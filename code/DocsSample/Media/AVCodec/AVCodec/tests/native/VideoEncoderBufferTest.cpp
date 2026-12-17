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

#include <algorithm>
#include <array>
#include <cstdlib>
#include <deque>
#include <iostream>
#include "../../entry/src/main/cpp/capabilities/include/video_encoder.h"

struct OH_AVBuffer {
    OH_AVCodecBufferAttr attr {};
};
struct OH_AVFormat {
    bool input = false;
};
struct OH_AVCodec {
    OH_AVBuffer input;
    OH_AVBuffer output;
    OH_AVErrCode inputStatus = AV_ERR_OK;
    OH_AVErrCode attrStatus = AV_ERR_OK;
    std::deque<OH_AVErrCode> outputResults;
    bool failInputGet = false;
    bool failOutputGet = false;
    bool formatAvailable = true;
    bool formatComplete = true;
    int32_t outputQueries = 0;
    int32_t inputDescriptions = 0;
    int32_t formatDestroys = 0;
    int32_t flushCalls = 0;
    int32_t stopCalls = 0;
};

const char *OH_MD_KEY_WIDTH = "width";
const char *OH_MD_KEY_HEIGHT = "height";
const char *OH_MD_KEY_VIDEO_PIC_WIDTH = "pictureWidth";
const char *OH_MD_KEY_VIDEO_PIC_HEIGHT = "pictureHeight";
const char *OH_MD_KEY_VIDEO_STRIDE = "stride";
const char *OH_MD_KEY_VIDEO_SLICE_HEIGHT = "sliceHeight";
const char *OH_MD_KEY_PIXEL_FORMAT = "pixelFormat";
const char *OH_MD_KEY_AUD_SAMPLE_RATE = "sampleRate";
const char *OH_MD_KEY_AUD_CHANNEL_COUNT = "channelCount";
const char *OH_MD_KEY_AUDIO_SAMPLE_FORMAT = "sampleFormat";
const char *OH_MD_KEY_VIDEO_ENCODER_TEMPORAL_LAYER_ID = "temporalLayer";

namespace {
constexpr int64_t QUERY_TIMEOUT_US = 100000;
constexpr uint32_t BUFFER_INDEX = 7;
constexpr uint32_t FIRST_OUTPUT_INDEX = 0;
constexpr int32_t TEST_TEMPORAL_LAYER = 1;
constexpr int32_t FRAME_BYTES = 32;
constexpr int32_t FRAME_WIDTH = 1280;
constexpr int32_t FRAME_HEIGHT = 720;
constexpr int32_t INPUT_WIDTH_STRIDE = 1344;
constexpr int32_t INPUT_HEIGHT_STRIDE = 736;
constexpr int32_t FORMAT_CHANGE_QUERY_LIMIT = 2;
constexpr int32_t AUDIO_CHANNEL_COUNT = 2;
constexpr int32_t AUDIO_SAMPLE_RATE = 48000;
constexpr int32_t AUDIO_PAUSE_INTERRUPTS = 2;
constexpr int32_t AUDIO_INTERRUPTS_WITH_STOP = AUDIO_PAUSE_INTERRUPTS + 1;
constexpr int64_t AUDIO_END_PTS_US = 68'136'000;
constexpr int64_t INITIAL_AUDIO_POSITION_US = 68'000'000;
constexpr int64_t VIDEO_TAIL_POSITION_US = 68'400'000;
constexpr std::array<uint8_t, 4> AUDIO_TAIL_PCM {1, 2, 3, 4};
constexpr size_t AUDIO_CALLBACK_BYTES = AUDIO_TAIL_PCM.size() * 2;
OH_AVCodec g_codec;
OH_AVFormat g_outputFormat;
OH_AVFormat g_inputFormat { true };
CodecUserData *g_temporalContext = nullptr;
int g_temporalReads = 0;
int g_rendererStarts = 0;
int g_rendererPauses = 0;
float g_rendererVolume = 1.0F;

struct AudioFixture {
    std::atomic<bool> paused { false };
    std::atomic<bool> running { true };
    std::condition_variable changed;
    std::atomic<uint64_t> underruns { 0 };
    std::atomic<int64_t> queueDuration { 0 };
    std::atomic<int64_t> positionUs { 0 };
    AudioPlaybackCallbackContext audio { paused, running, changed, underruns, queueDuration, positionUs };
    CodecUserData context;

