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
#include "TestCheck.h"
#include <cstdlib>
#include <condition_variable>
#include <cstdarg>
#include <iostream>
#include <system_error>
#include <cstring>
#include <future>
#include <algorithm>
#include <array>
#include <iterator>
#include <utility>
#include "AvcDecoderProfile.h"
#include "sample/player/core/Player.h"
#include "sample/player/output/video/gpu/OpenGLVideoSink.h"
#include "sample/player/output/video/gpu/VulkanVideoSink.h"
#include "sample/player/output/video/renderer/HdrMetadataHelper.h"
#include "codec_capability.h"
#include "sample/player/napi/NativePlayerContext.h"

extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroyFence(VkDevice, VkFence, const VkAllocationCallbacks *)
    __asm__("vkDestroyFence");
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroyFence(VkDevice, VkFence, const VkAllocationCallbacks *)
{
}
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroySemaphore(VkDevice, VkSemaphore, const VkAllocationCallbacks *)
    __asm__("vkDestroySemaphore");
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroySemaphore(VkDevice, VkSemaphore, const VkAllocationCallbacks *)
{
}
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroyCommandPool(VkDevice, VkCommandPool, const VkAllocationCallbacks *)
    __asm__("vkDestroyCommandPool");
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroyCommandPool(VkDevice, VkCommandPool, const VkAllocationCallbacks *)
{
}
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroySwapchainKHR(VkDevice, VkSwapchainKHR, const VkAllocationCallbacks *)
    __asm__("vkDestroySwapchainKHR");
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroySwapchainKHR(VkDevice, VkSwapchainKHR, const VkAllocationCallbacks *)
{
}
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroyImage(VkDevice, VkImage, const VkAllocationCallbacks *)
    __asm__("vkDestroyImage");
extern "C" VKAPI_ATTR void VKAPI_CALL FakeDestroyImage(VkDevice, VkImage, const VkAllocationCallbacks *)
{
}
extern "C" VKAPI_ATTR void VKAPI_CALL FakeFreeMemory(VkDevice, VkDeviceMemory, const VkAllocationCallbacks *)
    __asm__("vkFreeMemory");
extern "C" VKAPI_ATTR void VKAPI_CALL FakeFreeMemory(VkDevice, VkDeviceMemory, const VkAllocationCallbacks *)
{
}

namespace {
constexpr size_t BUFFER_CAPACITY = 16;
constexpr int CREATE_FAILURE = -7;
constexpr int START_FAILURE = -9;
constexpr int CLEANUP_FAILURE = -27;
constexpr int TRACK_START_FAILURE = -31;
constexpr int SEEK_FAILURE = -33;
constexpr int REPLAY_COUNT = 3;
constexpr int CALLBACK_TIMEOUT_SECONDS = 3;
constexpr int AUDIO_TRACK_INDEX = 2;
constexpr int AUDIO_SAMPLE_RATE = 48000;
constexpr int AUDIO_CHANNEL_COUNT = 2;
constexpr int64_t SOURCE_DURATION_US = 1000000;
constexpr int64_t SEEK_POSITION_US = 200000;
constexpr int32_t VIDEO_TRACK_INDEX = 1;
constexpr int32_t FRAME_DIMENSION = 2;
constexpr double VIDEO_FRAME_RATE = 30.0;
constexpr int64_t FIRST_TAIL_PTS_US = 1'500'000;
constexpr int64_t LAST_TAIL_PTS_US = FIRST_TAIL_PTS_US + 20'000;
constexpr int64_t VIDEO_DURATION_US = 2'000'000;
constexpr int32_t VIDEO_FRAME_SIZE = static_cast<int32_t>(BUFFER_CAPACITY);
constexpr int64_t MILLISECOND_US = 1000;
constexpr auto BEFORE_AUDIO_EOS = std::chrono::milliseconds(30);
constexpr auto OUTPUT_TIMEOUT = std::chrono::milliseconds(650);
// AVCDecoderConfigurationRecord包含High 4:2:2序列参数集。
constexpr uint8_t AVC_HIGH_422_CONFIG[] = {
    0x01, 0x7A, 0x00, 0x1E, 0xFF, 0xE1, 0x00, 0x18, 0x67, 0x7A, 0x00, 0x1E,
    0xBC, 0xD9, 0x40, 0xD4, 0x3D, 0xA1, 0x00, 0x00, 0x03, 0x00, 0x01, 0x00,
    0x00, 0x03, 0x00, 0x1E, 0x0F, 0x16, 0x2D, 0x96, 0x01, 0x00, 0x06, 0x68,
    0xEB, 0xE3, 0xCB, 0x22, 0xC0, 0xFE, 0xF8, 0xF8, 0x00,
};
constexpr uint8_t AVC_HIGH_CONFIG[] = {
    0x00, 0x00, 0x00, 0x01, 0x67, 0x64, 0x00, 0x1E, 0xBC, 0xD9,
};
constexpr uint8_t AVC_HIGH_422_ANNEX_B[] = {
    0x00, 0x00, 0x01, 0x68, 0xEE, 0x3C, 0x80,
    0x00, 0x00, 0x00, 0x01, 0x67, 0x7A, 0x00, 0x1E, 0xBC, 0xD9,
};
constexpr size_t TRUNCATED_AVC_CONFIG_SIZE = 25;
constexpr int SOFTWARE_DECODER_CREATE_FAILURE = -37;
std::atomic<int> g_rendererStarts { 0 };
std::atomic<int> g_rendererReleaseFailures { 0 };
std::atomic<int> g_rendererReleasesBeforeFailure { 0 };
OH_AudioRenderer *g_unreleasedRenderer = nullptr;
std::atomic<bool> g_checkRendererStop { false };
std::atomic<int> g_rendererStopChecks { 0 };
CodecUserData *g_rendererContext = nullptr;

enum class BufferReturn { PENDING, FREED, FLUSHED, DESTROYED };
enum class VideoOutput { FRAME, FRAME_WITH_EOS, EMPTY_EOS };
constexpr int32_t INITIAL_STRIDE = 8;
constexpr int32_t CHANGED_WIDTH = 4;
constexpr int32_t CHANGED_HEIGHT = 6;
constexpr int32_t CHANGED_STRIDE = 16;
constexpr int32_t CHANGED_SLICE_HEIGHT = 8;
constexpr uint32_t FORMAT_NOTICE_INDEX = 1000;
constexpr uint32_t STRIDE_NOTICE_INDEX = 1001;
constexpr size_t RENDERED_LAYOUT_FIELDS = 5;
using RenderedLayout = std::array<int32_t, RENDERED_LAYOUT_FIELDS>;

struct VideoBoundary {
    std::mutex mutex;
    std::condition_variable changed;
    CodecUserData *context = nullptr;
    bool enabled = false;
    bool sampledAudioClock = false;
    bool blockDestroy = false;
    bool destroying = false;
    int32_t startResult = AVCODEC_SAMPLE_ERR_OK;
    std::vector<BufferReturn> returns;
    std::vector<uint32_t> rendered;
    bool changeLayout = false;
    std::shared_ptr<OH_AVFormat> pendingDescription;
    std::vector<RenderedLayout> renderedLayouts;
} g_video;

}

