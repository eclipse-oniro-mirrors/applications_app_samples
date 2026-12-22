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
#include <string>
#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"

#undef LOG_TAG
#define LOG_TAG "recorder"

Recorder::~Recorder()
{
    // Release线程会访问Recorder成员；析构前必须等待它和所有工作线程退出。
    StartRelease(true);
    (void)WaitForDone();
    if (audioCapturer_ != nullptr) {
        // 采集服务仍可能使用旧句柄和已停用的回调上下文，保留到进程退出。
        (void)audioCapturer_.release();
        (void)audioEncContext_.release();
    }
}

int32_t Recorder::Init(SampleInfo &sampleInfo)
{
    std::unique_lock<std::mutex> lock(mutex_);
    CHECK_AND_RETURN_RET_LOG(!isStarted_, AVCODEC_SAMPLE_ERR_ERROR, "Already started.");
    CHECK_AND_RETURN_RET_LOG(videoEncoder_ == nullptr && muxer_ == nullptr,
                             AVCODEC_SAMPLE_ERR_ERROR, "Already started.");
    CHECK_AND_RETURN_RET_LOG(audioCapturer_ == nullptr, AVCODEC_SAMPLE_ERR_ERROR,
                             "Previous audio capturer release was not confirmed");
    {
        std::lock_guard<std::mutex> releaseLock(releaseMutex_);
        CHECK_AND_RETURN_RET_LOG(releaseCompleted_, AVCODEC_SAMPLE_ERR_ERROR,
                                 "Previous recorder release is still running");
    }

    JoinPreviousSessionThreads();
    sampleInfo_ = sampleInfo;
    sampleInfo_.output.sessionId = CreateCodecSessionId("recording");
    cleanupProgress_.Reset();
    sessionReport_.Begin(sampleInfo_.output.sessionId, DescribeCodecRequest(sampleInfo_, true));
    sessionReport_.Event("initialize.begin");
    AVCODEC_SAMPLE_LOGI("Recording session: %{public}s", sampleInfo_.output.sessionId.c_str());
    ResetSessionState();
    // 先创建收尾线程，编码线程或回调报错后只需通知，不再尝试创建线程。
    if (!PrepareReleaseThread()) {
        sessionReport_.Event("initialize.end", "Release thread creation failed");
        sessionReport_.End("initialize_failed");
        AVCODEC_SAMPLE_LOGE("Recorder release thread creation failed");
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    sessionActive_.store(true);
    AVCODEC_SAMPLE_LOGI("Init config: mime=%{public}s, size=%{public}dx%{public}d, fps=%{public}.2f, "
        "bitrate=%{public}" PRId64 ", pixelFormat=%{public}d, sync=%{public}d, outputFormat=%{public}d, "
        "audio=%{public}dHz/%{public}dch/%{public}" PRId64 "bps",
        sampleInfo_.video.videoCodecMime.c_str(), sampleInfo_.video.videoWidth, sampleInfo_.video.videoHeight,
        sampleInfo_.video.frameRate, sampleInfo_.video.bitrate, sampleInfo_.video.pixelFormat,
        sampleInfo_.codec.codecSyncMode, sampleInfo_.output.outputFormat, sampleInfo_.audio.audioSampleRate,
        sampleInfo_.audio.audioChannelCount, sampleInfo_.audio.audioBitRate);

    const int32_t ret = InitializeSession(sampleInfo);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("recorder.initialize", ret, "创建或配置编码器、封装器失败");
        sessionReport_.Event("initialize.end", std::to_string(ret));
        sessionReport_.End("initialize_failed");
        AVCODEC_SAMPLE_LOGE("Recorder session initialization failed, ret: %{public}d", ret);
        // 初始化可能已经创建了部分codec、Muxer或采集器；统一走收尾线程，避免下一次录制复用残留资源。
        lock.unlock();
        StartRelease();
        (void)WaitForDone();
        return ret;
    }
    sessionReport_.Event("initialize.end");
    AVCODEC_SAMPLE_LOGI("Succeed");
    return AVCODEC_SAMPLE_ERR_OK;
}

