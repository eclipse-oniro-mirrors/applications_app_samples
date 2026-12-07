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

#include "video_output.h"

#include <algorithm>
#include <hilog/log.h>
#include <memory>
#include <multimedia/player_framework/native_avcodec_base.h>
#include <native_fence/native_fence.h>

namespace {
constexpr unsigned PLAYER_LOG_DOMAIN = 0xD000;
constexpr char PLAYER_LOG_TAG[] = "[Sample_AVCodecVideoPlayer]";
constexpr uint32_t FENCE_TIMEOUT_MS = 100;
constexpr int32_t CHROMA_SUBSAMPLING = 2;
constexpr uint32_t LUMA_PLANE = 0;
constexpr uint32_t CHROMA_PLANE = 1;
constexpr uint32_t SECOND_CHROMA_PLANE = 2;
constexpr int32_t MEDIA_ROTATION_90_DEGREES = 90;
constexpr int32_t MEDIA_ROTATION_180_DEGREES = 180;
constexpr int32_t MEDIA_ROTATION_270_DEGREES = 270;

using NativeBufferRef = std::unique_ptr<OH_NativeBuffer, decltype(&OH_NativeBuffer_Unreference)>;

bool WindowSucceeded(int32_t result, const char *operation)
{
    if (result != 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "%{public}s failed: %{public}d", operation, result);
    }
    return result == 0;
}

int32_t WindowTransform(int32_t rotation)
{
    switch (rotation) {
        case MEDIA_ROTATION_90_DEGREES:
            return NATIVEBUFFER_ROTATE_270;
        case MEDIA_ROTATION_180_DEGREES:
            return NATIVEBUFFER_ROTATE_180;
        case MEDIA_ROTATION_270_DEGREES:
            return NATIVEBUFFER_ROTATE_90;
        default:
            return NATIVEBUFFER_ROTATE_NONE;
    }
}

void CopyRows(uint8_t *target, size_t targetStride, const uint8_t *source, size_t sourceStride,
    size_t width, size_t rows)
{
    for (size_t row = 0; row < rows; ++row) {
        std::copy_n(source + row * sourceStride, width, target + row * targetStride);
    }
}

bool PlaneFits(uint64_t offset, size_t stride, size_t width, size_t rows, size_t size)
{
    if (stride == 0 || stride < width || rows == 0 || offset > size || width > size - offset) {
        return false;
    }
    return (rows - 1) <= (size - offset - width) / stride;
}

bool WaitForBufferFence(int fence)
{
    if (fence < 0) {
        return true;
    }
    const bool ready = OH_NativeFence_Wait(fence, FENCE_TIMEOUT_MS);
    OH_NativeFence_Close(fence);
    return ready;
}

int32_t GetFrameFormat(OH_NativeBuffer *buffer, int32_t fallbackFormat)
{
    if (buffer == nullptr) {
        return fallbackFormat;
    }
    OH_NativeBuffer_Config config {};
    OH_NativeBuffer_GetConfig(buffer, &config);
    return config.format;
}

size_t BytesPerSample(int32_t format)
{
    switch (format) {
        case NATIVEBUFFER_PIXEL_FMT_YCBCR_420_SP:
        case NATIVEBUFFER_PIXEL_FMT_YCRCB_420_SP:
            return sizeof(uint8_t);
        case NATIVEBUFFER_PIXEL_FMT_YCBCR_P010:
        case NATIVEBUFFER_PIXEL_FMT_YCRCB_P010:
            return sizeof(uint16_t);
        default:
            return 0;
    }
}

bool CopyMetadataValue(OH_NativeBuffer *source, OH_NativeBuffer *target, OH_NativeBuffer_MetadataKey key)
{
    int32_t size = 0;
    uint8_t *value = nullptr;
    const int32_t result = OH_NativeBuffer_GetMetadataValue(source, key, &size, &value);
    const std::unique_ptr<uint8_t[]> metadata(value);
    if (result != 0 || size <= 0 || metadata == nullptr) {
        if (key != OH_HDR_METADATA_TYPE) {
            return true;
        }
        OH_NativeBuffer_MetadataType type = OH_VIDEO_NONE;
        return OH_NativeBuffer_SetMetadataValue(target, key, sizeof(type), reinterpret_cast<uint8_t *>(&type)) == 0;
    }
    return OH_NativeBuffer_SetMetadataValue(target, key, size, metadata.get()) == 0;
}

