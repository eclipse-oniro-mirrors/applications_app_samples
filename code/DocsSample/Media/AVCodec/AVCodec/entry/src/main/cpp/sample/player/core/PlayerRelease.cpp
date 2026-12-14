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

#include "Player.h"

#include <new>
#include <system_error>

#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"

#undef LOG_TAG
#define LOG_TAG "samplePlayer"

namespace {
constexpr auto FAILURE_CHECK_INTERVAL = std::chrono::milliseconds(100);
}

bool Player::StartRelease()
{
    if (releaseThread_ && releaseThread_->joinable()) {
        return true;
    }
    try {
        auto thread = std::make_unique<std::thread>();
        const auto release = [this]() { ReleaseWorker(); };
        *thread = releaseThreadFactory_ == nullptr ? std::thread(release) : releaseThreadFactory_(release);
        releaseThread_ = std::move(thread);
        return true;
    } catch (const std::system_error &error) {
        RecordCleanup("release.thread.start", error.code().value());
    } catch (const std::bad_alloc &) {
        RecordCleanup("release.thread.start", AVCODEC_SAMPLE_ERR_ERROR);
    }
    return false;
}

void Player::StartReleaseOrRun()
{
    if (!StartRelease()) {
        // 调用方已进入收尾，且未持有操作锁。控制线程可以直接等待工作线程退出。
        ReleaseWorker();
    }
}

void Player::ReleaseWorker()
{
    AVCODEC_SAMPLE_LOGI("Release worker started");
    std::unique_lock<std::mutex> lock(doneMutex);
    // 回调错误可能只停止一条流水线；有界等待可检查未发完成通知的线程失败。
    while (!playbackFailed_.load() && !(isAudioDone.load() && isVideoDone.load())) {
        if (!backgroundPolicyChanged_) {
            doneCond_.wait_for(lock, FAILURE_CHECK_INTERVAL);
            continue;
        }
        backgroundPolicyChanged_ = false;
        lock.unlock();
        {
            std::lock_guard<std::mutex> playerLock(mutex_);
            ApplyBackgroundPolicy();
        }
        lock.lock();
    }
    lock.unlock();
    if (isReleased_.exchange(true)) {
        return;
    }
    Release();
}

void Player::JoinReleaseThread()
{
    if (!releaseThread_ || !releaseThread_->joinable()) {
        releaseThread_.reset();
        return;
    }
    if (releaseThread_->get_id() == std::this_thread::get_id()) {
        return;
    }
    releaseThread_->join();
    releaseThread_.reset();
}

bool Player::HasWorkerThreads() const
{
    return videoPipeline_.HasThreads() || audioPipeline_.HasThreads();
}

void Player::JoinWorkerThreads(bool trackCleanup)
{
    if (trackCleanup) {
        cleanupProgress_.Enter("workers.video");
    }
    videoPipeline_.Join();
    if (trackCleanup) {
        cleanupProgress_.Enter("workers.audio");
    }
    audioPipeline_.Join();
}

void Player::RecordCleanup(const char *stage, int32_t result)
{
    if (result == 0) { return; }
    cleanupFailure_.Record(stage, result, "Native resource cleanup failed");
    AVCODEC_SAMPLE_LOGW("Playback cleanup failed: %{public}s, ret: %{public}d", stage, result);
}

bool Player::RecordVideoDecoderReclaim()
{
    if (videoDecContext_ == nullptr || !videoDecContext_->isReclaimed.load()) {
        return false;
    }
    failure_.Record("video.decoder.reclaim", AVCODEC_SAMPLE_ERR_ERROR, "视频解码器已被系统回收");
    return true;
}

// [Start player_release]
void Player::ReleaseVideoDecoder(bool trackCleanup)
{
    OHNativeWindow *decoderWindow = decoderWindowLease_.GetWindow();
    const bool reclaimed = videoDecContext_ != nullptr && videoDecContext_->isReclaimed.load();
    if (videoDecContext_ != nullptr) {
        videoDecContext_->isDestroyed = true;
    }
    if (videoDecoder_ != nullptr) {
        // [StartExclude player_release]
        if (trackCleanup && !reclaimed) {
            cleanupProgress_.Enter("gpu.quiesce");
        }
        if (!reclaimed && videoSink_ != nullptr && !videoSink_->Quiesce()) {
            RecordCleanup("sink.quiesce", AVCODEC_SAMPLE_ERR_ERROR);
            AVCODEC_SAMPLE_LOGW("Wait video presentation before decoder release failed");
        }
        // [EndExclude player_release]
        if (trackCleanup) {
            cleanupProgress_.Enter("codec.video.destroy");
        }
        RecordCleanup("video.decoder.destroy", videoDecoder_->Release());
        videoDecoder_.reset();
    }
    if (sampleInfo_.video.window == decoderWindow) {
        sampleInfo_.video.window = nullptr;
    }
    // OH_VideoDecoder_Destroy()完成后，codec不再访问输出surface，才能解除窗口引用。
    decoderWindowLease_ = {};
    if (videoDecContext_ != nullptr) {
        std::unique_lock<std::shared_mutex> codecLock(videoDecContext_->codecMutex);
        videoDecContext_->ClearQueue();
        codecLock.unlock();
        videoDecContext_.reset();
    }
}
// [End player_release]

