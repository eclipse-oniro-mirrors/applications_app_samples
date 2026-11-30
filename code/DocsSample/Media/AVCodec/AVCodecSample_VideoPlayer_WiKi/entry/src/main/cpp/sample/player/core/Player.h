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

#ifndef AVCODEC_WIKI_PLAYER_H
#define AVCODEC_WIKI_PLAYER_H

#include <cstdint>
#include <native_window/external_window.h>
#include "codec_user_data.h"

namespace VideoPlayerWiki {
class VideoDecoder;

// 一个Player负责一次播放。Play返回前等输入和输出线程退出，调用方可以在其他线程请求Stop。
class Player {
public:
    int32_t Play(int32_t fd, int64_t size, bool synchronous, bool surface, OHNativeWindow *window);
    void Stop();

private:
    bool Prepare(VideoDecoder &decoder, OH_AVFormat *format, bool synchronous, bool surface, OHNativeWindow *window);
    int32_t Release(VideoDecoder &decoder);

    CodecUserData data_;
};
} // namespace VideoPlayerWiki

#endif
