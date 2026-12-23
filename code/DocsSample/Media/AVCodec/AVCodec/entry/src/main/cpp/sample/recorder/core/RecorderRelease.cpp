/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#include "Recorder.h"

#include <new>
#include <system_error>

#undef LOG_TAG
#define LOG_TAG "recorder"

namespace {
constexpr auto CAMERA_DRAIN_GRACE = std::chrono::milliseconds(50);
constexpr auto ENCODER_DRAIN_TIMEOUT = std::chrono::seconds(5);
constexpr auto RELEASE_WARNING_INTERVAL = std::chrono::seconds(5);

std::string ElapsedMilliseconds(std::chrono::steady_clock::time_point started)
{
    return std::to_string(std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now() - started).count()) + " ms";
}
}

bool Recorder::PrepareReleaseThread()
{
    std::lock_guard<std::mutex> releaseLock(releaseMutex_);
    try {
        auto thread = std::make_unique<std::thread>();
        const auto release = [this]() { WaitForReleaseRequest(); };
        *thread = releaseThreadFactory_ == nullptr ? std::thread(release) : releaseThreadFactory_(release);
        releaseThread_ = std::move(thread);
        releaseRequested_ = false;
        releaseResult_ = AVCODEC_SAMPLE_ERR_OK;
        releaseCompleted_ = false;
        cameraInputBound_ = false;
        return true;
    } catch (const std::system_error &error) {
        failure_.Record("recorder.release.thread", error.code().value(), "Start recorder release thread failed");
    } catch (const std::bad_alloc &) {
        failure_.Record("recorder.release.thread", AVCODEC_SAMPLE_ERR_ERROR, "Allocate recorder release thread failed");
    }
    releaseResult_ = AVCODEC_SAMPLE_ERR_ERROR;
    return false;
}

void Recorder::WaitForReleaseRequest()
{
    std::unique_lock<std::mutex> releaseLock(releaseMutex_);
    doneCond_.wait(releaseLock, [this]() { return releaseRequested_; });
    releaseLock.unlock();
    Release();
}

bool Recorder::BindCameraInput(const std::string &sessionId)
{
    std::lock_guard<std::mutex> lock(mutex_);
    std::lock_guard<std::mutex> releaseLock(releaseMutex_);
    if (sessionId.empty() || sessionId != sampleInfo_.output.sessionId || releaseCompleted_ ||
        releaseRequested_ || isStopping_) {
        return false;
    }
    cameraInputBound_ = true;
    return true;
}

bool Recorder::StartRelease(bool cameraStopped)
{
    {
        std::lock_guard<std::mutex> releaseLock(releaseMutex_);
        if (cameraInputBound_ && !cameraStopped) {
            // 编码故障能停止工作线程。相机仍借用输入端时，等待ArkTS确认停止供帧。
            return false;
        }
        if (releaseCompleted_ || releaseRequested_) {
            return true;
        }
        cameraInputBound_ = false;
        releaseRequested_ = true;
    }
    doneCond_.notify_all();
    return true;
}

void Recorder::ReleaseThread()
{
    const auto started = std::chrono::steady_clock::now();
    {
        // 错误释放与停止后的EOS提交串行，输入线程join后才允许Destroy。
        std::lock_guard<std::mutex> inputLock(videoInputMutex_);
        // videoInputStopping_请求停止Buffer视频输入；join保证销毁编码器时已无普通帧提交。
        videoInputStopping_.store(true);
        cleanupProgress_.Enter("workers.video.input");
        videoInputWorker_.Join();
    }
    cleanupProgress_.Enter("workers.video.output");
    videoOutputWorker_.Join();
    cleanupProgress_.Enter("workers.secondary.output");
    secondaryVideoOutputWorker_.Join();
    {
        std::lock_guard<std::mutex> inputLock(audioInputMutex_);
        cleanupProgress_.Enter("workers.audio.input");
        audioInputWorker_.Join();
    }
    cleanupProgress_.Enter("workers.audio.output");
    audioOutputWorker_.Join();
    sessionReport_.Event("workers.joined", ElapsedMilliseconds(started));
}

