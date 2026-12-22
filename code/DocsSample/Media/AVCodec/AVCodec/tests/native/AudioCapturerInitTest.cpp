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

#include <cstdlib>
#include <numeric>
#include "sample/recorder/diagnostics/RecorderAudioStats.h"
#include <iostream>
#include "../../entry/src/main/cpp/capabilities/include/audio_capturer.h"
#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"

struct OH_AudioStreamBuilderStruct {};
struct OH_AudioCapturerStruct {};

namespace {
enum class Failure { NONE, CREATE, CONFIGURE, GENERATE };
constexpr int32_t CAPTURE_SESSION_COUNT = 2;
constexpr int32_t CAPTURE_SAMPLE_RATE = 48000;
constexpr int32_t CAPTURE_CHANNEL_COUNT = 2;
constexpr int32_t CAPTURE_INPUT_DURATION_MS = 20;
constexpr int32_t MILLISECONDS_PER_SECOND = 1000;
constexpr int32_t CAPTURE_INPUT_BYTES = CAPTURE_SAMPLE_RATE * CAPTURE_CHANNEL_COUNT * sizeof(int16_t) *
    CAPTURE_INPUT_DURATION_MS / MILLISECONDS_PER_SECOND;
constexpr uint64_t CALLBACKS_THROUGH_OVERFLOW = 3;
OH_AudioStreamBuilder g_builder;
OH_AudioCapturer g_capturer;
Failure g_failure = Failure::NONE;
int32_t g_generates = 0;
int32_t g_builderDestroys = 0;
int32_t g_capturerReleases = 0;
bool g_releaseFails = false;
OH_AudioCapturer_Callbacks g_registeredCallbacks {};
void *g_registeredContext = nullptr;

void Require(bool condition, const char *message)
{
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(EXIT_FAILURE);
    }
}

void TestInitializationFailure(Failure stage)
{
    g_failure = stage;
    g_generates = 0;
    g_builderDestroys = 0;
    g_capturerReleases = 0;
    AudioCapturer wrapper;
    SampleInfo sample;
    sample.audio.audioMaxInputSize = CAPTURE_INPUT_BYTES;
    sample.audio.audioSampleRate = CAPTURE_SAMPLE_RATE;
    sample.audio.audioChannelCount = CAPTURE_CHANNEL_COUNT;
    CodecUserData context;
    Require(wrapper.AudioCapturerInit(sample, &context) == AVCODEC_SAMPLE_ERR_ERROR,
        "Initialization failure propagates immediately");
    Require(g_builderDestroys == 1 &&
        g_capturerReleases == (stage == Failure::GENERATE ? 1 : 0), "Partially created resources are released");
    Require(g_generates == (stage == Failure::GENERATE ? 1 : 0), "Failed configuration never generates a capturer");
    Require(!wrapper.AudioCapturerStart(), "Failed initialization cannot start capture");
    wrapper.AudioCapturerRelease();
    Require(g_builderDestroys == 1, "Cleanup after failure is idempotent");
}

