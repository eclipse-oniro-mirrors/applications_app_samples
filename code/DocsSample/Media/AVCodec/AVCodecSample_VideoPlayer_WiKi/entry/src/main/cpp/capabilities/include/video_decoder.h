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

#ifndef AVCODEC_WIKI_VIDEO_DECODER_H
#define AVCODEC_WIKI_VIDEO_DECODER_H

#include <multimedia/player_framework/native_avcodec_base.h>
#include <native_window/external_window.h>
#include "codec_user_data.h"

namespace VideoPlayerWiki {
class VideoDecoder {
public:
    explicit VideoDecoder(CodecUserData &data) : data_(data) {}
    ~VideoDecoder();

    bool Configure(OH_AVFormat *trackFormat, bool synchronous, OHNativeWindow *surface);
    bool Start();
    bool Release();
    CodecBuffer QueryBuffer(BufferPort port, int64_t timeoutUs);
    bool PushInput(uint32_t index) const;
    bool FreeOutput(uint32_t index) const;
    bool RenderOutput(uint32_t index, int64_t targetNs) const;
    OH_AVFormat *GetOutputDescription() const;

private:
    CodecUserData &data_;
    OH_AVCodec *decoder_ = nullptr;
    bool started_ = false;
};
} // namespace VideoPlayerWiki

#endif