// [Start recorder_release]
void Recorder::ReleaseVideoEncoder()
{
    // 相机停止供帧、视频输入线程退出后才释放Receiver。
    frameReceiver_.reset();
    // [StartExclude recorder_release]
    // API 26要求先销毁副编码器，再销毁主编码器；主路拥有共享输入的生命周期。
    if (secondaryVideoEncoder_ != nullptr) {
        if (secondaryEncContext_ != nullptr) {
            secondaryEncContext_->isDestroyed.store(true);
            std::unique_lock<std::shared_mutex> codecLock(secondaryEncContext_->codecMutex);
            secondaryEncContext_->ClearQueue();
        }
        const int32_t ret = secondaryVideoEncoder_->Release();
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            releaseResult_ = ret;
            failure_.Record("recorder.secondary.destroy", ret, "Destroy secondary encoder failed");
        }
        secondaryVideoEncoder_.reset();
        if (secondaryEncContext_ != nullptr) {
            secondaryEncContext_.reset();
        }
    }
    // [EndExclude recorder_release]
    if (videoEncoder_ != nullptr) {
        if (encContext_ != nullptr) {
            // 回调只借用上下文。先拒绝迟到回调，再销毁codec和上下文。
            encContext_->isDestroyed.store(true);
            // 清空回调队列并取得写锁后，再释放codec buffer。
            std::unique_lock<std::shared_mutex> codecLock(encContext_->codecMutex);
            encContext_->ClearQueue();
        }
        // codec销毁前仍可能访问其输出surface，因此先释放codec，再归还应用持有的窗口引用。
        const int32_t ret = videoEncoder_->Release();
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            releaseResult_ = ret;
            failure_.Record("recorder.video.destroy", ret, "Destroy video encoder failed");
        }
        videoEncoder_.reset();
        if (sampleInfo_.video.window != nullptr) {
            OH_NativeWindow_DestroyNativeWindow(sampleInfo_.video.window);
            sampleInfo_.video.window = nullptr;
        }
    }
}
// [End recorder_release]

void Recorder::ReleaseAudioEncoder()
{
    if (audioEncContext_ != nullptr) {
        // inputMutex保证已有采集回调退出。后续回调读取isDestroyed后直接返回。
        std::lock_guard<std::mutex> inputLock(audioEncContext_->inputMutex);
        audioEncContext_->isDestroyed.store(true);
        audioEncContext_->inputCond.notify_all();
    }
    if (audioEncoder_ != nullptr) {
        if (audioEncContext_ != nullptr) {
            std::unique_lock<std::shared_mutex> codecLock(audioEncContext_->codecMutex);
            audioEncContext_->ClearQueue();
        }
        // 编码器停止回调后再停止采集器，最后才能释放两个组件共用的音频上下文。
        const int32_t ret = audioEncoder_->Release();
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            releaseResult_ = ret;
            failure_.Record("recorder.audio.destroy", ret, "Destroy audio encoder failed");
        }
        audioEncoder_.reset();
    }
    if (audioCapturer_ != nullptr) {
        const int32_t ret = audioCapturer_->AudioCapturerRelease();
        if (ret != AUDIOSTREAM_SUCCESS) {
            if (releaseResult_ == AVCODEC_SAMPLE_ERR_OK) {
                releaseResult_ = ret;
            }
            failure_.Record("recorder.audio.capture.release", ret, "Release audio capturer failed");
            sessionReport_.Event("audio.capture.release_unconfirmed", std::to_string(ret));
            return;
        }
        audioCapturer_.reset();
    }
    if (audioEncContext_ != nullptr) {
        // 该上下文只在所有音频线程结束且codec回调已停止后释放。
        audioEncContext_.reset();
    }
}

