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

#ifndef AVCODEC_SAMPLE_SEEK_PREVIEW_FRAME_H
#define AVCODEC_SAMPLE_SEEK_PREVIEW_FRAME_H

#include <cstdint>
#include <vector>

class ElementaryVideoStream;

struct SeekPreviewRequest {
    int32_t fd = -1;
    int64_t offset = 0;
    int64_t length = 0;
    int64_t timeUs = 0;
    int32_t width = 0;
    int32_t height = 0;
};

struct SeekPreviewFrame {
    int32_t width = 0;
    int32_t height = 0;
    std::vector<uint8_t> rgba;
};

// 使用独立解码器从最近的同步帧生成RGBA图像。调用方持有request.fd并保证对应stream的索引。
bool DecodeSeekPreviewFrame(const ElementaryVideoStream &stream, const SeekPreviewRequest &request,
    SeekPreviewFrame &frame);

#endif // AVCODEC_SAMPLE_SEEK_PREVIEW_FRAME_H