bool CopyColorMetadata(OH_NativeBuffer *source, OH_NativeBuffer *target)
{
    OH_NativeBuffer_ColorSpace colorSpace = OH_COLORSPACE_NONE;
    const bool colorCopied = OH_NativeBuffer_GetColorSpace(source, &colorSpace) != 0 ||
        OH_NativeBuffer_SetColorSpace(target, colorSpace) == 0;
    const bool staticCopied = CopyMetadataValue(source, target, OH_HDR_STATIC_METADATA);
    const bool dynamicCopied = CopyMetadataValue(source, target, OH_HDR_DYNAMIC_METADATA);
    const bool typeCopied = CopyMetadataValue(source, target, OH_HDR_METADATA_TYPE);
    return colorCopied && staticCopied && dynamicCopied && typeCopied;
}
}

bool BufferOutput::Configure(OH_AVFormat *format)
{
    int32_t pixelFormat = AV_PIXEL_FORMAT_NV12;
    if (!OH_AVFormat_GetIntValue(format, OH_MD_KEY_VIDEO_PIC_WIDTH, &width_)) {
        OH_AVFormat_GetIntValue(format, OH_MD_KEY_WIDTH, &width_);
    }
    if (!OH_AVFormat_GetIntValue(format, OH_MD_KEY_VIDEO_PIC_HEIGHT, &height_)) {
        OH_AVFormat_GetIntValue(format, OH_MD_KEY_HEIGHT, &height_);
    }
    stride_ = width_;
    sliceHeight_ = height_;
    OH_AVFormat_GetIntValue(format, OH_MD_KEY_VIDEO_STRIDE, &stride_);
    OH_AVFormat_GetIntValue(format, OH_MD_KEY_VIDEO_SLICE_HEIGHT, &sliceHeight_);
    OH_AVFormat_GetIntValue(format, OH_MD_KEY_PIXEL_FORMAT, &pixelFormat);
    if (width_ <= 0 || height_ <= 0 || stride_ < width_ || sliceHeight_ < height_ ||
        width_ % CHROMA_SUBSAMPLING != 0 || height_ % CHROMA_SUBSAMPLING != 0 ||
        (pixelFormat != AV_PIXEL_FORMAT_NV12 && pixelFormat != AV_PIXEL_FORMAT_NV21)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "Unsupported video output layout: %{public}dx%{public}d "
            "stride %{public}d slice %{public}d format %{public}d",
            width_, height_, stride_, sliceHeight_, pixelFormat);
        return false;
    }
    fallbackFormat_ = pixelFormat == AV_PIXEL_FORMAT_NV12 ?
        NATIVEBUFFER_PIXEL_FMT_YCBCR_420_SP : NATIVEBUFFER_PIXEL_FMT_YCRCB_420_SP;
    const uint64_t usage = NATIVEBUFFER_USAGE_CPU_WRITE | NATIVEBUFFER_USAGE_MEM_DMA;
    return WindowSucceeded(OH_NativeWindow_NativeWindowHandleOpt(window_, SET_BUFFER_GEOMETRY, width_, height_),
        "Set window geometry") &&
        WindowSucceeded(OH_NativeWindow_NativeWindowHandleOpt(window_, SET_USAGE, usage), "Set window usage") &&
        WindowSucceeded(OH_NativeWindow_NativeWindowHandleOpt(window_, SET_TRANSFORM, WindowTransform(rotation_)),
            "Set window transform");
}

bool BufferOutput::SetWindowFormat(int32_t format)
{
    if (windowFormat_ == format) {
        return true;
    }
    if (!WindowSucceeded(OH_NativeWindow_NativeWindowHandleOpt(window_, SET_FORMAT, format), "Set window format")) {
        return false;
    }
    windowFormat_ = format;
    return true;
}

bool BufferOutput::CopyFrame(OHNativeWindowBuffer *target, OH_NativeBuffer *sourceBuffer, const uint8_t *source,
    size_t rowBytes)
{
    OH_NativeBuffer *native = nullptr;
    const BufferHandle *handle = OH_NativeWindow_GetBufferHandleFromNative(target);
    if (handle == nullptr || handle->format != windowFormat_ || handle->size <= 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "Unexpected window buffer format %{public}d, expected %{public}d, size %{public}d",
            handle == nullptr ? -1 : handle->format, windowFormat_, handle == nullptr ? -1 : handle->size);
        return false;
    }
    if (!WindowSucceeded(OH_NativeBuffer_FromNativeWindowBuffer(target, &native), "Get native buffer") ||
        native == nullptr) {
        return false;
    }
    if (!CopyPixels(native, static_cast<size_t>(handle->size), source, rowBytes)) {
        return false;
    }
    if (sourceBuffer != nullptr && !CopyColorMetadata(sourceBuffer, native) && !metadataFailureLogged_) {
        metadataFailureLogged_ = true;
        OH_LOG_Print(LOG_APP, LOG_WARN, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Copy decoded color metadata failed");
    }
    return true;
}

