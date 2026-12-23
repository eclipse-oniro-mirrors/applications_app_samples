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

#include <array>
#include <chrono>
#include <cstdio>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <thread>
#include <type_traits>
#include <unordered_map>
#include <unistd.h>
#include "TestCheck.h"
#include "avi_audio_timing.h"
#include "codec_capability.h"
#include "demuxer.h"
#include "video_decoder.h"

struct OH_AVFormat {
    const char *mime = nullptr;
    std::unordered_map<std::string, int32_t> integers;
    std::vector<uint8_t> codecConfig;
};
struct OH_AVSource {};
struct OH_AVDemuxer {};
struct OH_AVCodec {};

namespace {
constexpr int32_t TEST_INPUT_CAPACITY = 64;
}

struct OH_AVBuffer {
    std::array<uint8_t, TEST_INPUT_CAPACITY> storage {};
    OH_AVCodecBufferAttr attr {};
    int32_t capacity = TEST_INPUT_CAPACITY;
};

namespace {
using TestSupport::Require;

constexpr char TEST_RAW_VIDEO_MIME[] = "video/rawvideo";
constexpr char TEST_RAW_VIDEO_INPUT_PIXEL_FORMAT[] = "rawvideo_input_pix_fmt";
constexpr char TEST_COMPRESSED_VIDEO_MIME[] = "video/avc";
constexpr char TEST_MJPEG_IMAGE_MIME[] = "image/mjpeg";
constexpr char TEST_WMA_PRO_MIME[] = "audio/wmapro";
constexpr int32_t TEST_AUDIO_BLOCK_ALIGN = 1'024;
constexpr int32_t AMR_BLOCK_ALIGN = 2;
constexpr int32_t AMR_TIMESTAMP_DIVISOR = 16;
constexpr int64_t AMR_SAMPLE_DURATION_US = 20'000;
constexpr int64_t AMR_AFTER_SEEK_PTS_US = 2'000'000;
constexpr int32_t AMR_PACKET_SIZE = AMR_BLOCK_ALIGN * AMR_TIMESTAMP_DIVISOR;
constexpr uint32_t AMR_PACKET_FLAGS = AVCODEC_BUFFER_FLAGS_SYNC_FRAME | AVCODEC_BUFFER_FLAGS_CODEC_DATA;
constexpr uint32_t VIDEO_TRACK_INDEX = 0;
constexpr int32_t VIDEO_TRACK_COUNT = 1;
constexpr int32_t VIDEO_WIDTH = 128;
constexpr int32_t VIDEO_HEIGHT = 128;
// 输入格式编号由平台轨道元数据提供，输出使用公开的OH_AVPixelFormat枚举。
constexpr int32_t TEST_INPUT_NV12 = 1;
constexpr int32_t TEST_INPUT_ZERO = 0;

OH_AVFormat g_trackFormat;
std::unordered_map<std::string, int32_t> g_decoderIntegers;
std::vector<uint8_t> g_decoderCodecConfig;
bool g_rejectInputPixelFormat = false;
bool g_rejectCodecConfig = false;
bool g_unrecognizedSource = false;
bool g_rejectBufferAttributes = false;
OH_AVErrCode g_decoderStartResult = AV_ERR_OK;
std::vector<int64_t> g_outputTimeouts;
unsigned int g_pendingFormatChanges = 0;
bool g_outputIdle = false;
OH_AVBuffer g_outputBuffer;
std::optional<OH_AVCodecBufferAttr> g_containerSample;
struct ReclaimStub {
    bool checkRegistration = false;
    bool failOutputQuery = false;
    bool failRegistration = false;
    int32_t registrations = 0;
    int32_t prepares = 0;
    int32_t destroys = 0;
    OH_AVCodec *codec = nullptr;
    OH_AVCodecOnReclaim callback = nullptr;
    void *data = nullptr;
} g_reclaim;

// AVI的单条AMR-NB轨道。strh含每秒50个变长样本，strf的块对齐为2字节。movi含一个32字节的AMR帧。
constexpr uint8_t AVI_AMR_HEADER[] = {
    'R', 'I', 'F', 'F', 0x9E, 0, 0, 0, 'A', 'V', 'I', ' ',
    'L', 'I', 'S', 'T', 0x5E, 0, 0, 0, 'h', 'd', 'r', 'l',
    'L', 'I', 'S', 'T', 0x52, 0, 0, 0, 's', 't', 'r', 'l',
    's', 't', 'r', 'h', 48, 0, 0, 0,
    'a', 'u', 'd', 's', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 1, 0, 0, 0, 50, 0, 0, 0, 0, 0, 0, 0,
    1, 0, 0, 0, 32, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    's', 't', 'r', 'f', 14, 0, 0, 0,
    0x38, 0, 1, 0, 0x40, 0x1F, 0, 0, 0xF5, 0x05, 0, 0, 2, 0,
    'L', 'I', 'S', 'T', 44, 0, 0, 0, 'm', 'o', 'v', 'i',
    '0', '0', 'w', 'b', 32, 0, 0, 0,
    0x3C, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
};

// 简单档次的矩形VOL与3个I/P/I VOP头，时间分辨率为1000，帧间隔为40个时钟刻度。
constexpr uint8_t ELEMENTARY_VIDEO_BYTES[] = {
    0x00, 0x00, 0x01, 0xB0, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x20, 0x00, 0x84, 0x40,
    0xFA, 0x30, 0xA2, 0x14, 0x08, 0x30, 0x28, 0xC0,
    0x00, 0x00, 0x01, 0xB6, 0x10, 0x03, 0x5A,
    0x00, 0x00, 0x01, 0xB6, 0x50, 0xA3, 0x5A,
    0x00, 0x00, 0x01, 0xB6, 0x11, 0x43, 0x5A,
};
constexpr int32_t ELEMENTARY_WIDTH = 320;
constexpr int32_t ELEMENTARY_HEIGHT = 192;
constexpr double ELEMENTARY_FRAME_RATE = 25.0;
constexpr int64_t PICTURE_INTERVAL_US = 40'000;
constexpr int64_t PICTURE_COUNT = 3;
constexpr int64_t LAST_PICTURE_PTS_US = (PICTURE_COUNT - 1) * PICTURE_INTERVAL_US;
constexpr int64_t SEEK_TARGET_MS = 40;
constexpr int32_t UNDERSIZED_CAPACITY = 1;

void LoadTrack(SampleInfo &info, const char *mime, std::optional<int32_t> trackInputFormat)
{
    g_trackFormat = {mime, {{OH_MD_KEY_TRACK_TYPE, MEDIA_TYPE_VID},
        {OH_MD_KEY_WIDTH, VIDEO_WIDTH}, {OH_MD_KEY_HEIGHT, VIDEO_HEIGHT}}, {}};
    if (trackInputFormat.has_value()) {
        g_trackFormat.integers.emplace(TEST_RAW_VIDEO_INPUT_PIXEL_FORMAT, *trackInputFormat);
    }
    Demuxer demuxer;
    Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK, "Read the source video track");
    Require(info.video.videoCodecMime == mime, "Keep the video MIME from the source track");
}