struct OH_AudioStreamBuilderStruct { };
struct OH_AudioRendererStruct { };
struct NativeWindow { };
struct OH_AVFormat {
    int32_t width;
    int32_t height;
    int32_t stride;
    int32_t sliceHeight;
    OH_AVPixelFormat pixelFormat;
};
struct OH_AVBuffer {
    uint8_t data[BUFFER_CAPACITY] {};
    OH_AVCodecBufferAttr attr {};
};
OH_AVBuffer g_videoBuffer;
OHNativeWindow g_videoWindow;
const char *OH_MD_KEY_VIDEO_PIC_WIDTH = "picture_width";
const char *OH_MD_KEY_VIDEO_PIC_HEIGHT = "picture_height";
const char *OH_MD_KEY_VIDEO_STRIDE = "stride";
const char *OH_MD_KEY_VIDEO_SLICE_HEIGHT = "slice_height";
const char *OH_MD_KEY_PIXEL_FORMAT = "pixel_format";
const char *OH_AVCODEC_MIMETYPE_VIDEO_AVC = "video/avc";
const char *OH_AVCODEC_MIMETYPE_VIDEO_HEVC = "video/hevc";
extern "C" {
int OH_LOG_Print(LogType, LogLevel, unsigned int, const char *, const char *, ...)
{
    return 0;
}
bool OH_AVCapability_IsHardware(OH_AVCapability *)
{
    return false;
}
OH_AudioStream_Result OH_AudioStreamBuilder_Create(OH_AudioStreamBuilder **out, OH_AudioStream_Type)
{
    *out = new OH_AudioStreamBuilder;
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_Destroy(OH_AudioStreamBuilder *value)
{
    delete value;
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_GenerateRenderer(OH_AudioStreamBuilder *, OH_AudioRenderer **out)
{
    *out = new OH_AudioRenderer;
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_Release(OH_AudioRenderer *value)
{
    if (g_rendererReleasesBeforeFailure.load() > 0) {
        --g_rendererReleasesBeforeFailure;
    } else if (g_rendererReleaseFailures.load() > 0) {
        --g_rendererReleaseFailures;
        g_unreleasedRenderer = value;
        return AUDIOSTREAM_ERROR_ILLEGAL_STATE;
    }
    if (g_unreleasedRenderer == value) {
        g_unreleasedRenderer = nullptr;
    }
    delete value;
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_Start(OH_AudioRenderer *)
{
    ++g_rendererStarts;
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_Stop(OH_AudioRenderer *)
{
    if (g_checkRendererStop) {
        TestSupport::Require(g_rendererContext != nullptr, "Renderer has a registered callback context");
        std::thread callback([]() {
            std::unique_lock<std::mutex> queueLock(g_rendererContext->outputMutex, std::try_to_lock);
            TestSupport::Require(queueLock.owns_lock(), "Renderer stop lets the write callback acquire the PCM queue");
        });
        callback.join();
        ++g_rendererStopChecks;
    }
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_Pause(OH_AudioRenderer *)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_SetSpeed(OH_AudioRenderer *, float)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_SetVolume(OH_AudioRenderer *, float)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result FakeGetAudioTimestampInfo(OH_AudioRenderer *, int64_t *position, int64_t *timestamp)
    __asm__("OH_AudioRenderer_GetAudioTimestampInfo");
OH_AudioStream_Result FakeGetAudioTimestampInfo(OH_AudioRenderer *, int64_t *position, int64_t *timestamp)
{
    *position = 1;
    *timestamp = std::chrono::duration_cast<std::chrono::nanoseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
    std::lock_guard<std::mutex> lock(g_video.mutex);
    g_video.sampledAudioClock = true;
    g_video.changed.notify_all();
    return AUDIOSTREAM_SUCCESS;
}
bool FakeAvFormatGetIntValue(OH_AVFormat *, const char *, int32_t *) __asm__("OH_AVFormat_GetIntValue");
bool FakeAvFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
{
    if (std::strcmp(key, OH_MD_KEY_VIDEO_PIC_WIDTH) == 0) {
        *value = format->width;
    } else if (std::strcmp(key, OH_MD_KEY_VIDEO_PIC_HEIGHT) == 0) {
        *value = format->height;
    } else if (std::strcmp(key, OH_MD_KEY_VIDEO_STRIDE) == 0 && format->stride > 0) {
        *value = format->stride;
    } else if (std::strcmp(key, OH_MD_KEY_VIDEO_SLICE_HEIGHT) == 0 && format->sliceHeight > 0) {
        *value = format->sliceHeight;
    } else if (std::strcmp(key, OH_MD_KEY_PIXEL_FORMAT) == 0) {
        *value = format->pixelFormat;
    } else {
        return false;
    }
    return true;
}
void FakeAvFormatDestroy(OH_AVFormat *) __asm__("OH_AVFormat_Destroy");
void FakeAvFormatDestroy(OH_AVFormat *format)
{
    delete format;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetLatencyMode(OH_AudioStreamBuilder *, OH_AudioStream_LatencyMode)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetSamplingRate(OH_AudioStreamBuilder *, int32_t)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetChannelCount(OH_AudioStreamBuilder *, int32_t)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetSampleFormat(OH_AudioStreamBuilder *, OH_AudioStream_SampleFormat)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetEncodingType(OH_AudioStreamBuilder *, OH_AudioStream_EncodingType)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetRendererInfo(OH_AudioStreamBuilder *, OH_AudioStream_Usage)
{
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetRendererCallback(
    OH_AudioStreamBuilder *, OH_AudioRenderer_Callbacks, void *context)
{
    g_rendererContext = static_cast<CodecUserData *>(context);
    return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetRendererInterruptCallback(
    OH_AudioStreamBuilder *, OH_AudioRenderer_OnInterruptCallback, void *)
{
    return AUDIOSTREAM_SUCCESS;
}
int32_t OH_NativeWindow_NativeWindowHandleOpt(OHNativeWindow *, int, ...)
{
    return 0;
}
// SDK符号通过链接名保留，替身函数遵守项目命名规则。
uint8_t *FakeAvBufferGetAddr(OH_AVBuffer *buffer) __asm__("OH_AVBuffer_GetAddr");
uint8_t *FakeAvBufferGetAddr(OH_AVBuffer *buffer)
{
    return buffer->data;
}
int32_t FakeAvBufferGetCapacity(OH_AVBuffer *buffer) __asm__("OH_AVBuffer_GetCapacity");
int32_t FakeAvBufferGetCapacity(OH_AVBuffer *)
{
    return BUFFER_CAPACITY;
}
OH_AVErrCode OH_AVBuffer_GetBufferAttr(OH_AVBuffer *buffer, OH_AVCodecBufferAttr *attr)
{
    *attr = buffer->attr;
    return AV_ERR_OK;
}
}

namespace {
using TestSupport::Require;

struct Boundary {
    int audioReleaseSkips = 0;
    int audioReleaseError = 0;
    int create = 0;
    int start = 0;
    int seek = 0;
    std::function<void()> onSeek;
    int destroy = 0;
    int releases = 0;
    CodecUserData *audio = nullptr;
    bool natural = false;
    bool softwareVideoSupported = true;
    bool softwareVideoCreateFails = false;
    std::vector<int32_t> videoDecoderTypes;
} g_boundary;
struct Completion {
    std::mutex mutex;
    std::condition_variable changed;
    int calls = 0;
    bool success = false;
    PlaybackCompletionReason reason = PlaybackCompletionReason::ERROR;
    bool rendererReleasePending = false;
    static void OnDone(void *data, const PlaybackCompletion &completion)
    {
        auto *result = static_cast<Completion *>(data);
        std::lock_guard<std::mutex> lock(result->mutex);
        ++result->calls;
        result->success = completion.success;
        result->reason = completion.reason;
        result->rendererReleasePending = completion.rendererReleasePending;
        result->changed.notify_all();
    }
    void Wait()
    {
        std::unique_lock<std::mutex> lock(mutex);
        const bool completed =
            changed.wait_for(lock, std::chrono::seconds(CALLBACK_TIMEOUT_SECONDS), [this]() { return calls > 0; });
        Require(completed, "Playback completion callback arrives before the deadline");
        Require(calls == 1, "calls == 1");
    }
};

void ResetVideoBoundary()
{
    g_boundary = {};
    std::lock_guard<std::mutex> lock(g_video.mutex);
    g_video.enabled = true;
    g_video.sampledAudioClock = false;
    g_video.blockDestroy = false;
    g_video.destroying = false;
    g_video.startResult = AVCODEC_SAMPLE_ERR_OK;
    g_video.returns.clear();
    g_video.rendered.clear();
    g_video.changeLayout = false;
    g_video.renderedLayouts.clear();
}

// 格式变化通知只进入输出队列，不占用帧索引，也不参与归还统计。
void QueueVideoNotice(uint32_t noticeIndex)
{
    auto notice = std::make_shared<CodecBufferInfo>();
    notice->bufferIndex = noticeIndex;
    g_video.context->outputBufferQueue.Enqueue(notice);
}

uint32_t QueueVideoFrame(int64_t ptsUs, VideoOutput outputKind = VideoOutput::FRAME)
{
    std::lock_guard<std::mutex> lock(g_video.mutex);
    const auto index = static_cast<uint32_t>(g_video.returns.size());
    auto output = std::make_shared<CodecBufferInfo>();
    output->bufferIndex = index;
    output->buffer = &g_videoBuffer;
    output->attr.pts = ptsUs;
    output->attr.flags = outputKind == VideoOutput::FRAME ? AVCODEC_BUFFER_FLAGS_NONE : AVCODEC_BUFFER_FLAGS_EOS;
    output->attr.size = outputKind == VideoOutput::EMPTY_EOS ? 0 : VIDEO_FRAME_SIZE;
    g_video.returns.push_back(BufferReturn::PENDING);
    g_video.context->outputBufferQueue.Enqueue(output);
    return index;
}

void WaitForAudioClock()
{
    std::unique_lock<std::mutex> lock(g_video.mutex);
    Require(g_video.changed.wait_for(lock, OUTPUT_TIMEOUT, []() { return g_video.sampledAudioClock; }),
        "The video output worker samples the active audio clock before the command");
}

void WaitForVideoReturn(uint32_t index)
{
    std::unique_lock<std::mutex> lock(g_video.mutex);
    const bool returned = g_video.changed.wait_for(lock, OUTPUT_TIMEOUT, [index]() {
        return g_video.returns[index] != BufferReturn::PENDING;
    });
    Require(returned, "Video buffer is returned before the original audio clock deadline");
}

void VerifyWaitingVideoFrame(uint32_t index)
{
    std::unique_lock<std::mutex> lock(g_video.mutex);
    const bool returned = g_video.changed.wait_for(lock, BEFORE_AUDIO_EOS, [index]() {
        return g_video.returns[index] != BufferReturn::PENDING;
    });
    Require(!returned, "The output frame is held until its presentation deadline");
}

SampleInfo Input(Completion &done)
{
    SampleInfo info;
    info.codec.codecRunMode = BUFFER;
    info.playback.playDoneCallback = Completion::OnDone;
    info.playback.playDoneCallbackData = &done;
    return info;
}

void StartVideoPlayback(Player &player, Completion &done, bool synchronous, CodecRunMode runMode = BUFFER)
{
    auto info = Input(done);
    info.codec.codecSyncMode = synchronous;
    info.codec.codecRunMode = runMode;
    Require(player.Init(info) == 0, "Initialize audio and video playback");
    Require(player.Start() == 0, "Start the production audio and video workers");
}

void TestVideoReclaimWhilePaused(bool synchronous)
{
    ResetVideoBoundary();
    Player player;
    Completion done;
    StartVideoPlayback(player, done, synchronous);
    Require(player.Pause() == AVCODEC_SAMPLE_ERR_OK, "Pause so a pending frame remains with the decoder");
    const uint32_t index = QueueVideoFrame(0);
    CodecUserData *context = g_video.context;
    SampleCallback::OnReclaim(reinterpret_cast<OH_AVCodec *>(&g_video), context);
    done.Wait();
    Require(!done.success && done.reason == PlaybackCompletionReason::ERROR, "Report reclaimed playback as failed");
    const auto report = player.GetCompletedPlaybackInfo();
    Require(report.failure.stage == "video.decoder.reclaim" &&
        report.failure.code == AVCODEC_SAMPLE_ERR_ERROR, "Report the reclaim callback as a playback failure");
    Require(g_video.returns[index] == BufferReturn::DESTROYED && g_video.rendered.empty(),
        "Destroy returns pending output without rendering, freeing or flushing it");
    Completion replay;
    StartVideoPlayback(player, replay, synchronous);
    Require(!g_video.context->isReclaimed.load(), "A new decoder has a fresh callback context");
    Require(player.Stop() == AVCODEC_SAMPLE_ERR_OK, "The fresh decoder can stop normally");
    replay.Wait();
}

void TestAvcProfileDetection()
{
    Require(HasExtendedAvcProfile({std::begin(AVC_HIGH_422_CONFIG), std::end(AVC_HIGH_422_CONFIG)}),
        "Read High 4:2:2 from the AVC configuration SPS");
    Require(HasExtendedAvcProfile({std::begin(AVC_HIGH_422_ANNEX_B), std::end(AVC_HIGH_422_ANNEX_B)}),
        "Read High 4:2:2 from an Annex B configuration");
    Require(!HasExtendedAvcProfile({std::begin(AVC_HIGH_CONFIG), std::end(AVC_HIGH_CONFIG)}),
        "Keep normal High profile on the platform decoder");
    Require(!HasExtendedAvcProfile({}), "Skip an absent configuration");
    Require(!HasExtendedAvcProfile({AVC_HIGH_422_CONFIG, AVC_HIGH_422_CONFIG + TRUNCATED_AVC_CONFIG_SIZE}),
        "Skip an incomplete SPS");
}

void CheckAvcDecoderSelection(int32_t requestedType, const std::vector<uint8_t> &config,
    bool softwareSupported, bool softwareCreateFails, const std::vector<int32_t> &expectedTypes)
{
    ResetVideoBoundary();
    g_boundary.softwareVideoSupported = softwareSupported;
    g_boundary.softwareVideoCreateFails = softwareCreateFails;
    Completion done;
    Player player;
    auto info = Input(done);
    info.codec.codecType = requestedType;
    info.video.codecConfig = config;
    Require(player.Init(info) == 0, "Initialize playback with the selected AVC decoder");
    Require(g_boundary.videoDecoderTypes == expectedTypes, "Observe the decoder attempts in order");
    Require(player.Stop() == 0, "Release the initialized player");
    done.Wait();
    g_video.enabled = false;
}

void TestAvcDecoderSelection()
{
    const std::vector<uint8_t> extended(std::begin(AVC_HIGH_422_CONFIG), std::end(AVC_HIGH_422_CONFIG));
    const std::vector<uint8_t> ordinary(std::begin(AVC_HIGH_CONFIG), std::end(AVC_HIGH_CONFIG));
    CheckAvcDecoderSelection(AUTO, extended, true, false, {VIDEO_SW_DECODER});
    CheckAvcDecoderSelection(AUTO, extended, false, false, {AUTO});
    CheckAvcDecoderSelection(AUTO, extended, true, true, {VIDEO_SW_DECODER, AUTO});
    CheckAvcDecoderSelection(AUTO, ordinary, true, false, {AUTO});
    CheckAvcDecoderSelection(VIDEO_HW_DECODER, extended, true, false, {VIDEO_HW_DECODER});
    CheckAvcDecoderSelection(VIDEO_SW_DECODER, extended, true, false, {VIDEO_SW_DECODER});
}

void TestVideoTailAfterAudioEos(bool synchronous, CodecRunMode runMode, bool payloadInEos)
{
    ResetVideoBoundary();
    Completion done;
    Player player;
    StartVideoPlayback(player, done, synchronous, runMode);
    const uint32_t first = QueueVideoFrame(FIRST_TAIL_PTS_US);
    WaitForAudioClock();
    VerifyWaitingVideoFrame(first);
    g_rendererStopChecks = 0;
    g_checkRendererStop = true;
    auto eos = std::make_shared<CodecBufferInfo>();
    eos->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    g_boundary.audio->outputBufferQueue.Enqueue(eos);
    WaitForVideoReturn(first);
    const auto lastKind = payloadInEos ? VideoOutput::FRAME_WITH_EOS : VideoOutput::FRAME;
    const uint32_t last = QueueVideoFrame(LAST_TAIL_PTS_US, lastKind);
    const uint32_t videoEos = payloadInEos ? last : QueueVideoFrame(VIDEO_DURATION_US, VideoOutput::EMPTY_EOS);
    done.Wait();
    g_checkRendererStop = false;
    Require(g_rendererStopChecks == (synchronous ? 0 : 1), "Only asynchronous output stops the renderer at audio EOS");
    Require(done.success && done.reason == PlaybackCompletionReason::COMPLETED, "Audio-first EOS completes playback");
    Require(g_video.rendered == std::vector<uint32_t> {first, last}, "Video tail is rendered in decode order");
    Require(g_video.returns[first] == BufferReturn::FREED && g_video.returns[last] == BufferReturn::FREED,
        "Both tail frames return their codec indices");
    const auto eosReturn = payloadInEos ? BufferReturn::FREED : BufferReturn::DESTROYED;
    Require(g_video.returns[videoEos] == eosReturn, "Only an empty video EOS is reclaimed by decoder destruction");
    const auto report = player.GetCompletedPlaybackInfo();
    Require(report.positionUs == LAST_TAIL_PTS_US, "Video advances the position after audio ends");
}

void TestSyncVideoOutputLayoutChange()
{
    ResetVideoBoundary();
    g_video.changeLayout = true;
    Completion done;
    Player player;
    StartVideoPlayback(player, done, true);
    auto audioEos = std::make_shared<CodecBufferInfo>();
    audioEos->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    g_boundary.audio->outputBufferQueue.Enqueue(audioEos);
    const uint32_t first = QueueVideoFrame(0);
    WaitForVideoReturn(first);
    QueueVideoNotice(FORMAT_NOTICE_INDEX);
    const uint32_t changed = QueueVideoFrame(LAST_TAIL_PTS_US - FIRST_TAIL_PTS_US);
    WaitForVideoReturn(changed);
    QueueVideoNotice(STRIDE_NOTICE_INDEX);
    const uint32_t last = QueueVideoFrame(2 * (LAST_TAIL_PTS_US - FIRST_TAIL_PTS_US), VideoOutput::FRAME_WITH_EOS);
    done.Wait();
    const std::vector<RenderedLayout> expected = {
        {FRAME_DIMENSION, FRAME_DIMENSION, INITIAL_STRIDE, FRAME_DIMENSION, AV_PIXEL_FORMAT_NV12},
        {CHANGED_WIDTH, CHANGED_HEIGHT, CHANGED_STRIDE, CHANGED_SLICE_HEIGHT, AV_PIXEL_FORMAT_NV21},
        {CHANGED_WIDTH, CHANGED_HEIGHT, 0, 0, AV_PIXEL_FORMAT_NV21}
    };
    Require(done.success && g_video.renderedLayouts == expected, "Each frame uses the latest output layout");
    Require(g_video.rendered == std::vector<uint32_t> {first, changed, last}, "Render all frames and the EOS payload");
    const auto returnedOnce = [](BufferReturn state) { return state == BufferReturn::FREED; };
    Require(std::all_of(g_video.returns.begin(), g_video.returns.end(), returnedOnce),
        "Return every rendered index once");
}

void TestVideoStartDiagnostic()
{
    ResetVideoBoundary();
    g_video.startResult = AV_ERR_INVALID_STATE;
    Completion done;
    Player player;
    auto info = Input(done);
    Require(player.Init(info) == AVCODEC_SAMPLE_ERR_OK, "Configure the player before injecting a video start error");
    Require(player.Start() == AV_ERR_INVALID_STATE, "Preserve the SDK startup error");
    done.Wait();
    const auto failure = player.GetCompletedPlaybackInfo().failure;
    Require(failure.stage == "decoder.start" && failure.code == AV_ERR_INVALID_STATE,
        "The completed playback report keeps the original SDK error");
    Require(done.reason == PlaybackCompletionReason::ERROR, "Report playback failure after releasing resources");
}

void TestVideoPauseAndSeek(bool synchronous)
{
    ResetVideoBoundary();
    Completion done;
    Player player;
    StartVideoPlayback(player, done, synchronous);
    const uint32_t obsolete = QueueVideoFrame(FIRST_TAIL_PTS_US);
    WaitForAudioClock();
    Require(player.Pause() == 0, "Pause while video is waiting for its audio clock");
    WaitForVideoReturn(obsolete);
    {
        std::lock_guard<std::mutex> lock(g_video.mutex);
        Require(g_video.rendered.empty(), "Pause releases the waiting frame without presentation");
    }
    Require(player.SeekTo(SEEK_POSITION_US) == 0, "Seek while paused");
    const uint32_t beforeTarget = QueueVideoFrame(0);
    const uint32_t atTarget = QueueVideoFrame(SEEK_POSITION_US);
    WaitForVideoReturn(atTarget);
    Require(player.GetState() == PLAYER_STATE_PAUSED, "A seek frame preserves the paused state");
    Require(player.Stop() == 0, "Stop after presenting the paused seek frame");
    done.Wait();
    Require(g_video.rendered == std::vector<uint32_t> {atTarget}, "Only the frame at the seek target is rendered");
    Require(g_video.returns[obsolete] == BufferReturn::FREED && g_video.returns[beforeTarget] == BufferReturn::FREED,
        "The paused frame and the pre-target frame return their indices");
}

void TestSeekAfterAudioEos(bool synchronous, bool forward)
{
    ResetVideoBoundary();
    Completion done;
    Player player;
    StartVideoPlayback(player, done, synchronous);
    const uint32_t tail = QueueVideoFrame(FIRST_TAIL_PTS_US);
    WaitForAudioClock();
    auto eos = std::make_shared<CodecBufferInfo>();
    eos->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    g_boundary.audio->outputBufferQueue.Enqueue(eos);
    WaitForVideoReturn(tail);
    Require(player.Pause() == 0, "Pause during the video-only tail");

    const int64_t targetUs = forward ? LAST_TAIL_PTS_US : SEEK_POSITION_US;
    Require(player.SeekTo(targetUs) == 0, "Seek remains available after audio EOS");
    const uint32_t beforeTarget = QueueVideoFrame(0);
    const uint32_t atTarget = QueueVideoFrame(targetUs);
    WaitForVideoReturn(atTarget);
    Require(player.GetState() == PLAYER_STATE_PAUSED, "Tail seek preserves paused playback");
    Require(player.Stop() == 0, "Stop after tail seek");
    done.Wait();
    Require(done.reason == PlaybackCompletionReason::STOPPED, "Tail seek completes with one stop callback");
    Require(g_video.rendered == std::vector<uint32_t> {tail, atTarget}, "Only the tail and seek target are rendered");
    Require(g_video.returns[beforeTarget] == BufferReturn::FREED, "The pre-target buffer is returned");
}

void TestSeekIntoAudioTail(bool synchronous, bool paused)
{
    ResetVideoBoundary();
    OH_AVBuffer pcm{};
    Completion done;
    Player player;
    StartVideoPlayback(player, done, synchronous);
    if (paused) { Require(player.Pause() == 0, "Pause before seeking into the audio tail"); }
    Require(player.SeekTo(SEEK_POSITION_US) == 0, "Seek into the audio tail");
    const int starts = g_rendererStarts.load();
    auto audioFrame = std::make_shared<CodecBufferInfo>();
    audioFrame->buffer = &pcm;
    audioFrame->attr.pts = SEEK_POSITION_US;
    audioFrame->attr.size = sizeof(pcm.data);
    auto audioEos = std::make_shared<CodecBufferInfo>();
    audioEos->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    g_boundary.audio->outputBufferQueue.Enqueue(audioFrame);
    g_boundary.audio->outputBufferQueue.Enqueue(audioEos);
    const auto beforeTarget = QueueVideoFrame(0);
    const auto videoEos = QueueVideoFrame(VIDEO_DURATION_US, VideoOutput::EMPTY_EOS);
    WaitForVideoReturn(beforeTarget);
    if (paused) {
        Require(g_rendererStarts.load() == starts, "Seeking does not start the paused renderer");
        Require(player.Resume() == 0, "Resume after seeking into the audio tail");
    }
    done.Wait();
    Require(done.success && done.reason == PlaybackCompletionReason::COMPLETED, "The audio tail completes playback");
    Require(g_rendererStarts.load() == starts + 1, "Start the tail renderer once");
    Require(player.GetCompletedPlaybackInfo().audioOutputBuffers == 1, "The pending PCM reaches the render queue");
    Require(g_video.rendered.empty() && g_video.returns[videoEos] == BufferReturn::DESTROYED,
        "Empty EOS is not rendered and is reclaimed by destroy");
}

void TestVideoWaitInterrupted(bool synchronous, bool seek)
{
    ResetVideoBoundary();
    Completion done;
    Player player;
    StartVideoPlayback(player, done, synchronous);
    const uint32_t obsolete = QueueVideoFrame(FIRST_TAIL_PTS_US);
    WaitForAudioClock();
    if (seek) {
        Require(player.SeekTo(SEEK_POSITION_US) == 0, "Seek interrupts the audio clock wait");
    }
    Require(player.Stop() == 0, "Stop interrupts the audio clock wait or completes the seek");
    done.Wait();
    const BufferReturn expected = seek ? BufferReturn::FLUSHED : BufferReturn::DESTROYED;
    Require(done.reason == PlaybackCompletionReason::STOPPED, "The completion callback reports user stop");
    Require(g_video.rendered.empty(), "A frame from the interrupted playback interval is discarded");
    Require(g_video.returns[obsolete] == expected, "Flush or destruction reclaims the waiting frame exactly once");
}

void TestMonotonicVideoWaitInterrupted(bool synchronous, bool seek)
{
    constexpr int64_t waitingGapUs = 2'000'000;
    constexpr auto pollInterval = std::chrono::milliseconds(1);
    constexpr uint32_t outputFramesBeforeCommand = 2;
    ResetVideoBoundary();
    Completion done;
    Player player;
    StartVideoPlayback(player, done, synchronous);
    const uint32_t first = QueueVideoFrame(FIRST_TAIL_PTS_US);
    WaitForAudioClock();
    auto eos = std::make_shared<CodecBufferInfo>();
    eos->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    g_boundary.audio->outputBufferQueue.Enqueue(eos);
    WaitForVideoReturn(first);

    const uint32_t waiting = QueueVideoFrame(FIRST_TAIL_PTS_US + waitingGapUs);
    const auto deadline = std::chrono::steady_clock::now() + OUTPUT_TIMEOUT;
    while (g_video.context->outputFrameCount.load() < outputFramesBeforeCommand &&
        std::chrono::steady_clock::now() < deadline) {
        std::this_thread::sleep_for(pollInterval);
    }
    Require(g_video.context->outputFrameCount.load() == outputFramesBeforeCommand,
        "Video worker receives the frame paced by the monotonic clock");
    VerifyWaitingVideoFrame(waiting);
    if (seek) {
        Require(player.SeekTo(SEEK_POSITION_US) == 0, "Seek interrupts the monotonic video wait");
    }
    Require(player.Stop() == 0, "Stop completes without waiting for the frame presentation deadline");
    done.Wait();
    Require(g_video.rendered == std::vector<uint32_t> {first}, "The interrupted frame is never presented");
    Require(g_video.returns[waiting] == (seek ? BufferReturn::FLUSHED : BufferReturn::DESTROYED),
        "Flush or destruction reclaims the waiting frame exactly once");
}

void TestVideoCleanupProgress()
{
    ResetVideoBoundary();
    Completion done;
    Player player;
    StartVideoPlayback(player, done, false);
    Require(!player.GetPlaybackInfo().cleanupProgress.active, "Normal startup does not start cleanup diagnostics");
    const uint32_t obsolete = QueueVideoFrame(FIRST_TAIL_PTS_US);
    WaitForAudioClock();
    {
        std::lock_guard<std::mutex> lock(g_video.mutex);
        g_video.blockDestroy = true;
    }
    Require(player.Stop() == 0, "Stop with a decoder that delays destruction");
    {
        std::unique_lock<std::mutex> lock(g_video.mutex);
        const bool started = g_video.changed.wait_for(lock, OUTPUT_TIMEOUT, []() { return g_video.destroying; });
        Require(started, "The release worker reaches video decoder destruction");
    }
    const CleanupProgressInfo pending = player.GetPlaybackInfo().cleanupProgress;
    Require(player.GetState() == PLAYER_STATE_STOPPING, "The session stays in STOPPING while the decoder is owned");
    Require(pending.active && pending.stage == "codec.video.destroy", "Report the blocked release stage");
    {
        std::lock_guard<std::mutex> lock(g_video.mutex);
        Require(g_video.returns[obsolete] == BufferReturn::PENDING, "Decoder owns the index until destruction");
        g_video.blockDestroy = false;
        g_video.changed.notify_all();
    }
    done.Wait();
    const CleanupProgressInfo finished = player.GetCompletedPlaybackInfo().cleanupProgress;
    Require(!finished.active && finished.revision > pending.revision,
        "Completed playback stores final cleanup progress");
    Require(finished.totalMs >= pending.totalMs, "The final duration includes the earlier wait");
    Require(g_video.returns[obsolete] == BufferReturn::DESTROYED, "Destruction reclaims the held index");
}
void TestInitializationFailure()
{
    g_boundary = {};
    g_boundary.create = CREATE_FAILURE;
    Completion done;
    Player player;
    auto info = Input(done);
    bool owned = false;
    Require(player.Init(info, &owned) != 0, "player.Init(info, &owned) != 0");
    Require(owned, "owned");
    done.Wait();
    Require(done.reason == PlaybackCompletionReason::ERROR, "done.reason == PlaybackCompletionReason::ERROR");
    Require(player.GetState() == PLAYER_STATE_IDLE, "player.GetState() == PLAYER_STATE_IDLE");
    Require(g_boundary.releases == 1, "g_boundary.releases == 1");
}
void TestStopReadyAndReplay()
{
    g_boundary = {};
    Player player;
    for (int iteration = 0; iteration < REPLAY_COUNT; ++iteration) {
        Completion done;
        auto info = Input(done);
        Require(player.Init(info) == 0, "player.Init(info) == 0");
        Require(player.GetState() == PLAYER_STATE_READY, "player.GetState() == PLAYER_STATE_READY");
        Require(player.Stop() == 0, "player.Stop() == 0");
        done.Wait();
        Require(done.reason == PlaybackCompletionReason::STOPPED, "done.reason == PlaybackCompletionReason::STOPPED");
        Require(player.GetState() == PLAYER_STATE_IDLE, "player.GetState() == PLAYER_STATE_IDLE");
    }
    Require(g_boundary.releases == REPLAY_COUNT, "g_boundary.releases == REPLAY_COUNT");
}
void TestStartFailure()
{
    g_boundary = {};
    g_boundary.start = START_FAILURE;
    Completion done;
    Player player;
    auto info = Input(done);
    Require(player.Init(info) == 0, "player.Init(info) == 0");
    Require(player.Start() != 0, "player.Start() != 0");
    done.Wait();
    Require(done.reason == PlaybackCompletionReason::ERROR, "done.reason == PlaybackCompletionReason::ERROR");
    Require(player.GetState() == PLAYER_STATE_IDLE, "player.GetState() == PLAYER_STATE_IDLE");
}
std::thread RejectReleaseThread(std::function<void()>)
{
    throw std::system_error(std::make_error_code(std::errc::resource_unavailable_try_again));
}

enum class ReleaseFailurePath { INIT_FAILURE, START_FAILURE, STARTED, READY_STOP };

void TestReleaseThreadFailure(ReleaseFailurePath path)
{
    g_boundary = {};
    Completion done;
    Player player(RejectReleaseThread);
    auto info = Input(done);
    if (path == ReleaseFailurePath::INIT_FAILURE) {
        g_boundary.create = CREATE_FAILURE;
        Require(player.Init(info) != 0, "Initialization failure returns after cleanup");
    } else {
        Require(player.Init(info) == 0, "Prepare playback with a failing release thread factory");
        if (path == ReleaseFailurePath::READY_STOP) {
            Require(player.Stop() == 0, "Ready stop releases from the control thread");
        } else {
            g_boundary.start = path == ReleaseFailurePath::START_FAILURE ? START_FAILURE : 0;
            Require(player.Start() != 0, "Startup cannot leave media workers running without cleanup");
        }
    }
    done.Wait();
    const auto report = player.GetCompletedPlaybackInfo();
    Require(player.GetState() == PLAYER_STATE_IDLE && g_boundary.releases == 1,
        "Release returns the player to idle and destroys the input once");
    Require(report.cleanupFailure.stage == "release.thread.start", "Report the release thread creation failure");
    if (path == ReleaseFailurePath::START_FAILURE || path == ReleaseFailurePath::INIT_FAILURE) {
        Require(!report.failure.stage.empty() && report.failure.stage != report.cleanupFailure.stage,
            "Keep the earlier media error in the completion report");
    }
    Require(done.reason == (path == ReleaseFailurePath::READY_STOP
        ? PlaybackCompletionReason::STOPPED : PlaybackCompletionReason::ERROR), "Keep the expected completion reason");
}

void TestNaturalCompletionAndCleanupFailure()
{
    for (bool synchronous : { false, true }) {
        g_boundary = {};
        g_boundary.natural = true;
        g_boundary.destroy = CLEANUP_FAILURE;
        Completion done;
        Player player;
        auto info = Input(done);
        info.codec.codecSyncMode = synchronous;
        Require(player.Init(info) == 0, "player.Init(info) == 0");
        Require(player.Start() == 0, "player.Start() == 0");
        done.Wait();
        Require(done.success, "done.success");
        Require(!done.rendererReleasePending, "A demuxer cleanup error does not retain the renderer");
        Require(
            done.reason == PlaybackCompletionReason::COMPLETED, "done.reason == PlaybackCompletionReason::COMPLETED");
        const auto report = player.GetCompletedPlaybackInfo();
        Require(report.failure.stage.empty(), "report.failure.stage.empty()");
        Require(report.cleanupFailure.stage == "demuxer.release", "report.cleanupFailure.stage == \"demuxer.release\"");
        Require(report.cleanupFailure.code == CLEANUP_FAILURE, "report.cleanupFailure.code == CLEANUP_FAILURE");
    }
}
void TestNaturalCompletionWithRendererReleasePending()
{
    g_boundary = {};
    g_boundary.natural = true;
    g_rendererReleaseFailures = 1;
    {
        Completion done;
        Player player;
        auto info = Input(done);
        Require(player.Init(info) == 0 && player.Start() == 0, "Start playback before injecting final release failure");
        done.Wait();
        Require(done.success && done.reason == PlaybackCompletionReason::COMPLETED, "Keep natural completion");
        Require(done.rendererReleasePending, "Publish the retained renderer in the completion callback");
        Require(player.GetState() == PLAYER_STATE_CLEANUP_PENDING, "Keep the player unavailable to media tasks");
        Require(player.GetCompletedPlaybackInfo().cleanupFailure.stage == "audio.renderer.release",
            "Store the renderer failure separately from the playback outcome");
        Require(player.Init(info) != 0, "Reject startup while the renderer is retained");
    }
    Require(g_unreleasedRenderer != nullptr && g_rendererContext->isDestroyed.load(),
        "The renderer callback context stays valid and disabled");
    delete g_rendererContext;
    g_rendererContext = nullptr;
    delete g_unreleasedRenderer;
    g_unreleasedRenderer = nullptr;
}

void TestSeekAndTrackFailures()
{
    g_boundary = {};
    Completion done;
    Player player;
    auto info = Input(done);
    Require(player.Init(info) == 0, "player.Init(info) == 0");
    Require(player.Start() == 0, "player.Start() == 0");
    g_boundary.start = TRACK_START_FAILURE;
    Require(player.SelectAudioTrack(AUDIO_TRACK_INDEX) != 0, "player.SelectAudioTrack(AUDIO_TRACK_INDEX) != 0");
    done.Wait();
    Require(done.reason == PlaybackCompletionReason::ERROR, "done.reason == PlaybackCompletionReason::ERROR");
    Require(player.GetState() == PLAYER_STATE_IDLE, "player.GetState() == PLAYER_STATE_IDLE");
    g_boundary = {};
    Completion seekDone;
    info = Input(seekDone);
    Require(player.Init(info) == 0, "player.Init(info) == 0");
    Require(player.Start() == 0, "player.Start() == 0");
    g_boundary.seek = SEEK_FAILURE;
    Require(player.SeekTo(SEEK_POSITION_US) != 0, "player.SeekTo(SEEK_POSITION_US) != 0");
    seekDone.Wait();
    Require(seekDone.reason == PlaybackCompletionReason::ERROR, "seekDone.reason == PlaybackCompletionReason::ERROR");
}

void TestSeekRendererReleaseFailure(bool persistent)
{
    g_boundary = {};
    constexpr int finalReleaseAttempts = 2;
    g_rendererReleaseFailures = persistent ? finalReleaseAttempts : 1;
    {
        Completion done;
        Player player;
        auto info = Input(done);
        Require(player.Init(info) == 0, "Prepare playback before renderer release failure");
        Require(player.Start() == 0, "Start playback before renderer release failure");
        Require(player.SeekTo(SEEK_POSITION_US) != 0, "Reject seek when renderer release fails");
        done.Wait();
        const auto report = player.GetCompletedPlaybackInfo();
        Require(report.failure.stage == "seek.audio.renderer.release" &&
            report.failure.code == AUDIOSTREAM_ERROR_ILLEGAL_STATE, "Keep the first renderer error and SDK code");
        Require(done.calls == 1 && done.reason == PlaybackCompletionReason::ERROR,
            "Notify playback failure once after cleanup");
        if (persistent) {
            Require(report.cleanupFailure.stage == "audio.renderer.release", "Record the final release failure");
            Require(player.Init(info) != 0, "Refuse to reuse the player's callback context after cleanup fails");
        } else {
            Require(g_unreleasedRenderer == nullptr, "Normal cleanup releases the original renderer");
        }
    }
    if (persistent) {
        Require(g_unreleasedRenderer != nullptr && g_rendererContext->isDestroyed.load(),
            "The SDK callback context stays valid and inactive after Player destruction");
        delete g_rendererContext;
        g_rendererContext = nullptr;
        delete g_unreleasedRenderer;
        g_unreleasedRenderer = nullptr;
    }
}
void TestTrackRendererReleaseFailure(bool rollback)
{
    g_boundary = {};
    Completion done;
    Player player;
    auto info = Input(done);
    Require(player.Init(info) == 0, "Prepare playback before track switch");
    Require(player.Start() == 0, "Start playback before track switch");
    const int rendererStarts = g_rendererStarts.load();
    g_rendererReleaseFailures = 1;
    if (rollback) {
        g_rendererReleasesBeforeFailure = 1;
        g_boundary.start = TRACK_START_FAILURE;
    }
    Require(player.SelectAudioTrack(AUDIO_TRACK_INDEX) != 0, "Report renderer release failure during track switch");
    done.Wait();
    const auto report = player.GetCompletedPlaybackInfo();
    const auto &rendererFailure = rollback ? report.cleanupFailure : report.failure;
    const char *stage = rollback ? "audio.track.rollback.renderer.release" : "audio.track.renderer.release";
    Require(rendererFailure.stage == stage && rendererFailure.code == AUDIOSTREAM_ERROR_ILLEGAL_STATE,
        "Keep the renderer release stage and original SDK error");
    if (rollback) {
        Require(report.failure.stage == "audio.decoder.start" && report.failure.code == TRACK_START_FAILURE,
            "Keep the original decode startup failure when rollback also fails");
    }
    Require(done.calls == 1 && done.reason == PlaybackCompletionReason::ERROR,
        "Notify track switch playback failure once");
    Require(g_rendererStarts.load() == rendererStarts, "Do not start a renderer after failed release");
    Require(g_unreleasedRenderer == nullptr, "Playback cleanup retries release on the retained renderer");
}

void TestTrackDecoderReleaseFailure(bool rollback)
{
    g_boundary = {};
    Completion done;
    Player player;
    auto info = Input(done);
    Require(player.Init(info) == 0 && player.Start() == 0, "Start playback before injecting decoder release failure");
    const int rendererStarts = g_rendererStarts.load();
    g_boundary.audioReleaseError = AV_ERR_INVALID_STATE;
    if (rollback) {
        g_boundary.audioReleaseSkips = 1;
        g_boundary.start = TRACK_START_FAILURE;
    }
    Require(player.SelectAudioTrack(AUDIO_TRACK_INDEX) != 0, "Fail the track switch when decoder release fails");
    done.Wait();
    const auto report = player.GetCompletedPlaybackInfo();
    const auto &error = rollback ? report.cleanupFailure : report.failure;
    Require(error.stage == (rollback ? "audio.track.rollback.decoder.release" : "audio.track.decoder.release") &&
        error.code == AV_ERR_INVALID_STATE, "Keep the decoder release stage and SDK error");
    if (rollback) {
        Require(report.failure.code == TRACK_START_FAILURE, "Preserve the original candidate startup failure");
    }
    Require(done.reason == PlaybackCompletionReason::ERROR && g_rendererStarts.load() == rendererStarts,
        "Playback finishes with error and skips starting another renderer");
}

void TestCommandStopOwnership()
{
    g_boundary = {};
    NativePlayerSession session;
    Require(
        session.Begin(NativePlayerSession::Operation::START), "session.Begin(NativePlayerSession::Operation::START)");
    Require(
        !session.Begin(NativePlayerSession::Operation::TRACK), "!session.Begin(NativePlayerSession::Operation::TRACK)");
    Require(session.RequestStop(), "session.RequestStop()");
    Require(session.StopPending(), "session.StopPending()");
    Completion done;
    auto info = Input(done);
    Require(StartPlayerPlayback(session, info, Completion::OnDone, &done) != 0,
        "StartPlayerPlayback(session, info, Completion::OnDone, &done) != 0");
    done.Wait();
    session.Finish();
    Require(done.reason == PlaybackCompletionReason::STOPPED, "done.reason == PlaybackCompletionReason::STOPPED");
    Require(session.player.GetState() == PLAYER_STATE_IDLE, "session.player.GetState() == PLAYER_STATE_IDLE");
    Require(!session.seeking, "!session.seeking");
    Require(session.Begin(NativePlayerSession::Operation::SEEK), "session.Begin(NativePlayerSession::Operation::SEEK)");
    Require(!session.StopPending(), "!session.StopPending()");
    session.Finish();
}

void TestSeekPreviewOwnership()
{
    NativePlayerSession session;
    Require(session.TryBeginSeekPreview(), "Start the first seek preview");
    Require(!session.TryBeginSeekPreview(), "Decline a second preview while the first is active");
    Require(!session.seeking, "A seek preview leaves the playback command gate idle");
    Require(session.Begin(NativePlayerSession::Operation::SEEK), "Begin playback seek during a preview");
    session.Finish();
    Require(!session.TryBeginSeekPreview(), "Finishing playback seek leaves the preview active");

    session.FinishSeekPreview();
    Require(session.Begin(NativePlayerSession::Operation::TRACK), "Begin a playback track change");
    Require(session.TryBeginSeekPreview(), "Accept a new preview after the previous one finishes");
    session.FinishSeekPreview();
    Require(session.seeking, "Finishing a preview leaves the playback command active");
    Require(!session.Begin(NativePlayerSession::Operation::SEEK), "Decline playback seek during a track change");
    session.Finish();
}

void WaitForPlaybackState(const Player &player, PlayerState expected)
{
    constexpr auto POLL_INTERVAL = std::chrono::milliseconds(1);
    const auto deadline = std::chrono::steady_clock::now() + OUTPUT_TIMEOUT;
    while (player.GetState() != expected && std::chrono::steady_clock::now() < deadline) {
        std::this_thread::sleep_for(POLL_INTERVAL);
    }
    Require(player.GetState() == expected, "Playback applies the requested background policy");
}

// 排队期间的后台状态必须跨Init保留，后台起播不能提前启动renderer。
void TestBackgroundQueuedStart()
{
    g_boundary = {};
    g_rendererStarts = 0;
    Completion done;
    NativePlayerSession session;
    auto info = Input(done);
    session.player.SetBackgroundPlaybackEnabled(false);
    Require(session.Begin(NativePlayerSession::Operation::START), "Begin queued startup");
    session.player.SetAppBackground(true);
    Require(StartPlayerPlayback(session, info, Completion::OnDone, &done) == 0, "Start queued playback");
    session.Finish();
    Require(session.player.GetState() == PLAYER_STATE_PAUSED, "Background startup remains paused");
    Require(g_rendererStarts.load() == 0, "Background startup does not start the renderer");
    session.player.SetAppBackground(false);
    WaitForPlaybackState(session.player, PLAYER_STATE_PLAYING);
    Require(g_rendererStarts.load() == 1, "Foreground starts the renderer once");
    Require(session.player.Stop() == 0, "Stop queued playback");
    done.Wait();
}

void TestBackgroundReadyAndReplay()
{
    g_boundary = {};
    Player player;
    for (int iteration = 0; iteration < REPLAY_COUNT; ++iteration) {
        Completion done;
        auto info = Input(done);
        Require(player.Init(info) == 0, "Initialize playback for background policy");
        player.SetAppBackground(false);
        player.SetAppBackground(true);
        g_rendererStarts = 0;
        Require(player.Start() == 0, "Start background playback in READY state");
        Require(player.GetState() == PLAYER_STATE_PAUSED, "Background playback remains paused");
        Require(g_rendererStarts.load() == 0, "No renderer start before background permission");
        player.SetBackgroundPlaybackEnabled(true);
        WaitForPlaybackState(player, PLAYER_STATE_PLAYING);
        player.SetBackgroundPlaybackEnabled(false);
        WaitForPlaybackState(player, PLAYER_STATE_PAUSED);
        Require(player.Stop() == 0, "Stop background playback");
        done.Wait();
    }
}

void TestAllowedBackgroundStart()
{
    g_boundary = {};
    Completion done;
    Player player;
    auto info = Input(done);
    player.SetAppBackground(true);
    player.SetBackgroundPlaybackEnabled(true);
    Require(player.Init(info) == 0, "Initialize allowed background playback");
    g_rendererStarts = 0;
    Require(player.Start() == 0, "Start allowed background playback");
    Require(player.GetState() == PLAYER_STATE_PLAYING, "Allowed background startup plays");
    Require(g_rendererStarts.load() == 1, "Allowed background startup starts the renderer once");
    Require(player.Pause() == 0, "Pause playback manually");
    player.SetAppBackground(false);
    Require(player.GetState() == PLAYER_STATE_PAUSED, "Foreground preserves a manual pause");
    Require(player.Stop() == 0, "Stop allowed background playback");
    done.Wait();
}

void TestBackgroundDuringSeek(bool returnToForeground, bool manualPause)
{
    g_boundary = {};
    Completion done;
    Player player;
    auto info = Input(done);
    Require(player.Init(info) == 0 && player.Start() == 0, "Start playback before seek");
    if (manualPause) { Require(player.Pause() == 0, "Pause manually before seek"); }
    const auto entered = std::make_shared<std::promise<void>>();
    std::promise<void> unblock;
    auto enteredFuture = entered->get_future();
    const auto unblocked = unblock.get_future().share();
    g_boundary.onSeek = [entered, unblocked]() {
        entered->set_value();
        unblocked.wait();
    };
    auto seek = std::async(std::launch::async, [&player]() { return player.SeekTo(SEEK_POSITION_US); });
    Require(enteredFuture.wait_for(OUTPUT_TIMEOUT) == std::future_status::ready, "Seek reaches the demuxer");
    auto change = std::async(std::launch::async, [&player, returnToForeground]() {
        player.SetAppBackground(true);
        if (returnToForeground) { player.SetAppBackground(false); }
    });
    Require(change.wait_for(OUTPUT_TIMEOUT) == std::future_status::ready, "Lifecycle returns while seek is blocked");
    change.get();
    const auto startsBefore = g_rendererStarts.load();
    unblock.set_value();
    Require(seek.get() == 0, "Finish the seek");
    g_boundary.onSeek = {};
    const auto expected = returnToForeground && !manualPause ? PLAYER_STATE_PLAYING : PLAYER_STATE_PAUSED;
    WaitForPlaybackState(player, expected);
    if (!returnToForeground && !manualPause) {
        Require(g_rendererStarts.load() == startsBefore, "The renderer stays stopped in the background");
        player.SetAppBackground(false);
        WaitForPlaybackState(player, PLAYER_STATE_PLAYING);
    }
    Require(player.Stop() == 0, "Stop after lifecycle transition");
    done.Wait();
}
}

// 替换设备能力边界；Init、Start、Stop、Seek和Release编排链接生产实现。
int32_t Demuxer::Create(SampleInfo &info)
{
    info.video.videoCodecMime.clear();
    if (g_video.enabled) {
        info.video.videoCodecMime = "video/avc";
        info.video.videoWidth = FRAME_DIMENSION;
        info.video.videoHeight = FRAME_DIMENSION;
        info.video.frameRate = VIDEO_FRAME_RATE;
    }
    info.audio.audioCodecMime = "audio/aac";
    info.audio.audioSampleRate = AUDIO_SAMPLE_RATE;
    info.audio.audioChannelCount = AUDIO_CHANNEL_COUNT;
    info.source.durationUs = g_video.enabled ? VIDEO_DURATION_US : SOURCE_DURATION_US;
    return g_boundary.create;
}
Demuxer::~Demuxer() = default;

std::shared_ptr<const ElementaryVideoStream> Demuxer::GetElementaryStream() const
{
    return nullptr;
}

int32_t Demuxer::Release()
{
    ++g_boundary.releases;
    return g_boundary.destroy;
}
int32_t Demuxer::Seek(int64_t, OH_AVSeekMode)
{
    if (g_boundary.onSeek) { g_boundary.onSeek(); }
    return g_boundary.seek;
}
int32_t Demuxer::GetAudioTrackId()
{
    return 0;
}
int32_t Demuxer::GetVideoTrackId()
{
    return VIDEO_TRACK_INDEX;
}
int32_t Demuxer::ReadSample(int32_t, OH_AVBuffer *, OH_AVCodecBufferAttr &attr)
{
    attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    return 0;
}
int32_t Demuxer::SelectAudioTrack(int32_t, SampleInfo &)
{
    return 0;
}
int32_t Demuxer::GetAudioTrackInfo(int32_t, AudioSampleInfo &info)
{
    info.audioCodecMime = "audio/aac";
    return 0;
}
AudioDecoder::~AudioDecoder() = default;
int32_t AudioDecoder::Create(const std::string &)
{
    return 0;
}
int32_t AudioDecoder::Config(const SampleInfo &, CodecUserData *context)
{
    g_boundary.audio = context;
    return 0;
}
int32_t AudioDecoder::ValidateConfiguration(const SampleInfo &)
{
    return 0;
}
int32_t AudioDecoder::Start()
{
    if (g_boundary.start != 0) {
        return g_boundary.start;
    }
    if (g_boundary.natural) {
        g_boundary.audio->outputFrameCount.fetch_add(1);
        auto eos = std::make_shared<CodecBufferInfo>();
        eos->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
        g_boundary.audio->outputBufferQueue.Enqueue(eos);
    }
    return 0;
}
int32_t AudioDecoder::GetInputBuffer(CodecBufferInfo &, int64_t)
{
    return AVCODEC_SAMPLE_ERR_AGAIN;
}
int32_t AudioDecoder::PushInputBuffer(CodecBufferInfo &)
{
    return 0;
}
int32_t AudioDecoder::GetOutputBuffer(CodecBufferInfo &output, int64_t timeoutUs, const EosOutputCallback &onEosOutput)
{
    if (g_video.enabled) {
        const auto timeoutMs = static_cast<int32_t>(timeoutUs / MILLISECOND_US);
        const auto result = g_boundary.audio->outputBufferQueue.Dequeue(timeoutMs);
        if (result == nullptr) {
            return AVCODEC_SAMPLE_ERR_AGAIN;
        }
        if (result->attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
            output = *result;
            if (output.attr.size > 0 && onEosOutput) {
                onEosOutput(output);
            }
            output.buffer = nullptr;
            return AVCODEC_SAMPLE_ERR_END;
        }
        output = *result;
        return AVCODEC_SAMPLE_ERR_OK;
    }
    return g_boundary.natural ? AVCODEC_SAMPLE_ERR_END : AVCODEC_SAMPLE_ERR_AGAIN;
}
int32_t AudioDecoder::FreeOutputBuffer(const CodecBufferInfo &)
{
    return 0;
}
int32_t AudioDecoder::Stop()
{
    return 0;
}
int32_t AudioDecoder::Flush()
{
    return 0;
}
int32_t AudioDecoder::Release()
{
    if (g_boundary.audioReleaseSkips > 0) {
        --g_boundary.audioReleaseSkips;
        return AVCODEC_SAMPLE_ERR_OK;
    }
    return std::exchange(g_boundary.audioReleaseError, 0);
}
VideoDecoder::~VideoDecoder() = default;
int32_t VideoDecoder::Create(const std::string &, int32_t type)
{
    g_boundary.videoDecoderTypes.push_back(type);
    if (type == VIDEO_SW_DECODER && g_boundary.softwareVideoCreateFails) {
        return SOFTWARE_DECODER_CREATE_FAILURE;
    }
    return 0;
}
int32_t VideoDecoder::CreateByName(const std::string &)
{
    return 0;
}
int32_t VideoDecoder::Config(const SampleInfo &, CodecUserData *context)
{
    g_video.context = context;
    return 0;
}
int32_t VideoDecoder::Start()
{
    if (g_video.startResult != AVCODEC_SAMPLE_ERR_OK) {
        return g_video.startResult;
    }
    g_video.context->inputBufferQueue.Enqueue(std::make_shared<CodecBufferInfo>());
    return 0;
}
int32_t VideoDecoder::Stop()
{
    return 0;
}
int32_t VideoDecoder::Flush()
{
    std::lock_guard<std::mutex> lock(g_video.mutex);
    std::replace(g_video.returns.begin(), g_video.returns.end(), BufferReturn::PENDING, BufferReturn::FLUSHED);
    g_video.changed.notify_all();
    return 0;
}
int32_t VideoDecoder::Release()
{
    std::unique_lock<std::mutex> lock(g_video.mutex);
    g_video.destroying = true;
    g_video.changed.notify_all();
    g_video.changed.wait(lock, []() { return !g_video.blockDestroy; });
    std::replace(g_video.returns.begin(), g_video.returns.end(), BufferReturn::PENDING, BufferReturn::DESTROYED);
    g_video.context = nullptr;
    g_video.changed.notify_all();
    return 0;
}
int32_t VideoDecoder::GetInputBuffer(CodecBufferInfo &, int64_t)
{
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t VideoDecoder::PushInputBuffer(CodecBufferInfo &)
{
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t VideoDecoder::GetOutputBuffer(CodecBufferInfo &output, int64_t timeoutUs)
{
    const auto result = g_video.context->outputBufferQueue.Dequeue(static_cast<int32_t>(timeoutUs / MILLISECOND_US));
    if (result == nullptr) {
        return AVCODEC_SAMPLE_ERR_AGAIN;
    }
    // 格式变化通知不带帧：记下新布局并返回CHANGED，由播放线程通过GetOutputDescription读取。
    if (g_video.changeLayout && result->bufferIndex == FORMAT_NOTICE_INDEX) {
        g_video.pendingDescription = std::make_shared<OH_AVFormat>(OH_AVFormat {CHANGED_WIDTH, CHANGED_HEIGHT,
            CHANGED_STRIDE, CHANGED_SLICE_HEIGHT, AV_PIXEL_FORMAT_NV21});
        return AVCODEC_SAMPLE_ERR_CHANGED;
    }
    if (g_video.changeLayout && result->bufferIndex == STRIDE_NOTICE_INDEX) {
        g_video.pendingDescription = std::make_shared<OH_AVFormat>(
            OH_AVFormat {CHANGED_WIDTH, CHANGED_HEIGHT, 0, 0, AV_PIXEL_FORMAT_NV21});
        return AVCODEC_SAMPLE_ERR_CHANGED;
    }
    output = *result;
    return AVCODEC_SAMPLE_ERR_OK;
}
OH_AVFormat *VideoDecoder::GetOutputDescription()
{
    if (g_video.pendingDescription != nullptr) {
        auto *format = new OH_AVFormat {*g_video.pendingDescription};
        g_video.pendingDescription.reset();
        return format;
    }
    if (!g_video.changeLayout) {
        return nullptr;
    }
    return new OH_AVFormat {FRAME_DIMENSION, FRAME_DIMENSION, INITIAL_STRIDE, FRAME_DIMENSION, AV_PIXEL_FORMAT_NV12};
}
int32_t VideoDecoder::OnUserSpeedChanged(double)
{
    return 0;
}
int32_t VideoDecoder::OnThermalWarningReceived(double)
{
    return 0;
}
int32_t VideoDecoder::FreeOutputBuffer(const CodecBufferInfo &bufferInfo, bool render)
{
    std::lock_guard<std::mutex> lock(g_video.mutex);
    Require(bufferInfo.bufferIndex < g_video.returns.size(), "Return a known video output index");
    auto &ownership = g_video.returns[bufferInfo.bufferIndex];
    Require(ownership == BufferReturn::PENDING, "Return each output index once");
    if (render) {
        g_video.rendered.push_back(bufferInfo.bufferIndex);
    }
    ownership = BufferReturn::FREED;
    g_video.changed.notify_all();
    return 0;
}
int32_t VideoDecoder::FreeOutputBuffer(const CodecBufferInfo &bufferInfo, bool render, int64_t)
{
    return FreeOutputBuffer(bufferInfo, render);
}
bool CodecCapability::ValidateVideoConfiguration(const SampleInfo &info, bool)
{
    return info.codec.codecType != VIDEO_SW_DECODER || g_boundary.softwareVideoSupported;
}
bool CodecCapability::ValidateVideoFeatureConfiguration(const SampleInfo &)
{
    return true;
}
OH_AVCapability *CodecCapability::GetCapability(const std::string &, bool, int32_t, const std::string &)
{
    return nullptr;
}
namespace NativeXComponentSample {
PluginManager PluginManager::pluginManager_;
PluginManager::~PluginManager() = default;
PluginManager::PluginWindowLease::PluginWindowLease(OHNativeWindow *window, int32_t width, int32_t height,
    uint64_t generation)
    : window_(window), width_(width), height_(height), generation_(generation)
{
}
PluginManager::PluginWindowLease::~PluginWindowLease() = default;
PluginManager::PluginWindowLease &PluginManager::PluginWindowLease::operator=(PluginWindowLease &&other) noexcept
{
    if (this != &other) {
        window_ = std::exchange(other.window_, nullptr);
        width_ = std::exchange(other.width_, 0);
        height_ = std::exchange(other.height_, 0);
        generation_ = std::exchange(other.generation_, 0);
    }
    return *this;
}
PluginManager::PluginWindowLease PluginManager::AcquirePluginWindow()
{
    return PluginWindowLease(&g_videoWindow, FRAME_DIMENSION, FRAME_DIMENSION, 0);
}
}
OpenGLVideoSink::~OpenGLVideoSink() = default;
int32_t OpenGLVideoSink::Present(const VideoPresentRequest &)
{
    return 0;
}
void OpenGLVideoSink::BeginPlayback() { }
bool OpenGLVideoSink::Quiesce()
{
    return true;
}
void OpenGLVideoSink::DiscardPendingFrames() { }
OHNativeWindow *OpenGLVideoSink::PrepareForPlayback(const SampleInfo &)
{
    return nullptr;
}
void OpenGLVideoSink::Reset() { }
VulkanVideoSink::~VulkanVideoSink() = default;
int32_t VulkanVideoSink::Present(const VideoPresentRequest &)
{
    return 0;
}
void VulkanVideoSink::BeginPlayback() { }
bool VulkanVideoSink::Quiesce()
{
    return true;
}
void VulkanVideoSink::DiscardPendingFrames() { }
OHNativeWindow *VulkanVideoSink::PrepareForPlayback(const SampleInfo &)
{
    return nullptr;
}
VideoSinkDiagnostics VulkanVideoSink::GetDiagnostics() const
{
    return {};
}
void VulkanVideoSink::Reset() { }
bool BufferRenderer::Render(CodecBufferInfo &bufferInfo, const SampleInfo &, const CodecUserData &context, int64_t)
{
    std::lock_guard<std::mutex> lock(g_video.mutex);
    g_video.rendered.push_back(bufferInfo.bufferIndex);
    g_video.renderedLayouts.push_back(
        {context.width, context.height, context.widthStride, context.heightStride, context.outputPixelFormat});
    return true;
}
void BufferRenderer::Reset() { }
bool HdrMetadataHelper::IsHdrVivid(OH_AVBuffer *)
{
    return false;
}
bool HdrMetadataHelper::IsLastFlushedBufferHdrVivid(OHNativeWindow *)
{
    return false;
}
int main()
{
    TestVideoReclaimWhilePaused(true);
    TestVideoReclaimWhilePaused(false);
    TestAvcProfileDetection();
    TestAvcDecoderSelection();
    TestInitializationFailure();
    TestStopReadyAndReplay();
    TestStartFailure();
    TestReleaseThreadFailure(ReleaseFailurePath::INIT_FAILURE);
    TestReleaseThreadFailure(ReleaseFailurePath::START_FAILURE);
    TestReleaseThreadFailure(ReleaseFailurePath::STARTED);
    TestReleaseThreadFailure(ReleaseFailurePath::READY_STOP);
    TestNaturalCompletionAndCleanupFailure();
    TestNaturalCompletionWithRendererReleasePending();
    TestSeekAndTrackFailures();
    TestSeekRendererReleaseFailure(false);
    TestSeekRendererReleaseFailure(true);
    TestTrackRendererReleaseFailure(false);
    TestTrackRendererReleaseFailure(true);
    TestTrackDecoderReleaseFailure(false);
    TestTrackDecoderReleaseFailure(true);
    TestCommandStopOwnership();
    TestSeekPreviewOwnership();
    TestBackgroundQueuedStart();
    TestBackgroundReadyAndReplay();
    TestAllowedBackgroundStart();
    TestBackgroundDuringSeek(false, false);
    TestBackgroundDuringSeek(true, false);
    TestBackgroundDuringSeek(true, true);
    TestVideoStartDiagnostic();
    TestSyncVideoOutputLayoutChange();
    for (bool synchronous : {false, true}) {
        for (const CodecRunMode runMode : {BUFFER, SURFACE}) {
            TestVideoTailAfterAudioEos(synchronous, runMode, false);
            TestVideoTailAfterAudioEos(synchronous, runMode, true);
        }
        TestVideoPauseAndSeek(synchronous);
        TestSeekAfterAudioEos(synchronous, true);
        TestSeekAfterAudioEos(synchronous, false);
        TestSeekIntoAudioTail(synchronous, false);
        TestSeekIntoAudioTail(synchronous, true);
        TestVideoWaitInterrupted(synchronous, true);
        TestVideoWaitInterrupted(synchronous, false);
        TestMonotonicVideoWaitInterrupted(synchronous, true);
        TestMonotonicVideoWaitInterrupted(synchronous, false);
    }
    TestVideoCleanupProgress();
    std::cout << "Player production lifecycle integration passed" << std::endl;
}
