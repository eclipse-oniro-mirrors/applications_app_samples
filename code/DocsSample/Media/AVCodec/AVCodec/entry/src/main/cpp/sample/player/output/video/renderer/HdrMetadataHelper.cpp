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

#include "HdrMetadataHelper.h"

#include <algorithm>
#include <memory>
#include <utility>

#include <native_fence/native_fence.h>

namespace {
struct NativeBufferUnreferencer {
    void operator()(OH_NativeBuffer *buffer) const
    {
        if (buffer != nullptr) {
            (void)OH_NativeBuffer_Unreference(buffer);
        }
    }
};

using NativeBufferReference = std::unique_ptr<OH_NativeBuffer, NativeBufferUnreferencer>;

struct MetadataValue {
    std::unique_ptr<uint8_t[]> bytes;
    int32_t size = 0;
};

NativeBufferReference GetNativeBuffer(OH_AVBuffer *buffer)
{
    return NativeBufferReference(buffer == nullptr ? nullptr : OH_AVBuffer_GetNativeBuffer(buffer));
}

MetadataValue ReadMetadata(OH_NativeBuffer *buffer, OH_NativeBuffer_MetadataKey key)
{
    if (buffer == nullptr) {
        return {};
    }
    int32_t size = 0;
    uint8_t *data = nullptr;
    const int32_t result = OH_NativeBuffer_GetMetadataValue(buffer, key, &size, &data);
    // SDK为元数据分配数组，当前调用负责释放。
    std::unique_ptr<uint8_t[]> bytes(data);
    if (result != 0 || size <= 0 || bytes == nullptr) {
        return {};
    }
    return {std::move(bytes), size};
}

bool SetMetadataType(OH_NativeBuffer *buffer, OH_NativeBuffer_MetadataType type)
{
    return OH_NativeBuffer_SetMetadataValue(buffer, OH_HDR_METADATA_TYPE, static_cast<int32_t>(sizeof(type)),
        reinterpret_cast<uint8_t *>(&type)) == 0;
}

bool IsHdrVividNativeBuffer(OH_NativeBuffer *nativeBuffer)
{
    if (nativeBuffer == nullptr) {
        return false;
    }

    const auto metadata = ReadMetadata(nativeBuffer, OH_HDR_METADATA_TYPE);
    if (metadata.size < static_cast<int32_t>(sizeof(OH_NativeBuffer_MetadataType))) {
        return false;
    }
    OH_NativeBuffer_MetadataType type = OH_VIDEO_NONE;
    std::copy_n(metadata.bytes.get(), sizeof(type), reinterpret_cast<uint8_t *>(&type));
    if (type != OH_VIDEO_HDR_VIVID) {
        return false;
    }

    // HDR Vivid的类型字段来自解码后的NativeBuffer，已经足以确认当前帧的
    // 色彩类型。动态元数据在部分硬解路径中由显示服务维护，不一定会复制到
    // 应用可读的NativeBuffer；不能因为该字段为空而把真实HDR帧判成SDR。
    return true;
}

bool SetNativeWindowMetadata(OHNativeWindow *window, OH_NativeBuffer_ColorSpace colorSpace,
    OH_NativeBuffer_MetadataType metadataType)
{
    if (window == nullptr) {
        return false;
    }
    // native-window接口接收字节数组，而OH_HDR_METADATA_TYPE的载荷是完整的
    // OH_NativeBuffer_MetadataType枚举值，不能只写入一个枚举字节。
    const int32_t colorSpaceRet = OH_NativeWindow_SetColorSpace(window, colorSpace);
    const int32_t metadataRet = OH_NativeWindow_SetMetadataValue(window, OH_HDR_METADATA_TYPE,
        static_cast<int32_t>(sizeof(metadataType)), reinterpret_cast<uint8_t *>(&metadataType));
    return colorSpaceRet == 0 && metadataRet == 0;
}

bool CopyMetadata(OH_NativeBuffer *source, OH_NativeBuffer *target, OH_NativeBuffer_MetadataKey key)
{
    const auto metadata = ReadMetadata(source, key);
    return metadata.bytes == nullptr ||
        OH_NativeBuffer_SetMetadataValue(target, key, metadata.size, metadata.bytes.get()) == 0;
}
} // 匿名命名空间

bool HdrMetadataHelper::IsHdrVivid(OH_AVBuffer *buffer)
{
    NativeBufferReference nativeBuffer = GetNativeBuffer(buffer);
    return IsHdrVividNativeBuffer(nativeBuffer.get());
}

bool HdrMetadataHelper::IsHdrVividNativeBuffer(OH_NativeBuffer *buffer)
{
    return ::IsHdrVividNativeBuffer(buffer);
}

