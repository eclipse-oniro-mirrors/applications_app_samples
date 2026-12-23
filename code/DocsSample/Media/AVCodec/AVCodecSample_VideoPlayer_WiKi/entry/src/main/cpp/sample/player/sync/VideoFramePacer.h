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

#ifndef AVCODEC_WIKI_VIDEO_FRAME_PACER_H
#define AVCODEC_WIKI_VIDEO_FRAME_PACER_H

#include <chrono>
#include <cstdint>
#include "codec_user_data.h"

namespace VideoPlayerWiki {
// 输出线程以首帧PTS建立时间基准，按单调时钟等待后续帧。
class VideoFramePacer {
public:
    bool WaitForFrame(int64_t ptsUs, bool directSurface, CodecUserData &data, int64_t &presentTimeNs);
    void RecordSurfaceFrame(int64_t presentTimeNs);
    bool WaitForSurfaceTail(CodecUserData &data) const;

private:
    int64_t initialPtsUs_ = 0;
    int64_t initialTimeNs_ = 0;
    CodecUserData::Clock::time_point surfaceTail_ {};
};
} // namespace VideoPlayerWiki

#endif