    AudioFixture()
    {
        context.audioPlayback = &audio;
    }
};

void Require(bool condition, const char *message)
{
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(EXIT_FAILURE);
    }
}

void TestInputStatus()
{
    g_codec = {};
    VideoEncoder encoder;
    CodecBufferInfo info;
    Require(encoder.GetInputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR,
        "Missing encoder is an error");
    Require(encoder.Create("video/avc") == AVCODEC_SAMPLE_ERR_OK, "Create encoder");
    Require(encoder.GetInputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_OK &&
        info.buffer == &g_codec.input && info.bufferIndex == BUFFER_INDEX, "Input Buffer and index stay paired");
    g_codec.inputStatus = AV_ERR_TRY_AGAIN_LATER;
    Require(encoder.GetInputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_AGAIN && info.buffer == nullptr,
        "Input timeout permits retry and clears the previous Buffer");
    g_codec.inputStatus = AV_ERR_UNKNOWN;
    Require(encoder.GetInputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR,
        "Input query failure must not be retried as a timeout");
    g_codec.inputStatus = AV_ERR_OK;
    g_codec.failInputGet = true;
    Require(encoder.GetInputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR && info.buffer == nullptr,
        "Input Get failure is an error");
}

void TestOutputStatus()
{
    g_codec = {};
    VideoEncoder encoder;
    Require(encoder.Create("video/avc") == AVCODEC_SAMPLE_ERR_OK, "Create encoder");
    g_codec.output.attr.size = FRAME_BYTES;
    g_codec.output.attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    CodecBufferInfo info;
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_OK &&
        info.buffer == &g_codec.output && info.bufferIndex == BUFFER_INDEX && info.attr.size == FRAME_BYTES &&
        (info.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0, "Output preserves Buffer, index, attributes and EOS");
    g_codec.outputResults = { AV_ERR_TRY_AGAIN_LATER, AV_ERR_UNKNOWN };
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_AGAIN && info.buffer == nullptr,
        "Output timeout clears stale data and permits retry");
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR,
        "Output query failure is distinct from timeout");
    g_codec.failOutputGet = true;
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR && info.buffer == nullptr,
        "Output Get failure is an error");
    g_codec.failOutputGet = false;
    g_codec.attrStatus = AV_ERR_UNKNOWN;
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR && info.buffer == nullptr,
        "Invalid attributes must not expose an output Buffer");
}

void TestFormatChanges()
{
    g_codec = {};
    VideoEncoder encoder;
    Require(encoder.Create("video/avc") == AVCODEC_SAMPLE_ERR_OK, "Create encoder");
    CodecBufferInfo info;
    g_codec.outputResults = { AV_ERR_STREAM_CHANGED, AV_ERR_OK };
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_OK &&
        g_codec.formatDestroys == 1, "Format change retries acquisition and releases the description");
    g_codec.outputResults = { AV_ERR_STREAM_CHANGED, AV_ERR_STREAM_CHANGED, AV_ERR_OK };
    const int32_t previousQueries = g_codec.outputQueries;
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_AGAIN && info.buffer == nullptr &&
        g_codec.outputQueries - previousQueries == FORMAT_CHANGE_QUERY_LIMIT,
        "Repeated format changes return control so the worker can observe stop");
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_OK,
        "Next poll resumes acquisition after repeated format changes");
    g_codec.outputResults = { AV_ERR_STREAM_CHANGED };
    g_codec.formatAvailable = false;
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR,
        "Missing output description is an error");
    g_codec.formatAvailable = true;
    g_codec.formatComplete = false;
    g_codec.outputResults = { AV_ERR_STREAM_CHANGED };
    Require(encoder.GetOutputBuffer(info, QUERY_TIMEOUT_US) == AVCODEC_SAMPLE_ERR_ERROR,
        "Incomplete output description is an error");
}

