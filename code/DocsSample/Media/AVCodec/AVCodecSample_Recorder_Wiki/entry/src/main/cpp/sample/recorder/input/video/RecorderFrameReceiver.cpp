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

#include "RecorderFrameReceiver.h"

#include <chrono>
#include <memory>
#include <native_buffer/native_buffer.h>
#include "RecorderFrameCopy.h"
#include "av_codec_sample_log.h"

namespace RecorderWiki {
namespace {
constexpr int32_t RECEIVER_CAPACITY = 4;
constexpr std::chrono::milliseconds FRAME_WAIT {100};
std::mutex g_receiverMutex;
FrameReceiver *g_activeReceiver = nullptr;

bool GetLayout(int32_t format, RecorderFrames::Yuv420Layout &layout)
{
    switch (format) {
        case NATIVEBUFFER_PIXEL_FMT_YCBCR_420_SP:
            layout = RecorderFrames::Yuv420Layout::NV12;
            return true;
        case NATIVEBUFFER_PIXEL_FMT_YCRCB_420_SP:
            layout = RecorderFrames::Yuv420Layout::NV21;
            return true;
        case NATIVEBUFFER_PIXEL_FMT_YCBCR_420_P:
            layout = RecorderFrames::Yuv420Layout::I420;
            return true;
        case NATIVEBUFFER_PIXEL_FMT_YCRCB_420_P:
            layout = RecorderFrames::Yuv420Layout::YV12;
            return true;
        default:
            return false;
    }
}

bool CopyPlanes(const OH_ImageBufferData &data, OH_AVBuffer *destination, int32_t width, int32_t height,
    int32_t stride, int32_t sliceHeight)
{
    OH_NativeBuffer_Config config {};
    OH_NativeBuffer_GetConfig(data.nativeBuffer, &config);
    RecorderFrames::Yuv420Layout layout {};
    const int32_t capacity = OH_AVBuffer_GetCapacity(destination);
    if (capacity <= 0 || !GetLayout(config.format, layout)) {
        return false;
    }
    void *address = nullptr;
    OH_NativeBuffer_Planes planes {};
    if (!CheckResult(OH_NativeBuffer_MapPlanes(data.nativeBuffer, &address, &planes), "Map camera image")) {
        return false;
    }
    RecorderFrames::Plane mapped[RecorderFrames::YUV_COMPONENT_COUNT] {};
    const bool countValid = planes.planeCount <= RecorderFrames::YUV_COMPONENT_COUNT;
    if (countValid) {
        for (uint32_t index = 0; index < planes.planeCount; ++index) {
            const auto &plane = planes.planes[index];
            mapped[index] = {plane.offset, plane.rowStride, plane.columnStride};
        }
    }
    RecorderFrames::Plane y;
    RecorderFrames::Plane u;
    RecorderFrames::Plane v;
    const bool copied = countValid &&
        RecorderFrames::ResolveYuv420Planes(mapped, planes.planeCount, layout, data.bufferSize,
            width, height, y, u, v) &&
        RecorderFrames::CopyNv12(static_cast<const uint8_t *>(address), data.bufferSize, y, u, v,
            OH_AVBuffer_GetAddr(destination), static_cast<size_t>(capacity), width, height, stride, sliceHeight);
    const bool unmapped = CheckResult(OH_NativeBuffer_Unmap(data.nativeBuffer), "Unmap camera image");
    return copied && unmapped;
}
} // namespace

FrameReceiver::~FrameReceiver()
{
    {
        std::lock_guard<std::mutex> lock(g_receiverMutex);
        if (g_activeReceiver == this) {
            g_activeReceiver = nullptr;
        }
    }
    if (registered_) {
        OH_ImageReceiverNative_OffImageArrive(receiver_, OnImage);
    }
    if (receiver_ != nullptr) {
        OH_ImageReceiverNative_Release(receiver_);
    }
}

uint64_t FrameReceiver::Open(int32_t width, int32_t height)
{
    OH_ImageReceiverOptions *raw = nullptr;
    if (!CheckResult(OH_ImageReceiverOptions_Create(&raw), "Create camera receiver options")) {
        return 0;
    }
    const std::unique_ptr<OH_ImageReceiverOptions, decltype(&OH_ImageReceiverOptions_Release)>
        options(raw, OH_ImageReceiverOptions_Release);
    const Image_Size size {static_cast<uint32_t>(width), static_cast<uint32_t>(height)};
    uint64_t id = 0;
    if (!CheckResult(OH_ImageReceiverOptions_SetSize(options.get(), size), "Set camera receiver size") ||
        !CheckResult(OH_ImageReceiverOptions_SetCapacity(options.get(), RECEIVER_CAPACITY), "Set receiver capacity") ||
        !CheckResult(OH_ImageReceiverNative_Create(options.get(), &receiver_), "Create camera receiver") ||
        !CheckResult(OH_ImageReceiverNative_GetReceivingSurfaceId(receiver_, &id), "Get receiver surface")) {
        return 0;
    }
    width_ = width;
    height_ = height;
    {
        std::lock_guard<std::mutex> lock(g_receiverMutex);
        g_activeReceiver = this;
    }
    registered_ = CheckResult(OH_ImageReceiverNative_OnImageArrive(receiver_, OnImage, nullptr),
        "Subscribe to camera images");
    return registered_ ? id : 0;
}

void FrameReceiver::OnImage(OH_ImageReceiverNative *receiver, void *)
{
    // 注销前先清除登记。持锁检查可避免在途回调访问已析构的对象。
    std::lock_guard<std::mutex> lock(g_receiverMutex);
    if (g_activeReceiver != nullptr && g_activeReceiver->receiver_ == receiver) {
        g_activeReceiver->Wake();
    }
}

void FrameReceiver::Wake()
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        available_ = true;
    }
    ready_.notify_one();
}

OH_ImageNative *FrameReceiver::ReadLatest()
{
    {
        std::unique_lock<std::mutex> lock(mutex_);
        if (!ready_.wait_for(lock, FRAME_WAIT, [this] { return available_; })) {
            return nullptr;
        }
        available_ = false;
    }
    OH_ImageNative *image = nullptr;
    OH_ImageReceiverNative_ReadLatestImage(receiver_, &image);
    return image;
}

bool FrameReceiver::Copy(OH_ImageNative *image, OH_AVBuffer *buffer, int32_t stride, int32_t sliceHeight) const
{
    Image_Size size {};
    OH_ImageBufferData data {};
    return CheckResult(OH_ImageNative_GetImageSize(image, &size), "Read camera image size") &&
        size.width == static_cast<uint32_t>(width_) && size.height == static_cast<uint32_t>(height_) &&
        CheckResult(OH_ImageNative_GetBufferData(image, &data), "Read camera image buffer") &&
        data.nativeBuffer != nullptr && CopyPlanes(data, buffer, width_, height_, stride, sliceHeight);
}
} // namespace RecorderWiki
