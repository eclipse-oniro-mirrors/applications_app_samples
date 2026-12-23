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

#include <algorithm>
#include <cmath>
#include <queue>
#include <sys/stat.h>

#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"

#undef LOG_TAG
#define LOG_TAG "samplePlayer"

namespace {
constexpr double NANOSECONDS_PER_MICROSECOND = 1000.0;
} // 匿名命名空间

Player::~Player()
{
    stateMachine_.BeginStop();
    isStarted_ = false;
    if (!releaseThread_ || !releaseThread_->joinable()) {
        if (!HasWorkerThreads()) {
            std::lock_guard<std::mutex> lock(doneMutex);
            isAudioDone = true;
            isVideoDone = true;
        }
        StartReleaseOrRun();
    }
    JoinReleaseThread();
    if (audioRenderer_ != nullptr && audioDecContext_ != nullptr) {
        // SDK仍可能调用旧回调。等待在途回调退出，将失效的上下文保留到进程结束。
        std::unique_lock<std::shared_mutex> callbackLock(audioDecContext_->rendererCallbackMutex);
        (void)audioDecContext_.release();
    }
}

PlayerState Player::GetState() const
{
    return stateMachine_.GetState();
}

PlaybackInfo Player::GetPlaybackInfo() const
{
    PlaybackInfo info;
    info.state = stateMachine_.GetState();
    info.failure = failure_.Snapshot();
    info.cleanupFailure = cleanupFailure_.Snapshot();
    info.cleanupProgress = cleanupProgress_.Snapshot();
    info.diagnostics = diagnostics_.Snapshot();
    if (info.state == PLAYER_STATE_IDLE || info.state == PLAYER_STATE_CLEANUP_PENDING) {
        return info;
    }
    info.speed = speed.load();
    info.durationUs = playbackDurationUs_.load();
    info.hasVideo = hasVideoTrack_.load();
    info.hasAudio = hasAudioTrack_.load();
    info.smartFluencyAvailable = smartFluencyAvailable_.load();
    info.hdrVividConfirmed = hdrVividConfirmed_.load();
    info.softwareDecoderFallbackUsed = softwareDecoderFallbackUsed_.load();
    info.isBufferMode = isBufferMode_.load();
    info.videoOutputFrames = videoOutputFrames_.load();
    info.videoRenderedFrames = videoRenderedFrames_.load();
    info.videoDroppedFrames = videoDroppedFrames_.load();
    info.audioOutputBuffers = audioOutputBuffers_.load();
    info.bufferPresentFrames = bufferPresentFrames_.load();
    info.bufferPresentFailures = bufferPresentFailures_.load();
    const uint64_t bufferPresentDurationNs = bufferPresentDurationNs_.load();
    if (info.bufferPresentFrames > 0) {
        info.bufferPresentAverageUs = static_cast<double>(bufferPresentDurationNs) /
            static_cast<double>(info.bufferPresentFrames) / NANOSECONDS_PER_MICROSECOND;
    }
    info.positionUs = playbackPositionUs_.load();
    {
        std::lock_guard<std::mutex> lock(videoSinkDiagnosticsMutex_);
        info.videoSinkDiagnostics = videoSinkDiagnostics_;
    }
    info.diagnostics.audioInterrupted = audioCallbackContext_.interrupted.load();
    info.diagnostics.audioInterruptions = audioCallbackContext_.interruptCount.load();
    info.diagnostics.lastAudioInterruptHint = audioCallbackContext_.interruptHint.load();
    info.diagnostics.backgroundPaused = backgroundPausedPlayback_.load();
    if (info.durationUs > 0) {
        info.positionUs = std::clamp(info.positionUs, int64_t { 0 }, info.durationUs);
    }
    return info;
}

PlaybackInfo Player::GetCompletedPlaybackInfo() const
{
    std::lock_guard<std::mutex> lock(mutex_);
    return completedPlaybackInfo_;
}

MediaInfo Player::GetMediaInfo() const
{
    std::lock_guard<std::mutex> lock(mutex_);
    MediaInfo info = mediaInfo_;
    info.hdrVividConfirmed = hdrVividConfirmed_.load();
    return info;
}

