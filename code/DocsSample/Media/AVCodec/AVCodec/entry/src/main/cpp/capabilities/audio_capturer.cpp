/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#include <algorithm>
#include <cstring>
#include <new>
#include "audio_capturer.h"
#include "sample_callback.h"
#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"
#include "sample/recorder/diagnostics/RecorderAudioStats.h"

#undef LOG_TAG
#define LOG_TAG "AudioCapturer"

AudioCapturer::~AudioCapturer()
{
    (void)AudioCapturerRelease();
}

constexpr double SILENT_CAPTURE_PEAK = 0.0;
constexpr uint32_t BITS_PER_BYTE = 8;

// S16LE低字节在前，逐字节还原采样，避免对未对齐地址做类型转换。
static int16_t ReadLeSample(const uint8_t *bytes)
{
    const uint16_t value = static_cast<uint16_t>(bytes[0]) |
        static_cast<uint16_t>(static_cast<uint16_t>(bytes[1]) << BITS_PER_BYTE);
    return static_cast<int16_t>(value);
}

// 采集器固定输出S16LE，按单次回调的最大绝对采样值换算0到1的峰值。
static double MeasureCapturePeak(const void *buffer, int32_t bufferLen)
{
    constexpr int32_t silentSample = 0;
    constexpr double fullScale = 32768.0;
    const auto *bytes = static_cast<const uint8_t *>(buffer);
    int32_t peak = silentSample;
    for (int32_t offset = 0; offset + static_cast<int32_t>(sizeof(int16_t)) <= bufferLen;
        offset += static_cast<int32_t>(sizeof(int16_t))) {
        const int16_t sample = ReadLeSample(bytes + offset);
        peak = std::max(peak, std::abs(static_cast<int32_t>(sample)));
    }
    return static_cast<double>(peak) / fullScale;
}

static int32_t AudioCapturerOnReadData(OH_AudioCapturer *capturer, void *userData, void *buffer, int32_t bufferLen)
{
    (void)capturer;
    // 回调由音频服务线程触发。只在锁保护下把本次数据复制到缓存，不保存服务提供的buffer地址。
    CodecUserData *codecUserData = static_cast<CodecUserData *>(userData);
    if (codecUserData == nullptr || codecUserData->isDestroyed.load()) {
        return 0;
    }
    if (buffer == nullptr || bufferLen <= 0) {
        AVCODEC_SAMPLE_LOGW("Invalid audio capture callback buffer");
        return 0;
    }
    const int64_t startedAtUs = RecorderClockUs();
    std::unique_lock<std::mutex> lock(codecUserData->inputMutex);
    if (codecUserData->isDestroyed.load() || codecUserData->capturePaused || codecUserData->hasError.load()) {
        return 0;
    }
    const bool accepted = codecUserData->WriteCache(buffer, bufferLen);
    if (codecUserData->recordingAudioStats != nullptr) {
        codecUserData->recordingAudioStats->CaptureCallback(accepted ? bufferLen : 0,
            codecUserData->CaptureSize(), codecUserData->captureQueue.Capacity(), RecorderClockUs() - startedAtUs,
            !accepted, accepted ? MeasureCapturePeak(buffer, bufferLen) : SILENT_CAPTURE_PEAK);
    }
    if (!accepted) {
        if (codecUserData->failureDetails != nullptr) {
            codecUserData->failureDetails->Record("recorder.audio.capacity", AVCODEC_SAMPLE_ERR_ERROR,
                "Audio capture backlog exceeded its fixed capacity");
        }
        codecUserData->SignalError();
    }
    codecUserData->inputCond.notify_all();
    return 0;
}

