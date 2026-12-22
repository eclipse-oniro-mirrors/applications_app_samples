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

#ifndef AVCODEC_SAMPLE_MPEG2_ELEMENTARY_STREAM_H
#define AVCODEC_SAMPLE_MPEG2_ELEMENTARY_STREAM_H

#include "ElementaryVideoStream.h"

class Mpeg2ElementaryStream : public ElementaryVideoStream {
public:
    // 支持尺寸和帧率稳定的MPEG-2帧图像。
    Mpeg2ElementaryStream();

private:
    class IndexBuilder;
    bool BuildIndex(int32_t fd, int64_t offset, int64_t end) override;
};

#endif // AVCODEC_SAMPLE_MPEG2_ELEMENTARY_STREAM_H
