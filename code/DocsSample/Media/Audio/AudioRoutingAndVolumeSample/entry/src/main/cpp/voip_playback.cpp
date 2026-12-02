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

#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <mutex>

#include "hilog/log.h"
#include "napi/native_api.h"
#include "ohaudio/native_audiostream_base.h"
#include "ohaudio/native_audiorenderer.h"
#include "ohaudio/native_audiostreambuilder.h"

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x3200
#define LOG_TAG "VoipPlaybackSample"

namespace {
constexpr int32_t SAMPLE_RATE = 48000;
constexpr int32_t CHANNEL_COUNT = 2;
constexpr int32_t FRAME_SIZE_MS = 20;
constexpr int32_t MS_PER_SECOND = 1000;
constexpr int32_t BEEP_FREQUENCY = 1000;
constexpr int32_t BEEP_ON_MS = 200;
constexpr int32_t BEEP_OFF_MS = 300;
constexpr int32_t AMPLITUDE = INT16_MAX / 3;
constexpr double PI = 3.14159265358979323846;
constexpr double TWO_PI = PI + PI;

constexpr int32_t BEEP_ON_FRAMES = SAMPLE_RATE * BEEP_ON_MS / MS_PER_SECOND;
constexpr int32_t BEEP_CYCLE_FRAMES = SAMPLE_RATE * (BEEP_ON_MS + BEEP_OFF_MS) / MS_PER_SECOND;

std::mutex g_rendererMutex;
OH_AudioRenderer *g_audioRenderer = nullptr;
std::atomic<int64_t> g_frameIndex{0};

OH_AudioData_Callback_Result WriteBeepData(OH_AudioRenderer *renderer, void *userData, void *audioData,
                                           int32_t audioDataSize)
{
    if (audioData == nullptr || audioDataSize <= 0) {
        return AUDIO_DATA_CALLBACK_RESULT_INVALID;
    }
    auto *samples = static_cast<int16_t *>(audioData);
    int32_t frameCount = audioDataSize / static_cast<int32_t>(sizeof(int16_t)) / CHANNEL_COUNT;
    int64_t frameIndex = g_frameIndex.load(std::memory_order_relaxed);
    for (int32_t i = 0; i < frameCount; ++i) {
        int32_t cycleIndex = static_cast<int32_t>((frameIndex + i) % BEEP_CYCLE_FRAMES);
        int16_t value = 0;
        if (cycleIndex < BEEP_ON_FRAMES) {
            double time = static_cast<double>(cycleIndex) / SAMPLE_RATE;
            value = static_cast<int16_t>(std::sin(TWO_PI * BEEP_FREQUENCY * time) * AMPLITUDE);
        }
        for (int32_t channel = 0; channel < CHANNEL_COUNT; ++channel) {
            samples[i * CHANNEL_COUNT + channel] = value;
        }
    }
    g_frameIndex.store(frameIndex + frameCount, std::memory_order_relaxed);
    return AUDIO_DATA_CALLBACK_RESULT_VALID;
}

void ReleaseRendererLocked()
{
    if (g_audioRenderer == nullptr) {
        return;
    }
    OH_AudioRenderer_Stop(g_audioRenderer);
    OH_AudioRenderer_Release(g_audioRenderer);
    g_audioRenderer = nullptr;
}

OH_AudioStream_Result ConfigureRendererBuilder(OH_AudioStreamBuilder *builder, bool privacyShared,
                                              bool &privacyApplied)
{
    privacyApplied = false;
    OH_AudioStream_Result result = OH_AudioStreamBuilder_SetSamplingRate(builder, SAMPLE_RATE);
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_SetChannelCount(builder, CHANNEL_COUNT);
    }
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_SetSampleFormat(builder, AUDIOSTREAM_SAMPLE_S16LE);
    }
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_SetEncodingType(builder, AUDIOSTREAM_ENCODING_TYPE_RAW);
    }
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_SetRendererInfo(builder, AUDIOSTREAM_USAGE_VOICE_COMMUNICATION);
    }
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_SetFrameSizeInCallback(builder, SAMPLE_RATE * FRAME_SIZE_MS / MS_PER_SECOND);
    }
    if (result == AUDIOSTREAM_SUCCESS && privacyShared) {
        OH_AudioStream_Result privacyResult =
            OH_AudioStreamBuilder_SetRendererPrivacy(builder, AUDIO_STREAM_PRIVACY_TYPE_SHARED);
        privacyApplied = privacyResult == AUDIOSTREAM_SUCCESS;
        if (!privacyApplied) {
            OH_LOG_WARN(LOG_APP, "Set renderer privacy failed, result: %{public}d, use default privacy",
                static_cast<int32_t>(privacyResult));
        }
    }
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_SetRendererWriteDataCallback(builder, WriteBeepData, nullptr);
    }
    if (result == AUDIOSTREAM_SUCCESS) {
        result = OH_AudioStreamBuilder_GenerateRenderer(builder, &g_audioRenderer);
    }
    return result;
}