void TestStopWithoutFlush()
{
    g_codec = {};
    VideoEncoder encoder;
    Require(encoder.Create("video/avc") == AVCODEC_SAMPLE_ERR_OK, "Create encoder");
    Require(encoder.Stop() == AVCODEC_SAMPLE_ERR_OK && g_codec.stopCalls == 1 && g_codec.flushCalls == 0,
        "Stop must not implicitly call Flush");
}

void TestInputLayoutCallback()
{
    g_codec = {};
    CodecUserData context;
    context.isEncFirstFrame = true;
    SampleCallback::OnNeedInputBuffer(&g_codec, BUFFER_INDEX, &g_codec.input, &context);
    Require(g_codec.inputDescriptions == 1 && !context.isEncFirstFrame && !context.hasError &&
        context.inputWidthStride == INPUT_WIDTH_STRIDE && context.inputHeightStride == INPUT_HEIGHT_STRIDE &&
        context.inputPixelFormat == AV_PIXEL_FORMAT_NV12, "First input callback caches the actual input layout");
    const auto input = context.inputBufferQueue.Dequeue(0);
    Require(input != nullptr && input->buffer == &g_codec.input && input->bufferIndex == BUFFER_INDEX,
        "Input layout is ready before publishing the callback Buffer");
    SampleCallback::OnCodecFormatChange(&g_codec, &g_outputFormat, &context);
    Require(context.widthStride == FRAME_WIDTH && context.inputWidthStride == INPUT_WIDTH_STRIDE &&
        context.heightStride == FRAME_HEIGHT && context.inputHeightStride == INPUT_HEIGHT_STRIDE &&
        context.inputPixelFormat == AV_PIXEL_FORMAT_NV12 && context.outputPixelFormat == AV_PIXEL_FORMAT_NV21,
        "Output format changes must not overwrite encoder input layout");
    SampleCallback::OnNeedInputBuffer(&g_codec, BUFFER_INDEX, &g_codec.input, &context);
    Require(g_codec.inputDescriptions == 1, "Later input callbacks reuse the first input description");
    CodecUserData invalid;
    invalid.isEncFirstFrame = true;
    g_codec.formatComplete = false;
    SampleCallback::OnNeedInputBuffer(&g_codec, BUFFER_INDEX, &g_codec.input, &invalid);
    Require(invalid.hasError && invalid.inputBufferQueue.Dequeue(0) == nullptr,
        "Missing layout fails the callback instead of exposing an unusable Buffer");
}

void TestAudioTailPosition()
{
    SampleInfo sample;
    sample.audio.audioChannelCount = AUDIO_CHANNEL_COUNT;
    sample.audio.audioSampleRate = AUDIO_SAMPLE_RATE;
    CodecUserData context;
    context.sampleInfo = &sample;
    context.endPosAudioBufferPts = AUDIO_END_PTS_US;
    std::atomic<int64_t> positionUs {INITIAL_AUDIO_POSITION_US};
    std::atomic<bool> paused { false };
    std::atomic<bool> running { true };
    std::condition_variable changed;
    std::atomic<uint64_t> underruns { 0 };
    std::atomic<int64_t> queueDuration { 0 };
    AudioPlaybackCallbackContext audio(paused, running, changed, underruns, queueDuration, positionUs);
    context.audioPlayback = &audio;
    for (uint8_t value : AUDIO_TAIL_PCM) {
        Require(context.renderQueue.Write(&value, 1), "Queue tail PCM");
    }
    std::array<uint8_t, AUDIO_CALLBACK_BYTES> output {};
    Require(SampleCallback::OnRenderWriteData(nullptr, &context, output.data(), output.size()) == 0 &&
        context.audioFramesWritten == 1 && positionUs == context.endPosAudioBufferPts,
        "Last partial PCM callback updates the audio position and valid frame count");
    Require(std::equal(AUDIO_TAIL_PCM.begin(), AUDIO_TAIL_PCM.end(), output.begin()) &&
        std::all_of(output.begin() + AUDIO_TAIL_PCM.size(), output.end(), [](uint8_t value) { return value == 0; }),
        "Last PCM bytes are preserved and the remainder is silence");
    positionUs = VIDEO_TAIL_POSITION_US;
    Require(SampleCallback::OnRenderWriteData(nullptr, &context, output.data(), output.size()) == 0 &&
        positionUs == VIDEO_TAIL_POSITION_US && context.audioFramesWritten == 1 &&
        std::all_of(output.begin(), output.end(), [](uint8_t value) { return value == 0; }),
        "Silence after audio EOS must not rewind the position advanced by remaining video");
}