int32_t ConfigureDecoder(const SampleInfo &info)
{
    g_decoderIntegers.clear();
    g_decoderCodecConfig.clear();
    CodecUserData context;
    VideoDecoder decoder;
    Require(decoder.Create(info.video.videoCodecMime, AUTO) == AVCODEC_SAMPLE_ERR_OK, "Create the video decoder");
    return decoder.Config(info, &context);
}

void TestAviAmrTimestamps()
{
    constexpr int64_t headerSize = sizeof(AVI_AMR_HEADER);
    constexpr uint32_t noCorrection = 1;
    const std::unique_ptr<std::FILE, decltype(&std::fclose)> file(std::tmpfile(), std::fclose);
    Require(file != nullptr && std::fwrite(AVI_AMR_HEADER, 1, sizeof(AVI_AMR_HEADER), file.get()) ==
        sizeof(AVI_AMR_HEADER) && std::fflush(file.get()) == 0, "Write the AVI audio format fixture");
    const int32_t fd = fileno(file.get());
    Require(GetAviAmrTimestampDivisor(fd, 0, headerSize, 0, AMR_BLOCK_ALIGN) == AMR_TIMESTAMP_DIVISOR,
        "Derive the timestamp divisor from the AVI sample size and block alignment");
    Require(GetAviAmrTimestampDivisor(fd, 0, headerSize - 1, 0, AMR_BLOCK_ALIGN) == noCorrection &&
        GetAviAmrTimestampDivisor(fd, 0, headerSize, 1, AMR_BLOCK_ALIGN) == noCorrection &&
        GetAviAmrTimestampDivisor(fd, 0, headerSize, 0, AMR_PACKET_SIZE) == noCorrection,
        "Keep timestamps when header data is incomplete or does not match the selected track");

    SampleInfo info;
    info.source.inputFd = fd;
    info.source.inputFileSize = headerSize;
    g_trackFormat = {OH_AVCODEC_MIMETYPE_AUDIO_AMR_NB,
        {{OH_MD_KEY_TRACK_TYPE, MEDIA_TYPE_AUD}, {OH_MD_KEY_BLOCK_ALIGN, AMR_BLOCK_ALIGN}}, {}};
    Demuxer demuxer;
    Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK && demuxer.GetAudioTrackId() == 0,
        "Read AMR audio track timing during demuxer creation");
    const int32_t trackId = demuxer.GetAudioTrackId();
    OH_AVBuffer buffer;
    OH_AVCodecBufferAttr attrs {};
    for (const int64_t pts : {int64_t { 0 }, AMR_SAMPLE_DURATION_US, AMR_AFTER_SEEK_PTS_US}) {
        g_containerSample = {pts * AMR_TIMESTAMP_DIVISOR, AMR_PACKET_SIZE, 0, AMR_PACKET_FLAGS};
        Require(demuxer.ReadSample(trackId, &buffer, attrs) == AVCODEC_SAMPLE_ERR_OK &&
            attrs.pts == pts && buffer.attr.pts == pts && attrs.size == AMR_PACKET_SIZE &&
            attrs.flags == AMR_PACKET_FLAGS, "Use matching corrected timestamps in C++ and the SDK buffer");
    }
    g_rejectBufferAttributes = true;
    Require(demuxer.ReadSample(trackId, &buffer, attrs) == AVCODEC_SAMPLE_ERR_ERROR,
        "Report a failed SDK timestamp write");
    g_rejectBufferAttributes = false;
    g_containerSample.reset();
}

void TestAviAmrWithCorrectTimestamps()
{
    const std::unique_ptr<std::FILE, decltype(&std::fclose)> file(std::tmpfile(), std::fclose);
    Require(file != nullptr && std::fwrite(AVI_AMR_HEADER, 1, sizeof(AVI_AMR_HEADER), file.get()) ==
        sizeof(AVI_AMR_HEADER) && std::fflush(file.get()) == 0, "Write the AVI audio format fixture");
    SampleInfo info;
    info.source.inputFd = fileno(file.get());
    info.source.inputFileSize = sizeof(AVI_AMR_HEADER);
    g_trackFormat = {OH_AVCODEC_MIMETYPE_AUDIO_AMR_NB,
        {{OH_MD_KEY_TRACK_TYPE, MEDIA_TYPE_AUD}, {OH_MD_KEY_BLOCK_ALIGN, AMR_BLOCK_ALIGN}}, {}};
    Demuxer demuxer;
    Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK, "Create demuxer for AMR audio with correct timestamps");
    const int32_t trackId = demuxer.GetAudioTrackId();
    OH_AVBuffer buffer;
    OH_AVCodecBufferAttr attrs {};
    g_rejectBufferAttributes = true;
    for (const int64_t pts : {int64_t { 0 }, AMR_SAMPLE_DURATION_US, AMR_AFTER_SEEK_PTS_US}) {
        g_containerSample = {pts, AMR_PACKET_SIZE, 0, AMR_PACKET_FLAGS};
        Require(demuxer.ReadSample(trackId, &buffer, attrs) == AVCODEC_SAMPLE_ERR_OK &&
            attrs.pts == pts && buffer.attr.pts == pts, "Preserve a correct SDK timestamp without writing the buffer");
    }
    g_rejectBufferAttributes = false;
    g_containerSample.reset();
}

void TestMotionJpegTrack()
{
    for (const char *mime : {OH_AVCODEC_MIMETYPE_IMAGE_JPG, TEST_MJPEG_IMAGE_MIME}) {
        g_trackFormat = {mime, {{OH_MD_KEY_TRACK_TYPE, MEDIA_TYPE_VID}}, {}};
        SampleInfo info;
        Demuxer demuxer;
        Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK && demuxer.GetVideoTrackId() == VIDEO_TRACK_INDEX,
            "Select the Motion JPEG video track");
        Require(info.video.videoCodecMime == OH_AVCODEC_MIMETYPE_VIDEO_MJPEG,
            "Use the system Motion JPEG video decoder MIME");
        Require(info.source.trackFormats.front().codecMime == mime, "Keep the original track MIME in the media info");
    }
}