int32_t Player::ReleaseAudioDecoderHandle()
{
    if (audioDecoder_ == nullptr) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    const int32_t ret = audioDecoder_->Release();
    audioDecoder_.reset();
    return ret;
}

int32_t Player::ReleaseAudioDecoder(bool trackCleanup)
{
    if (trackCleanup && audioDecoder_ != nullptr) {
        cleanupProgress_.Enter("codec.audio.destroy");
    }
    const int32_t ret = ReleaseAudioDecoderHandle();
    RecordCleanup("audio.decoder.destroy", ret);
    if (audioDecContext_ != nullptr && audioRenderer_ == nullptr) {
        std::unique_lock<std::shared_mutex> codecLock(audioDecContext_->codecMutex);
        audioDecContext_->ClearQueue();
        codecLock.unlock();
        audioDecContext_.reset();
    }
    return ret;
}

PlaybackCompletionReason Player::GetCompletionReason(bool &playbackSucceeded) const
{
    const bool hasDecodedOutput = hasDecodedOutput_.load() ||
        (videoDecContext_ != nullptr && videoDecContext_->outputFrameCount > 0) ||
        (audioDecContext_ != nullptr && audioDecContext_->outputFrameCount > 0);
    const bool codecFailed = (videoDecContext_ != nullptr && videoDecContext_->hasError.load()) ||
        (audioDecContext_ != nullptr && audioDecContext_->hasError.load());
    const bool stoppedByUser = stopRequested_.load();
    playbackSucceeded = stoppedByUser || (hasDecodedOutput && !playbackFailed_.load() && !codecFailed);
    if (stoppedByUser) {
        return PlaybackCompletionReason::STOPPED;
    }
    return playbackSucceeded ? PlaybackCompletionReason::COMPLETED : PlaybackCompletionReason::ERROR;
}

int32_t Player::ReleaseAudioRenderer()
{
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ == nullptr) {
        return AUDIOSTREAM_SUCCESS;
    }
    const int32_t ret = OH_AudioRenderer_Release(audioRenderer_);
    if (ret == AUDIOSTREAM_SUCCESS) {
        audioRenderer_ = nullptr;
    }
    return ret;
}

void Player::ReleasePlaybackResources()
{
    audioWorkerRunning_ = false;
    audioTrackSwitching_ = false;
    // 回收后优先销毁解码器。送显线程已退出，输出Surface保留到Destroy完成。
    const bool videoReclaimed = videoDecContext_ != nullptr && videoDecContext_->isReclaimed.load();
    if (videoReclaimed) {
        ReleaseVideoDecoder(true);
    }
    if (videoDecContext_ != nullptr) {
        videoDecContext_->isDestroyed = true;
    }
    if (audioDecContext_ != nullptr) {
        audioDecContext_->isDestroyed = true;
    }
    if (audioRenderer_ != nullptr) {
        cleanupProgress_.Enter("audio.renderer.release");
        RecordCleanup("audio.renderer.release", ReleaseAudioRenderer());
    }
#ifdef DEBUG_DECODE
    if (audioOutputFile_.is_open()) {
        audioOutputFile_.close();
    }
#endif
    if (demuxer_ != nullptr) {
        cleanupProgress_.Enter("demuxer.release");
        RecordCleanup("demuxer.release", demuxer_->Release());
        demuxer_.reset();
    }
    // 先销毁codec。OpenGL的NativeImage和直连XComponent surface仍是其输出端，
    // 必须等codec完全释放后才能拆除sink。
    if (!videoReclaimed) {
        ReleaseVideoDecoder(true);
    }
    ReleaseVideoSink();
    ReleaseAudioDecoder(true);
    if (outputFile_ != nullptr && outputFile_->is_open()) {
        cleanupProgress_.Enter("dump.close");
        outputFile_->close();
        if (outputFile_->fail()) { RecordCleanup("dump.close", AVCODEC_SAMPLE_ERR_ERROR); }
        dumpSession_.Stop(outputFile_->fail() ? "write_failed" : "completed");
    }
    outputFile_ = nullptr;
    if (builder_ != nullptr) {
        cleanupProgress_.Enter("audio.builder.destroy");
        RecordCleanup("audio.builder.destroy", OH_AudioStreamBuilder_Destroy(builder_));
        builder_ = nullptr;
    }
    doneCond_.notify_all();
}