void TestOutputMetadataBeforeHandoff()
{
    CodecUserData context;
    g_temporalContext = &context;
    g_temporalReads = 0;
    SampleCallback::OnNewOutputBuffer(&g_codec, FIRST_OUTPUT_INDEX, &g_codec.output, &context);
    const auto output = context.outputBufferQueue.Dequeue(0);
    Require(g_temporalReads == 1 && output != nullptr && output->buffer == &g_codec.output &&
        output->bufferIndex == FIRST_OUTPUT_INDEX, "The callback publishes the Buffer after reading metadata");
    SampleCallback::OnNewOutputBuffer(&g_codec, BUFFER_INDEX, &g_codec.output, &context);
    Require(g_temporalReads == 1 && context.outputBufferQueue.Dequeue(0) != nullptr,
        "The callback skips metadata sampling on non-logged indices");
    g_temporalContext = nullptr;
}
void TestAudioInterruptions()
{
    AudioFixture fixture;
    OH_AudioRenderer *renderer = reinterpret_cast<OH_AudioRenderer *>(&fixture);
    const auto interrupt = [&fixture, renderer](OH_AudioInterrupt_Hint hint) {
        SampleCallback::OnRenderInterrupt(renderer, &fixture.context, AUDIOSTREAM_INTERRUPT_FORCE, hint);
    };
    g_rendererStarts = 0;
    g_rendererPauses = 0;
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_PAUSE);
    Require(fixture.audio.interrupted && fixture.audio.resumePending && g_rendererPauses == 1,
        "Pause interruption updates the shared state");
    fixture.paused = true;
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_RESUME);
    Require(!fixture.audio.interrupted && !fixture.audio.resumePending && g_rendererStarts == 0,
        "System resume preserves user pause");
    fixture.paused = false;
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_PAUSE);
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_RESUME);
    Require(g_rendererStarts == 1, "Active playback resumes after interruption");
    fixture.audio.volume = 0.5F;
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_DUCK);
    Require(fixture.audio.ducked && g_rendererVolume < fixture.audio.volume, "Duck applies attenuation once");
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_UNDUCK);
    Require(!fixture.audio.ducked && g_rendererVolume == fixture.audio.volume, "Unduck restores configured volume");
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_STOP);
    fixture.running = false;
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_RESUME);
    Require(g_rendererStarts == 1 && fixture.audio.interruptCount == AUDIO_INTERRUPTS_WITH_STOP,
        "Stopped playback cannot resume");
    fixture.context.isDestroyed = true;
    interrupt(AUDIOSTREAM_INTERRUPT_HINT_PAUSE);
    Require(g_rendererPauses == AUDIO_PAUSE_INTERRUPTS && fixture.audio.interruptCount == AUDIO_INTERRUPTS_WITH_STOP,
        "Late callbacks ignore destroyed contexts");
}
} // namespace

extern "C" OH_AVCodec *FakeVideoEncoderCreateByMime(const char *)
    __asm__("OH_VideoEncoder_CreateByMime");
extern "C" OH_AVCodec *FakeVideoEncoderCreateByMime(const char *)
{
    return &g_codec;
}
extern "C" OH_AVErrCode FakeVideoEncoderDestroy(OH_AVCodec *)
    __asm__("OH_VideoEncoder_Destroy");
