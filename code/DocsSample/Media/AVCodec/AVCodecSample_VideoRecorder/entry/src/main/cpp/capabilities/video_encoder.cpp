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

#include "video_encoder.h"

#include <memory>
#include <multimedia/player_framework/native_avcodec_videoencoder.h>
#include "av_codec_sample_log.h"
#include "codec_user_data.h"

namespace VideoRecorder {
namespace {
void OnError(OH_AVCodec *, int32_t code, void *data)
{
    CheckResult(code, "Video encoder callback");
    static_cast<CodecUserData *>(data)->Finish(OutputState::FAILED);
}

void OnOutputFormatChanged(OH_AVCodec *, OH_AVFormat *, void *) {}
void OnInput(OH_AVCodec *, uint32_t index, OH_AVBuffer *buffer, void *data)
{
    static_cast<CodecUserData *>(data)->Push(BufferPort::INPUT, {index, buffer});
}

void OnOutput(OH_AVCodec *, uint32_t index, OH_AVBuffer *buffer, void *data)
{
    static_cast<CodecUserData *>(data)->Push(BufferPort::OUTPUT, {index, buffer});
}

OH_AVCodecCallback GetVideoEncoderCallbacks()
{
    return {OnError, OnOutputFormatChanged, OnInput, OnOutput};
}
} // namespace

namespace {
using MediaFormat = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;
constexpr int64_t VIDEO_BITRATE = 4'000'000;
} // namespace

VideoEncoder::~VideoEncoder()
{
    Release();
}

bool VideoEncoder::Prepare(const VideoConfig &config, CodecUserData &data)
{
    encoder_ = OH_VideoEncoder_CreateByMime(OH_AVCODEC_MIMETYPE_VIDEO_AVC);
    const MediaFormat format(OH_AVFormat_CreateVideoFormat(OH_AVCODEC_MIMETYPE_VIDEO_AVC,
        config.width, config.height), OH_AVFormat_Destroy);
    if (encoder_ == nullptr || format == nullptr ||
        !OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_PIXEL_FORMAT, AV_PIXEL_FORMAT_NV12) ||
        !OH_AVFormat_SetDoubleValue(format.get(), OH_MD_KEY_FRAME_RATE, config.frameRate) ||
        !OH_AVFormat_SetLongValue(format.get(), OH_MD_KEY_BITRATE, VIDEO_BITRATE) ||
        (config.synchronous && !OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_ENABLE_SYNC_MODE, 1))) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG,
            "Create video encoder or format failed");
        return false;
    }
    return CheckResult(OH_VideoEncoder_Configure(encoder_, format.get()), "Configure video encoder") &&
        (!config.surface || (CheckResult(OH_VideoEncoder_GetSurface(encoder_, &window_), "Get encoder input surface") &&
        window_ != nullptr)) &&
        (config.synchronous || CheckResult(OH_VideoEncoder_RegisterCallback(encoder_, GetVideoEncoderCallbacks(),
            &data), "Register encoder callbacks")) &&
        CheckResult(OH_VideoEncoder_Prepare(encoder_), "Prepare video encoder");
}

uint64_t VideoEncoder::GetSurfaceId() const
{
    uint64_t id = 0;
    if (!CheckResult(OH_NativeWindow_GetSurfaceId(window_, &id), "Get encoder surface ID")) {
        return 0;
    }
    return id;
}

bool VideoEncoder::Start()
{
    started_ = CheckResult(OH_VideoEncoder_Start(encoder_), "Start video encoder");
    return started_;
}

bool VideoEncoder::NotifyEndOfStream() const
{
    return CheckResult(OH_VideoEncoder_NotifyEndOfStream(encoder_), "Send video input EOS");
}