void TestVideoCodecConfig()
{
    const std::vector<uint8_t> expectedConfig { 0x21, 0x36, 0x49 };
    g_trackFormat = {TEST_COMPRESSED_VIDEO_MIME, {{OH_MD_KEY_TRACK_TYPE, MEDIA_TYPE_VID}}, expectedConfig};
    SampleInfo info;
    Demuxer demuxer;
    Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK && info.video.codecConfig == expectedConfig,
        "Copy video codec configuration data from the selected track");
    Require(ConfigureDecoder(info) == AVCODEC_SAMPLE_ERR_OK && g_decoderCodecConfig == expectedConfig,
        "Forward the selected track's codec data to the video decoder");
    g_rejectCodecConfig = true;
    Require(ConfigureDecoder(info) == AVCODEC_SAMPLE_ERR_ERROR && g_decoderIntegers.empty(),
        "Do not configure the decoder after a rejected codec data setter");
    g_rejectCodecConfig = false;

    LoadTrack(info, TEST_COMPRESSED_VIDEO_MIME, std::nullopt);
    Require(info.video.codecConfig.empty() && ConfigureDecoder(info) == AVCODEC_SAMPLE_ERR_OK &&
        g_decoderCodecConfig.empty(), "Omit codec data when the selected track has none");
}

void TestAudioBlockAlign()
{
    g_trackFormat = {TEST_WMA_PRO_MIME,
        {{OH_MD_KEY_TRACK_TYPE, MEDIA_TYPE_AUD}, {OH_MD_KEY_BLOCK_ALIGN, TEST_AUDIO_BLOCK_ALIGN}}, {}};
    SampleInfo info;
    {
        Demuxer demuxer;
        Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK && info.audio.audioBlockAlign == TEST_AUDIO_BLOCK_ALIGN,
            "Read the block size from the selected audio track");
    }
    g_trackFormat.integers.erase(OH_MD_KEY_BLOCK_ALIGN);
    info.audio.trackIndex = -1;
    Demuxer demuxer;
    Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK && info.audio.audioBlockAlign == 0,
        "Clear the block size when the next audio track has no block alignment");
}

void CheckConfiguration(const SampleInfo &info, std::optional<int32_t> expectedInputFormat)
{
    Require(ConfigureDecoder(info) == AVCODEC_SAMPLE_ERR_OK, "Configure the video decoder");
    const auto input = g_decoderIntegers.find(TEST_RAW_VIDEO_INPUT_PIXEL_FORMAT);
    if (expectedInputFormat.has_value()) {
        Require(input != g_decoderIntegers.end(), "Forward the RAWVIDEO input pixel format");
        Require(input->second == *expectedInputFormat, "Keep the original RAWVIDEO input pixel format value");
    } else {
        Require(input == g_decoderIntegers.end(), "Omit the input pixel format when it does not apply");
    }
    Require(g_decoderIntegers.at(OH_MD_KEY_PIXEL_FORMAT) == info.video.pixelFormat, "Keep the requested output format");
}

void TestRawVideoMetadata(bool synchronous)
{
    SampleInfo info;
    info.codec.codecSyncMode = synchronous;
    info.video.pixelFormat = AV_PIXEL_FORMAT_NV12;
    LoadTrack(info, TEST_RAW_VIDEO_MIME, TEST_INPUT_NV12);
    CheckConfiguration(info, TEST_INPUT_NV12);
    LoadTrack(info, TEST_RAW_VIDEO_MIME, TEST_INPUT_ZERO);
    CheckConfiguration(info, TEST_INPUT_ZERO);
    LoadTrack(info, TEST_RAW_VIDEO_MIME, std::nullopt);
    CheckConfiguration(info, std::nullopt);
    LoadTrack(info, TEST_RAW_VIDEO_MIME, TEST_INPUT_NV12);
    CheckConfiguration(info, TEST_INPUT_NV12);
    LoadTrack(info, TEST_COMPRESSED_VIDEO_MIME, TEST_INPUT_NV12);
    CheckConfiguration(info, std::nullopt);
}

void TestRejectedInputPixelFormat()
{
    SampleInfo info;
    LoadTrack(info, TEST_RAW_VIDEO_MIME, TEST_INPUT_NV12);
    g_rejectInputPixelFormat = true;
    Require(ConfigureDecoder(info) == AVCODEC_SAMPLE_ERR_ERROR, "Report a rejected RAWVIDEO input pixel format");
    Require(g_decoderIntegers.empty(), "Do not call the decoder with an incomplete configuration");
}

void TestDecoderStartError()
{
    VideoDecoder decoder;
    Require(decoder.Create(TEST_COMPRESSED_VIDEO_MIME, AUTO) == AVCODEC_SAMPLE_ERR_OK,
        "Create the decoder for startup error propagation");
    g_decoderStartResult = AV_ERR_INVALID_STATE;
    Require(decoder.Start() == AV_ERR_INVALID_STATE, "Preserve the status returned by the SDK");
    g_decoderStartResult = AV_ERR_NO_MEMORY;
    Require(decoder.Start() == AV_ERR_NO_MEMORY, "Distinguish different SDK startup failures");
    g_decoderStartResult = AV_ERR_OK;
    Require(decoder.Start() == AVCODEC_SAMPLE_ERR_OK, "Successful SDK startup keeps the sample success code");
}

// 格式变化通知直接交回调用方，每次通知只查询一次，由输出线程读取新格式后重新取帧。
void TestOutputFormatChange()
{
    constexpr int64_t queryTimeoutUs = 1'000'000;
    constexpr unsigned int formatChangesBeforeOutput = 2;
    VideoDecoder decoder;
    Require(decoder.Create(TEST_COMPRESSED_VIDEO_MIME, AUTO) == AVCODEC_SAMPLE_ERR_OK, "Create sync decoder");
    CodecBufferInfo output;
    g_pendingFormatChanges = formatChangesBeforeOutput;
    g_outputTimeouts.clear();
    for (unsigned int notice = 0; notice < formatChangesBeforeOutput; ++notice) {
        Require(decoder.GetOutputBuffer(output, queryTimeoutUs) == AVCODEC_SAMPLE_ERR_CHANGED &&
            output.buffer == nullptr,
            "Report each format notice without an output frame");
    }
    Require(g_outputTimeouts.size() == formatChangesBeforeOutput &&
        std::all_of(g_outputTimeouts.begin(), g_outputTimeouts.end(),
            [queryTimeoutUs](int64_t timeout) { return timeout == queryTimeoutUs; }),
        "Each notice uses one query with the caller timeout");
    Require(decoder.GetOutputBuffer(output, queryTimeoutUs) == AVCODEC_SAMPLE_ERR_OK,
        "A frame arrives once the format notices are consumed");
    Require(output.buffer == &g_outputBuffer && g_outputTimeouts.size() == formatChangesBeforeOutput + 1,
        "Return the frame after both notices");
    g_pendingFormatChanges = 1;
    Require(decoder.GetOutputBuffer(output, 0) == AVCODEC_SAMPLE_ERR_CHANGED,
        "Forward a notice even with a zero timeout");
    g_outputIdle = true;
    g_outputTimeouts.clear();
    Require(decoder.GetOutputBuffer(output, 0) == AVCODEC_SAMPLE_ERR_AGAIN && output.buffer == nullptr,
        "An idle query returns control to the output worker");
    g_outputIdle = false;
}