void Recorder::Release()
{
    AVCODEC_SAMPLE_LOGI("Release: Starting cleanup");

    {
        std::lock_guard<std::mutex> lock(mutex_);
        isStarted_ = false;
        audioInputStopping_ = true;
        // videoInputStopping_请求停止Buffer视频输入；isStarted_已清零，此时退出而不再提交EOS。
        videoInputStopping_ = true;
    }
    CancelWorkerWaits();

    AVCODEC_SAMPLE_LOGI("Release: Joining encoding threads...");
    ReleaseThread();
    AVCODEC_SAMPLE_LOGI("Release: All encoding threads joined");

    {
        std::lock_guard<std::mutex> lock(mutex_);
        ReleaseMediaPipeline();
        audioStats_.Stop();
        cleanupProgress_.Enter("output.finalize");
        CloseVideoDumpFiles();
        primaryStats_.Stop();
        secondaryStats_.Stop();
        RefreshStreamStorage(true, true);
        if (sampleInfo_.output.enableDualOutput) {
            RefreshStreamStorage(false, true);
        }
        if (encContext_ != nullptr) {
            // 视频codec已释放且输出线程已join，回调上下文不再会被访问。
            encContext_.reset();
        }
        const bool released = audioCapturer_ == nullptr;
        if (released) {
            sessionReport_.Event("native.released");
        }
        cleanupProgress_.Complete();
        if (releaseResult_ == AVCODEC_SAMPLE_ERR_OK && !failure_.Snapshot().stage.empty()) {
            releaseResult_ = AVCODEC_SAMPLE_ERR_ERROR;
        }
        std::lock_guard<std::mutex> releaseLock(releaseMutex_);
        // 收尾线程可以结束；采集器释放结果不明时继续持有会话，阻止交接给新任务。
        sessionActive_.store(!released);
        releaseCompleted_ = true;
    }
    doneCond_.notify_all();
    AVCODEC_SAMPLE_LOGI("Release: Cleanup complete, notifying doneCond");
}

void Recorder::ReleaseMediaPipeline()
{
    const auto muxerStarted = std::chrono::steady_clock::now();
    cleanupProgress_.Enter("muxers.release");
    ReleaseMuxers();
    sessionReport_.Event("muxers.released", ElapsedMilliseconds(muxerStarted));
    const auto videoStarted = std::chrono::steady_clock::now();
    cleanupProgress_.Enter("codec.video.release");
    ReleaseVideoEncoder();
    sessionReport_.Event("video.codec.released", ElapsedMilliseconds(videoStarted));
    const auto audioStarted = std::chrono::steady_clock::now();
    cleanupProgress_.Enter("codec.audio.release");
    ReleaseAudioEncoder();
    sessionReport_.Event("audio.codec.released", ElapsedMilliseconds(audioStarted));
}

void Recorder::CancelWorkerWaits()
{
    if (frameReceiver_ != nullptr) { frameReceiver_->CancelWait(); }
    for (auto *context : {encContext_.get(), secondaryEncContext_.get(), audioEncContext_.get()}) {
        if (context != nullptr) {
            context->inputCond.notify_all();
            context->inputBufferQueue.CancelWait();
            context->outputBufferQueue.CancelWait();
        }
    }
    std::lock_guard<std::mutex> lock(outputDoneMutex_);
    outputDoneCond_.notify_all();
}

void Recorder::AbortRecording(const char *reason)
{
    sessionReport_.Event("recording.aborted", reason);
    sessionReport_.End("output_failed");
    failure_.Record("recorder.output", AVCODEC_SAMPLE_ERR_ERROR, reason);
    AVCODEC_SAMPLE_LOGE("Abort recording: %{public}s", reason);
    const bool wasStopping = isStopping_.exchange(true);
    audioInputStopping_.store(true);
    isStarted_.store(false);
    // videoInputStopping_请求停止Buffer视频输入；先清零isStarted_，避免故障被当作正常停止而补发EOS。
    videoInputStopping_.store(true);
    CancelWorkerWaits();
    if (!wasStopping) {
        StartRelease();
    }
}