bool BufferOutput::CopyPixels(OH_NativeBuffer *target, size_t targetSize, const uint8_t *source,
    size_t rowBytes) const
{
    void *address = nullptr;
    OH_NativeBuffer_Planes planes {};
    if (!WindowSucceeded(OH_NativeBuffer_MapPlanes(target, &address, &planes), "Map window buffer")) {
        return false;
    }
    const size_t height = static_cast<size_t>(height_);
    const size_t chromaRows = height / CHROMA_SUBSAMPLING;
    const size_t sourceStride = static_cast<size_t>(stride_);
    OH_NativeBuffer_Config config {};
    OH_NativeBuffer_GetConfig(target, &config);
    // 半平面格式的两组整行共用Buffer的字节行跨度，平面信息提供各自的起点。
    const size_t targetStride = static_cast<size_t>(std::max(config.stride, 0));
    const uint64_t lumaOffset = planes.planes[LUMA_PLANE].offset;
    uint64_t chromaOffset = planes.planes[CHROMA_PLANE].offset;
    if (planes.planeCount > SECOND_CHROMA_PLANE) {
        // 色度分量交错存储，先写入偏移较小的分量。
        chromaOffset = std::min(chromaOffset, planes.planes[SECOND_CHROMA_PLANE].offset);
    }
    const bool copied = address != nullptr && planes.planeCount > CHROMA_PLANE &&
        PlaneFits(lumaOffset, targetStride, rowBytes, height, targetSize) &&
        PlaneFits(chromaOffset, targetStride, rowBytes, chromaRows, targetSize);
    if (copied) {
        auto *targetAddress = static_cast<uint8_t *>(address);
        CopyRows(targetAddress + lumaOffset, targetStride, source, sourceStride, rowBytes, height);
        CopyRows(targetAddress + chromaOffset, targetStride,
            source + sourceStride * static_cast<size_t>(sliceHeight_), sourceStride, rowBytes, chromaRows);
    } else {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "Window planes do not fit: %{public}u planes, stride %{public}d, size %{public}zu",
            planes.planeCount, config.stride, targetSize);
    }
    const bool unmapped = WindowSucceeded(OH_NativeBuffer_Unmap(target), "Unmap window buffer");
    return copied && unmapped;
}

bool BufferOutput::Present(OH_AVBuffer *buffer, const OH_AVCodecBufferAttr &attr)
{
    // 解码器可能用NV12报告P010，以当前帧的NativeBuffer格式为准。
    const NativeBufferRef decoded(OH_AVBuffer_GetNativeBuffer(buffer), OH_NativeBuffer_Unreference);
    const int32_t format = GetFrameFormat(decoded.get(), fallbackFormat_);
    const size_t bytesPerSample = BytesPerSample(format);
    const size_t rowBytes = static_cast<size_t>(width_) * bytesPerSample;
    if (bytesPerSample == 0 || rowBytes > static_cast<size_t>(stride_)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "Unsupported decoded frame format %{public}d or row size %{public}zu", format, rowBytes);
        return false;
    }
    const uint8_t *source = OH_AVBuffer_GetAddr(buffer);
    const int32_t capacity = OH_AVBuffer_GetCapacity(buffer);
    const int64_t chromaRows = height_ / CHROMA_SUBSAMPLING;
    const int64_t required = (static_cast<int64_t>(sliceHeight_) + chromaRows - 1) * stride_ +
        static_cast<int64_t>(rowBytes);
    if (source == nullptr || attr.offset < 0 || attr.offset > capacity || required > capacity - attr.offset) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "Decoded frame exceeds buffer: offset %{public}d, capacity %{public}d, bytes %{public}lld",
            attr.offset, capacity, static_cast<long long>(required));
        return false;
    }
    if (!SetWindowFormat(format)) {
        return false;
    }
    OHNativeWindowBuffer *target = nullptr;
    int fence = -1;
    const int32_t acquired = OH_NativeWindow_NativeWindowRequestBuffer(window_, &target, &fence);
    const bool ready = WaitForBufferFence(fence);
    if (!WindowSucceeded(acquired, "Request window buffer") || target == nullptr) {
        return false;
    }
    if (!ready) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Wait for window buffer fence failed");
    }
    if (ready && CopyFrame(target, decoded.get(), source + attr.offset, rowBytes) &&
        WindowSucceeded(OH_NativeWindow_NativeWindowFlushBuffer(window_, target, -1, {}), "Flush window buffer")) {
        return true;
    }
    OH_NativeWindow_NativeWindowAbortBuffer(window_, target);
    return false;
}