void TestDecoderReclaim(bool synchronous)
{
    g_reclaim = {};
    g_reclaim.checkRegistration = true;
    CodecUserData context;
    std::atomic<bool> running {true};
    std::atomic<bool> failed {false};
    context.runningFlag = &running;
    context.playbackFailure = &failed;
    VideoDecoder decoder;
    SampleInfo info;
    info.codec.codecSyncMode = synchronous;
    Require(decoder.Create(TEST_COMPRESSED_VIDEO_MIME, AUTO) == AVCODEC_SAMPLE_ERR_OK &&
        decoder.Config(info, &context) == AVCODEC_SAMPLE_ERR_OK, "Configure the decoder with reclaim registration");
    Require(g_reclaim.callback != nullptr && g_reclaim.data == &context && g_reclaim.prepares == 1,
        "Register before Prepare with the current instance context");
    g_outputTimeouts.clear();
    g_reclaim.failOutputQuery = true;
    uint32_t index = 0;
    Require(decoder.QueryOutputBuffer(index, 0) == AVCODEC_SAMPLE_ERR_ERROR && g_outputTimeouts.size() == 1 &&
        !context.isReclaimed && running && !failed, "An SDK query error follows the ordinary error path");
    g_reclaim.callback(g_reclaim.codec, g_reclaim.data);
    g_reclaim.callback(g_reclaim.codec, g_reclaim.data);
    Require(context.isReclaimed && !running && failed && context.hasError, "The callback stops decoder workers");
    Require(g_reclaim.destroys == 0, "Reclaim callback only signals the application");
    Require(decoder.Release() == AVCODEC_SAMPLE_ERR_OK && decoder.Release() == AVCODEC_SAMPLE_ERR_OK &&
        g_reclaim.destroys == 1, "Destroy is dispatched once by the caller");
    g_reclaim = {};
}

void TestReclaimRegistrationFailure()
{
    g_reclaim = {};
    g_reclaim.checkRegistration = true;
    g_reclaim.failRegistration = true;
    CodecUserData context;
    VideoDecoder decoder;
    const SampleInfo info;
    Require(decoder.Create(TEST_COMPRESSED_VIDEO_MIME, AUTO) == AVCODEC_SAMPLE_ERR_OK &&
        decoder.Config(info, &context) == AV_ERR_INVALID_STATE, "Surface registration failure to the caller");
    Require(g_reclaim.prepares == 0, "Registration failure must not prepare the instance");
    Require(decoder.Release() == AVCODEC_SAMPLE_ERR_OK && g_reclaim.destroys == 1,
        "Clean up after registration failure");
    g_reclaim = {};
}

void CheckElementarySample(Demuxer &demuxer, OH_AVBuffer &buffer, int64_t pts, uint32_t flags)
{
    OH_AVCodecBufferAttr attr {};
    Require(demuxer.ReadSample(demuxer.GetVideoTrackId(), &buffer, attr) == AVCODEC_SAMPLE_ERR_OK,
        "Read elementary video data through Demuxer");
    Require(attr.pts == pts && attr.flags == flags, "Match the sample timestamp and flags");
    Require(buffer.attr.pts == attr.pts && buffer.attr.size == attr.size && buffer.attr.offset == 0 &&
        buffer.attr.flags == flags, "Write the sample metadata to the SDK buffer");
    if (flags == AVCODEC_BUFFER_FLAGS_EOS) {
        Require(attr.size == 0, "Use an empty buffer to signal EOS");
    } else {
        Require(attr.size > 0, "Expose the complete elementary sample size");
    }
}

void TestElementaryFallback()
{
    std::unique_ptr<std::FILE, decltype(&std::fclose)> file(std::tmpfile(), std::fclose);
    Require(file != nullptr, "Open a temporary file without an extension");
    const size_t byteCount = sizeof(ELEMENTARY_VIDEO_BYTES);
    Require(std::fwrite(ELEMENTARY_VIDEO_BYTES, 1, byteCount, file.get()) == byteCount &&
        std::fflush(file.get()) == 0, "Write elementary video headers and samples");
    SampleInfo info;
    info.source.inputFd = fileno(file.get());
    info.source.inputFileSize = static_cast<int64_t>(byteCount);
    Demuxer demuxer;
    g_unrecognizedSource = true;
    Require(demuxer.Create(info) == AVCODEC_SAMPLE_ERR_OK, "Fall back when the system source rejects the file");
    g_unrecognizedSource = false;
    Require(info.source.trackCount == VIDEO_TRACK_COUNT && info.source.trackFormats.size() == VIDEO_TRACK_COUNT &&
        demuxer.GetAudioTrackId() < 0, "Report exactly one video track for the elementary stream");
    Require(info.video.videoCodecMime == OH_AVCODEC_MIMETYPE_VIDEO_MPEG4_PART2 &&
        info.video.videoWidth == ELEMENTARY_WIDTH && info.video.videoHeight == ELEMENTARY_HEIGHT &&
        info.video.frameRate == ELEMENTARY_FRAME_RATE && info.source.durationUs == PICTURE_COUNT * PICTURE_INTERVAL_US,
        "Publish the video metadata parsed from the input");
    OH_AVBuffer buffer;
    OH_AVCodecBufferAttr attr {};
    buffer.capacity = UNDERSIZED_CAPACITY;
    Require(demuxer.ReadSample(demuxer.GetVideoTrackId(), &buffer, attr) == AVCODEC_SAMPLE_ERR_ERROR,
        "Reject a sample larger than the SDK buffer");
    buffer.capacity = TEST_INPUT_CAPACITY;
    g_rejectBufferAttributes = true;
    Require(demuxer.ReadSample(demuxer.GetVideoTrackId(), &buffer, attr) == AVCODEC_SAMPLE_ERR_ERROR,
        "Propagate failure to write buffer attributes");
    g_rejectBufferAttributes = false;
    CheckElementarySample(demuxer, buffer, 0, AVCODEC_BUFFER_FLAGS_SYNC_FRAME);
    CheckElementarySample(demuxer, buffer, PICTURE_INTERVAL_US, AVCODEC_BUFFER_FLAGS_NONE);
    Require(demuxer.Seek(SEEK_TARGET_MS, SEEK_MODE_NEXT_SYNC) == AVCODEC_SAMPLE_ERR_OK, "Seek to the next sync sample");
    CheckElementarySample(demuxer, buffer, LAST_PICTURE_PTS_US, AVCODEC_BUFFER_FLAGS_SYNC_FRAME);
    CheckElementarySample(demuxer, buffer, 0, AVCODEC_BUFFER_FLAGS_EOS);
    Require(demuxer.Seek(0) == AVCODEC_SAMPLE_ERR_OK, "Return to the start after EOS");
    CheckElementarySample(demuxer, buffer, 0, AVCODEC_BUFFER_FLAGS_SYNC_FRAME);
    Require(demuxer.Release() == AVCODEC_SAMPLE_ERR_OK && std::fseek(file.get(), 0, SEEK_SET) == 0,
        "Release demuxing state while leaving the caller's descriptor open");
}
}

