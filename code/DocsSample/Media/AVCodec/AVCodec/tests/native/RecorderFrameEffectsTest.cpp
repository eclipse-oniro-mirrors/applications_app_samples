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

#include <algorithm>
#include <cstdlib>
#include <iostream>
#include <vector>
#include "../../entry/src/main/cpp/sample/recorder/input/video/RecorderFrameEffects.h"

namespace {
constexpr int32_t WIDTH = 160;
constexpr int32_t HEIGHT = 64;
constexpr int32_t STRIDE = 176;
constexpr int32_t SLICE_HEIGHT = 80;
constexpr int32_t CHROMA_SUBSAMPLING = RecorderFrames::CHROMA_SUBSAMPLING;
constexpr size_t LUMA_BYTES = STRIDE * SLICE_HEIGHT;
constexpr size_t FRAME_BYTES = LUMA_BYTES + LUMA_BYTES / CHROMA_SUBSAMPLING;
constexpr int32_t TINY_DIMENSION = CHROMA_SUBSAMPLING;
constexpr size_t TINY_LUMA_BYTES = TINY_DIMENSION * TINY_DIMENSION;
constexpr size_t TINY_FRAME_BYTES = TINY_LUMA_BYTES + TINY_LUMA_BYTES / CHROMA_SUBSAMPLING;
constexpr uint8_t SENTINEL = 91;
constexpr int32_t NV12_WIDTH = 4;
constexpr int32_t NV12_HEIGHT = 4;
constexpr int32_t RED_PIXEL = 0;
constexpr int32_t GREEN_PIXEL = 2;
constexpr int32_t BLUE_PIXEL = 2 * NV12_WIDTH;
constexpr int32_t WHITE_PIXEL = 2 * NV12_WIDTH + 2;
constexpr int32_t RED_CHANNEL = 0;
constexpr int32_t GREEN_CHANNEL = 1;
constexpr int32_t BLUE_CHANNEL = 2;
constexpr int32_t COLOR_CHANNELS = 3;
constexpr int32_t ALPHA_INDEX = 3;
constexpr uint8_t NEAR_FULL = 250;
constexpr uint8_t NEAR_ZERO = 1;

// 主色分量接近满量程，其余两个分量接近零，透明度为不透明。
bool CheckPixel(const std::vector<uint8_t> &rgba, int32_t pixel, int32_t dominant)
{
    const size_t offset = static_cast<size_t>(pixel) * RecorderFrames::RGBA_BYTES;
    if (rgba.size() <= offset || rgba[offset + ALPHA_INDEX] != RecorderFrames::OPAQUE_ALPHA) {
        return false;
    }
    for (int32_t channel = 0; channel < COLOR_CHANNELS; ++channel) {
        const bool dominantChannel = channel == dominant;
        if (dominantChannel ? rgba[offset + channel] < NEAR_FULL : rgba[offset + channel] > NEAR_ZERO) {
            return false;
        }
    }
    return true;
}

void CheckEffects(bool passed)
{
    if (!passed) {
        std::cerr << "Recorder effect changed unexpected pixels" << std::endl;
        std::exit(EXIT_FAILURE);
    }
}
}