extern "C" OH_AVErrCode FakeVideoEncoderDestroy(OH_AVCodec *)
{
    return AV_ERR_OK;
}
extern "C" OH_AVErrCode FakeVideoEncoderQueryInputBuffer(OH_AVCodec *, uint32_t *index, int64_t)
    __asm__("OH_VideoEncoder_QueryInputBuffer");
extern "C" OH_AVErrCode FakeVideoEncoderQueryInputBuffer(OH_AVCodec *, uint32_t *index, int64_t)
{
    *index = BUFFER_INDEX;
    return g_codec.inputStatus;
}
extern "C" OH_AVBuffer *FakeVideoEncoderGetInputBuffer(OH_AVCodec *, uint32_t index)
    __asm__("OH_VideoEncoder_GetInputBuffer");
extern "C" OH_AVBuffer *FakeVideoEncoderGetInputBuffer(OH_AVCodec *, uint32_t index)
{
    Require(index == BUFFER_INDEX, "Input Get must use the queried index");
    return g_codec.failInputGet ? nullptr : &g_codec.input;
}
extern "C" OH_AVErrCode FakeVideoEncoderQueryOutputBuffer(OH_AVCodec *, uint32_t *index, int64_t)
    __asm__("OH_VideoEncoder_QueryOutputBuffer");
extern "C" OH_AVErrCode FakeVideoEncoderQueryOutputBuffer(OH_AVCodec *, uint32_t *index, int64_t)
{
    ++g_codec.outputQueries;
    *index = BUFFER_INDEX;
    if (g_codec.outputResults.empty()) {
        return AV_ERR_OK;
    }
    const auto status = g_codec.outputResults.front();
    g_codec.outputResults.pop_front();
    return status;
}
extern "C" OH_AVBuffer *FakeVideoEncoderGetOutputBuffer(OH_AVCodec *, uint32_t index)
    __asm__("OH_VideoEncoder_GetOutputBuffer");
extern "C" OH_AVBuffer *FakeVideoEncoderGetOutputBuffer(OH_AVCodec *, uint32_t index)
{
    Require(index == BUFFER_INDEX, "Output Get must use the queried index");
    return g_codec.failOutputGet ? nullptr : &g_codec.output;
}
extern "C" OH_AVErrCode FakeAvBufferGetBufferAttr(OH_AVBuffer *buffer, OH_AVCodecBufferAttr *attr)
    __asm__("OH_AVBuffer_GetBufferAttr");
extern "C" OH_AVErrCode FakeAvBufferGetBufferAttr(OH_AVBuffer *buffer, OH_AVCodecBufferAttr *attr)
{
    *attr = buffer->attr;
    return g_codec.attrStatus;
}
extern "C" OH_AVFormat *FakeVideoEncoderGetOutputDescription(OH_AVCodec *)
    __asm__("OH_VideoEncoder_GetOutputDescription");
extern "C" OH_AVFormat *FakeVideoEncoderGetOutputDescription(OH_AVCodec *)
{
    return g_codec.formatAvailable ? &g_outputFormat : nullptr;
}
extern "C" OH_AVFormat *FakeVideoDecoderGetOutputDescription(OH_AVCodec *)
    __asm__("OH_VideoDecoder_GetOutputDescription");
extern "C" OH_AVFormat *FakeVideoDecoderGetOutputDescription(OH_AVCodec *)
{
    return nullptr;
}
extern "C" OH_AVFormat *FakeAvBufferGetParameter(OH_AVBuffer *) __asm__("OH_AVBuffer_GetParameter");
extern "C" OH_AVFormat *FakeAvBufferGetParameter(OH_AVBuffer *buffer)
{
    Require(buffer == &g_codec.output && g_temporalContext != nullptr &&
        g_temporalContext->outputBufferQueue.Dequeue(0) == nullptr, "The consumer cannot return the Buffer yet");
    ++g_temporalReads;
    return &g_outputFormat;
}
extern "C" OH_AVFormat *FakeVideoEncoderGetInputDescription(OH_AVCodec *)
    __asm__("OH_VideoEncoder_GetInputDescription");