const char *OH_AVCODEC_MIMETYPE_VIDEO_AVC = "video/avc";
const char *OH_AVCODEC_MIMETYPE_VIDEO_HEVC = "video/hevc";
const char *OH_AVCODEC_MIMETYPE_VIDEO_VVC = "video/vvc";
const char *OH_AVCODEC_MIMETYPE_VIDEO_MPEG2 = "video/mpeg2";
const char *OH_AVCODEC_MIMETYPE_VIDEO_MPEG4_PART2 = "video/mp4v-es";
const char *OH_AVCODEC_MIMETYPE_AUDIO_AMR_NB = "audio/3gpp";
const char *OH_MD_KEY_TRACK_COUNT = "track_count";
const char *OH_MD_KEY_TRACK_TYPE = "track_type";
const char *OH_MD_KEY_CODEC_MIME = "codec_mime";
const char *OH_MD_KEY_DURATION = "duration";
const char *OH_MD_KEY_BITRATE = "bitrate";
const char *OH_MD_KEY_WIDTH = "width";
const char *OH_MD_KEY_VIDEO_PIC_WIDTH = "picture_width";
const char *OH_MD_KEY_VIDEO_PIC_HEIGHT = "picture_height";
const char *OH_MD_KEY_VIDEO_STRIDE = "stride";
const char *OH_MD_KEY_VIDEO_SLICE_HEIGHT = "slice_height";
const char *OH_MD_KEY_HEIGHT = "height";
const char *OH_MD_KEY_FRAME_RATE = "frame_rate";
const char *OH_MD_KEY_ROTATION = "rotation_angle";
const char *OH_MD_KEY_PIXEL_FORMAT = "pixel_format";
const char *OH_MD_KEY_TRACK_REFERENCE_TYPE = "track_reference_type";
const char *OH_MD_KEY_REFERENCE_TRACK_IDS = "reference_track_ids";
const char *OH_MD_KEY_AUD_SAMPLE_RATE = "sample_rate";
const char *OH_MD_KEY_AUD_CHANNEL_COUNT = "channel_count";
const char *OH_MD_KEY_COLOR_PRIMARIES = "color_primaries";
const char *OH_MD_KEY_TRANSFER_CHARACTERISTICS = "transfer_characteristics";
const char *OH_MD_KEY_MATRIX_COEFFICIENTS = "matrix_coefficients";
const char *OH_MD_KEY_RANGE_FLAG = "range_flag";
const char *OH_MD_KEY_VIDEO_IS_HDR_VIVID = "video_is_hdr_vivid";
const char *OH_MD_KEY_PROFILE = "profile";
const char *OH_MD_KEY_AUDIO_SAMPLE_FORMAT = "audio_sample_format";
const char *OH_MD_KEY_CHANNEL_LAYOUT = "channel_layout";
const char *OH_MD_KEY_AAC_IS_ADTS = "aac_is_adts";
const char *OH_MD_KEY_CODEC_CONFIG = "codec_config";
const char *OH_MD_KEY_BLOCK_ALIGN = "audio_block_align";
const char *OH_AVCODEC_MIMETYPE_IMAGE_JPG = "image/jpeg";
const char *OH_AVCODEC_MIMETYPE_VIDEO_MJPEG = "video/mjpeg";
const char *OH_MD_KEY_VIDEO_DECODER_BLANK_FRAME_ON_SHUTDOWN = "video_decoder_blank_frame_on_shutdown";
const char *OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY = "video_enable_low_latency";
const char *OH_MD_KEY_VIDEO_DECODER_OUTPUT_IN_DECODING_ORDER = "output_in_decoding_order";
const char *OH_MD_KEY_VIDEO_DECODER_OUTPUT_COLOR_SPACE = "video_decoder_output_color_space";
const char *OH_MD_KEY_ENABLE_SYNC_MODE = "enable_sync_mode";

namespace CodecCapability {
bool ValidateVideoConfiguration(const SampleInfo &, bool)
{
    return true;
}

bool ValidateVideoFeatureConfiguration(const SampleInfo &)
{
    return true;
}
}

extern "C" OH_AVFormat *FakeVideoEncoderGetInputDescription(OH_AVCodec *)
    __asm__("OH_VideoEncoder_GetInputDescription");
static_assert(std::is_same_v<decltype(&FakeVideoEncoderGetInputDescription),
    decltype(&OH_VideoEncoder_GetInputDescription)>);
OH_AVFormat *FakeVideoEncoderGetInputDescription(OH_AVCodec *)
{
    return nullptr;
}

extern "C" OH_AVSource *FakeAVSourceCreateWithFD(int32_t, int64_t, int64_t) __asm__("OH_AVSource_CreateWithFD");
static_assert(std::is_same_v<decltype(&FakeAVSourceCreateWithFD), decltype(&OH_AVSource_CreateWithFD)>);
OH_AVSource *FakeAVSourceCreateWithFD(int32_t, int64_t, int64_t)
{
    return g_unrecognizedSource ? nullptr : new OH_AVSource;
}

extern "C" OH_AVSource *FakeAVSourceCreateWithURI(char *) __asm__("OH_AVSource_CreateWithURI");
static_assert(std::is_same_v<decltype(&FakeAVSourceCreateWithURI), decltype(&OH_AVSource_CreateWithURI)>);
OH_AVSource *FakeAVSourceCreateWithURI(char *)
{
    return nullptr;
}

extern "C" OH_AVSource *FakeAVSourceCreateWithDataSource(OH_AVDataSource *) __asm__("OH_AVSource_CreateWithDataSource");
static_assert(std::is_same_v<decltype(&FakeAVSourceCreateWithDataSource), decltype(&OH_AVSource_CreateWithDataSource)>);
OH_AVSource *FakeAVSourceCreateWithDataSource(OH_AVDataSource *)
{
    return nullptr;
}

extern "C" OH_AVErrCode FakeAVSourceDestroy(OH_AVSource *source) __asm__("OH_AVSource_Destroy");
static_assert(std::is_same_v<decltype(&FakeAVSourceDestroy), decltype(&OH_AVSource_Destroy)>);
OH_AVErrCode FakeAVSourceDestroy(OH_AVSource *source)
{
    delete source;
    return AV_ERR_OK;
}