static bool PrepareCaptureQueue(const SampleInfo &sampleInfo, CodecUserData *audioEncContext)
{
    // 两秒S16LE缓存，最多4MiB；只在注册回调前分配，超限终止录制而不静默丢样本。
    constexpr size_t captureSeconds = 2;
    constexpr size_t maximumCapacity = 4 * 1024 * 1024;
    if (audioEncContext == nullptr || sampleInfo.audio.audioSampleRate <= 0 ||
        sampleInfo.audio.audioChannelCount <= 0 || sampleInfo.audio.audioMaxInputSize <= 0) {
        return false;
    }
    const uint64_t bytesPerChannel = static_cast<uint64_t>(sampleInfo.audio.audioSampleRate) *
        sizeof(int16_t) * captureSeconds;
    if (bytesPerChannel > maximumCapacity / static_cast<uint32_t>(sampleInfo.audio.audioChannelCount)) {
        return false;
    }
    const uint64_t bytes = bytesPerChannel * sampleInfo.audio.audioChannelCount;
    const uint64_t capacity = std::max<uint64_t>(bytes, sampleInfo.audio.audioMaxInputSize);
    if (capacity > maximumCapacity) {
        return false;
    }
    try {
        audioEncContext->captureQueue = PcmQueue(capacity, capacity);
    } catch (const std::bad_alloc &) {
        return false;
    }

    return true;
}

int32_t AudioCapturer::AudioCapturerInit(const SampleInfo &sampleInfo, CodecUserData *audioEncContext)
{
    // 停止旧回调后才允许替换缓存。
    const int32_t releaseRet = AudioCapturerRelease();
    if (releaseRet != AUDIOSTREAM_SUCCESS) {
        return releaseRet;
    }
    if (!PrepareCaptureQueue(sampleInfo, audioEncContext)) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }

    const int32_t createRet = OH_AudioStreamBuilder_Create(&builder_, AUDIOSTREAM_TYPE_CAPTURER);
    if (createRet != AUDIOSTREAM_SUCCESS || builder_ == nullptr) {
        AVCODEC_SAMPLE_LOGE("Create audio capturer builder failed, ret: %{public}d", createRet);
        AudioCapturerRelease();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const auto latencyMode = sampleInfo.audio.audioLatencyMode == AUDIOSTREAM_LATENCY_MODE_FAST ?
        AUDIOSTREAM_LATENCY_MODE_FAST : AUDIOSTREAM_LATENCY_MODE_NORMAL;
    OH_AudioCapturer_Callbacks callbacks {};
    callbacks.OH_AudioCapturer_OnReadData = AudioCapturerOnReadData;
    // 回调上下文audioEncContext在停止采集和释放Capturer前必须一直有效。
    const bool configured =
        OH_AudioStreamBuilder_SetSamplingRate(builder_, sampleInfo.audio.audioSampleRate) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetChannelCount(builder_, sampleInfo.audio.audioChannelCount) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetSampleFormat(builder_, AUDIOSTREAM_SAMPLE_S16LE) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetLatencyMode(builder_, latencyMode) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetEncodingType(builder_, AUDIOSTREAM_ENCODING_TYPE_RAW) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetCapturerCallback(builder_, callbacks, audioEncContext) == AUDIOSTREAM_SUCCESS;
    if (!configured) {
        AVCODEC_SAMPLE_LOGE("Configure audio capturer builder failed");
        AudioCapturerRelease();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const int32_t generateRet = OH_AudioStreamBuilder_GenerateCapturer(builder_, &audioCapturer_);
    if (generateRet != AUDIOSTREAM_SUCCESS || audioCapturer_ == nullptr) {
        AVCODEC_SAMPLE_LOGE("Generate audio capturer failed, ret: %{public}d", generateRet);
        AudioCapturerRelease();
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}

bool AudioCapturer::AudioCapturerStart()
{
    return audioCapturer_ != nullptr && OH_AudioCapturer_Start(audioCapturer_) == AUDIOSTREAM_SUCCESS;
}

int32_t AudioCapturer::AudioCapturerRelease()
{
    if (audioCapturer_ != nullptr) {
        // 先停止并释放Capturer，确认不再派发读数据回调后再销毁Builder。
        (void)OH_AudioCapturer_Stop(audioCapturer_);
        const int32_t ret = OH_AudioCapturer_Release(audioCapturer_);
        if (ret != AUDIOSTREAM_SUCCESS) {
            AVCODEC_SAMPLE_LOGE("Release audio capturer failed, ret: %{public}d", ret);
            return ret;
        }
        audioCapturer_ = nullptr;
    }
    if (builder_ != nullptr) {
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
    }
    return AUDIOSTREAM_SUCCESS;
}
