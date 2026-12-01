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
#include "SessionReport.h"

#include "output/video/gpu/OpenGLVideoSink.h"
#include "output/video/gpu/VulkanVideoSink.h"

#include <queue>

#include "AvcDecoderProfile.h"
#include "codec_capability.h"
#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"

#undef LOG_TAG
#define LOG_TAG "samplePlayer"

int32_t Player::CreateAudioDecoder()
{
    if (sampleInfo_.audio.audioCodecMime.empty()) {
        // 无音轨是合法输入；音频上下文为空时Start() 只启动视频流水线。
        audioDecoder_.reset();
        audioDecContext_.reset();
        isAudioDone.store(true);
        AVCODEC_SAMPLE_LOGI("No audio track found, skip audio decoder creation");
        return AVCODEC_SAMPLE_ERR_OK;
    }
    CHECK_AND_RETURN_RET_LOG(audioDecoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR,
        "Audio decoder object is null");
    AVCODEC_SAMPLE_LOGW("audio mime:%{public}s", sampleInfo_.audio.audioCodecMime.c_str());
    int32_t ret = audioDecoder_->Create(sampleInfo_.audio.audioCodecMime);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("audio.decoder.create", ret, "创建音频解码器失败");
        isAudioDone.store(true);
        AVCODEC_SAMPLE_LOGE("Create audio decoder failed, mime:%{public}s",
            sampleInfo_.audio.audioCodecMime.c_str());
        return ret;
    }
    InitializeAudioDecoderContext();
    ret = audioDecoder_->Config(sampleInfo_, audioDecContext_.get());
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("audio.decoder.configure", ret, "音频解码器配置失败");
        AVCODEC_SAMPLE_LOGE("Audio Decoder config failed, mime:%{public}s, ret:%{public}d",
            sampleInfo_.audio.audioCodecMime.c_str(), ret);
        audioDecoder_->Release();
        return ret;
    }
    ret = CreateAudioRenderer();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("audio.renderer.create", ret, "创建音频输出流失败");
    }
    return ret;
}

bool Player::CanConfigureAudioTrack(const AudioSampleInfo &audioInfo) const
{
    SampleInfo candidateInfo = sampleInfo_;
    candidateInfo.audio = audioInfo;
    auto candidateDecoder = std::make_unique<AudioDecoder>();
    int32_t ret = candidateDecoder->Create(candidateInfo.audio.audioCodecMime);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        AVCODEC_SAMPLE_LOGW("Audio track decoder create failed, mime: %{public}s",
            candidateInfo.audio.audioCodecMime.c_str());
        return false;
    }
    ret = candidateDecoder->ValidateConfiguration(candidateInfo);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        AVCODEC_SAMPLE_LOGW("Audio track decoder configuration failed, mime: %{public}s",
            candidateInfo.audio.audioCodecMime.c_str());
        return false;
    }
    return true;
}