extern "C" OH_AVDemuxer *FakeAVDemuxerCreateWithSource(OH_AVSource *) __asm__("OH_AVDemuxer_CreateWithSource");
static_assert(std::is_same_v<decltype(&FakeAVDemuxerCreateWithSource), decltype(&OH_AVDemuxer_CreateWithSource)>);
OH_AVDemuxer *FakeAVDemuxerCreateWithSource(OH_AVSource *)
{
    return new OH_AVDemuxer;
}

extern "C" OH_AVErrCode FakeAVDemuxerDestroy(OH_AVDemuxer *demuxer) __asm__("OH_AVDemuxer_Destroy");
static_assert(std::is_same_v<decltype(&FakeAVDemuxerDestroy), decltype(&OH_AVDemuxer_Destroy)>);
OH_AVErrCode FakeAVDemuxerDestroy(OH_AVDemuxer *demuxer)
{
    delete demuxer;
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeAVDemuxerSelectTrackByID(OH_AVDemuxer *, uint32_t index)
    __asm__("OH_AVDemuxer_SelectTrackByID");
static_assert(std::is_same_v<decltype(&FakeAVDemuxerSelectTrackByID), decltype(&OH_AVDemuxer_SelectTrackByID)>);
OH_AVErrCode FakeAVDemuxerSelectTrackByID(OH_AVDemuxer *, uint32_t index)
{
    Require(index == VIDEO_TRACK_INDEX, "The selected track is the video track");
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeAVDemuxerSetDrmCallback(OH_AVDemuxer *, Demuxer_MediaKeySystemInfoCallback)
    __asm__("OH_AVDemuxer_SetDemuxerMediaKeySystemInfoCallback");
static_assert(std::is_same_v<decltype(&FakeAVDemuxerSetDrmCallback),
    decltype(&OH_AVDemuxer_SetDemuxerMediaKeySystemInfoCallback)>);
OH_AVErrCode FakeAVDemuxerSetDrmCallback(OH_AVDemuxer *, Demuxer_MediaKeySystemInfoCallback)
{
    return AV_ERR_OK;
}

extern "C" OH_AVFormat *FakeAVSourceGetSourceFormat(OH_AVSource *) __asm__("OH_AVSource_GetSourceFormat");
static_assert(std::is_same_v<decltype(&FakeAVSourceGetSourceFormat), decltype(&OH_AVSource_GetSourceFormat)>);
OH_AVFormat *FakeAVSourceGetSourceFormat(OH_AVSource *)
{
    auto format = std::make_unique<OH_AVFormat>();
    format->integers[OH_MD_KEY_TRACK_COUNT] = VIDEO_TRACK_COUNT;
    return format.release();
}

extern "C" OH_AVFormat *FakeAVSourceGetTrackFormat(OH_AVSource *, uint32_t index) __asm__("OH_AVSource_GetTrackFormat");
static_assert(std::is_same_v<decltype(&FakeAVSourceGetTrackFormat), decltype(&OH_AVSource_GetTrackFormat)>);
OH_AVFormat *FakeAVSourceGetTrackFormat(OH_AVSource *, uint32_t index)
{
    Require(index == VIDEO_TRACK_INDEX, "The source returns the requested video track");
    return new OH_AVFormat(g_trackFormat);
}

extern "C" OH_AVFormat *FakeAVSourceGetCustomMetadataFormat(OH_AVSource *)
    __asm__("OH_AVSource_GetCustomMetadataFormat");
static_assert(std::is_same_v<decltype(&FakeAVSourceGetCustomMetadataFormat),
    decltype(&OH_AVSource_GetCustomMetadataFormat)>);
OH_AVFormat *FakeAVSourceGetCustomMetadataFormat(OH_AVSource *)
{
    return nullptr;
}

extern "C" OH_AVFormat *FakeAVFormatCreate() __asm__("OH_AVFormat_Create");
static_assert(std::is_same_v<decltype(&FakeAVFormatCreate), decltype(&OH_AVFormat_Create)>);
OH_AVFormat *FakeAVFormatCreate()
{
    return new OH_AVFormat;
}

extern "C" void FakeAVFormatDestroy(OH_AVFormat *format) __asm__("OH_AVFormat_Destroy");
static_assert(std::is_same_v<decltype(&FakeAVFormatDestroy), decltype(&OH_AVFormat_Destroy)>);
void FakeAVFormatDestroy(OH_AVFormat *format)
{
    delete format;
}

extern "C" bool FakeAVFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
    __asm__("OH_AVFormat_GetIntValue");
static_assert(std::is_same_v<decltype(&FakeAVFormatGetIntValue), decltype(&OH_AVFormat_GetIntValue)>);
bool FakeAVFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
{
    const auto entry = format->integers.find(key);
    if (entry == format->integers.end()) {
        return false;
    }
    *value = entry->second;
    return true;
}

extern "C" bool FakeAVFormatGetLongValue(OH_AVFormat *, const char *, int64_t *) __asm__("OH_AVFormat_GetLongValue");
static_assert(std::is_same_v<decltype(&FakeAVFormatGetLongValue), decltype(&OH_AVFormat_GetLongValue)>);
bool FakeAVFormatGetLongValue(OH_AVFormat *, const char *, int64_t *)
{
    return false;
}

extern "C" bool FakeAVFormatGetDoubleValue(OH_AVFormat *, const char *, double *) __asm__("OH_AVFormat_GetDoubleValue");
static_assert(std::is_same_v<decltype(&FakeAVFormatGetDoubleValue), decltype(&OH_AVFormat_GetDoubleValue)>);
bool FakeAVFormatGetDoubleValue(OH_AVFormat *, const char *, double *)
{
    return false;
}

extern "C" bool FakeAVFormatGetStringValue(OH_AVFormat *format, const char *key, const char **value)
    __asm__("OH_AVFormat_GetStringValue");
static_assert(std::is_same_v<decltype(&FakeAVFormatGetStringValue), decltype(&OH_AVFormat_GetStringValue)>);
bool FakeAVFormatGetStringValue(OH_AVFormat *format, const char *key, const char **value)
{
    if (format->mime == nullptr || std::string_view(key) != OH_MD_KEY_CODEC_MIME) {
        return false;
    }
    *value = format->mime;
    return true;
}

extern "C" bool FakeAVFormatGetBuffer(OH_AVFormat *, const char *, uint8_t **, size_t *)
    __asm__("OH_AVFormat_GetBuffer");
static_assert(std::is_same_v<decltype(&FakeAVFormatGetBuffer), decltype(&OH_AVFormat_GetBuffer)>);
bool FakeAVFormatGetBuffer(OH_AVFormat *format, const char *key, uint8_t **data, size_t *size)
{
    if (std::string_view(key) != OH_MD_KEY_CODEC_CONFIG || format->codecConfig.empty()) {
        return false;
    }
    *data = format->codecConfig.data();
    *size = format->codecConfig.size();
    return true;
}

extern "C" bool FakeAVFormatGetIntBuffer(OH_AVFormat *, const char *, int32_t **, size_t *)
    __asm__("OH_AVFormat_GetIntBuffer");
static_assert(std::is_same_v<decltype(&FakeAVFormatGetIntBuffer), decltype(&OH_AVFormat_GetIntBuffer)>);
bool FakeAVFormatGetIntBuffer(OH_AVFormat *, const char *, int32_t **, size_t *)
{
    return false;
}

extern "C" const char *FakeAVFormatDumpInfo(OH_AVFormat *) __asm__("OH_AVFormat_DumpInfo");
static_assert(std::is_same_v<decltype(&FakeAVFormatDumpInfo), decltype(&OH_AVFormat_DumpInfo)>);
const char *FakeAVFormatDumpInfo(OH_AVFormat *)
{
    return nullptr;
}

extern "C" uint8_t *FakeAVBufferGetAddr(OH_AVBuffer *) __asm__("OH_AVBuffer_GetAddr");
static_assert(std::is_same_v<decltype(&FakeAVBufferGetAddr), decltype(&OH_AVBuffer_GetAddr)>);
uint8_t *FakeAVBufferGetAddr(OH_AVBuffer *buffer)
{
    return buffer->storage.data();
}

extern "C" int32_t FakeAVBufferGetCapacity(OH_AVBuffer *) __asm__("OH_AVBuffer_GetCapacity");
static_assert(std::is_same_v<decltype(&FakeAVBufferGetCapacity), decltype(&OH_AVBuffer_GetCapacity)>);
int32_t FakeAVBufferGetCapacity(OH_AVBuffer *buffer)
{
    return buffer->capacity;
}

extern "C" OH_AVErrCode FakeAVBufferSetBufferAttr(OH_AVBuffer *, const OH_AVCodecBufferAttr *)
    __asm__("OH_AVBuffer_SetBufferAttr");
static_assert(std::is_same_v<decltype(&FakeAVBufferSetBufferAttr), decltype(&OH_AVBuffer_SetBufferAttr)>);
OH_AVErrCode FakeAVBufferSetBufferAttr(OH_AVBuffer *buffer, const OH_AVCodecBufferAttr *attr)
{
    if (g_rejectBufferAttributes) {
        return AV_ERR_INVALID_VAL;
    }
    buffer->attr = *attr;
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeAVBufferGetBufferAttr(OH_AVBuffer *, OH_AVCodecBufferAttr *)
    __asm__("OH_AVBuffer_GetBufferAttr");
static_assert(std::is_same_v<decltype(&FakeAVBufferGetBufferAttr), decltype(&OH_AVBuffer_GetBufferAttr)>);
OH_AVErrCode FakeAVBufferGetBufferAttr(OH_AVBuffer *buffer, OH_AVCodecBufferAttr *attr)
{
    *attr = buffer->attr;
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeAVDemuxerReadSampleBuffer(OH_AVDemuxer *, uint32_t, OH_AVBuffer *)
    __asm__("OH_AVDemuxer_ReadSampleBuffer");
static_assert(std::is_same_v<decltype(&FakeAVDemuxerReadSampleBuffer), decltype(&OH_AVDemuxer_ReadSampleBuffer)>);
OH_AVErrCode FakeAVDemuxerReadSampleBuffer(OH_AVDemuxer *, uint32_t, OH_AVBuffer *buffer)
{
    if (!g_containerSample.has_value()) {
        return AV_ERR_INVALID_VAL;
    }
    buffer->attr = *g_containerSample;
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeAVDemuxerSeekToTime(OH_AVDemuxer *, int64_t, OH_AVSeekMode)
    __asm__("OH_AVDemuxer_SeekToTime");
static_assert(std::is_same_v<decltype(&FakeAVDemuxerSeekToTime), decltype(&OH_AVDemuxer_SeekToTime)>);
OH_AVErrCode FakeAVDemuxerSeekToTime(OH_AVDemuxer *, int64_t, OH_AVSeekMode)
{
    return AV_ERR_INVALID_VAL;
}

extern "C" bool FakeAVFormatSetDoubleValue(OH_AVFormat *, const char *, double) __asm__("OH_AVFormat_SetDoubleValue");
static_assert(std::is_same_v<decltype(&FakeAVFormatSetDoubleValue), decltype(&OH_AVFormat_SetDoubleValue)>);
bool FakeAVFormatSetDoubleValue(OH_AVFormat *, const char *, double)
{
    return true;
}

extern "C" bool FakeAVFormatSetIntValue(OH_AVFormat *format, const char *key, int32_t value)
    __asm__("OH_AVFormat_SetIntValue");
static_assert(std::is_same_v<decltype(&FakeAVFormatSetIntValue), decltype(&OH_AVFormat_SetIntValue)>);
bool FakeAVFormatSetIntValue(OH_AVFormat *format, const char *key, int32_t value)
{
    if (g_rejectInputPixelFormat && std::string_view(key) == TEST_RAW_VIDEO_INPUT_PIXEL_FORMAT) {
        return false;
    }
    format->integers[key] = value;
    return true;
}

extern "C" bool FakeAVFormatSetBuffer(OH_AVFormat *, const char *, const uint8_t *, size_t)
    __asm__("OH_AVFormat_SetBuffer");
static_assert(std::is_same_v<decltype(&FakeAVFormatSetBuffer), decltype(&OH_AVFormat_SetBuffer)>);
bool FakeAVFormatSetBuffer(OH_AVFormat *format, const char *key, const uint8_t *data, size_t size)
{
    if (std::string_view(key) != OH_MD_KEY_CODEC_CONFIG || g_rejectCodecConfig) {
        return false;
    }
    format->codecConfig.assign(data, data + size);
    return true;
}

extern "C" OH_AVCapability *FakeAVCodecGetCapabilityByCategory(const char *, bool, OH_AVCodecCategory)
    __asm__("OH_AVCodec_GetCapabilityByCategory");
static_assert(std::is_same_v<decltype(&FakeAVCodecGetCapabilityByCategory),
    decltype(&OH_AVCodec_GetCapabilityByCategory)>);
OH_AVCapability *FakeAVCodecGetCapabilityByCategory(const char *, bool, OH_AVCodecCategory)
{
    return nullptr;
}

extern "C" const char *FakeAVCapabilityGetName(OH_AVCapability *) __asm__("OH_AVCapability_GetName");
static_assert(std::is_same_v<decltype(&FakeAVCapabilityGetName), decltype(&OH_AVCapability_GetName)>);
const char *FakeAVCapabilityGetName(OH_AVCapability *)
{
    return nullptr;
}

extern "C" OH_AVCodec *FakeVideoDecoderCreateByMime(const char *) __asm__("OH_VideoDecoder_CreateByMime");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderCreateByMime), decltype(&OH_VideoDecoder_CreateByMime)>);
OH_AVCodec *FakeVideoDecoderCreateByMime(const char *)
{
    return new OH_AVCodec;
}

extern "C" OH_AVCodec *FakeVideoDecoderCreateByName(const char *) __asm__("OH_VideoDecoder_CreateByName");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderCreateByName), decltype(&OH_VideoDecoder_CreateByName)>);
OH_AVCodec *FakeVideoDecoderCreateByName(const char *)
{
    return nullptr;
}

extern "C" OH_AVErrCode FakeVideoDecoderDestroy(OH_AVCodec *codec) __asm__("OH_VideoDecoder_Destroy");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderDestroy), decltype(&OH_VideoDecoder_Destroy)>);
OH_AVErrCode FakeVideoDecoderDestroy(OH_AVCodec *codec)
{
    ++g_reclaim.destroys;
    delete codec;
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeVideoDecoderConfigure(OH_AVCodec *, OH_AVFormat *format)
    __asm__("OH_VideoDecoder_Configure");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderConfigure), decltype(&OH_VideoDecoder_Configure)>);