void Player::ReleaseVideoSink()
{
    if (videoSink_ == nullptr) {
        return;
    }
    // 先保存诊断，再释放解码输出和XComponent使用的送显资源。
    completedPlaybackInfo_.videoSinkDiagnostics = videoSink_->GetDiagnostics();
    cleanupProgress_.Enter("gpu.reset");
    videoSink_->Reset();
    videoSink_.reset();
    videoSinkRunMode_ = -1;
}

void Player::Release()
{
    cleanupProgress_.Enter("control.wait");
    std::lock_guard<std::mutex> operationLock(audioTrackOperationMutex_);
    std::unique_lock<std::mutex> lock(mutex_);
    stateMachine_.BeginStop();
    isStarted_ = false;
    audioWorkerRunning_ = false;
    paused_ = false;
    renderSingleFrameAfterSeek_ = false;
    NotifyPlaybackTimingChanged();
    CancelAudioStartAfterVideoSeek();
    CancelWorkerWaits();
    JoinWorkerThreads(true);
    (void)RecordVideoDecoderReclaim();
    bool playbackSucceeded = false;
    const PlaybackCompletionReason completionReason = GetCompletionReason(playbackSucceeded);
    diagnostics_.RecordEvent(completionReason == PlaybackCompletionReason::ERROR ? "playback.failed" :
        (completionReason == PlaybackCompletionReason::STOPPED ? "playback.stopped" : "playback.completed"),
        playbackPositionUs_.load());
    if (completionReason == PlaybackCompletionReason::ERROR) {
        failure_.Record("playback.output", AVCODEC_SAMPLE_ERR_ERROR,
            "播放未产生有效输出或工作线程异常结束；详细原因请结合日志检查");
    }
    // 完成回调在资源释放后到达ArkTS；先保存计数，避免结束报告读取到重置后的零值。
    completedPlaybackInfo_ = GetPlaybackInfo();
    ReleasePlaybackResources();
    const bool rendererReleasePending = audioRenderer_ != nullptr;
    completedPlaybackInfo_.cleanupFailure = cleanupFailure_.Snapshot();
    cleanupProgress_.Complete();
    completedPlaybackInfo_.cleanupProgress = cleanupProgress_.Snapshot();
    auto playDoneCallback = sampleInfo_.playback.playDoneCallback;
    void *playDoneCallbackData = sampleInfo_.playback.playDoneCallbackData;
    sampleInfo_.playback.playDoneCallback = nullptr;
    sampleInfo_.playback.playDoneCallbackData = nullptr;
    ResetReleasedPlaybackState();
    stateMachine_.CompleteStop(rendererReleasePending);
    lock.unlock();
    if (playDoneCallback != nullptr) {
        playDoneCallback(playDoneCallbackData, {playbackSucceeded, completionReason, rendererReleasePending});
    }
    AVCODEC_SAMPLE_LOGI("Succeed");
}

void Player::ResetReleasedPlaybackState()
{
    smartFluencyAvailable_ = false;
    isBufferMode_ = false;
    speed.store(1.0f);
    playbackPositionUs_.store(0);
    playbackDurationUs_.store(0);
    videoOutputFrames_.store(0);
    videoRenderedFrames_.store(0);
    videoDroppedFrames_.store(0);
    audioOutputBuffers_.store(0);
    bufferPresentFrames_.store(0);
    bufferPresentFailures_.store(0);
    bufferPresentDurationNs_.store(0);
    {
        std::lock_guard<std::mutex> diagnosticsLock(videoSinkDiagnosticsMutex_);
        videoSinkDiagnostics_ = {};
    }
    softwareDecoderFallbackUsed_.store(false);
    hasVideoTrack_.store(false);
    hasAudioTrack_.store(false);
    hasDecodedOutput_ = false;
    audioCallbackContext_.interrupted = false;
    audioCallbackContext_.resumePending = false;
    audioCallbackContext_.interruptHint = AUDIOSTREAM_INTERRUPT_HINT_NONE;
    audioCallbackContext_.ducked = false;
    backgroundPausedPlayback_ = false;
    diagnostics_.SetBackgroundPaused(false);
    seekInProgress_ = false;
    seekTargetUs_ = 0;
    discardVideoUntilSeekTarget_ = false;
    discardAudioUntilSeekTarget_ = false;
}
