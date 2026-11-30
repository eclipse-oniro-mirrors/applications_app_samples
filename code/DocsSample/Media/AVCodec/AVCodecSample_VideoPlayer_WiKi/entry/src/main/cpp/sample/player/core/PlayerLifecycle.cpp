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

#include "av_codec_sample_log.h"
#include "video_decoder.h"

namespace VideoPlayerWiki {
bool Player::Prepare(VideoDecoder &decoder, OH_AVFormat *format, bool synchronous, bool surface,
    OHNativeWindow *window)
{
    if (data_.State() != PlaybackState::RUNNING) {
        return false;
    }
    if (window == nullptr) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Playback window is missing");
        return false;
    }
    OH_NativeWindow_CleanCache(window);
    if (surface && !CheckResult(OH_NativeWindow_NativeWindowHandleOpt(window, SET_TRANSFORM, NATIVEBUFFER_ROTATE_NONE),
        "Reset window transform")) {
        return false;
    }
    if (!CheckResult(OH_NativeWindow_NativeWindowSetScalingModeV2(window, OH_SCALING_MODE_SCALE_FIT_V2),
        "Set playback window scaling")) {
        return false;
    }
    return decoder.Configure(format, synchronous, surface ? window : nullptr) &&
        data_.State() == PlaybackState::RUNNING && decoder.Start();
}
} // namespace VideoPlayerWiki