OH_AVErrCode FakeVideoDecoderConfigure(OH_AVCodec *, OH_AVFormat *format)
{
    g_decoderIntegers = format->integers;
    g_decoderCodecConfig = format->codecConfig;
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeVideoDecoderSetSurface(OH_AVCodec *, OHNativeWindow *)
    __asm__("OH_VideoDecoder_SetSurface");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderSetSurface), decltype(&OH_VideoDecoder_SetSurface)>);
OH_AVErrCode FakeVideoDecoderSetSurface(OH_AVCodec *, OHNativeWindow *)
{
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeVideoDecoderRegisterCallback(OH_AVCodec *, OH_AVCodecCallback, void *)
    __asm__("OH_VideoDecoder_RegisterCallback");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderRegisterCallback), decltype(&OH_VideoDecoder_RegisterCallback)>);
OH_AVErrCode FakeVideoDecoderRegisterCallback(OH_AVCodec *, OH_AVCodecCallback, void *)
{
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeVideoDecoderPrepare(OH_AVCodec *) __asm__("OH_VideoDecoder_Prepare");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderPrepare), decltype(&OH_VideoDecoder_Prepare)>);
OH_AVErrCode FakeVideoDecoderPrepare(OH_AVCodec *)
{
    if (g_reclaim.checkRegistration) {
        Require(g_reclaim.registrations == 1, "Resource reclaim is registered exactly once before Prepare");
        ++g_reclaim.prepares;
    }
    return AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeVideoDecoderRegisterReclaim(OH_AVCodec *, OH_AVCodecOnReclaim, void *)
    __asm__("OH_VideoDecoder_RegisterReclaimCallback");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderRegisterReclaim),
    decltype(&OH_VideoDecoder_RegisterReclaimCallback)>);