int32_t Player::CreateAudioRenderer()
{
    int32_t ret = OH_AudioStreamBuilder_Create(&builder_, AUDIOSTREAM_TYPE_RENDERER);
    if (ret != AUDIOSTREAM_SUCCESS || builder_ == nullptr) {
        AVCODEC_SAMPLE_LOGE("Create audio stream builder failed, ret:%{public}d", ret);
        audioDecoder_->Release();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    ConfigureAudioRendererBuilder();
    ConfigureAudioRendererCallbacks();
    ret = OH_AudioStreamBuilder_GenerateRenderer(builder_, &audioRenderer_);
    if (ret != AUDIOSTREAM_SUCCESS || audioRenderer_ == nullptr) {
        AVCODEC_SAMPLE_LOGE("Generate audio renderer failed, ret:%{public}d", ret);
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
        audioDecoder_->Release();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const int32_t volumeRet = OH_AudioRenderer_SetVolume(audioRenderer_, sampleInfo_.audioPlayback.volume);
    audioCallbackContext_.volume.store(sampleInfo_.audioPlayback.volume);
    if (volumeRet != AUDIOSTREAM_SUCCESS) {
        AVCODEC_SAMPLE_LOGW("Set initial audio volume failed, ret: %{public}d", volumeRet);
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

void Player::ConfigureAudioRendererBuilder()
{
    const auto latencyMode = sampleInfo_.audioPlayback.enableLowLatency ?
        AUDIOSTREAM_LATENCY_MODE_FAST : AUDIOSTREAM_LATENCY_MODE_NORMAL;
    const int32_t latencyRet = OH_AudioStreamBuilder_SetLatencyMode(builder_, latencyMode);
    if (latencyRet != AUDIOSTREAM_SUCCESS) {
        AVCODEC_SAMPLE_LOGW("Set audio latency mode failed, mode: %{public}d, ret: %{public}d",
            static_cast<int32_t>(latencyMode), latencyRet);
    }
    OH_AudioStreamBuilder_SetSamplingRate(builder_, sampleInfo_.audio.audioSampleRate);
    OH_AudioStreamBuilder_SetChannelCount(builder_, sampleInfo_.audio.audioChannelCount);
    OH_AudioStreamBuilder_SetSampleFormat(builder_, AUDIOSTREAM_SAMPLE_S16LE);
    OH_AudioStreamBuilder_SetEncodingType(builder_, AUDIOSTREAM_ENCODING_TYPE_RAW);
    OH_AudioStreamBuilder_SetRendererInfo(builder_, AUDIOSTREAM_USAGE_MOVIE);
    AVCODEC_SAMPLE_LOGW("Init audioSampleRate: %{public}d, ChannelCount: %{public}d",
        sampleInfo_.audio.audioSampleRate, sampleInfo_.audio.audioChannelCount);
}

void Player::ConfigureAudioRendererCallbacks()
{
    OH_AudioRenderer_Callbacks callbacks;
#ifndef DEBUG_DECODE
    callbacks.OH_AudioRenderer_OnWriteData = SampleCallback::OnRenderWriteData;
#else
    callbacks.OH_AudioRenderer_OnWriteData = nullptr;
#endif
    callbacks.OH_AudioRenderer_OnStreamEvent = SampleCallback::OnRenderStreamEvent;
    callbacks.OH_AudioRenderer_OnInterruptEvent = SampleCallback::OnRenderInterruptEvent;
    callbacks.OH_AudioRenderer_OnError = SampleCallback::OnRenderError;
    OH_AudioStreamBuilder_SetRendererCallback(builder_, callbacks, audioDecContext_.get());
    const OH_AudioStream_Result interruptRet = OH_AudioStreamBuilder_SetRendererInterruptCallback(
        builder_, SampleCallback::OnRenderInterrupt, audioDecContext_.get());
    if (interruptRet != AUDIOSTREAM_SUCCESS) {
        AVCODEC_SAMPLE_LOGW("Set audio interruption callback failed, ret: %{public}d", interruptRet);
    }
}

int32_t Player::CreateVideoDecoder()
{
    if (sampleInfo_.video.videoCodecMime.empty()) {
        isVideoDone.store(true);
        return AVCODEC_SAMPLE_ERR_OK;
    }
    const bool canChoose = sampleInfo_.codec.codecName.empty() && requestedVideoDecoderType_ == AUTO &&
        activeVideoDecoderType_ == AUTO;
    bool triedSoftware = false;
    if (canChoose && sampleInfo_.video.videoCodecMime == OH_AVCODEC_MIMETYPE_VIDEO_AVC &&
        HasExtendedAvcProfile(sampleInfo_.video.codecConfig) && CanUseSoftwareVideoDecoder()) {
        triedSoftware = true;
        const int32_t ret = CreateVideoDecoderForType(VIDEO_SW_DECODER);
        if (ret == AVCODEC_SAMPLE_ERR_OK) {
            RecordSoftwareDecoderSelection();
            diagnostics_.RecordEvent("video.decoder.ready");
            return AVCODEC_SAMPLE_ERR_OK;
        }
        if (playbackFailed_.load()) {
            return ret;
        }
        failure_.Reset(sampleInfo_.video.videoCodecMime, sampleInfo_.codec.codecName, sampleInfo_.codec.codecRunMode);
    }
    int32_t ret = CreateVideoDecoderForType(activeVideoDecoderType_);
    if (ret == AVCODEC_SAMPLE_ERR_OK) {
        diagnostics_.RecordEvent("video.decoder.ready");
        return ret;
    }
    if (!canChoose || triedSoftware || playbackFailed_.load()) {
        isVideoDone.store(true);
        return ret;
    }
    return TrySoftwareDecoderFallback(ret);
}

int32_t Player::TrySoftwareDecoderFallback(int32_t initialError)
{
    AVCODEC_SAMPLE_LOGW("Automatic video decoder configuration failed, ret: %{public}d, run mode: %{public}d, "
        "HDR Vivid conversion: %{public}d; fallback to software decoder, mime: %{public}s", initialError,
        sampleInfo_.codec.codecRunMode, sampleInfo_.codec.convertHdrVividToBt709,
        sampleInfo_.video.videoCodecMime.c_str());
    if (!CanUseSoftwareVideoDecoder()) {
        isVideoDone.store(true);
        AVCODEC_SAMPLE_LOGW("Software decoder fallback is unsupported for this media, skip fallback, mime: %{public}s",
            sampleInfo_.video.videoCodecMime.c_str());
        return initialError;
    }
    const int32_t ret = CreateVideoDecoderForType(VIDEO_SW_DECODER);
    if (ret == AVCODEC_SAMPLE_ERR_OK) {
        RecordSoftwareDecoderSelection();
        return AVCODEC_SAMPLE_ERR_OK;
    }
    isVideoDone.store(true);
    AVCODEC_SAMPLE_LOGE("Software video decoder fallback failed, mime: %{public}s",
        sampleInfo_.video.videoCodecMime.c_str());
    return ret;
}

bool Player::CanUseSoftwareVideoDecoder() const
{
    SampleInfo softwareInfo = sampleInfo_;
    softwareInfo.codec.codecType = VIDEO_SW_DECODER;
    return CodecCapability::ValidateVideoConfiguration(softwareInfo, false) &&
        CodecCapability::ValidateVideoFeatureConfiguration(softwareInfo);
}

void Player::RecordSoftwareDecoderSelection()
{
    failure_.Reset(sampleInfo_.video.videoCodecMime, sampleInfo_.codec.codecName, sampleInfo_.codec.codecRunMode);
    softwareDecoderFallbackUsed_.store(true);
    diagnostics_.RecordEvent("video.decoder.software.fallback");
    AVCODEC_SAMPLE_LOGI("Selected software video decoder for automatic playback, mime: %{public}s",
        sampleInfo_.video.videoCodecMime.c_str());
}

int32_t Player::CreateVideoDecoderForType(int32_t decoderType)
{
    ReleaseVideoDecoder();
    if (!sampleInfo_.codec.codecName.empty()) {
        OH_AVCapability *capability = CodecCapability::GetCapability(sampleInfo_.video.videoCodecMime,
            false, decoderType, sampleInfo_.codec.codecName);
        if (capability == nullptr) {
            failure_.Record("decoder.capability", AVCODEC_SAMPLE_ERR_ERROR, "指定解码器不存在或 MIME 不匹配");
            return AVCODEC_SAMPLE_ERR_ERROR;
        }
        decoderType = OH_AVCapability_IsHardware(capability) ? VIDEO_HW_DECODER : VIDEO_SW_DECODER;
    }
    // 保留用户请求的解码器类型，不把本次的软件回退带到下一次重播。
    if (sampleInfo_.codec.codecRunMode == SURFACE) {
        decoderWindowLease_ = NativeXComponentSample::PluginManager::GetInstance()->AcquirePluginWindow();
        CHECK_AND_RETURN_RET_LOG(decoderWindowLease_, AVCODEC_SAMPLE_ERR_ERROR,
            "Acquire XComponent window for Surface decoder failed");
        sampleInfo_.video.window = decoderWindowLease_.GetWindow();
    }
    SampleInfo configureInfo = sampleInfo_;
    configureInfo.codec.codecType = decoderType;
    if (sampleInfo_.codec.codecRunMode == VULKAN && videoSink_ != nullptr && videoSink_->UsesSurfaceDecoder()) {
        // Vulkan直接采样原始NativeBuffer；容器旋转由纹理坐标统一完成。
        // 保留sampleInfo_ 中的原始角度供显示区域和媒体信息使用，避免生产端再次旋转。
        configureInfo.video.rotation = 0;
    }
    videoDecoder_ = std::make_unique<VideoDecoder>();
    AVCODEC_SAMPLE_LOGI("Create video decoder, mime: %{public}s, type: %{public}d",
        sampleInfo_.video.videoCodecMime.c_str(), decoderType);
    int32_t ret = sampleInfo_.codec.codecName.empty() ?
        videoDecoder_->Create(sampleInfo_.video.videoCodecMime, decoderType) :
        videoDecoder_->CreateByName(sampleInfo_.codec.codecName);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("decoder.create", ret, "创建视频解码器失败");
        ReleaseVideoDecoder();
        return ret;
    }
    ret = ConfigureVideoDecoder(configureInfo, decoderType);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        return ret;
    }
    activeVideoDecoderType_ = decoderType;
    diagnostics_.RecordEvent("video.chain." + std::to_string(sampleInfo_.codec.codecRunMode) +
        (configureInfo.video.window == nullptr ? ".buffer" : ".surface"));
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::HandleInitError(std::unique_lock<std::mutex>& outerLock)
{
    diagnostics_.RecordEvent("playback.initialize.failed");
    failure_.Record("playback.initialize", AVCODEC_SAMPLE_ERR_ERROR, "初始化播放链路失败，请结合日志检查");
    playbackFailed_ = true;
    stateMachine_.BeginStop();
    {
        std::unique_lock<std::mutex> doneLock(doneMutex);
        isAudioDone = true;
        isVideoDone = true;
        isReleased_ = false;
    }
    doneCond_.notify_all();
    if (outerLock.owns_lock()) {
        outerLock.unlock();
    }
    StartReleaseOrRun();
    return AVCODEC_SAMPLE_ERR_ERROR;
}

void Player::ResetPlaybackState()
{
    cleanupProgress_.Reset();
    mediaInfo_ = {};
    completedPlaybackInfo_ = {};
    cleanupFailure_.Reset("", "", 0);
    dumpLayoutKey_ = 0;
    failure_.Reset(sampleInfo_.video.videoCodecMime, sampleInfo_.codec.codecName, sampleInfo_.codec.codecRunMode);
    diagnostics_.Reset();
    sampleInfo_.output.sessionId = CreateCodecSessionId("playback");
    diagnostics_.SetSession(sampleInfo_.output.sessionId, DescribeCodecRequest(sampleInfo_, false));
    playbackFailed_ = false;
    audioCallbackContext_.interrupted = false;
    audioCallbackContext_.resumePending = false;
    audioCallbackContext_.interruptCount = 0;
    audioCallbackContext_.interruptHint = AUDIOSTREAM_INTERRUPT_HINT_NONE;
    audioCallbackContext_.ducked = false;
    backgroundPausedPlayback_ = false;
    hasDecodedOutput_ = false;
    stopRequested_ = false;
    paused_ = false;
    resumeAfterSeek_ = true;
    audioStartPendingAfterVideoSeek_ = false;
    audioStartCond_.notify_all();
    seekInProgress_ = false;
    seekTargetUs_ = 0;
    discardVideoUntilSeekTarget_ = false;
    discardAudioUntilSeekTarget_ = false;
    speed.store(1.0f);
    ResetPlaybackCounters();
    {
        std::lock_guard<std::mutex> diagnosticsLock(videoSinkDiagnosticsMutex_);
        videoSinkDiagnostics_ = {};
    }
    hasVideoTrack_.store(false);
    hasAudioTrack_.store(false);
    hdrVividConfirmed_.store(false);
    requestedVideoDecoderType_ = sampleInfo_.codec.codecType;
    activeVideoDecoderType_ = requestedVideoDecoderType_;
    softwareDecoderFallbackUsed_.store(false);
    isSmartFluencySupported_ = sampleInfo_.codec.isSmartFluencySupported;
    isBufferMode_.store(IsBufferBasedRunMode(sampleInfo_.codec.codecRunMode));
    thermalWarningActive_ = false;
    thermalFrameRetentionRatio_ = 0.0;
    videoDecoder_.reset();
    audioDecoder_ = std::make_unique<AudioDecoder>();
    demuxer_ = std::make_unique<Demuxer>();
}

void Player::PrepareForInitialization(const SampleInfo &sampleInfo)
{
    sampleInfo_ = sampleInfo;
    // Surface解码器Configure() 前不修改XComponent NativeWindow。
    // HDR Vivid转BT.709在Configure() 中创建后处理链路；并发更新生产者状态会打断该过程。
    transformHint = NATIVEBUFFER_ROTATE_NONE;
    if (videoSink_ != nullptr && videoSinkRunMode_ != sampleInfo_.codec.codecRunMode) {
        // 新解码器绑定共享窗口前释放上一运行模式的GPU sink，清除旧的显示资源和几何状态。
        videoSink_->Reset();
        videoSink_.reset();
        videoSinkRunMode_ = -1;
    } else if (videoSink_ != nullptr) {
        videoSink_->BeginPlayback();
    }
    // Demuxer::Create填充实际视频尺寸。GPU sink解析后再创建NativeImage；0x0尺寸会回退为Buffer输出。
    ResetPlaybackState();
}

bool Player::PrepareVideoSinkForPlayback()
{
    // 纯音频媒体没有视频输出链路，无需创建GPU送显对象。
    if (sampleInfo_.video.videoCodecMime.empty()) {
        return true;
    }
    if (sampleInfo_.codec.codecRunMode == SURFACE) {
        return true;
    }
    // Surface窗口只属于当前一次解码器配置。非Surface模式先清空旧租约指针，
    // 避免GPU建链失败后将已释放的NativeWindow传给新解码器。
    sampleInfo_.video.window = nullptr;
    if (videoSink_ == nullptr) {
        switch (sampleInfo_.codec.codecRunMode) {
            case OPENGL:
                videoSink_ = std::make_unique<OpenGLVideoSink>();
                break;
            case VULKAN:
                videoSink_ = std::make_unique<VulkanVideoSink>();
                break;
            case BUFFER:
                videoSink_ = std::make_unique<BufferVideoSink>();
                break;
            default:
                AVCODEC_SAMPLE_LOGE("Unsupported video output run mode: %{public}d",
                    sampleInfo_.codec.codecRunMode);
                return false;
        }
        videoSinkRunMode_ = sampleInfo_.codec.codecRunMode;
    }
    sampleInfo_.video.window = videoSink_->PrepareForPlayback(sampleInfo_);
    if (videoSink_->UsesSurfaceDecoder()) {
        AVCODEC_SAMPLE_LOGI("GPU sink prepared Surface decoder output, run mode: %{public}d",
            sampleInfo_.codec.codecRunMode);
        return true;
    }
    if (sampleInfo_.codec.codecRunMode == OPENGL) {
        // OpenGL保留已有的Buffer fallback，避免EGL/NativeImage不可用时影响普通播放。
        if (sampleInfo_.video.window == nullptr) {
            AVCODEC_SAMPLE_LOGW("OpenGL NativeImage surface unavailable, using decoder Buffer output");
        }
        return true;
    }
    if (sampleInfo_.codec.codecRunMode == BUFFER) {
        return true;
    }
    if (sampleInfo_.codec.codecRunMode == VULKAN) {
        AVCODEC_SAMPLE_LOGE("Vulkan Surface initialization failed; do not fall back to decoder Buffer output");
        return false;
    }
    return false;
}

void Player::UpdateSmartFluencyAvailability()
{
#ifdef AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY
    smartFluencyAvailable_ = isSmartFluencySupported_ && videoDecContext_ != nullptr;
#else
    smartFluencyAvailable_ = false;
#endif
    AVCODEC_SAMPLE_LOGI("Smart fluency available for this playback: %{public}d", smartFluencyAvailable_.load());
}

void Player::UpdateMediaInfoSnapshot()
{
    mediaInfo_.available = true;
    mediaInfo_.elementaryStream = demuxer_ != nullptr && demuxer_->GetElementaryStream() != nullptr;
    mediaInfo_.fileSize = sampleInfo_.source.inputFileSize;
    mediaInfo_.durationUs = sampleInfo_.source.durationUs;
    mediaInfo_.trackCount = sampleInfo_.source.trackCount;
    mediaInfo_.videoCodecMime = sampleInfo_.video.videoCodecMime;
    mediaInfo_.videoWidth = sampleInfo_.video.videoWidth;
    mediaInfo_.videoHeight = sampleInfo_.video.videoHeight;
    mediaInfo_.frameRate = sampleInfo_.video.frameRate;
    mediaInfo_.videoBitrate = sampleInfo_.video.bitrate;
    mediaInfo_.codecProfile = sampleInfo_.video.hevcProfile;
    mediaInfo_.rotation = sampleInfo_.video.rotation;
    mediaInfo_.hdrVividContainerSignaled = sampleInfo_.video.hdrVividContainerSignaled;
    mediaInfo_.audioCodecMime = sampleInfo_.audio.audioCodecMime;
    mediaInfo_.audioSampleFormat = sampleInfo_.audio.audioSampleFormat;
    mediaInfo_.audioSampleRate = sampleInfo_.audio.audioSampleRate;
    mediaInfo_.audioChannelCount = sampleInfo_.audio.audioChannelCount;
    mediaInfo_.audioChannelLayout = sampleInfo_.audio.audioChannelLayout;
    mediaInfo_.audioBitrate = sampleInfo_.audio.audioBitRate;
    mediaInfo_.aacAdts = sampleInfo_.audio.aacAdts;
    mediaInfo_.codecConfigLength = static_cast<int64_t>(sampleInfo_.audio.codecConfigLen);
    mediaInfo_.decoderType = activeVideoDecoderType_;
    mediaInfo_.decoderRunMode = sampleInfo_.codec.codecRunMode;
    mediaInfo_.decoderSyncMode = sampleInfo_.codec.codecSyncMode;
    mediaInfo_.videoDumpEnabled = sampleInfo_.output.enableVideoDump;
    mediaInfo_.softwareDecoderFallbackUsed = softwareDecoderFallbackUsed_.load();
    mediaInfo_.sourceFormatDump = sampleInfo_.source.sourceFormatDump;
    mediaInfo_.trackFormats = sampleInfo_.source.trackFormats;
}

int32_t Player::CreateTrackDecoders()
{
    int32_t ret = CreateAudioDecoder();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        if (sampleInfo_.video.videoCodecMime.empty()) {
            AVCODEC_SAMPLE_LOGE("Create audio decoder failed for audio-only media");
            return ret;
        }
        AVCODEC_SAMPLE_LOGW("Audio decoder unavailable, continue with video-only playback");
        if (audioDecoder_ != nullptr) {
            audioDecoder_->Release();
        }
        audioDecoder_.reset();
        audioDecContext_.reset();
        builder_ = nullptr;
        sampleInfo_.audio = {};
        isAudioDone.store(true);
    }
    ret = CreateVideoDecoder();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        AVCODEC_SAMPLE_LOGE("Create video decoder failed");
    }
    return ret;
}

int32_t Player::InitializePlaybackResources(std::unique_lock<std::mutex> &lock)
{
    int32_t ret = demuxer_->Create(sampleInfo_);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("demuxer.create", ret, "打开媒体源或解析轨道失败");
        AVCODEC_SAMPLE_LOGE("Create demuxer failed");
        return HandleInitError(lock);
    }
    failure_.Reset(sampleInfo_.video.videoCodecMime, sampleInfo_.codec.codecName, sampleInfo_.codec.codecRunMode);
    if (!PrepareVideoSinkForPlayback()) {
        failure_.Record("sink.prepare", AVCODEC_SAMPLE_ERR_ERROR, "初始化视频送显链路失败");
        return HandleInitError(lock);
    }
    const bool usesSurfaceDecoder = videoSink_ != nullptr && videoSink_->UsesSurfaceDecoder();
    if (sampleInfo_.codec.codecRunMode == VULKAN && (!usesSurfaceDecoder || sampleInfo_.video.window == nullptr)) {
        // Vulkan只支持Surface -> NativeImage -> Vulkan外部纹理链路，不回退到decoder Buffer输出。
        AVCODEC_SAMPLE_LOGE("Vulkan Surface decoder is not ready, abort initialization");
        return HandleInitError(lock);
    }
    if (sampleInfo_.codec.codecRunMode != SURFACE && !usesSurfaceDecoder &&
        sampleInfo_.codec.convertHdrVividToBt709) {
        sampleInfo_.codec.convertHdrVividToBt709 = false;
        AVCODEC_SAMPLE_LOGW("HDR Vivid to BT.709 conversion is unavailable for decoder Buffer output");
    }
    isBufferMode_.store(IsBufferBasedRunMode(sampleInfo_.codec.codecRunMode) && !usesSurfaceDecoder);
    ret = CreateTrackDecoders();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        return HandleInitError(lock);
    }
    UpdateSmartFluencyAvailability();
    if (audioDecContext_ == nullptr && videoDecContext_ == nullptr) {
        AVCODEC_SAMPLE_LOGE("No supported audio or video track found");
        return HandleInitError(lock);
    }
    playbackDurationUs_.store(sampleInfo_.source.durationUs);
    hasVideoTrack_.store(videoDecContext_ != nullptr);
    hasAudioTrack_.store(audioDecContext_ != nullptr);
    UpdateMediaInfoSnapshot();
    isReleased_ = false;
    CapturePlaybackConfiguration();
    AVCODEC_SAMPLE_LOGI("Playback session: %{public}s", sampleInfo_.output.sessionId.c_str());
    if (!stateMachine_.MarkReady()) {
        AVCODEC_SAMPLE_LOGE("Failed to enter ready state");
        return HandleInitError(lock);
    }
    AVCODEC_SAMPLE_LOGI("Succeed");
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::Init(SampleInfo &sampleInfo, bool *completionOwned)
{
    if (completionOwned != nullptr) { *completionOwned = false; }
    JoinReleaseThread();
    const PlayerState previousState = stateMachine_.GetState();
    CHECK_AND_RETURN_RET_LOG(stateMachine_.BeginInitialization(), AVCODEC_SAMPLE_ERR_ERROR,
        "Init is not allowed in state: %{public}d", static_cast<int32_t>(previousState));
    std::unique_lock<std::mutex> lock(mutex_);
    if (demuxer_ != nullptr || videoDecoder_ != nullptr || audioDecoder_ != nullptr || audioRenderer_ != nullptr) {
        stateMachine_.AbortInitialization();
        AVCODEC_SAMPLE_LOGE("Player resources were not released before Init");
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    PrepareForInitialization(sampleInfo);
    if (completionOwned != nullptr) { *completionOwned = true; }
    AVCODEC_SAMPLE_LOGI("Smart fluency supported: %{public}d", isSmartFluencySupported_);
    return InitializePlaybackResources(lock);
}

int32_t Player::StartVideoDecoder()
{
    CHECK_AND_RETURN_RET_LOG(!videoPipeline_.HasThreads(), AVCODEC_SAMPLE_ERR_ERROR,
        "Video threads already running");
    CHECK_AND_RETURN_RET_LOG(!playbackFailed_.load(), AVCODEC_SAMPLE_ERR_ERROR, "Playback is already failing");
    const int32_t ret = videoDecoder_->Start();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("decoder.start", ret, "启动视频解码器失败");
        AVCODEC_SAMPLE_LOGE("Video Decoder start failed");
        return ret;
    }
    CHECK_AND_RETURN_RET_LOG(!playbackFailed_.load(), AVCODEC_SAMPLE_ERR_ERROR, "Playback is already failing");
    PipelineWorkers::StartConfig startConfig;
    startConfig.syncMode = sampleInfo_.codec.codecSyncMode;
    startConfig.inputSync = [this]() { VideoDecInputSyncThread(); };
    startConfig.outputSync = [this]() { VideoDecOutputSyncThread(); };
    startConfig.inputAsync = [this]() { VideoDecInputAsyncThread(); };
    startConfig.outputAsync = [this]() { VideoDecOutputAsyncThread(); };
    startConfig.stopOnFailure = [this]() {
        isStarted_ = false;
        CancelWorkerWaits();
    };
    if (!videoPipeline_.Start(std::move(startConfig))) {
        AVCODEC_SAMPLE_LOGE("Create video threads failed");
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::StartAudioDecoder()
{
    CHECK_AND_RETURN_RET_LOG(!audioPipeline_.HasThreads(), AVCODEC_SAMPLE_ERR_ERROR,
        "Audio threads already running");
    {
        std::lock_guard<std::mutex> lock(audioDecContext_->outputMutex);
        audioDecContext_->renderQueue.Clear();
    }
    audioWorkerRunning_ = true;
    int32_t ret = audioDecoder_->Start();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        audioWorkerRunning_ = false;
        failure_.Record("audio.decoder.start", ret, "启动音频解码器失败");
        AVCODEC_SAMPLE_LOGE("Audio Decoder start failed");
        return ret;
    }
    PipelineWorkers::StartConfig startConfig;
    startConfig.syncMode = sampleInfo_.codec.codecSyncMode;
    startConfig.inputSync = [this]() { AudioDecInputSyncThread(); };
    startConfig.outputSync = [this]() { AudioDecOutputSyncThread(); };
    startConfig.inputAsync = [this]() { AudioDecInputThread(); };
    startConfig.outputAsync = [this]() { AudioDecOutputThread(); };
    startConfig.stopOnFailure = [this]() {
        isStarted_ = false;
        CancelWorkerWaits();
    };
    if (!audioPipeline_.Start(std::move(startConfig))) {
        audioWorkerRunning_ = false;
        AVCODEC_SAMPLE_LOGE("Create audio threads failed");
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
#ifdef DEBUG_DECODE
    audioOutputFile_.open("/data/storage/el2/base/haps/entry/files/audio_decode_out.pcm",
        std::ios::out | std::ios::binary);
#endif
    return AVCODEC_SAMPLE_ERR_OK;
}

void Player::CleanupAfterStartFailure(bool videoStarted)
{
    playbackFailed_ = true;
    stateMachine_.BeginStop();
    isStarted_ = false;
    audioWorkerRunning_ = false;
    {
        std::lock_guard<std::mutex> lock(doneMutex);
        if (!videoStarted) {
            isVideoDone = true;
        }
        isAudioDone = true;
        isReleased_ = false;
    }
    doneCond_.notify_all();
    StartReleaseOrRun();
}

int32_t Player::Start()
{
    std::unique_lock<std::mutex> lock(mutex_);
    const PlayerState currentState = stateMachine_.GetState();
    CHECK_AND_RETURN_RET_LOG(currentState == PLAYER_STATE_READY, AVCODEC_SAMPLE_ERR_ERROR,
        "Start is not allowed in state: %{public}d", static_cast<int32_t>(currentState));
    CHECK_AND_RETURN_RET_LOG(demuxer_, AVCODEC_SAMPLE_ERR_ERROR, "Demuxer not initialized");
    {
        std::lock_guard<std::mutex> doneLock(doneMutex);
        isAudioDone = audioDecContext_ == nullptr;
        isVideoDone = videoDecContext_ == nullptr;
    }
    isStarted_ = true;
    paused_ = ShouldPauseForBackground();
    backgroundPausedPlayback_ = paused_.load();
    audioWorkerRunning_ = audioDecContext_ != nullptr;
    bool videoStarted = false;
    const int32_t ret = StartPlaybackDecoders(videoStarted);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        lock.unlock();
        CleanupAfterStartFailure(videoStarted);
        return ret;
    }
    CHECK_AND_RETURN_RET_LOG(stateMachine_.BeginPlayback(), AVCODEC_SAMPLE_ERR_ERROR,
        "Failed to enter playing state");
    if (backgroundPausedPlayback_.load()) {
        stateMachine_.BeginPause();
        diagnostics_.SetBackgroundPaused(true);
    }
    ApplyBackgroundPolicy();
    if (!StartRelease()) {
        failure_.Record("release.thread.start", AVCODEC_SAMPLE_ERR_ERROR, "Start playback release thread failed");
        playbackFailed_ = true;
        stateMachine_.BeginStop();
        lock.unlock();
        ReleaseWorker();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    AVCODEC_SAMPLE_LOGI("Player started successfully");
    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t Player::StartPlaybackDecoders(bool &videoStarted)
{
    int32_t ret = demuxer_->Seek(0);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("demuxer.seek", ret, "播放开始前定位到文件起点失败");
        AVCODEC_SAMPLE_LOGE("Seek failed");
        return ret;
    }
    if (videoDecContext_ != nullptr) {
        ret = StartVideoDecoder();
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            return ret;
        }
        videoStarted = true;
    }
    if (audioDecContext_ == nullptr) {
        return AVCODEC_SAMPLE_ERR_OK;
    }
    ret = StartAudioDecoder();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        return ret;
    }
    paused_ = ShouldPauseForBackground();
    backgroundPausedPlayback_ = paused_.load();
    std::lock_guard<std::mutex> rendererLock(audioRendererMutex_);
    if (!paused_.load() && audioRenderer_ != nullptr &&
        OH_AudioRenderer_Start(audioRenderer_) != AUDIOSTREAM_SUCCESS) {
        AVCODEC_SAMPLE_LOGE("Start audio renderer failed");
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

void Player::InitializeAudioDecoderContext()
{
    if (audioDecContext_ == nullptr) {
        audioDecContext_ = std::make_unique<CodecUserData>();
    }
    audioDecContext_->isDestroyed = false;
    audioDecContext_->runningFlag = &audioWorkerRunning_;
    audioDecContext_->playbackFailure = &playbackFailed_;
    audioDecContext_->failureDetails = &failure_;
    audioDecContext_->audioPlayback = &audioCallbackContext_;
    audioDecContext_->sampleInfo = &sampleInfo_;
}

int32_t Player::ConfigureVideoDecoder(const SampleInfo &configureInfo, int32_t decoderType)
{
    videoDecContext_ = std::make_unique<CodecUserData>();
    videoDecContext_->runningFlag = &isStarted_;
    videoDecContext_->playbackFailure = &playbackFailed_;
    videoDecContext_->playbackDone = &doneCond_;
    videoDecContext_->sampleInfo = &sampleInfo_;
    videoDecContext_->failureDetails = &failure_;
    videoDecContext_->isDecFirstFrame = true;
    videoDecContext_->outputPixelFormat = configureInfo.video.pixelFormat;
    int32_t ret = videoDecoder_->Config(configureInfo, videoDecContext_.get());
    if (RecordVideoDecoderReclaim()) {
        ReleaseVideoDecoder();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        failure_.Record("decoder.configure/prepare", ret, "视频解码器配置或准备失败；请核对规格、输出链路和可选特性");
        AVCODEC_SAMPLE_LOGW("Video decoder configuration failed, type: %{public}d", decoderType);
        ReleaseVideoDecoder();
        return ret;
    }
    return ret;
}

void Player::ResetPlaybackCounters()
{
    playbackPositionUs_.store(0);
    playbackDurationUs_.store(0);
    videoOutputFrames_.store(0);
    videoRenderedFrames_.store(0);
    videoDroppedFrames_.store(0);
    audioOutputBuffers_.store(0);
    bufferPresentFrames_.store(0);
    bufferPresentFailures_.store(0);
    bufferPresentDurationNs_.store(0);
}

void Player::CapturePlaybackConfiguration()
{
    diagnostics_.SetObservedConfiguration("mime=" + sampleInfo_.video.videoCodecMime +
        "; decoderType=" + std::to_string(activeVideoDecoderType_) +
        "; runMode=" + std::to_string(sampleInfo_.codec.codecRunMode) +
        "; decoderBufferOutput=" + std::to_string(isBufferMode_.load()) +
        "; softwareFallback=" + std::to_string(softwareDecoderFallbackUsed_.load()) +
        "; size=" + std::to_string(sampleInfo_.video.videoWidth) + "x" +
        std::to_string(sampleInfo_.video.videoHeight));
}