void TestCaptureAndReuse()
{
    g_failure = Failure::NONE;
    g_builderDestroys = 0;
    g_capturerReleases = 0;
    AudioCapturer wrapper;
    SampleInfo sample;
    sample.audio.audioMaxInputSize = CAPTURE_INPUT_BYTES;
    sample.audio.audioSampleRate = CAPTURE_SAMPLE_RATE;
    sample.audio.audioChannelCount = CAPTURE_CHANNEL_COUNT;
    CodecUserData context;
    Require(wrapper.AudioCapturerInit(sample, &context) == AVCODEC_SAMPLE_ERR_OK &&
        g_registeredContext == &context && g_registeredCallbacks.OH_AudioCapturer_OnReadData != nullptr,
        "Successful initialization binds the session context");
    Require(wrapper.AudioCapturerStart(), "A generated capturer starts");
    Require(wrapper.AudioCapturerInit(sample, &context) == AVCODEC_SAMPLE_ERR_OK &&
        g_builderDestroys == 1 && g_capturerReleases == 1, "Reinitialization releases the previous capture session");
    wrapper.AudioCapturerRelease();
    Require(g_builderDestroys == CAPTURE_SESSION_COUNT && g_capturerReleases == CAPTURE_SESSION_COUNT,
        "Each generated capture session is released once");
}
void TestReleaseFailurePreventsReuse()
{
    AudioCapturer wrapper;
    SampleInfo sample;
    sample.audio.audioMaxInputSize = CAPTURE_INPUT_BYTES;
    sample.audio.audioSampleRate = CAPTURE_SAMPLE_RATE;
    sample.audio.audioChannelCount = CAPTURE_CHANNEL_COUNT;
    CodecUserData first;
    CodecUserData second;
    Require(wrapper.AudioCapturerInit(sample, &first) == AVCODEC_SAMPLE_ERR_OK, "Initialize the original capture");
    const int32_t before = g_builderDestroys;
    g_releaseFails = true;
    Require(wrapper.AudioCapturerRelease() == AUDIOSTREAM_ERROR_ILLEGAL_STATE, "Keep the SDK release error");
    Require(wrapper.AudioCapturerInit(sample, &second) == AUDIOSTREAM_ERROR_ILLEGAL_STATE,
        "An unresolved release blocks initialization");
    Require(g_registeredContext == &first && g_builderDestroys == before,
        "Failure retains the original callback and its builder");
    g_releaseFails = false;
    Require(wrapper.AudioCapturerRelease() == AUDIOSTREAM_SUCCESS && g_builderDestroys == before + 1,
        "Successful release retires the original capture");
}

void TestCaptureBackpressure()
{
    g_failure = Failure::NONE;
    SampleInfo sample;
    sample.audio.audioMaxInputSize = CAPTURE_INPUT_BYTES;
    sample.audio.audioSampleRate = CAPTURE_SAMPLE_RATE;
    sample.audio.audioChannelCount = CAPTURE_CHANNEL_COUNT;
    CodecUserData context;
    RecorderAudioStats stats;
    stats.Reset(sample.audio.audioSampleRate, sample.audio.audioChannelCount);
    context.recordingAudioStats = &stats;
    AudioCapturer wrapper;
    Require(wrapper.AudioCapturerInit(sample, &context) == AVCODEC_SAMPLE_ERR_OK, "Initialize bounded capture");
    const size_t capacity = context.captureQueue.Capacity();
    std::vector<uint8_t> input(capacity);
    std::vector<uint8_t> output(capacity);
    std::iota(input.begin(), input.end(), 0);
    const auto callback = g_registeredCallbacks.OH_AudioCapturer_OnReadData;
    context.capturePaused = true;
    callback(&g_capturer, &context, input.data(), input.size());
    Require(context.CaptureSize() == 0, "Paused capture discards service data");
    context.capturePaused = false;
    callback(&g_capturer, &context, input.data(), input.size());
    Require(context.CaptureSize() == capacity && !context.hasError, "Fixed capacity accepts its last byte");
    Require(stats.Snapshot().capturePeak > 0, "Capture level reflects the received PCM samples");
    Require(context.ReadCache(output.data(), output.size()) && output == input, "Capture preserves PCM byte order");
    callback(&g_capturer, &context, input.data(), input.size());
    callback(&g_capturer, &context, input.data(), 1);
    callback(&g_capturer, &context, input.data(), 1);
    const auto diagnostic = stats.Snapshot();
    Require(context.hasError && context.CaptureSize() == capacity,
        "Overflow signals failure without dropping queued PCM");
    Require(diagnostic.captureOverflows == 1 && diagnostic.peakPendingPcmBytes == capacity &&
        diagnostic.captureCapacityBytes == capacity && diagnostic.captureCallback.count == CALLBACKS_THROUGH_OVERFLOW,
        "Overflow is recorded once and subsequent callbacks cannot grow the backlog");
    wrapper.AudioCapturerRelease();
    context.isDestroyed = true;
    callback(&g_capturer, &context, input.data(), 1);
    Require(context.CaptureSize() == capacity, "Destroyed context ignores a late callback");
}
} // namespace

