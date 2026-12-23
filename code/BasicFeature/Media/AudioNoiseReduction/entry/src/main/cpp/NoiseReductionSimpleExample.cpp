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


/**
 * Documentation sample file for OHAudio (C API) noise reduction recording guide.
 *
 * This file is NOT compiled (not listed in CMakeLists.txt).
 * It contains the exact code blocks referenced by openharmony/docs snippets.
 * The // ... markers represent sections shared with other documentation blocks.
 */

#include "native_audiocapturer.h"
#include "native_audiostream_base.h"
#include "native_audio_common.h"
#include <cstdio>


#define MODE_ARRAY_SIZE 20

// [Start OH_AudioCapturer_GetSupportedNoiseReductionModes]
OH_AudioNoiseReductionMode modes[MODE_ARRAY_SIZE] = {0};
uint32_t outSize = 0;
(void)OH_AudioCapturer_GetSupportedNoiseReductionModes(audioCapturer, modes, MODE_ARRAY_SIZE, &outSize);
// [End OH_AudioCapturer_GetSupportedNoiseReductionModes]

// [Start OH_AudioCapturer_GetNoiseReductionMode]
OH_AudioNoiseReductionMode actual = AUDIO_NOISE_REDUCTION_MODE_FIDELITY;
(void)OH_AudioCapturer_GetNoiseReductionMode(audioCapturer, &actual);
// [End OH_AudioCapturer_GetNoiseReductionMode]

// [Start OnNoiseReductionModeChange]
static void OnNoiseReductionModeChange(OH_AudioCapturer *capturer, void *userData,
    OH_Audio_NoiseReductionModeChangeInfo *changeInfo)
{
    if (changeInfo == nullptr) {
        return;
    }
    printf("noise reduction changed: mode=%d, reason=%d\n",
        changeInfo->noiseReductionMode, changeInfo->reason);
    if (changeInfo->reason == OH_AUDIO_NOISE_REDUCTION_MODE_CHANGE_REASON_DEVICE_CHANGE) {
        // 输入设备变更后能力集可能变化，重新查询。
        OH_AudioNoiseReductionMode modes[MODE_ARRAY_SIZE] = {0};
        uint32_t outSize = 0;
        (void)OH_AudioCapturer_GetSupportedNoiseReductionModes(capturer, modes, MODE_ARRAY_SIZE, &outSize);
    }
}
// [End OnNoiseReductionModeChange]

// [Start OH_AudioCapturer_RegisterNoiseReductionModeChangeCallback]
(void)OH_AudioCapturer_RegisterNoiseReductionModeChangeCallback(
    audioCapturer, OnNoiseReductionModeChange, nullptr);
// [End OH_AudioCapturer_RegisterNoiseReductionModeChangeCallback]

// [Start OH_AudioCapturer_UnregisterNoiseReductionModeChangeCallback]
(void)OH_AudioCapturer_UnregisterNoiseReductionModeChangeCallback(
    audioCapturer, OnNoiseReductionModeChange);
// [End OH_AudioCapturer_UnregisterNoiseReductionModeChangeCallback]

// [Start OH_AudioCapturer_SetNoiseReductionMode]
OH_AudioNoiseReductionMode target = AUDIO_NOISE_REDUCTION_MODE_PURE_VOCALS;
(void)OH_AudioCapturer_SetNoiseReductionMode(audioCapturer, target);
// [End OH_AudioCapturer_SetNoiseReductionMode]

// [Start all_noiseReductionRecordingC]

OH_AudioCapturer *capturer = nullptr;

// 创建构造器并配置采集参数。
OH_AudioStreamBuilder *builder = nullptr;
OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_CAPTURER);
OH_AudioStreamBuilder_SetSamplingRate(builder, 48000);
OH_AudioStreamBuilder_SetChannelCount(builder, 2);
OH_AudioStreamBuilder_SetSampleFormat(builder, AUDIOSTREAM_SAMPLE_S16LE);
OH_AudioStreamBuilder_SetEncodingType(builder, AUDIOSTREAM_ENCODING_TYPE_RAW);
OH_AudioStreamBuilder_SetCapturerInfo(builder, AUDIOSTREAM_SOURCE_TYPE_VOICE_MESSAGE);
OH_AudioStreamBuilder_GenerateCapturer(builder, &capturer);

// 降噪模式变更回调。
static void OnNoiseReductionModeChange(OH_AudioCapturer *capturer, void *userData,
    OH_Audio_NoiseReductionModeChangeInfo *changeInfo)
{
    if (changeInfo == nullptr) {
        return;
    }
    printf("noise reduction changed: mode=%d, reason=%d\n",
        changeInfo->noiseReductionMode, changeInfo->reason);
    if (changeInfo->reason == OH_AUDIO_NOISE_REDUCTION_MODE_CHANGE_REASON_DEVICE_CHANGE) {
        // 输入设备变更后能力集可能变化，重新查询。
        OH_AudioNoiseReductionMode modes[MODE_ARRAY_SIZE] = {0};
        uint32_t outSize = 0;
        (void)OH_AudioCapturer_GetSupportedNoiseReductionModes(capturer, modes, MODE_ARRAY_SIZE, &outSize);
    }
}

// 查询支持的降噪模式。
OH_AudioNoiseReductionMode modes[MODE_ARRAY_SIZE] = {0};
uint32_t outSize = 0;
(void)OH_AudioCapturer_GetSupportedNoiseReductionModes(capturer, modes, MODE_ARRAY_SIZE, &outSize);

// 查询当前实际生效的降噪模式。
OH_AudioNoiseReductionMode actual = AUDIO_NOISE_REDUCTION_MODE_FIDELITY;
(void)OH_AudioCapturer_GetNoiseReductionMode(capturer, &actual);

// 注册降噪模式变更回调。
(void)OH_AudioCapturer_RegisterNoiseReductionModeChangeCallback(
    capturer, OnNoiseReductionModeChange, nullptr);

// 设置降噪模式（仅在PREPARED或STOPPED状态可设置）。
(void)OH_AudioCapturer_SetNoiseReductionMode(capturer, AUDIO_NOISE_REDUCTION_MODE_PURE_VOCALS);

// 启动采集。
(void)OH_AudioCapturer_Start(capturer);
// ... 录音 ...
(void)OH_AudioCapturer_Stop(capturer);

// 注销回调并释放资源。
(void)OH_AudioCapturer_UnregisterNoiseReductionModeChangeCallback(
    capturer, OnNoiseReductionModeChange);
(void)OH_AudioCapturer_Release(capturer);
(void)OH_AudioStreamBuilder_Destroy(builder);
// [End all_noiseReductionRecordingC]