int32_t Recorder::WaitForDone()
{
    AVCODEC_SAMPLE_LOGI("Wait called");
    std::unique_lock<std::mutex> releaseLock(releaseMutex_);
    while (!doneCond_.wait_for(releaseLock, RELEASE_WARNING_INTERVAL, [this]() { return releaseCompleted_; })) {
        sessionReport_.Event("release.pending", "Resources remain owned until release completes");
        const auto progress = cleanupProgress_.Snapshot();
        AVCODEC_SAMPLE_LOGW("Recorder cleanup pending, stage: %{public}s, elapsedMs: %{public}lld",
            progress.stage.c_str(), static_cast<long long>(progress.elapsedMs));
    }
    const int32_t result = releaseResult_;
    std::unique_ptr<std::thread> releaseThread = std::move(releaseThread_);
    releaseLock.unlock();
    if (releaseThread != nullptr && releaseThread->joinable()) {
        releaseThread->join();
    }
    AVCODEC_SAMPLE_LOGI("Done");
    return result;
}

int32_t Recorder::StopStart()
{
    sessionReport_.Event("stop.requested");
    sessionReport_.End("user_stop");
    std::lock_guard<std::mutex> lock(mutex_);
    if (isStarted_) {
        isStopping_.store(true);
        AVCODEC_SAMPLE_LOGI("StopStart: isStopping set to true, audio continues");
        return AVCODEC_SAMPLE_ERR_OK;
    } else {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
}

int32_t Recorder::StopEnd()
{
    std::lock_guard<std::mutex> stopLock(stopMutex_);
    {
        // 先关闭动态参数入口，再给相机排空和编码器EOS留出收尾时间。
        std::lock_guard<std::mutex> lock(mutex_);
        isStopping_.store(true);
    }
    // ArkTS确认停止供帧后才调用StopEnd；未交给相机的初始化回滚也走此入口。
    if (!isStarted_) {
        StartRelease(true);
        return WaitForDone();
    }

    AVCODEC_SAMPLE_LOGI("StopEnd: Waiting for camera pipeline to flush...");
    cleanupProgress_.Enter("camera.drain");
    std::this_thread::sleep_for(CAMERA_DRAIN_GRACE);
    cleanupProgress_.Enter("video.eos.submit");
    int32_t ret = SendVideoEndOfStream();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        return AbortAndWait(ret, "Video encoder notifyEndOfStream failed");
    }
    ret = SendAudioEndOfStream();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        return AbortAndWait(ret, "Audio encoder notifyEndOfStream failed");
    }
    ret = WaitForEncoderEndOfStream();
    AVCODEC_SAMPLE_LOGI("StopEnd: Encoder drain finished, ret: %{public}d", ret);
    StartRelease(true);
    const int32_t releaseRet = WaitForDone();
    return ret == AVCODEC_SAMPLE_ERR_OK ? releaseRet : ret;
}

int32_t Recorder::SendVideoEndOfStream()
{
    if (sampleInfo_.video.bufferInput) { return SendBufferVideoEndOfStream(); }
    // EOS入队后仍需消费输出，直到每路视频线程读到EOS并退出。
    int32_t ret = videoEncoder_->NotifyEndOfStream();
    if (ret != AVCODEC_SAMPLE_ERR_OK || secondaryVideoEncoder_ == nullptr) {
        return ret;
    }
    return secondaryVideoEncoder_->NotifyEndOfStream();
}

int32_t Recorder::SendAudioEndOfStream()
{
    std::lock_guard<std::mutex> inputLock(audioInputMutex_);
    if (!isStarted_) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    if (audioEncoder_ == nullptr) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    if (audioEncContext_ == nullptr) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const auto started = std::chrono::steady_clock::now();
    audioInputStopping_.store(true);
    {
        std::lock_guard<std::mutex> lock(audioEncContext_->inputMutex);
        // 停止接收新的PCM，保留已采集的数据供正常收尾使用。
        audioEncContext_->capturePaused = true;
    }
    audioEncContext_->inputCond.notify_all();
    cleanupProgress_.Enter("workers.audio.input");
    audioInputWorker_.Join();
    sessionReport_.Event("audio.input.joined", ElapsedMilliseconds(started));
    cleanupProgress_.Enter("audio.eos.submit");
    return FinishAudioInput();
}

