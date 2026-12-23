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

#include <algorithm>
#include <chrono>
#include <cstddef>
#include <memory>
#include <utility>
#include <native_buffer/native_buffer.h>
#include "av_codec_sample_log.h"

namespace {
namespace RecorderFrames {
constexpr int32_t CHROMA_SUBSAMPLING = 2;
constexpr uint32_t CHROMA_COMPONENTS = 2;
constexpr uint32_t SEMIPLANAR_PLANE_COUNT = 2;
constexpr uint32_t YUV_COMPONENT_COUNT = 3;
constexpr int32_t MAX_BUFFER_DIMENSION = 8192;
constexpr uint8_t LIMITED_RANGE_BLACK = 16;
constexpr uint8_t NEUTRAL_CHROMA = 128;

struct Plane {
    uint64_t offset = 0;
    uint32_t rowStride = 0;
    uint32_t pixelStride = 0;
};

enum class Yuv420Layout { NV12, NV21, I420, YV12 };

inline bool Contains(size_t bytes, const Plane &plane, int32_t columns, int32_t rows)
{
    if (columns <= 0 || rows <= 0 || plane.pixelStride == 0 ||
        plane.rowStride < static_cast<uint64_t>(columns - 1) * plane.pixelStride + 1) {
        return false;
    }
    const uint64_t end =
        static_cast<uint64_t>(rows - 1) * plane.rowStride + static_cast<uint64_t>(columns - 1) * plane.pixelStride + 1;
    return plane.offset < bytes && end <= bytes - plane.offset;
}

inline bool NormalizePlane(Plane &plane, size_t bytes, int32_t columns, int32_t rows, uint32_t pixelStride)
{
    if (plane.pixelStride == pixelStride && Contains(bytes, plane, columns, rows)) {
        return true;
    }
    // 部分设备的MapPlanes将行跨度放在columnStride，按像素步长和容量校验后才交换。
    std::swap(plane.rowStride, plane.pixelStride);
    return plane.pixelStride == pixelStride && Contains(bytes, plane, columns, rows);
}

bool ResolveYuv420Planes(const Plane *mapped, uint32_t count, Yuv420Layout layout, size_t bytes, int32_t width,
    int32_t height, Plane &y, Plane &u, Plane &v);

// U/V的位置由实际NativeBuffer格式和plane描述确定，不把相机YUV420SP一律当作NV12。
bool CopyNv12(const uint8_t *source, size_t bytes, const Plane &y, const Plane &u, const Plane &v,
    uint8_t *destination, size_t capacity, int32_t width, int32_t height, int32_t stride, int32_t sliceHeight);

namespace {
bool ResolveChromaPlanes(const Plane *mapped, uint32_t count, bool semiplanar, size_t bytes, int32_t width,
                         int32_t height, Plane &u, Plane &v)
{
    const uint32_t pixelStride = semiplanar ? CHROMA_COMPONENTS : 1;
    u = mapped[1];
    if (!NormalizePlane(u, bytes, width, height, pixelStride)) {
        return false;
    }
    if (count == SEMIPLANAR_PLANE_COUNT) {
        v = u;
        ++v.offset;
        return semiplanar && Contains(bytes, v, width, height);
    }
    v = mapped[YUV_COMPONENT_COUNT - 1];
    if (!NormalizePlane(v, bytes, width, height, pixelStride)) {
        return false;
    }
    const uint64_t offsetDistance = u.offset > v.offset ? u.offset - v.offset : v.offset - u.offset;
    return !semiplanar || (u.rowStride == v.rowStride && offsetDistance == 1);
}

bool ValidCopyDimensions(int32_t width, int32_t height, int32_t stride, int32_t sliceHeight)
{
    return width > 0 && height > 0 &&
           width % CHROMA_SUBSAMPLING == 0 && height % CHROMA_SUBSAMPLING == 0 && stride >= width &&
           sliceHeight >= height && stride <= MAX_BUFFER_DIMENSION && sliceHeight <= MAX_BUFFER_DIMENSION &&
           stride % CHROMA_SUBSAMPLING == 0 && sliceHeight % CHROMA_SUBSAMPLING == 0;
}

void CopyLuma(const uint8_t *source, const Plane &y, uint8_t *destination, int32_t width, int32_t height,
              int32_t stride)
{
    for (int32_t row = 0; row < height; ++row) {
        const uint8_t *input = source + y.offset + static_cast<size_t>(row) * y.rowStride;
        uint8_t *output = destination + static_cast<size_t>(row) * stride;
        if (y.pixelStride == 1) {
            std::copy_n(input, width, output);
            continue;
        }
        for (int32_t col = 0; col < width; ++col) {
            output[col] = input[static_cast<size_t>(col) * y.pixelStride];
        }
    }
}

void CopyChroma(const uint8_t *source, const Plane &u, const Plane &v, uint8_t *destination, int32_t width,
                int32_t height, int32_t stride)
{
    for (int32_t row = 0; row < height / CHROMA_SUBSAMPLING; ++row) {
        const uint8_t *inputU = source + u.offset + static_cast<size_t>(row) * u.rowStride;
        const uint8_t *inputV = source + v.offset + static_cast<size_t>(row) * v.rowStride;
        uint8_t *output = destination + static_cast<size_t>(row) * stride;
        if (u.pixelStride == CHROMA_COMPONENTS && v.pixelStride == CHROMA_COMPONENTS &&
            v.offset == u.offset + 1 && u.rowStride == v.rowStride) {
            std::copy_n(inputU, width, output);
            continue;
        }
        for (int32_t col = 0; col < width / CHROMA_SUBSAMPLING; ++col) {
            const size_t column = static_cast<size_t>(col);
            output[column * CHROMA_COMPONENTS] = inputU[column * u.pixelStride];
            output[column * CHROMA_COMPONENTS + 1] = inputV[column * v.pixelStride];
        }
    }
}
} // namespace

bool ResolveYuv420Planes(const Plane *mapped, uint32_t count, Yuv420Layout layout, size_t bytes, int32_t width,
                         int32_t height, Plane &y, Plane &u, Plane &v)
{
    if (mapped == nullptr || count < SEMIPLANAR_PLANE_COUNT || count > YUV_COMPONENT_COUNT || width <= 0 ||
        height <= 0 || width % CHROMA_SUBSAMPLING != 0 || height % CHROMA_SUBSAMPLING != 0) {
        return false;
    }
    y = mapped[0];
    const bool semiplanar = layout == Yuv420Layout::NV12 || layout == Yuv420Layout::NV21;
    if (!NormalizePlane(y, bytes, width, height, 1) ||
        !ResolveChromaPlanes(mapped, count, semiplanar, bytes, width / CHROMA_SUBSAMPLING, height / CHROMA_SUBSAMPLING,
                             u, v)) {
        return false;
    }
    // 三分量NV21可能按Y/U/V返回，其中U的偏移比V大1；不能再从U偏移推导V。
    const bool uFirst = layout == Yuv420Layout::NV12 || layout == Yuv420Layout::I420;
    if ((u.offset < v.offset) != uFirst) {
        std::swap(u, v);
    }
    return true;
}

bool CopyNv12(const uint8_t *source, size_t bytes, const Plane &y, const Plane &u, const Plane &v, uint8_t *destination,
              size_t capacity, int32_t width, int32_t height, int32_t stride, int32_t sliceHeight)
{
    if (source == nullptr || destination == nullptr || !ValidCopyDimensions(width, height, stride, sliceHeight)) {
        return false;
    }
    const size_t lumaBytes = static_cast<size_t>(stride) * sliceHeight;
    const int32_t chromaWidth = width / CHROMA_SUBSAMPLING;
    const int32_t chromaHeight = height / CHROMA_SUBSAMPLING;
    if (capacity < lumaBytes + lumaBytes / CHROMA_SUBSAMPLING || !Contains(bytes, y, width, height) ||
        !Contains(bytes, u, chromaWidth, chromaHeight) || !Contains(bytes, v, chromaWidth, chromaHeight)) {
        return false;
    }
    // 只初始化不会被有效像素覆盖的行尾和底部，避免每帧重复写整幅画面。
    for (int32_t row = 0; row < height; ++row) {
        std::fill_n(destination + static_cast<size_t>(row) * stride + width, stride - width, LIMITED_RANGE_BLACK);
    }
    std::fill_n(destination + static_cast<size_t>(height) * stride,
        static_cast<size_t>(sliceHeight - height) * stride, LIMITED_RANGE_BLACK);
    uint8_t *chroma = destination + lumaBytes;
    for (int32_t row = 0; row < chromaHeight; ++row) {
        std::fill_n(chroma + static_cast<size_t>(row) * stride + width, stride - width, NEUTRAL_CHROMA);
    }
    std::fill_n(chroma + static_cast<size_t>(chromaHeight) * stride,
        static_cast<size_t>(sliceHeight - height) / CHROMA_SUBSAMPLING * stride, NEUTRAL_CHROMA);
    CopyLuma(source, y, destination, width, height, stride);
    CopyChroma(source, u, v, destination + lumaBytes, width, height, stride);
    return true;
}
} // namespace RecorderFrames
} // namespace

namespace VideoRecorder {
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
} // namespace VideoRecorder