int main()
{
    std::vector<uint8_t> frame(FRAME_BYTES + 1, SENTINEL);
    auto apply = [&frame](size_t capacity, bool gray, bool mark) {
        return RecorderFrames::ApplyEffects(frame.data(), capacity, WIDTH, HEIGHT, STRIDE, SLICE_HEIGHT, gray, mark);
    };
    CheckEffects(!apply(FRAME_BYTES - 1, true, true));
    CheckEffects(std::all_of(frame.begin(), frame.end(), [](uint8_t byte) { return byte == SENTINEL; }));
    CheckEffects(apply(FRAME_BYTES, true, false));
    for (size_t offset = 0; offset < frame.size(); ++offset) {
        const size_t chromaOffset = offset >= LUMA_BYTES ? offset - LUMA_BYTES : FRAME_BYTES;
        const bool activeChroma = offset >= LUMA_BYTES && chromaOffset / STRIDE < HEIGHT / CHROMA_SUBSAMPLING &&
            chromaOffset % STRIDE < WIDTH;
        CheckEffects(frame[offset] == (activeChroma ? RecorderFrames::NEUTRAL_CHROMA : SENTINEL));
    }
    std::fill(frame.begin(), frame.end(), SENTINEL);
    CheckEffects(apply(FRAME_BYTES, false, true));
    size_t litPixels = 0;
    for (size_t offset = 0; offset < frame.size(); ++offset) {
        const size_t row = offset / STRIDE;
        const size_t column = offset % STRIDE;
        const bool inside = row >= RecorderFrames::WATERMARK_MARGIN &&
            row < RecorderFrames::WATERMARK_MARGIN + RecorderFrames::GLYPH_HEIGHT * RecorderFrames::GLYPH_SCALE &&
            column >= RecorderFrames::WATERMARK_MARGIN &&
            column < RecorderFrames::WATERMARK_MARGIN + RecorderFrames::WATERMARK_GLYPHS *
                (RecorderFrames::GLYPH_WIDTH + RecorderFrames::GLYPH_SPACING) * RecorderFrames::GLYPH_SCALE;
        if (!inside) { CheckEffects(frame[offset] == SENTINEL); }
        if (frame[offset] == RecorderFrames::WATERMARK_LUMA) { ++litPixels; }
    }
    CheckEffects(litPixels > 0);
    CheckEffects(!RecorderFrames::ApplyEffects(frame.data(), FRAME_BYTES, WIDTH - 1, HEIGHT,
        STRIDE, SLICE_HEIGHT, true, false));
    std::vector<uint8_t> tiny(TINY_FRAME_BYTES, SENTINEL);
    CheckEffects(RecorderFrames::ApplyEffects(tiny.data(), tiny.size(), TINY_DIMENSION, TINY_DIMENSION,
        TINY_DIMENSION, TINY_DIMENSION, false, true));
    CheckEffects(std::all_of(tiny.begin(), tiny.end(), [](uint8_t byte) { return byte == SENTINEL; }));
    // 2x2色块共用色度：左上红、右上绿、左下蓝、右下白；输出为不透明RGBA。
    std::vector<uint8_t> nv12 = {81, 81, 145, 145, 81, 81, 145, 145, 41, 41, 235, 235, 41, 41, 235, 235,
        90, 240, 54, 34, 240, 110, 128, 128};
    std::vector<uint8_t> rgba;
    CheckEffects(!RecorderFrames::Nv12ToRgba(nv12.data(), nv12.size() - 1, NV12_WIDTH, NV12_HEIGHT, rgba));
    CheckEffects(rgba.empty());
    CheckEffects(RecorderFrames::Nv12ToRgba(nv12.data(), nv12.size(), NV12_WIDTH, NV12_HEIGHT, rgba));
    CheckEffects(rgba.size() == static_cast<size_t>(NV12_WIDTH) * NV12_HEIGHT * RecorderFrames::RGBA_BYTES);
    CheckEffects(CheckPixel(rgba, RED_PIXEL, RED_CHANNEL));
    // 第2个像素是绿色块，第8个是蓝色块，第10个是白色块。
    CheckEffects(CheckPixel(rgba, GREEN_PIXEL, GREEN_CHANNEL));
    CheckEffects(CheckPixel(rgba, BLUE_PIXEL, BLUE_CHANNEL));
    // 白色块三个分量都接近满量程。
    const size_t white = static_cast<size_t>(WHITE_PIXEL) * RecorderFrames::RGBA_BYTES;
    CheckEffects(rgba[white + RED_CHANNEL] >= NEAR_FULL && rgba[white + GREEN_CHANNEL] >= NEAR_FULL &&
        rgba[white + BLUE_CHANNEL] >= NEAR_FULL && rgba[white + ALPHA_INDEX] == RecorderFrames::OPAQUE_ALPHA);
    std::cout << "Recorder frame effects passed" << std::endl;
}
