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
#include "sample/player/output/video/renderer/HdrMetadataHelper.h"

#include <algorithm>
#include <cstdlib>
#include <new>
#include <type_traits>

struct OH_NativeBuffer {};
struct OH_AVBuffer {};
struct NativeWindow {};

namespace {
using TestSupport::Require;
constexpr int32_t FRAME_COUNT = 60;
constexpr int32_t SDK_FAILURE = -1;
constexpr int32_t METADATA_PAYLOAD_SIZE = sizeof(OH_NativeBuffer_MetadataType);

OH_NativeBuffer g_source;
OH_NativeBuffer g_target;
int32_t g_outstandingArrays = 0;
int32_t g_metadataWrites = 0;
bool g_failRead = false;
bool g_failWrite = false;
bool g_missingDynamic = false;
OH_NativeBuffer_MetadataType g_writtenType = OH_VIDEO_NONE;
} // namespace

void *operator new[](size_t size)
{
    void *memory = std::malloc(size);
    if (memory == nullptr) {
        throw std::bad_alloc();
    }
    ++g_outstandingArrays;
    return memory;
}

void operator delete[](void *memory) noexcept
{
    if (memory != nullptr) {
        --g_outstandingArrays;
    }
    std::free(memory);
}

extern "C" OH_NativeBuffer *FakeAvBufferGetNativeBuffer(OH_AVBuffer *)
    __asm__("OH_AVBuffer_GetNativeBuffer");
static_assert(std::is_same_v<decltype(&FakeAvBufferGetNativeBuffer), decltype(&OH_AVBuffer_GetNativeBuffer)>);
OH_NativeBuffer *FakeAvBufferGetNativeBuffer(OH_AVBuffer *)
{
    return &g_source;
}

extern "C" int32_t FakeNativeBufferUnreference(OH_NativeBuffer *)
    __asm__("OH_NativeBuffer_Unreference");
static_assert(std::is_same_v<decltype(&FakeNativeBufferUnreference), decltype(&OH_NativeBuffer_Unreference)>);
int32_t FakeNativeBufferUnreference(OH_NativeBuffer *)
{
    return 0;
}
extern "C" int32_t FakeNativeBufferGetColorSpace(OH_NativeBuffer *, OH_NativeBuffer_ColorSpace *)
    __asm__("OH_NativeBuffer_GetColorSpace");
static_assert(std::is_same_v<decltype(&FakeNativeBufferGetColorSpace), decltype(&OH_NativeBuffer_GetColorSpace)>);
int32_t FakeNativeBufferGetColorSpace(OH_NativeBuffer *, OH_NativeBuffer_ColorSpace *value)
{
    *value = OH_COLORSPACE_BT2020_HLG_LIMIT;
    return 0;
}

extern "C" int32_t FakeNativeBufferSetColorSpace(OH_NativeBuffer *, OH_NativeBuffer_ColorSpace)
    __asm__("OH_NativeBuffer_SetColorSpace");
static_assert(std::is_same_v<decltype(&FakeNativeBufferSetColorSpace), decltype(&OH_NativeBuffer_SetColorSpace)>);
int32_t FakeNativeBufferSetColorSpace(OH_NativeBuffer *, OH_NativeBuffer_ColorSpace color)
{
    Require(color == OH_COLORSPACE_BT2020_HLG_LIMIT, "Copy the source color space");
    return 0;
}

extern "C" int32_t FakeNativeBufferGetMetadataValue(OH_NativeBuffer *, OH_NativeBuffer_MetadataKey,
    int32_t *, uint8_t **)
    __asm__("OH_NativeBuffer_GetMetadataValue");
static_assert(std::is_same_v<decltype(&FakeNativeBufferGetMetadataValue), decltype(&OH_NativeBuffer_GetMetadataValue)>);
int32_t FakeNativeBufferGetMetadataValue(OH_NativeBuffer *, OH_NativeBuffer_MetadataKey key,
    int32_t *size, uint8_t **value)
{
    if (g_missingDynamic && key == OH_HDR_DYNAMIC_METADATA) {
        return SDK_FAILURE;
    }
    const OH_NativeBuffer_MetadataType type = OH_VIDEO_HDR_VIVID;
    *size = METADATA_PAYLOAD_SIZE;
    *value = new uint8_t[*size];
    std::copy_n(reinterpret_cast<const uint8_t *>(&type), sizeof(type), *value);
    return g_failRead ? SDK_FAILURE : 0;
}