void Recorder::ResetSessionState()
{
    audioInputStopping_ = false;
    videoOutputDone_ = false;
    secondaryVideoOutputDone_ = false;
    audioOutputDone_ = false;
    isStopping_ = false;
    secondarySampleInfo_ = {};
    primaryStats_.Reset(sampleInfo_.video);
    secondaryStats_.Reset(secondarySampleInfo_.video);
    primaryStorageAtUs_ = 0;
    secondaryStorageAtUs_ = 0;
    primaryFileBytes_ = -1;
    secondaryFileBytes_ = -1;
    failure_.Reset(sampleInfo_.video.videoCodecMime, sampleInfo_.codec.codecName,
        sampleInfo_.video.bufferInput ? BUFFER : SURFACE);
    audioStats_.Reset(sampleInfo_.audio.audioSampleRate, sampleInfo_.audio.audioChannelCount);
    videoOutputEosReceived_ = false;
    secondaryVideoOutputEosReceived_ = false;
    audioOutputEosReceived_ = false;
    isAudioEncFirstFrame_ = true;
    audioSubmittedFrames_ = 0;
    // videoInputStopping_控制Buffer视频输入停止；新会话清零，允许输入线程重新取帧。
    videoInputStopping_ = false;
    captureStartedUs_ = 0;
    audioCaptureOffsetUs_ = 0;
    lastVideoInputPtsUs_ = 0;
    isPaused_ = false;
    pauseRevision_ = 0;
    pauseStartedUs_ = 0;
    pausedDurationUs_ = 0;
}

int32_t Recorder::SetPaused(const std::string &sessionId, bool paused)
{
    std::lock_guard<std::mutex> inputLock(mediaInputMutex_);
    std::lock_guard<std::mutex> lock(mutex_);
    if (sessionId != sampleInfo_.output.sessionId || !isStarted_ || isStopping_ ||
        !sampleInfo_.video.bufferInput || sampleInfo_.output.enableDualOutput) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    if (isPaused_.load() == paused) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    const int64_t now = RecorderClockUs();
    if (paused) {
        pauseStartedUs_ = now;
    } else {
        pausedDurationUs_ += now - pauseStartedUs_;
        OH_ImageNative *stale = frameReceiver_->ReadLatest();
        if (stale != nullptr) { (void)OH_ImageNative_Release(stale); }
    }
    if (audioEncContext_ != nullptr) {
        std::lock_guard<std::mutex> audioLock(audioEncContext_->inputMutex);
        audioEncContext_->capturePaused = paused;
    }
    isPaused_.store(paused);
    if (audioEncContext_ != nullptr) { audioEncContext_->inputCond.notify_all(); }
    ++pauseRevision_;
    sessionReport_.Event(paused ? "recording.paused" : "recording.resumed");
    return AVCODEC_SAMPLE_ERR_OK;
}

void Recorder::JoinPreviousSessionThreads()
{
    std::unique_ptr<std::thread> completedReleaseThread;
    {
        std::lock_guard<std::mutex> releaseLock(releaseMutex_);
        completedReleaseThread = std::move(releaseThread_);
    }
    // 完成标记发布后，收尾线程只通知等待者并退出，无需再取得mutex_。
    if (completedReleaseThread != nullptr && completedReleaseThread->joinable()) {
        completedReleaseThread->join();
    }

    audioInputWorker_.Join();
    audioOutputWorker_.Join();
}

