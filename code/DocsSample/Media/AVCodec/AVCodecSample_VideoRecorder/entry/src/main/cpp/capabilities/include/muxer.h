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

#ifndef AVCODEC_VIDEO_RECORDER_MUXER_H
#define AVCODEC_VIDEO_RECORDER_MUXER_H

#include <multimedia/player_framework/native_avmuxer.h>

namespace VideoRecorder {
struct VideoConfig;

class Muxer {
public:
    ~Muxer();

    bool Open(int32_t fd, const VideoConfig &config);
    bool WriteVideo(OH_AVBuffer *buffer) const;
    bool Release();

private:
    OH_AVMuxer *muxer_ = nullptr;
    int32_t videoTrack_ = -1;
    bool started_ = false;
};
} // namespace VideoRecorder

#endif