extern "C" int32_t FakeNativeBufferSetMetadataValue(OH_NativeBuffer *, OH_NativeBuffer_MetadataKey,
    int32_t, uint8_t *)
    __asm__("OH_NativeBuffer_SetMetadataValue");
static_assert(std::is_same_v<decltype(&FakeNativeBufferSetMetadataValue), decltype(&OH_NativeBuffer_SetMetadataValue)>);
int32_t FakeNativeBufferSetMetadataValue(OH_NativeBuffer *, OH_NativeBuffer_MetadataKey key,
    int32_t size, uint8_t *value)
{
    Require(size == METADATA_PAYLOAD_SIZE && value != nullptr, "Write the complete metadata payload");
    if (key == OH_HDR_METADATA_TYPE) {
        std::copy_n(value, sizeof(g_writtenType), reinterpret_cast<uint8_t *>(&g_writtenType));
    }
    ++g_metadataWrites;
    return g_failWrite ? SDK_FAILURE : 0;
}

extern "C" int32_t FakeNativeWindowSetColorSpace(OHNativeWindow *, OH_NativeBuffer_ColorSpace)
    __asm__("OH_NativeWindow_SetColorSpace");
static_assert(std::is_same_v<decltype(&FakeNativeWindowSetColorSpace), decltype(&OH_NativeWindow_SetColorSpace)>);
int32_t FakeNativeWindowSetColorSpace(OHNativeWindow *, OH_NativeBuffer_ColorSpace color)
{
    return FakeNativeBufferSetColorSpace(&g_target, color);
}

extern "C" int32_t FakeNativeWindowSetMetadataValue(OHNativeWindow *, OH_NativeBuffer_MetadataKey,
    int32_t, uint8_t *)
    __asm__("OH_NativeWindow_SetMetadataValue");
static_assert(std::is_same_v<decltype(&FakeNativeWindowSetMetadataValue), decltype(&OH_NativeWindow_SetMetadataValue)>);
int32_t FakeNativeWindowSetMetadataValue(OHNativeWindow *, OH_NativeBuffer_MetadataKey key,
    int32_t size, uint8_t *value)
{
    return FakeNativeBufferSetMetadataValue(&g_target, key, size, value);
}

void TestCopyRepeatedFrames()
{
    OH_AVBuffer source;
    constexpr int32_t metadataKeysPerFrame = 3;
    for (int32_t frame = 0; frame < FRAME_COUNT; ++frame) {
        Require(HdrMetadataHelper::CopyToNativeBuffer(&source, &g_target), "Copy HDR frame metadata");
        Require(g_outstandingArrays == 0, "Release all metadata arrays when the copy returns");
    }
    Require(g_metadataWrites == FRAME_COUNT * metadataKeysPerFrame, "Copy type, static, and dynamic metadata");
    Require(g_writtenType == OH_VIDEO_HDR_VIVID, "Preserve HDR Vivid type");
}

void TestMissingAndFailedMetadata()
{
    OH_AVBuffer source;
    NativeWindow window;
    g_missingDynamic = true;
    Require(HdrMetadataHelper::IsHdrVivid(&source), "Identify HDR Vivid when dynamic metadata is absent");
    Require(HdrMetadataHelper::SetNativeWindowMetadataFromBuffer(&window, &g_source), "Copy available metadata");
    Require(g_outstandingArrays == 0, "Release arrays after detection and window copy");

    g_failWrite = true;
    Require(!HdrMetadataHelper::CopyToNativeBuffer(&source, &g_target), "Report target buffer write failure");
    Require(!HdrMetadataHelper::SetNativeWindowMetadataFromBuffer(&window, &g_source), "Report window write failure");
    Require(g_outstandingArrays == 0, "Release arrays after metadata write failure");

    g_failWrite = false;
    g_failRead = true;
    Require(!HdrMetadataHelper::IsHdrVivid(&source), "A failed metadata read does not identify HDR");
    Require(HdrMetadataHelper::CopyToNativeBuffer(&source, &g_target), "Use the SDR type on failed metadata reads");
    Require(g_writtenType == OH_VIDEO_NONE && g_outstandingArrays == 0,
        "Reset the type and release any array returned");
}

int main()
{
    TestCopyRepeatedFrames();
    TestMissingAndFailedMetadata();
    return 0;
}
