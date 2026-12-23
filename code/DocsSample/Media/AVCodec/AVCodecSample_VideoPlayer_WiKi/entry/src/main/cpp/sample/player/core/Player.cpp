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

#include "Player.h"

#include "demuxer.h"
#include "video_decoder.h"
#include "VideoPipeline.h"

namespace VideoPlayerWiki {
int32_t Player::Play(int32_t fd, int64_t size, bool synchronous, bool surface, OHNativeWindow *window)
{
    Demuxer demuxer;
    VideoDecoder decoder(data_);
    if (data_.State() == PlaybackState::RUNNING) {
        const MediaFormat format = demuxer.Open(fd, size);
        if (format == nullptr || !Prepare(decoder, format.get(), synchronous, surface, window)) {
            data_.Finish(PlaybackState::FAILED);
        } else {
            int32_t rotation = 0;
            OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_ROTATION, &rotation);
            VideoPipeline pipeline(data_, demuxer, decoder, synchronous);
            pipeline.Run(window, surface, rotation);
        }
    }
    return Release(decoder);
}
} // namespace VideoPlayerWiki