OH_AVErrCode FakeVideoDecoderRegisterReclaim(OH_AVCodec *codec, OH_AVCodecOnReclaim callback, void *data)
{
    ++g_reclaim.registrations;
    g_reclaim.codec = codec;
    g_reclaim.callback = callback;
    g_reclaim.data = data;
    return g_reclaim.failRegistration ? AV_ERR_INVALID_STATE : AV_ERR_OK;
}

extern "C" OH_AVErrCode FakeVideoDecoderStart(OH_AVCodec *) __asm__("OH_VideoDecoder_Start");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderStart), decltype(&OH_VideoDecoder_Start)>);
OH_AVErrCode FakeVideoDecoderStart(OH_AVCodec *)
{
    return g_decoderStartResult;
}

extern "C" OH_AVErrCode FakeVideoDecoderQueryOutputBuffer(OH_AVCodec *, uint32_t *, int64_t)
    __asm__("OH_VideoDecoder_QueryOutputBuffer");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderQueryOutputBuffer),
    decltype(&OH_VideoDecoder_QueryOutputBuffer)>);
OH_AVErrCode FakeVideoDecoderQueryOutputBuffer(OH_AVCodec *, uint32_t *index, int64_t timeoutUs)
{
    g_outputTimeouts.push_back(timeoutUs);
    if (g_reclaim.failOutputQuery) {
        return AV_ERR_INVALID_STATE;
    }
    if (g_outputIdle) {
        return AV_ERR_TRY_AGAIN_LATER;
    }
    if (g_pendingFormatChanges > 0) {
        --g_pendingFormatChanges;
        std::this_thread::sleep_for(std::chrono::milliseconds(1));
        return AV_ERR_STREAM_CHANGED;
    }
    *index = VIDEO_TRACK_INDEX;
    return AV_ERR_OK;
}

extern "C" OH_AVBuffer *FakeVideoDecoderGetOutputBuffer(OH_AVCodec *, uint32_t)
    __asm__("OH_VideoDecoder_GetOutputBuffer");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderGetOutputBuffer), decltype(&OH_VideoDecoder_GetOutputBuffer)>);
OH_AVBuffer *FakeVideoDecoderGetOutputBuffer(OH_AVCodec *, uint32_t)
{
    return &g_outputBuffer;
}

extern "C" OH_AVFormat *FakeVideoDecoderGetOutputDescription(OH_AVCodec *)
    __asm__("OH_VideoDecoder_GetOutputDescription");
static_assert(std::is_same_v<decltype(&FakeVideoDecoderGetOutputDescription),
    decltype(&OH_VideoDecoder_GetOutputDescription)>);
OH_AVFormat *FakeVideoDecoderGetOutputDescription(OH_AVCodec *)
{
    auto *format = new OH_AVFormat;
    format->integers[OH_MD_KEY_VIDEO_PIC_WIDTH] = VIDEO_WIDTH;
    format->integers[OH_MD_KEY_VIDEO_PIC_HEIGHT] = VIDEO_HEIGHT;
    return format;
}

extern "C" int FakeLogPrint(LogType, LogLevel, unsigned int, const char *, const char *, ...) __asm__("OH_LOG_Print");
static_assert(std::is_same_v<decltype(&FakeLogPrint), decltype(&OH_LOG_Print)>);
int FakeLogPrint(LogType, LogLevel, unsigned int, const char *, const char *, ...)
{
    return 0;
}

int main()
{
    TestAviAmrTimestamps();
    TestAviAmrWithCorrectTimestamps();
    TestMotionJpegTrack();
    TestVideoCodecConfig();
    TestAudioBlockAlign();
    TestRawVideoMetadata(false);
    TestRawVideoMetadata(true);
    TestRejectedInputPixelFormat();
    TestDecoderStartError();
    TestOutputFormatChange();
    TestDecoderReclaim(true);
    TestDecoderReclaim(false);
    TestReclaimRegistrationFailure();
    TestElementaryFallback();
    std::cout << "Video track metadata and elementary playback fallback passed" << std::endl;
    return EXIT_SUCCESS;
}