int32_t Recorder::WaitForEncoderEndOfStream()
{
    const auto deadline = std::chrono::steady_clock::now() + ENCODER_DRAIN_TIMEOUT;
    cleanupProgress_.Enter("video.drain");
    const int32_t videoRet = WaitForVideoEndOfStream(deadline);
    if (audioEncoder_ != nullptr) {
        cleanupProgress_.Enter("audio.drain");
    }
    const int32_t audioRet = WaitForAudioEndOfStream(deadline);
    return videoRet == AVCODEC_SAMPLE_ERR_OK ? audioRet : videoRet;
}

int32_t Recorder::WaitForVideoEndOfStream(std::chrono::steady_clock::time_point deadline)
{
    const auto started = std::chrono::steady_clock::now();
    std::unique_lock<std::mutex> lock(outputDoneMutex_);
    const bool done = outputDoneCond_.wait_until(lock, deadline, [this]() {
        return !isStarted_ || (videoOutputDone_ && (secondaryVideoEncoder_ == nullptr || secondaryVideoOutputDone_));
    });
    sessionReport_.Event("video.drain.wait", ElapsedMilliseconds(started));
    if (!done || !videoOutputEosReceived_ ||
        (sampleInfo_.output.enableDualOutput && !secondaryVideoOutputEosReceived_)) {
        sessionReport_.Event("video.drain", done ? "ended_without_eos" : "timeout");
        sessionReport_.End(done ? "video_eos_missing" : "video_eos_timeout");
        failure_.Record("recorder.video.drain", AVCODEC_SAMPLE_ERR_ERROR,
            done ? "Video output ended without EOS" : "Video EOS drain timed out");
        AVCODEC_SAMPLE_LOGW("Video drain failed: done=%{public}d", done);
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Recorder::WaitForAudioEndOfStream(std::chrono::steady_clock::time_point deadline)
{
    if (audioEncoder_ == nullptr) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    std::unique_lock<std::mutex> lock(outputDoneMutex_);
    const auto started = std::chrono::steady_clock::now();
    const bool done = outputDoneCond_.wait_until(lock, deadline, [this]() {
        return !isStarted_ || audioOutputDone_.load();
    });
    sessionReport_.Event("audio.drain.wait", ElapsedMilliseconds(started));
    if (!done || !audioOutputEosReceived_) {
        sessionReport_.Event("audio.drain", done ? "ended_without_eos" : "timeout");
        sessionReport_.End(done ? "audio_eos_missing" : "audio_eos_timeout");
        failure_.Record("recorder.audio.drain", AVCODEC_SAMPLE_ERR_ERROR,
            done ? "Audio output ended without EOS" : "Audio EOS drain timed out");
        AVCODEC_SAMPLE_LOGW("Audio drain failed: done=%{public}d", done);
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Recorder::AbortAndWait(int32_t errorCode, const char *reason)
{
    AbortRecording(reason);
    StartRelease(true);
    (void)WaitForDone();
    return errorCode;
}

void Recorder::ReleaseMuxers()
{
    // 所有输出线程已join；先结束容器写入并刷新文件尾，再销毁codec。
    if (muxer_ != nullptr) {
        const int32_t ret = muxer_->Release();
        sessionReport_.Event("primary.muxer_released", std::to_string(ret));
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            releaseResult_ = ret;
            failure_.Record("recorder.primary.muxer", ret, "Destroy primary muxer failed");
            AVCODEC_SAMPLE_LOGE("Release primary muxer failed, ret: %{public}d", ret);
        }
        muxer_.reset();
    }
    if (secondaryMuxer_ != nullptr) {
        const int32_t ret = secondaryMuxer_->Release();
        sessionReport_.Event("secondary.muxer_released", std::to_string(ret));
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            releaseResult_ = ret;
            failure_.Record("recorder.secondary.muxer", ret, "Destroy secondary muxer failed");
            AVCODEC_SAMPLE_LOGE("Release secondary muxer failed, ret: %{public}d", ret);
        }
        secondaryMuxer_.reset();
    }
}