std::shared_ptr<const ElementaryVideoStream> Player::GetElementaryPreviewSource(int32_t fd, int64_t offset,
    int64_t length) const
{
    std::lock_guard<std::mutex> lock(mutex_);
    if (demuxer_ == nullptr || !mediaInfo_.elementaryStream || offset != sampleInfo_.source.inputFileOffset ||
        length != sampleInfo_.source.inputFileSize) {
        return nullptr;
    }
    struct stat playbackFile {};
    struct stat previewFile {};
    if (fstat(sampleInfo_.source.inputFd, &playbackFile) != 0 || fstat(fd, &previewFile) != 0 ||
        playbackFile.st_dev != previewFile.st_dev || playbackFile.st_ino != previewFile.st_ino) {
        return nullptr;
    }
    return demuxer_->GetElementaryStream();
}

bool Player::IsSmartFluencyAvailable() const
{
    return smartFluencyAvailable_.load();
}

int32_t Player::Stop()
{
    std::unique_lock<std::mutex> operationLock(audioTrackOperationMutex_);
    std::unique_lock<std::mutex> lock(mutex_);
    PlayerState currentState = stateMachine_.GetState();
    if (currentState == PLAYER_STATE_STOPPING) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    CHECK_AND_RETURN_RET_LOG(currentState == PLAYER_STATE_PLAYING || currentState == PLAYER_STATE_PAUSED ||
        currentState == PLAYER_STATE_READY,
        AVCODEC_SAMPLE_ERR_ERROR, "Stop requires ready, playing or paused state: %{public}d",
        static_cast<int32_t>(currentState));
    CHECK_AND_RETURN_RET_LOG(!playbackFailed_.load(), AVCODEC_SAMPLE_ERR_ERROR,
        "Playback is already failing");

    stateMachine_.BeginStop();
    stopRequested_ = true;
    isStarted_ = false;
    audioWorkerRunning_ = false;
    paused_ = false;
    backgroundPausedPlayback_ = false;
    diagnostics_.SetBackgroundPaused(false);
    renderSingleFrameAfterSeek_ = false;
    NotifyPlaybackTimingChanged();
    audioTrackSwitching_ = false;
    CancelAudioStartAfterVideoSeek();
    if (videoDecContext_ != nullptr) {
        videoDecContext_->inputBufferQueue.CancelWait();
        videoDecContext_->outputBufferQueue.CancelWait();
    }
    if (audioDecContext_ != nullptr) {
        audioDecContext_->inputBufferQueue.CancelWait();
        audioDecContext_->outputBufferQueue.CancelWait();
        audioDecContext_->renderCond.notify_all();
    }
    doneCond_.notify_all();
    AVCODEC_SAMPLE_LOGI("Stop requested");
    diagnostics_.RecordEvent("playback.stop.request", playbackPositionUs_.load());
    if (currentState == PLAYER_STATE_READY) {
        isAudioDone = true;
        isVideoDone = true;
        if (!StartRelease()) {
            lock.unlock();
            operationLock.unlock();
            ReleaseWorker();
        }
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::Pause()
{
    std::lock_guard<std::mutex> lock(mutex_);
    CHECK_AND_RETURN_RET_LOG(stateMachine_.GetState() == PLAYER_STATE_PLAYING, AVCODEC_SAMPLE_ERR_ERROR,
        "Pause is only allowed while playing");
    CHECK_AND_RETURN_RET_LOG(!playbackFailed_.load(), AVCODEC_SAMPLE_ERR_ERROR, "Playback is already failing");
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ != nullptr && !audioStartPendingAfterVideoSeek_.load()) {
        const int32_t ret = OH_AudioRenderer_Pause(audioRenderer_);
        CHECK_AND_RETURN_RET_LOG(ret == AUDIOSTREAM_SUCCESS, AVCODEC_SAMPLE_ERR_ERROR,
            "Pause audio renderer failed: %{public}d", ret);
    }
    CHECK_AND_RETURN_RET_LOG(stateMachine_.BeginPause(), AVCODEC_SAMPLE_ERR_ERROR,
        "Failed to enter paused state");
    paused_ = true;
    NotifyPlaybackTimingChanged();
    AVCODEC_SAMPLE_LOGI("Playback paused");
    diagnostics_.RecordEvent("playback.pause", playbackPositionUs_.load());
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::Resume()
{
    std::lock_guard<std::mutex> lock(mutex_);
    CHECK_AND_RETURN_RET_LOG(stateMachine_.GetState() == PLAYER_STATE_PAUSED, AVCODEC_SAMPLE_ERR_ERROR,
        "Resume is only allowed while paused");
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ != nullptr && !audioStartPendingAfterVideoSeek_.load()) {
        const int32_t ret = OH_AudioRenderer_Start(audioRenderer_);
        CHECK_AND_RETURN_RET_LOG(ret == AUDIOSTREAM_SUCCESS, AVCODEC_SAMPLE_ERR_ERROR,
            "Resume audio renderer failed: %{public}d", ret);
    }
    CHECK_AND_RETURN_RET_LOG(stateMachine_.BeginResume(), AVCODEC_SAMPLE_ERR_ERROR,
        "Failed to leave paused state");
    paused_ = false;
    renderSingleFrameAfterSeek_ = false;
    NotifyPlaybackTimingChanged();
    AVCODEC_SAMPLE_LOGI("Playback resumed");
    diagnostics_.RecordEvent("playback.resume", playbackPositionUs_.load());
    return AVCODEC_SAMPLE_ERR_OK;
}

void Player::SetBackgroundPlaybackEnabled(bool enabled)
{
    if (backgroundPlaybackEnabled_.exchange(enabled) != enabled) {
        NotifyBackgroundPolicyChanged();
    }
}

bool Player::ShouldPauseForBackground() const
{
    return appBackgrounded_.load() && !backgroundPlaybackEnabled_.load();
}

void Player::NotifyBackgroundPolicyChanged()
{
    {
        std::lock_guard<std::mutex> lock(doneMutex);
        backgroundPolicyChanged_ = true;
    }
    doneCond_.notify_all();
}

void Player::ApplyBackgroundPolicy()
{
    if (ShouldPauseForBackground()) {
        PauseForBackground();
    } else if (backgroundPausedPlayback_.load()) {
        ResumeFromBackground();
    }
    NotifyPlaybackTimingChanged();
}

void Player::PauseForBackground()
{
    if (backgroundPlaybackEnabled_.load()) {
        return;
    }
    if (stateMachine_.GetState() != PLAYER_STATE_PLAYING) {
        return;
    }
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ != nullptr && !audioStartPendingAfterVideoSeek_.load()) {
        const int32_t ret = OH_AudioRenderer_Pause(audioRenderer_);
        if (ret != AUDIOSTREAM_SUCCESS) {
            AVCODEC_SAMPLE_LOGW("Pause audio renderer for background failed: %{public}d", ret);
        }
    }
    if (stateMachine_.BeginPause()) {
        paused_ = true;
        NotifyPlaybackTimingChanged();
        backgroundPausedPlayback_ = true;
        diagnostics_.SetBackgroundPaused(true);
    }
}