int32_t Recorder::Start()
{
    std::unique_lock<std::mutex> lock(mutex_);
    CHECK_AND_RETURN_RET_LOG(!isStarted_, AVCODEC_SAMPLE_ERR_ERROR, "Already started.");
    CHECK_AND_RETURN_RET_LOG(encContext_ != nullptr && videoEncoder_ != nullptr && muxer_ != nullptr,
        AVCODEC_SAMPLE_ERR_ERROR, "Recorder is not initialized");
    CHECK_AND_RETURN_RET_LOG(!isStopping_, AVCODEC_SAMPLE_ERR_ERROR, "Recorder is stopping");
    captureStartedUs_ = RecorderClockUs();
    if (frameReceiver_ != nullptr) {
        // 预览阶段可能已产生帧，开始录制时丢弃这些旧图像。
        OH_ImageNative *stale = frameReceiver_->ReadLatest();
        if (stale != nullptr) { (void)OH_ImageNative_Release(stale); }
    }
    int32_t ret = StartVideoPipeline();
    if (ret == AVCODEC_SAMPLE_ERR_OK && audioEncContext_ != nullptr) {
        ret = StartAudioPipeline();
    }
    if (ret == AVCODEC_SAMPLE_ERR_OK) {
        ret = StartVideoInputThread();
    }
    if (ret == AVCODEC_SAMPLE_ERR_OK && (!isStarted_ || encContext_->hasError ||
        (audioEncContext_ != nullptr && audioEncContext_->hasError))) {
        ret = AVCODEC_SAMPLE_ERR_ERROR;
    }
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("recorder.start", ret, "启动采集、编码或工作线程失败");
        sessionReport_.End("start_failed");
        isStopping_ = true;
        isStarted_ = false;
        audioInputStopping_ = true;
        videoInputStopping_ = true;
        CancelWorkerWaits();
        lock.unlock();
        if (StartRelease()) {
            (void)WaitForDone();
        }
        return ret;
    }
    sessionReport_.Event("encoder.started");
    AVCODEC_SAMPLE_LOGI("Recorder started");
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Recorder::StartAudioPipeline()
{
    audioEncContext_->ClearCache();
    audioCaptureOffsetUs_ = sampleInfo_.video.bufferInput ? RecorderClockUs() - captureStartedUs_ : 0;
    if (!audioCapturer_->AudioCapturerStart()) {
        failure_.Record("recorder.audio.capture", AVCODEC_SAMPLE_ERR_ERROR, "Start audio capturer failed");
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const int32_t ret = audioEncoder_->Start();
    CHECK_AND_RETURN_RET_LOG(ret == AVCODEC_SAMPLE_ERR_OK, ret, "Start audio encoder failed");
    bool started = false;
    if (sampleInfo_.codec.codecSyncMode) {
        started = audioInputWorker_.Start([this]() { AudioEncInputSyncThread(); }) &&
            audioOutputWorker_.Start([this]() { AudioEncOutputSyncThread(); });
    } else {
        started = audioInputWorker_.Start([this]() { AudioEncInputAsyncThread(); }) &&
            audioOutputWorker_.Start([this]() { AudioEncOutputAsyncThread(); });
    }
    CHECK_AND_RETURN_RET_LOG(started, AVCODEC_SAMPLE_ERR_ERROR, "Create audio encoding workers failed");
    return AVCODEC_SAMPLE_ERR_OK;
}

// [Start Recorder::AudioEncOutputThread]
void Recorder::AudioEncOutputThread()
{
    while (true) {
        CHECK_AND_BREAK_LOG(isStarted_, "Work done, thread out");
 
        std::shared_ptr<CodecBufferInfo> bufferInfo = audioEncContext_->outputBufferQueue.Dequeue();
        std::shared_lock<std::shared_mutex> codecLock(audioEncContext_->codecMutex);
        CHECK_AND_BREAK_LOG(isStarted_, "Work done, thread out");
        CHECK_AND_CONTINUE_LOG(bufferInfo != nullptr, "Buffer queue is empty, continue");
 
        audioEncContext_->outputFrameCount++;
        AVCODEC_SAMPLE_LOGI(
            "Audio Out buffer count: %{public}u, size: %{public}d, flag: %{public}u, pts: %{public}" PRId64,
            audioEncContext_->outputFrameCount.load(), bufferInfo->attr.size, bufferInfo->attr.flags,
            bufferInfo->attr.pts);
        const bool isEosBuffer = (bufferInfo->attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
        int32_t writeRet = AVCODEC_SAMPLE_ERR_OK;
        if (!isEosBuffer && bufferInfo->attr.size > 0) {
            // AAC只编码一次；同一输出Buffer依次写入两个Muxer，之后仍按原索引归还。
            writeRet = muxer_->WriteSample(muxer_->GetAudioTrackId(), bufferInfo->buffer, bufferInfo->attr);
            if (writeRet == AVCODEC_SAMPLE_ERR_OK && secondaryMuxer_ != nullptr) {
                writeRet = secondaryMuxer_->WriteSample(secondaryMuxer_->GetAudioTrackId(), bufferInfo->buffer,
                    bufferInfo->attr);
            }
        }
        int32_t ret = audioEncoder_->FreeOutputData(bufferInfo->bufferIndex);
        CHECK_AND_BREAK_LOG(ret == AVCODEC_SAMPLE_ERR_OK, "Encoder output thread out");
        if (writeRet != AVCODEC_SAMPLE_ERR_OK) {
            AbortRecording("Write encoded audio sample failed");
            break;
        }
        if (isEosBuffer) {
            AVCODEC_SAMPLE_LOGI("Audio EOS processed, exiting output thread");
            isAudioEos_.store(true);
            videoEosCond_.notify_all();
            break;
        }
    }
    AVCODEC_SAMPLE_LOGI("Exit, frame count: %{public}u", audioEncContext_->inputFrameCount);
}
// [End Recorder::AudioEncOutputThread]
