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

#include "SeekPreviewFrame.h"

#include <algorithm>
#include <chrono>
#include <memory>
#include <new>

#include "demuxer.h"
#include "gpu/VideoFrameConverter.h"
#include "video_decoder.h"

namespace {
constexpr int64_t INPUT_TIMEOUT_US = 50'000;
constexpr int64_t OUTPUT_POLL_US = 20'000;
constexpr auto OUTPUT_TIMEOUT = std::chrono::milliseconds(500);

bool PushSyncSample(VideoDecoder &decoder, const ElementaryVideoStream &stream, const SeekPreviewRequest &request)
{
    CodecBufferInfo input;
    if (decoder.GetInputBuffer(input, INPUT_TIMEOUT_US) != AVCODEC_SAMPLE_ERR_OK) {
        return false;
    }
    ElementaryVideoStream::Sample sample;
    if (!stream.ReadClosestSyncSample(request.fd, request.timeUs, OH_AVBuffer_GetAddr(input.buffer),
        OH_AVBuffer_GetCapacity(input.buffer), sample)) {
        return false;
    }
    input.attr = {sample.ptsUs, sample.size, 0, AVCODEC_BUFFER_FLAGS_SYNC_FRAME};
    return OH_AVBuffer_SetBufferAttr(input.buffer, &input.attr) == AV_ERR_OK &&
        decoder.PushInputBuffer(input) == AVCODEC_SAMPLE_ERR_OK;
}

bool PushEndOfStream(VideoDecoder &decoder)
{
    CodecBufferInfo input;
    if (decoder.GetInputBuffer(input, INPUT_TIMEOUT_US) != AVCODEC_SAMPLE_ERR_OK) {
        return false;
    }
    input.attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    return OH_AVBuffer_SetBufferAttr(input.buffer, &input.attr) == AV_ERR_OK &&
        decoder.PushInputBuffer(input) == AVCODEC_SAMPLE_ERR_OK;
}

bool ReadOutputLayout(VideoDecoder &decoder, CodecUserData &layout)
{
    const std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)> format(
        decoder.GetOutputDescription(), OH_AVFormat_Destroy);
    int32_t pixelFormat = 0;
    if (!format || !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_VIDEO_PIC_WIDTH, &layout.width) ||
        !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_VIDEO_PIC_HEIGHT, &layout.height) ||
        !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_VIDEO_STRIDE, &layout.widthStride) ||
        !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_VIDEO_SLICE_HEIGHT, &layout.heightStride) ||
        !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_PIXEL_FORMAT, &pixelFormat)) {
        return false;
    }
    layout.outputPixelFormat = static_cast<OH_AVPixelFormat>(pixelFormat);
    return layout.width > 0 && layout.height > 0 && layout.widthStride > 0 && layout.heightStride > 0;
}

bool CopySeekPreview(VideoDecoder &decoder, const SeekPreviewRequest &request, const SampleInfo &info,
    const CodecBufferInfo &output, SeekPreviewFrame &frame)
{
    CodecUserData layout;
    if (!ReadOutputLayout(decoder, layout)) {
        return false;
    }
    const double scale = std::min({1.0, static_cast<double>(request.width) / layout.width,
        static_cast<double>(request.height) / layout.height});
    frame.width = std::max(1, static_cast<int32_t>(layout.width * scale));
    frame.height = std::max(1, static_cast<int32_t>(layout.height * scale));
    try {
        return VideoFrameConverter::ToRgbaScaled(output, info, layout, {frame.width, frame.height}, frame.rgba);
    } catch (const std::bad_alloc &) {
        return false;
    }
}

bool ReadSeekPreview(VideoDecoder &decoder, const SeekPreviewRequest &request, const SampleInfo &info,
    SeekPreviewFrame &frame)
{
    const auto deadline = std::chrono::steady_clock::now() + OUTPUT_TIMEOUT;
    while (std::chrono::steady_clock::now() < deadline) {
        CodecBufferInfo output;
        const int32_t result = decoder.QueryOutputBuffer(output.bufferIndex, OUTPUT_POLL_US);
        if (result == AVCODEC_SAMPLE_ERR_AGAIN || result == AVCODEC_SAMPLE_ERR_CHANGED) {
            continue;
        }
        if (result != AVCODEC_SAMPLE_ERR_OK) {
            return false;
        }
        output.buffer = decoder.GetOutputBuffer(output.bufferIndex);
        const bool valid = output.buffer != nullptr && OH_AVBuffer_GetBufferAttr(output.buffer, &output.attr) ==
            AV_ERR_OK;
        const bool hasFrame = valid && output.attr.size > 0 &&
            !(output.attr.flags & AVCODEC_BUFFER_FLAGS_CODEC_DATA);
        const bool copied = hasFrame && CopySeekPreview(decoder, request, info, output, frame);
        if (decoder.FreeOutputBuffer(output) != AVCODEC_SAMPLE_ERR_OK) {
            return false;
        }
        if (hasFrame || !valid || (output.attr.flags & AVCODEC_BUFFER_FLAGS_EOS)) {
            return copied;
        }
    }
    return false;
}
} // 匿名命名空间

bool DecodeSeekPreviewFrame(const ElementaryVideoStream &stream, const SeekPreviewRequest &request,
    SeekPreviewFrame &frame)
{
    const auto &metadata = stream.GetMetadata();
    SampleInfo info;
    info.video.videoCodecMime = GetElementaryVideoMime(stream.GetCodec());
    info.video.videoWidth = metadata.width;
    info.video.videoHeight = metadata.height;
    info.video.frameRate = metadata.frameRate;
    info.codec.codecSyncMode = true;
    info.codec.codecRunMode = BUFFER;
    CodecUserData context;
    context.sampleInfo = &info;
    VideoDecoder decoder;
    if (decoder.Create(info.video.videoCodecMime, info.codec.codecType) != AVCODEC_SAMPLE_ERR_OK ||
        decoder.Config(info, &context) != AVCODEC_SAMPLE_ERR_OK || decoder.Start() != AVCODEC_SAMPLE_ERR_OK) {
        return false;
    }
    const bool decoded = PushSyncSample(decoder, stream, request) && PushEndOfStream(decoder) &&
        ReadSeekPreview(decoder, request, info, frame);
    const bool stopped = !context.isReclaimed.load() && decoder.Stop() == AVCODEC_SAMPLE_ERR_OK;
    const bool released = decoder.Release() == AVCODEC_SAMPLE_ERR_OK;
    return decoded && stopped && released;
}