void Player::ResumeFromBackground()
{
    if (stateMachine_.GetState() != PLAYER_STATE_PAUSED) {
        backgroundPausedPlayback_ = false;
        diagnostics_.SetBackgroundPaused(false);
        return;
    }
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ != nullptr && !audioStartPendingAfterVideoSeek_.load()) {
        if (OH_AudioRenderer_Start(audioRenderer_) != AUDIOSTREAM_SUCCESS) {
            AVCODEC_SAMPLE_LOGW("Resume audio renderer after foreground failed");
            return;
        }
        const float multiplier = speed.load();
        if (multiplier != 1.0f && OH_AudioRenderer_SetSpeed(audioRenderer_, multiplier) != AUDIOSTREAM_SUCCESS) {
            AVCODEC_SAMPLE_LOGW("Restore audio speed after foreground failed");
        }
    }
    if (stateMachine_.BeginResume()) {
        paused_ = false;
        backgroundPausedPlayback_ = false;
        diagnostics_.SetBackgroundPaused(false);
    }
}

void Player::SetAppBackground(bool background)
{
    // 生命周期回调只提交状态，避免等待正在执行的解封装定位或codec调用。
    if (appBackgrounded_.exchange(background) != background) {
        NotifyBackgroundPolicyChanged();
    }
}