extern "C" OH_AVFormat *FakeVideoEncoderGetInputDescription(OH_AVCodec *)
{
    ++g_codec.inputDescriptions;
    return &g_inputFormat;
}
extern "C" bool FakeAvFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
    __asm__("OH_AVFormat_GetIntValue");
extern "C" bool FakeAvFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
{
    const std::string name(key);
    if (name == OH_MD_KEY_WIDTH || name == OH_MD_KEY_VIDEO_PIC_WIDTH) {
        *value = FRAME_WIDTH;
    } else if (name == OH_MD_KEY_HEIGHT || name == OH_MD_KEY_VIDEO_PIC_HEIGHT) {
        *value = FRAME_HEIGHT;
    } else if (name == OH_MD_KEY_VIDEO_STRIDE) {
        *value = format->input ? INPUT_WIDTH_STRIDE : FRAME_WIDTH;
    } else if (name == OH_MD_KEY_VIDEO_SLICE_HEIGHT) {
        *value = format->input ? INPUT_HEIGHT_STRIDE : FRAME_HEIGHT;
    } else if (name == OH_MD_KEY_PIXEL_FORMAT) {
        *value = format->input ? AV_PIXEL_FORMAT_NV12 : AV_PIXEL_FORMAT_NV21;
    } else if (name == OH_MD_KEY_VIDEO_ENCODER_TEMPORAL_LAYER_ID) {
        *value = TEST_TEMPORAL_LAYER;
    } else {
        return false;
    }
    return g_codec.formatComplete;
}
extern "C" void FakeAvFormatDestroy(OH_AVFormat *)
    __asm__("OH_AVFormat_Destroy");
extern "C" void FakeAvFormatDestroy(OH_AVFormat *)
{
    ++g_codec.formatDestroys;
}
extern "C" OH_AVErrCode FakeVideoEncoderStop(OH_AVCodec *)
    __asm__("OH_VideoEncoder_Stop");
extern "C" OH_AVErrCode FakeVideoEncoderStop(OH_AVCodec *)
{
    ++g_codec.stopCalls;
    return AV_ERR_OK;
}
extern "C" OH_AVErrCode FakeVideoEncoderFlush(OH_AVCodec *)
    __asm__("OH_VideoEncoder_Flush");
extern "C" OH_AVErrCode FakeVideoEncoderFlush(OH_AVCodec *)
{
    ++g_codec.flushCalls;
    return AV_ERR_OK;
}
extern "C" int FakeLogPrint(LogType, LogLevel, unsigned int, const char *, const char *, ...)
    __asm__("OH_LOG_Print");
extern "C" int FakeLogPrint(LogType, LogLevel, unsigned int, const char *, const char *, ...)
{
    return 0;
}

extern "C" OH_AudioStream_Result FakeRendererStart(OH_AudioRenderer *) __asm__("OH_AudioRenderer_Start");
extern "C" OH_AudioStream_Result FakeRendererStart(OH_AudioRenderer *)
{
    ++g_rendererStarts;
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeRendererPause(OH_AudioRenderer *) __asm__("OH_AudioRenderer_Pause");
extern "C" OH_AudioStream_Result FakeRendererPause(OH_AudioRenderer *)
{
    ++g_rendererPauses;
    return AUDIOSTREAM_SUCCESS;
}
extern "C" OH_AudioStream_Result FakeRendererSetVolume(OH_AudioRenderer *, float)
    __asm__("OH_AudioRenderer_SetVolume");
extern "C" OH_AudioStream_Result FakeRendererSetVolume(OH_AudioRenderer *, float volume)
{
    g_rendererVolume = volume;
    return AUDIOSTREAM_SUCCESS;
}

int main()
{
    TestInputStatus();
    TestOutputStatus();
    TestFormatChanges();
    TestStopWithoutFlush();
    TestInputLayoutCallback();
    TestOutputMetadataBeforeHandoff();
    TestAudioTailPosition();
    TestAudioInterruptions();
    std::cout << "Encoder Buffers: retry, errors, EOS, independent Stop and isolated input/output layout passed\n";
}
