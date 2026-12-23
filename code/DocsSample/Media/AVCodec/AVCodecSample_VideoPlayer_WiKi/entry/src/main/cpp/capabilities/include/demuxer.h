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

#ifndef AVCODEC_WIKI_DEMUXER_H
#define AVCODEC_WIKI_DEMUXER_H

#include <memory>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avsource.h>

namespace VideoPlayerWiki {
using MediaFormat = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;

class Demuxer {
public:
    MediaFormat Open(int32_t fd, int64_t size);
    bool ReadVideoSample(OH_AVBuffer *buffer) const;

private:
    MediaFormat SelectVideoTrack();

    std::unique_ptr<OH_AVSource, decltype(&OH_AVSource_Destroy)> source_ {nullptr, OH_AVSource_Destroy};
    std::unique_ptr<OH_AVDemuxer, decltype(&OH_AVDemuxer_Destroy)> demuxer_ {nullptr, OH_AVDemuxer_Destroy};
    uint32_t videoTrack_ = 0;
};
} // namespace VideoPlayerWiki

#endif