int32_t Player::SelectAudioTrack(int32_t trackIndex)
{
    std::lock_guard<std::mutex> operationLock(audioTrackOperationMutex_);
    std::unique_lock<std::mutex> lock(mutex_);
    CHECK_AND_RETURN_RET_LOG(!playbackFailed_.load(), AVCODEC_SAMPLE_ERR_ERROR, "Playback is already failing");
    const PlayerState currentState = stateMachine_.GetState();
    CHECK_AND_RETURN_RET_LOG(currentState == PLAYER_STATE_PLAYING || currentState == PLAYER_STATE_PAUSED,
        AVCODEC_SAMPLE_ERR_ERROR, "Audio track selection is only allowed while playing or paused");
    CHECK_AND_RETURN_RET_LOG(demuxer_ != nullptr && audioDecContext_ != nullptr && audioDecoder_ != nullptr,
        AVCODEC_SAMPLE_ERR_ERROR, "Audio playback is not initialized");
    CHECK_AND_RETURN_RET_LOG(trackIndex >= 0, AVCODEC_SAMPLE_ERR_ERROR,
        "Invalid audio track index: %{public}d", trackIndex);
    if (trackIndex == sampleInfo_.audio.trackIndex) {
        return AVCODEC_SAMPLE_ERR_OK;
    }

    AudioSampleInfo candidateAudioInfo;
    if (demuxer_->GetAudioTrackInfo(trackIndex, candidateAudioInfo) != AVCODEC_SAMPLE_ERR_OK ||
        !CanConfigureAudioTrack(candidateAudioInfo)) {
        AVCODEC_SAMPLE_LOGW("Audio track is not supported, keep current track: %{public}d", trackIndex);
        return AVCODEC_SAMPLE_ERR_ERROR;
    }

    const SampleInfo oldSampleInfo = sampleInfo_;
    const int32_t oldTrackIndex = sampleInfo_.audio.trackIndex;
    const float speedSnapshot = speed.load();
    const bool resumeRenderer = currentState == PLAYER_STATE_PLAYING;
    PrepareAudioTrackSwitch();
    lock.unlock();
    audioPipeline_.Join();
    lock.lock();
    int32_t ret = ReleaseAudioTrackResources();
    if (ret != AUDIOSTREAM_SUCCESS) {
        return FailAudioTrackSwitch();
    }
    ret = demuxer_->SelectAudioTrack(trackIndex, sampleInfo_);
    if (ret == AVCODEC_SAMPLE_ERR_OK) {
        sampleInfo_.codec.audioTrackIndex = trackIndex;
        ret = StartSelectedAudioTrack(resumeRenderer, speedSnapshot);
    }
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        return RestorePreviousAudioTrackAfterFailedSwitch(lock, oldSampleInfo, oldTrackIndex,
            resumeRenderer, speedSnapshot);
    }
    UpdateMediaInfoSnapshot();
    AVCODEC_SAMPLE_LOGI("Audio track switched without restarting video, track: %{public}d", trackIndex);
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::RestorePreviousAudioTrackAfterFailedSwitch(std::unique_lock<std::mutex>& lock,
    const SampleInfo& oldSampleInfo, int32_t oldTrackIndex, bool resumeRenderer, float speedSnapshot)
{
    AVCODEC_SAMPLE_LOGE("Switch audio track failed, restoring track: %{public}d", oldTrackIndex);
    PrepareAudioTrackSwitch();
    lock.unlock();
    audioPipeline_.Join();
    lock.lock();
    const int32_t releaseRet = ReleaseAudioTrackResources(true);
    if (releaseRet != AUDIOSTREAM_SUCCESS) {
        return FailAudioTrackSwitch();
    }
    sampleInfo_ = oldSampleInfo;
    const int32_t restoreRet = RestoreAudioTrack(oldTrackIndex, resumeRenderer, speedSnapshot);
    if (restoreRet != AVCODEC_SAMPLE_ERR_OK) {
        AVCODEC_SAMPLE_LOGE("Restore previous audio track failed, ret: %{public}d", restoreRet);
        failure_.Record("audio.track.restore", restoreRet, "Restore previous audio track failed");
        CleanupAudioTrackFailure(lock);
        return FailAudioTrackSwitch();
    }
    UpdateMediaInfoSnapshot();
    return AVCODEC_SAMPLE_ERR_ERROR;
}

