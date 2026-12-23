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

#include "video_decoder.h"

namespace VideoPlayerWiki {
namespace {
constexpr int32_t PLAY_OK = 0;
constexpr int32_t PLAY_FAILED = -1;
constexpr int32_t PLAY_STOPPED = -2;
} // namespace

void Player::Stop()
{
    data_.Finish(PlaybackState::STOPPED);
}

int32_t Player::Release(VideoDecoder &decoder)
{
    // 工作线程退出后再销毁解码器。销毁期间回调上下文仍由Player持有。
    const bool released = decoder.Release();
    const PlaybackState state = data_.State();
    if (state == PlaybackState::STOPPED) {
        return PLAY_STOPPED;
    }
    return state == PlaybackState::FINISHED && released ? PLAY_OK : PLAY_FAILED;
}
} // namespace VideoPlayerWiki