int32_t CreateVoipRendererAttempt(bool applyPrivacy, bool &privacyApplied)
{
    privacyApplied = false;
    OH_AudioStreamBuilder *builder = nullptr;
    OH_AudioStream_Result result = OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_RENDERER);
    if (result != AUDIOSTREAM_SUCCESS || builder == nullptr) {
        OH_LOG_ERROR(LOG_APP, "Create audio stream builder failed, result: %{public}d", static_cast<int32_t>(result));
        return static_cast<int32_t>(result != AUDIOSTREAM_SUCCESS ? result : AUDIOSTREAM_ERROR_INVALID_PARAM);
    }

    result = ConfigureRendererBuilder(builder, applyPrivacy, privacyApplied);

    OH_AudioStreamBuilder_Destroy(builder);
    builder = nullptr;

    if (result != AUDIOSTREAM_SUCCESS || g_audioRenderer == nullptr) {
        g_audioRenderer = nullptr;
        OH_LOG_ERROR(LOG_APP, "Create VoIP renderer failed, result: %{public}d", static_cast<int32_t>(result));
        return static_cast<int32_t>(result != AUDIOSTREAM_SUCCESS ? result : AUDIOSTREAM_ERROR_INVALID_PARAM);
    }

    g_frameIndex.store(0, std::memory_order_relaxed);
    result = OH_AudioRenderer_Start(g_audioRenderer);
    if (result != AUDIOSTREAM_SUCCESS) {
        OH_LOG_ERROR(LOG_APP, "Start VoIP renderer failed, result: %{public}d", static_cast<int32_t>(result));
        OH_AudioRenderer_Release(g_audioRenderer);
        g_audioRenderer = nullptr;
    }
    return static_cast<int32_t>(result);
}

int32_t CreateVoipRendererLocked(bool privacyShared, bool &privacyApplied)
{
    int32_t result = CreateVoipRendererAttempt(privacyShared, privacyApplied);
    if (privacyShared && privacyApplied && result != static_cast<int32_t>(AUDIOSTREAM_SUCCESS)) {
        OH_LOG_WARN(LOG_APP, "Create shared privacy renderer failed, retry with default privacy");
        ReleaseRendererLocked();
        result = CreateVoipRendererAttempt(false, privacyApplied);
    }
    return result;
}

bool IsPrivacySupported()
{
    OH_AudioStreamBuilder *builder = nullptr;
    OH_AudioStream_Result result = OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_RENDERER);
    if (result != AUDIOSTREAM_SUCCESS || builder == nullptr) {
        return false;
    }
    result = OH_AudioStreamBuilder_SetRendererPrivacy(builder, AUDIO_STREAM_PRIVACY_TYPE_SHARED);
    OH_AudioStreamBuilder_Destroy(builder);
    builder = nullptr;
    return result == AUDIOSTREAM_SUCCESS;
}

napi_value PlayVoip(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    bool privacyShared = false;
    if (argc >= 1) {
        napi_get_value_bool(env, args[0], &privacyShared);
    }

    std::lock_guard<std::mutex> lock(g_rendererMutex);
    ReleaseRendererLocked();
    bool privacyApplied = false;
    int32_t result = CreateVoipRendererLocked(privacyShared, privacyApplied);

    napi_value ret = nullptr;
    napi_create_object(env, &ret);
    napi_value code = nullptr;
    napi_create_int32(env, result, &code);
    napi_set_named_property(env, ret, "code", code);
    napi_value applied = nullptr;
    napi_get_boolean(env, privacyApplied, &applied);
    napi_set_named_property(env, ret, "privacyApplied", applied);
    return ret;
}

napi_value ReleaseVoip(napi_env env, napi_callback_info info)
{
    std::lock_guard<std::mutex> lock(g_rendererMutex);
    ReleaseRendererLocked();

    napi_value ret = nullptr;
    napi_create_int32(env, static_cast<int32_t>(AUDIOSTREAM_SUCCESS), &ret);
    return ret;
}

napi_value CheckPrivacySupported(napi_env env, napi_callback_info info)
{
    napi_value ret = nullptr;
    napi_get_boolean(env, IsPrivacySupported(), &ret);
    return ret;
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"playVoip", nullptr, PlayVoip, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"releaseVoip", nullptr, ReleaseVoip, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"checkPrivacySupported", nullptr, CheckPrivacySupported, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module voipModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "entry",
    .nm_priv = ((void *)0),
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterVoipPlaybackModule(void)
{
    napi_module_register(&voipModule);
}
} // namespace