void Player::PrepareAudioTrackSwitch()
{
    audioTrackSwitching_ = true;
    audioWorkerRunning_ = false;
    NotifyPlaybackTimingChanged();
    if (audioDecContext_ != nullptr) {
        audioDecContext_->isDestroyed = true;
        audioDecContext_->inputBufferQueue.CancelWait();
        audioDecContext_->outputBufferQueue.CancelWait();
        audioDecContext_->renderCond.notify_all();
    }
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ != nullptr && OH_AudioRenderer_Pause(audioRenderer_) != AUDIOSTREAM_SUCCESS) {
        AVCODEC_SAMPLE_LOGW("Pause audio renderer before track switch failed");
    }
}

void Player::CleanupAudioTrackFailure(std::unique_lock<std::mutex>& lock)
{
    PrepareAudioTrackSwitch();
    lock.unlock();
    audioPipeline_.Join();
    lock.lock();
    (void)ReleaseAudioTrackResources(true);
    audioTrackSwitching_ = false;
    audioWorkerRunning_ = false;
}

int32_t Player::FailAudioTrackSwitch()
{
    playbackFailed_ = true;
    isStarted_ = false;
    CancelWorkerWaits();
    doneCond_.notify_all();
    return AVCODEC_SAMPLE_ERR_ERROR;
}

int32_t Player::RecordTrackReleaseFailure(const char *stage, int32_t code, bool rollback)
{
    failure_.Record(stage, code, "Release audio track resources failed");
    if (rollback) {
        RecordCleanup(stage, code);
    }
    return code;
}