bool HdrMetadataHelper::IsLastFlushedBufferHdrVivid(OHNativeWindow *window)
{
    if (window == nullptr) {
        return false;
    }
    OHNativeWindowBuffer *windowBuffer = nullptr;
    int fenceFd = -1;
    float transformMatrix[16] = {};
    const int32_t ret = OH_NativeWindow_GetLastFlushedBufferV2(window, &windowBuffer, &fenceFd, transformMatrix);
    if (fenceFd >= 0) {
        OH_NativeFence_Close(fenceFd);
    }
    if (ret != 0 || windowBuffer == nullptr) {
        return false;
    }

    OH_NativeBuffer *nativeBuffer = nullptr;
    const int32_t nativeBufferRet = OH_NativeBuffer_FromNativeWindowBuffer(windowBuffer, &nativeBuffer);
    const bool isHdrVivid = nativeBufferRet == 0 && IsHdrVividNativeBuffer(nativeBuffer);
    (void)OH_NativeWindow_NativeObjectUnreference(windowBuffer);
    return isHdrVivid;
}

bool HdrMetadataHelper::CopyToNativeBuffer(OH_AVBuffer *sourceBuffer, OH_NativeBuffer *targetBuffer)
{
    if (targetBuffer == nullptr) {
        return false;
    }
    NativeBufferReference sourceNativeBuffer = GetNativeBuffer(sourceBuffer);
    if (sourceNativeBuffer == nullptr) {
        return true;
    }

    bool succeeded = true;
    OH_NativeBuffer_ColorSpace colorSpace = OH_COLORSPACE_NONE;
    if (OH_NativeBuffer_GetColorSpace(sourceNativeBuffer.get(), &colorSpace) == 0) {
        succeeded = OH_NativeBuffer_SetColorSpace(targetBuffer, colorSpace) == 0 && succeeded;
    }

    const auto metadata = ReadMetadata(sourceNativeBuffer.get(), OH_HDR_METADATA_TYPE);
    if (metadata.size < static_cast<int32_t>(sizeof(OH_NativeBuffer_MetadataType))) {
        return SetMetadataType(targetBuffer, OH_VIDEO_NONE) && succeeded;
    }

    succeeded = CopyMetadata(sourceNativeBuffer.get(), targetBuffer, OH_HDR_STATIC_METADATA) && succeeded;
    succeeded = CopyMetadata(sourceNativeBuffer.get(), targetBuffer, OH_HDR_DYNAMIC_METADATA) && succeeded;
    return OH_NativeBuffer_SetMetadataValue(targetBuffer, OH_HDR_METADATA_TYPE,
        metadata.size, metadata.bytes.get()) == 0 && succeeded;
}

bool HdrMetadataHelper::SetBt709OutputMetadata(OH_NativeBuffer *targetBuffer)
{
    if (targetBuffer == nullptr) {
        return false;
    }
    return OH_NativeBuffer_SetColorSpace(targetBuffer, OH_COLORSPACE_BT709_LIMIT) == 0 &&
        SetMetadataType(targetBuffer, OH_VIDEO_NONE);
}

bool HdrMetadataHelper::SetNativeWindowMetadataFromBuffer(OHNativeWindow *window, OH_NativeBuffer *sourceBuffer)
{
    if (window == nullptr || sourceBuffer == nullptr) {
        return false;
    }
    OH_NativeBuffer_ColorSpace colorSpace = OH_COLORSPACE_NONE;
    if (OH_NativeBuffer_GetColorSpace(sourceBuffer, &colorSpace) != 0) {
        return false;
    }
    const auto type = ReadMetadata(sourceBuffer, OH_HDR_METADATA_TYPE);
    if (type.size < static_cast<int32_t>(sizeof(OH_NativeBuffer_MetadataType))) {
        return SetNativeWindowMetadata(window, colorSpace, OH_VIDEO_NONE);
    }
    const int32_t colorSpaceRet = OH_NativeWindow_SetColorSpace(window, colorSpace);
    const int32_t metadataRet = OH_NativeWindow_SetMetadataValue(window, OH_HDR_METADATA_TYPE,
        type.size, type.bytes.get());
    const auto staticMetadata = ReadMetadata(sourceBuffer, OH_HDR_STATIC_METADATA);
    const int32_t staticRet = staticMetadata.bytes == nullptr ? 0 : OH_NativeWindow_SetMetadataValue(window,
        OH_HDR_STATIC_METADATA, staticMetadata.size, staticMetadata.bytes.get());
    const auto dynamicMetadata = ReadMetadata(sourceBuffer, OH_HDR_DYNAMIC_METADATA);
    const int32_t dynamicRet = dynamicMetadata.bytes == nullptr ? 0 : OH_NativeWindow_SetMetadataValue(window,
        OH_HDR_DYNAMIC_METADATA, dynamicMetadata.size, dynamicMetadata.bytes.get());
    return colorSpaceRet == 0 && metadataRet == 0 && staticRet == 0 && dynamicRet == 0;
}

bool HdrMetadataHelper::ResetNativeWindowSdrMetadata(OHNativeWindow *window)
{
    return SetNativeWindowMetadata(window, OH_COLORSPACE_BT709_LIMIT, OH_VIDEO_NONE);
}
