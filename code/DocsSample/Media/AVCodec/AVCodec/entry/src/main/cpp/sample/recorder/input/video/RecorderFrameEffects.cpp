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

#include "RecorderFrameEffects.h"
#include <algorithm>

namespace RecorderFrames {
void DrawWatermark(uint8_t *data, int32_t width, int32_t height, int32_t stride)
{
    const int32_t textWidth = WATERMARK_GLYPHS * (GLYPH_WIDTH + GLYPH_SPACING) * GLYPH_SCALE;
    const int32_t textHeight = GLYPH_HEIGHT * GLYPH_SCALE;
    if (width < WATERMARK_MARGIN + textWidth || height < WATERMARK_MARGIN + textHeight) {
        return;
    }
    for (int32_t y = 0; y < textHeight; ++y) {
        uint8_t *row = data + static_cast<size_t>(y + WATERMARK_MARGIN) * stride + WATERMARK_MARGIN;
        for (int32_t x = 0; x < textWidth; ++x) {
            const int32_t glyph = x / ((GLYPH_WIDTH + GLYPH_SPACING) * GLYPH_SCALE);
            const int32_t column = (x / GLYPH_SCALE) % (GLYPH_WIDTH + GLYPH_SPACING);
            const bool lit = column < GLYPH_WIDTH &&
                (WATERMARK_FONT[glyph][y / GLYPH_SCALE] & (1U << (GLYPH_WIDTH - column - 1))) != 0;
            row[x] = lit ? WATERMARK_LUMA : LIMITED_RANGE_BLACK;
        }
    }
}

bool ApplyEffects(uint8_t *data, size_t capacity, int32_t width, int32_t height,
    int32_t stride, int32_t sliceHeight, bool grayscale, bool watermark)
{
    if (data == nullptr || width <= 0 || height <= 0 || stride < width || sliceHeight < height ||
        stride > MAX_BUFFER_DIMENSION || sliceHeight > MAX_BUFFER_DIMENSION ||
        width % CHROMA_SUBSAMPLING != 0 || height % CHROMA_SUBSAMPLING != 0 ||
        stride % CHROMA_SUBSAMPLING != 0 || sliceHeight % CHROMA_SUBSAMPLING != 0) {
        return false;
    }
    const size_t lumaBytes = static_cast<size_t>(stride) * sliceHeight;
    if (capacity < lumaBytes + lumaBytes / CHROMA_SUBSAMPLING) {
        return false;
    }
    if (grayscale) {
        uint8_t *chroma = data + lumaBytes;
        for (int32_t row = 0; row < height / CHROMA_SUBSAMPLING; ++row) {
            std::fill_n(chroma + static_cast<size_t>(row) * stride, width, NEUTRAL_CHROMA);
        }
    }
    if (watermark) {
        DrawWatermark(data, width, height, stride);
    }
    return true;
}
namespace {
constexpr int32_t COLOR_SCALE = 1024;
constexpr int32_t COLOR_SHIFT = 10;
constexpr int32_t RED_INDEX = 0;
constexpr int32_t GREEN_INDEX = 1;
constexpr int32_t BLUE_INDEX = 2;
constexpr int32_t LUMA_SCALE = 1192;
constexpr int32_t RED_CHROMA = 1636;
constexpr int32_t GREEN_U_CHROMA = 400;
constexpr int32_t GREEN_V_CHROMA = 832;
constexpr int32_t BLUE_CHROMA = 2066;
constexpr int32_t CHROMA_BIAS = 128;
constexpr int32_t LUMA_BIAS = 16;

int32_t ClampColor(int32_t value)
{
    return value < 0 ? 0 : (value > OPAQUE_ALPHA ? OPAQUE_ALPHA : value);
}

void ConvertRow(const uint8_t *luma, const uint8_t *chroma, int32_t width, uint8_t *rgba)
{
    for (int32_t column = 0; column < width; ++column) {
        const int32_t scaled = (luma[column] - LUMA_BIAS) * LUMA_SCALE;
        const int32_t u = chroma[column & ~1] - CHROMA_BIAS;
        const int32_t v = chroma[(column & ~1) + 1] - CHROMA_BIAS;
        rgba[RED_INDEX] = static_cast<uint8_t>(ClampColor((scaled + RED_CHROMA * v) >> COLOR_SHIFT));
        const int32_t green = (scaled - GREEN_U_CHROMA * u - GREEN_V_CHROMA * v) >> COLOR_SHIFT;
        rgba[GREEN_INDEX] = static_cast<uint8_t>(ClampColor(green));
        rgba[BLUE_INDEX] = static_cast<uint8_t>(ClampColor((scaled + BLUE_CHROMA * u) >> COLOR_SHIFT));
        rgba += RGBA_BYTES;
    }
}
} // namespace

bool Nv12ToRgba(const uint8_t *nv12, size_t size, int32_t width, int32_t height, std::vector<uint8_t> &rgba)
{
    const size_t lumaBytes = static_cast<size_t>(width) * height;
    const size_t frameBytes = lumaBytes + lumaBytes / CHROMA_SUBSAMPLING;
    if (nv12 == nullptr || width <= 0 || height <= 0 || size < frameBytes) {
        return false;
    }
    rgba.assign(lumaBytes * RGBA_BYTES, OPAQUE_ALPHA);
    const uint8_t *chromaPlane = nv12 + lumaBytes;
    for (int32_t row = 0; row < height; ++row) {
        const uint8_t *chromaRow = chromaPlane + static_cast<size_t>(row / CHROMA_SUBSAMPLING) * width;
        ConvertRow(nv12 + static_cast<size_t>(row) * width, chromaRow, width,
            rgba.data() + static_cast<size_t>(row) * width * RGBA_BYTES);
    }
    return true;
}

} // namespace RecorderFrames