int32_t Player::ReleaseAudioTrackResources(bool rollback)
{
    const int32_t ret = ReleaseAudioRenderer();
    if (ret != AUDIOSTREAM_SUCCESS) {
        return RecordTrackReleaseFailure(rollback ? "audio.track.rollback.renderer.release" :
            "audio.track.renderer.release", ret, rollback);
    }
    if (builder_ != nullptr) {
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
    }
    const int32_t decoderRet = ReleaseAudioDecoderHandle();
    if (decoderRet != AVCODEC_SAMPLE_ERR_OK) {
        return RecordTrackReleaseFailure(rollback ? "audio.track.rollback.decoder.release" :
            "audio.track.decoder.release", decoderRet, rollback);
    }
    if (audioDecContext_ == nullptr) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    std::unique_lock<std::shared_mutex> codecLock(audioDecContext_->codecMutex);
    audioDecContext_->ClearQueue();
    audioDecContext_->inputBufferQueue.Reset();
    audioDecContext_->outputBufferQueue.Reset();
    {
        std::lock_guard<std::mutex> outputLock(audioDecContext_->outputMutex);
        audioDecContext_->renderQueue.Clear();
    }
    audioDecContext_->isDestroyed = false;
    audioDecContext_->audioFramesWritten = 0;
    audioDecContext_->currentPosAudioBufferPts = playbackPositionUs_.load();
    audioDecContext_->endPosAudioBufferPts = playbackPositionUs_.load();
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::StartSelectedAudioTrack(bool resumeRenderer, float speedSnapshot)
{
    audioDecoder_ = std::make_shared<AudioDecoder>();
    int32_t ret = CreateAudioDecoder();
    if (ret != AVCODEC_SAMPLE_ERR_OK || audioDecContext_ == nullptr) {
        return ret;
    }
    {
        std::lock_guard<std::mutex> doneLock(doneMutex);
        isAudioDone = false;
    }
    audioWorkerRunning_ = true;
    ret = StartAudioDecoder();
    if (ret != AVCODEC_SAMPLE_ERR_OK || !resumeRenderer) {
        if (ret == AVCODEC_SAMPLE_ERR_OK) {
            seekTargetUs_ = 0;
            discardAudioUntilSeekTarget_ = false;
        }
        return ret;
    }
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (audioRenderer_ == nullptr || OH_AudioRenderer_Start(audioRenderer_) != AUDIOSTREAM_SUCCESS) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    if (speedSnapshot != 1.0f && OH_AudioRenderer_SetSpeed(audioRenderer_, speedSnapshot) != AUDIOSTREAM_SUCCESS) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    seekTargetUs_ = 0;
    discardAudioUntilSeekTarget_ = false;
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::RestoreAudioTrack(int32_t oldTrackIndex, bool resumeRenderer, float speedSnapshot)
{
    sampleInfo_.codec.audioTrackIndex = oldTrackIndex;
    if (demuxer_->SelectAudioTrack(oldTrackIndex, sampleInfo_) != AVCODEC_SAMPLE_ERR_OK) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const int32_t ret = StartSelectedAudioTrack(resumeRenderer, speedSnapshot);
    if (ret == AVCODEC_SAMPLE_ERR_OK) {
        seekTargetUs_ = 0;
        discardAudioUntilSeekTarget_ = false;
        audioTrackSwitching_ = false;
        audioWorkerRunning_ = true;
    }
    return ret;
}

void Player::SetSpeed(float multiplier)
{
    std::lock_guard<std::mutex> lock(mutex_);
    const PlayerState currentState = stateMachine_.GetState();
    CHECK_AND_RETURN_LOG(currentState == PLAYER_STATE_PLAYING || currentState == PLAYER_STATE_PAUSED,
        "Set speed is only allowed while playing or paused");
    CHECK_AND_RETURN_LOG(std::isfinite(multiplier) && multiplier > 0.0f, "Playback speed must be finite and positive");
    if (speed.load() == multiplier) {
        AVCODEC_SAMPLE_LOGW("Same speed value");
        return;
    }
    {
        std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
        if (audioRenderer_ != nullptr) {
            int32_t ret = OH_AudioRenderer_SetSpeed(audioRenderer_, multiplier);
            CHECK_AND_RETURN_LOG(ret == AUDIOSTREAM_SUCCESS, "Set audio renderer speed failed: %{public}d", ret);
        }
    }
    speed.store(multiplier);
    NotifyPlaybackTimingChanged();
    if (smartFluencyAvailable_.load() && videoDecoder_ != nullptr) {
        videoDecoder_->OnUserSpeedChanged(multiplier);
    }
}

void Player::SetSmartFluencySupported(bool supported)
{
    std::lock_guard<std::mutex> lock(mutex_);
    isSmartFluencySupported_ = supported;
    AVCODEC_SAMPLE_LOGI("SetSmartFluencySupported: %{public}d", supported);
}

void Player::OnThermalWarningReceived(double ratio)
{
    CHECK_AND_RETURN_LOG(std::isfinite(ratio) && ratio > 0.0 && ratio <= 1.0, "Invalid thermal retention ratio");
    std::lock_guard<std::mutex> lock(mutex_);
    if (!smartFluencyAvailable_.load() || videoDecoder_ == nullptr) {
        AVCODEC_SAMPLE_LOGW("Smart frame retention is disabled for this playback, skip thermal warning");
        return;
    }
    thermalWarningActive_ = true;
    thermalFrameRetentionRatio_ = ratio;
    AVCODEC_SAMPLE_LOGI("Thermal warning received, switching to UNIFORM mode with ratio=%.2f", ratio);
    videoDecoder_->OnThermalWarningReceived(ratio);
}

void Player::OnThermalLevelRecovered()
{
    std::lock_guard<std::mutex> lock(mutex_);
    if (!thermalWarningActive_) {
        return;
    }
    thermalWarningActive_ = false;
    AVCODEC_SAMPLE_LOGI("Thermal level recovered, restoring speed-based mode");
    if (smartFluencyAvailable_.load() && videoDecoder_ != nullptr) {
        videoDecoder_->OnUserSpeedChanged(speed.load());
    }
}

void Player::SetTransform(int32_t hint)
{
    std::lock_guard<std::mutex> lock(mutex_);
    const PlayerState currentState = stateMachine_.GetState();
    CHECK_AND_RETURN_LOG(currentState == PLAYER_STATE_PLAYING || currentState == PLAYER_STATE_PAUSED,
        "Set transform is only allowed while playing or paused");
    if (transformHint == hint) {
        AVCODEC_SAMPLE_LOGW("Same transform hint value");
        return;
    }
    transformHint = hint;
    auto windowLease = NativeXComponentSample::PluginManager::GetInstance()->AcquirePluginWindow();
    OHNativeWindow *window = windowLease.GetWindow();
    CHECK_AND_RETURN_LOG(window != nullptr, "Native window is null");
    OH_NativeWindow_NativeWindowHandleOpt(window, SET_TRANSFORM, transformHint);
}

void Player::NotifyPlaybackTimingChanged()
{
    {
        std::lock_guard<std::mutex> lock(pauseMutex_);
        videoTimingRevision_.fetch_add(1);
    }
    pauseCond_.notify_all();
}