extern "C" OH_AudioStream_Result FakeAudioStreamBuilderCreate(OH_AudioStreamBuilder **value, OH_AudioStream_Type)
    __asm__("OH_AudioStreamBuilder_Create");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderCreate(OH_AudioStreamBuilder **value, OH_AudioStream_Type)
{
    *value = &g_builder;
    return g_failure == Failure::CREATE ? AUDIOSTREAM_ERROR_SYSTEM : AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderDestroy(OH_AudioStreamBuilder *)
    __asm__("OH_AudioStreamBuilder_Destroy");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderDestroy(OH_AudioStreamBuilder *)
{
    ++g_builderDestroys;
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetSamplingRate(OH_AudioStreamBuilder *, int32_t)
    __asm__("OH_AudioStreamBuilder_SetSamplingRate");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetSamplingRate(OH_AudioStreamBuilder *, int32_t)
{
    return g_failure == Failure::CONFIGURE ? AUDIOSTREAM_ERROR_INVALID_PARAM : AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetChannelCount(OH_AudioStreamBuilder *, int32_t)
    __asm__("OH_AudioStreamBuilder_SetChannelCount");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetChannelCount(OH_AudioStreamBuilder *, int32_t)
{
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetSampleFormat(OH_AudioStreamBuilder *,
    OH_AudioStream_SampleFormat)
    __asm__("OH_AudioStreamBuilder_SetSampleFormat");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetSampleFormat(OH_AudioStreamBuilder *,
    OH_AudioStream_SampleFormat)
{
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetLatencyMode(OH_AudioStreamBuilder *,
    OH_AudioStream_LatencyMode)
    __asm__("OH_AudioStreamBuilder_SetLatencyMode");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetLatencyMode(OH_AudioStreamBuilder *,
    OH_AudioStream_LatencyMode)
{
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetEncodingType(OH_AudioStreamBuilder *,
    OH_AudioStream_EncodingType)
    __asm__("OH_AudioStreamBuilder_SetEncodingType");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetEncodingType(OH_AudioStreamBuilder *,
    OH_AudioStream_EncodingType)
{
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetCapturerCallback(OH_AudioStreamBuilder *,
    OH_AudioCapturer_Callbacks callbacks, void *userData)
    __asm__("OH_AudioStreamBuilder_SetCapturerCallback");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderSetCapturerCallback(OH_AudioStreamBuilder *,
    OH_AudioCapturer_Callbacks callbacks, void *userData)
{
    g_registeredCallbacks = callbacks;
    g_registeredContext = userData;
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderGenerateCapturer(OH_AudioStreamBuilder *,
    OH_AudioCapturer **value)
    __asm__("OH_AudioStreamBuilder_GenerateCapturer");
extern "C" OH_AudioStream_Result FakeAudioStreamBuilderGenerateCapturer(OH_AudioStreamBuilder *,
    OH_AudioCapturer **value)
{
    ++g_generates;
    *value = &g_capturer;
    return g_failure == Failure::GENERATE ? AUDIOSTREAM_ERROR_SYSTEM : AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioCapturerStart(OH_AudioCapturer *)
    __asm__("OH_AudioCapturer_Start");
extern "C" OH_AudioStream_Result FakeAudioCapturerStart(OH_AudioCapturer *)
{
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioCapturerStop(OH_AudioCapturer *)
    __asm__("OH_AudioCapturer_Stop");
extern "C" OH_AudioStream_Result FakeAudioCapturerStop(OH_AudioCapturer *)
{
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeAudioCapturerRelease(OH_AudioCapturer *)
    __asm__("OH_AudioCapturer_Release");
extern "C" OH_AudioStream_Result FakeAudioCapturerRelease(OH_AudioCapturer *)
{
    ++g_capturerReleases;
    return g_releaseFails ? AUDIOSTREAM_ERROR_ILLEGAL_STATE : AUDIOSTREAM_SUCCESS;
}
extern "C" int FakeLogPrint(LogType, LogLevel, unsigned int, const char *, const char *, ...)
    __asm__("OH_LOG_Print");
extern "C" int FakeLogPrint(LogType, LogLevel, unsigned int, const char *, const char *, ...)
{
    return 0;
}

int main()
{
    TestInitializationFailure(Failure::CREATE);
    TestInitializationFailure(Failure::CONFIGURE);
    TestInitializationFailure(Failure::GENERATE);
    TestCaptureAndReuse();
    TestReleaseFailurePreventsReuse();
    TestCaptureBackpressure();
    std::cout << "Audio capture: initialization failures, partial cleanup and reuse passed\n";
}