CodecBuffer VideoEncoder::Query(BufferPort port, int64_t timeoutUs, CodecUserData &data) const
{
    CodecBuffer buffer;
    const bool input = port == BufferPort::INPUT;
    const auto result = input ? OH_VideoEncoder_QueryInputBuffer(encoder_, &buffer.index, timeoutUs) :
        OH_VideoEncoder_QueryOutputBuffer(encoder_, &buffer.index, timeoutUs);
    if (result == AV_ERR_TRY_AGAIN_LATER || (!input && result == AV_ERR_STREAM_CHANGED)) {
        return {};
    }
    if (CheckResult(result, input ? "Query video input buffer" : "Query video output buffer")) {
        buffer.buffer = input ? OH_VideoEncoder_GetInputBuffer(encoder_, buffer.index) :
            OH_VideoEncoder_GetOutputBuffer(encoder_, buffer.index);
    }
    if (buffer.buffer == nullptr) {
        data.Finish(OutputState::FAILED);
    }
    return buffer;
}

bool VideoEncoder::ReadInputLayout(int32_t &stride, int32_t &sliceHeight) const
{
    const MediaFormat format(OH_VideoEncoder_GetInputDescription(encoder_), OH_AVFormat_Destroy);
    return format != nullptr && OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_VIDEO_STRIDE, &stride) &&
        OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_VIDEO_SLICE_HEIGHT, &sliceHeight);
}

bool VideoEncoder::PushInput(CodecBuffer input, const OH_AVCodecBufferAttr &attr) const
{
    return CheckResult(OH_AVBuffer_SetBufferAttr(input.buffer, &attr), "Set encoder input attributes") &&
        CheckResult(OH_VideoEncoder_PushInputBuffer(encoder_, input.index), "Submit video input");
}

bool VideoEncoder::FreeOutput(uint32_t index) const
{
    return CheckResult(OH_VideoEncoder_FreeOutputBuffer(encoder_, index), "Return encoded buffer");
}

bool VideoEncoder::Release()
{
    bool released = true;
    if (encoder_ != nullptr) {
        const bool stopped = !started_ || CheckResult(OH_VideoEncoder_Stop(encoder_), "Stop video encoder");
        const bool destroyed = CheckResult(OH_VideoEncoder_Destroy(encoder_), "Destroy video encoder");
        released = stopped && destroyed;
        started_ = false;
        encoder_ = nullptr;
    }
    if (window_ != nullptr) {
        OH_NativeWindow_DestroyNativeWindow(window_);
        window_ = nullptr;
    }
    return released;
}
CodecUserData::Queue &CodecUserData::GetQueue(BufferPort port)
{
    return port == BufferPort::INPUT ? inputs_ : outputs_;
}

void CodecUserData::Push(BufferPort port, CodecBuffer buffer)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (state_ != OutputState::RUNNING) {
            return;
        }
        auto &queue = GetQueue(port);
        if (buffer.buffer == nullptr || queue.count == queue.buffers.size()) {
            OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Invalid encoder buffer callback");
            state_ = OutputState::FAILED;
        } else {
            queue.buffers[(queue.first + queue.count) % queue.buffers.size()] = buffer;
            ++queue.count;
        }
    }
    changed_.notify_all();
}

CodecBuffer CodecUserData::Take(BufferPort port, std::chrono::milliseconds timeout)
{
    std::unique_lock<std::mutex> lock(mutex_);
    auto &queue = GetQueue(port);
    changed_.wait_for(lock, timeout, [this, port] { return state_ != OutputState::RUNNING || GetQueue(port).count; });
    if (state_ != OutputState::RUNNING || queue.count == 0) {
        return {};
    }
    const CodecBuffer buffer = queue.buffers[queue.first];
    queue.first = (queue.first + 1) % queue.buffers.size();
    --queue.count;
    return buffer;
}

void CodecUserData::Finish(OutputState state)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (state_ == OutputState::RUNNING) {
            state_ = state;
        }
    }
    changed_.notify_all();
}

bool CodecUserData::WaitForEos(std::chrono::seconds timeout)
{
    std::unique_lock<std::mutex> lock(mutex_);
    if (!changed_.wait_for(lock, timeout, [this] { return state_ != OutputState::RUNNING; })) {
        state_ = OutputState::FAILED;
        lock.unlock();
        changed_.notify_all();
        return false;
    }
    return state_ == OutputState::EOS;
}

bool CodecUserData::IsRunning()
{
    std::lock_guard<std::mutex> lock(mutex_);
    return state_ == OutputState::RUNNING;
}
} // namespace VideoRecorder
