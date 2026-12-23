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

#include "sample_callback.h"
#include "av_codec_sample_log.h"
#include "codec_user_data.h"

namespace VideoPlayerWiki {
namespace {
void OnError(OH_AVCodec *, int32_t code, void *data)
{
    CheckResult(code, "Video decoder callback");
    static_cast<CodecUserData *>(data)->Finish(PlaybackState::FAILED);
}

void OnStreamChanged(OH_AVCodec *, OH_AVFormat *, void *data)
{
    static_cast<CodecUserData *>(data)->MarkFormatChanged();
}

void OnInputBuffer(OH_AVCodec *, uint32_t index, OH_AVBuffer *buffer, void *data)
{
    static_cast<CodecUserData *>(data)->PushBuffer(BufferPort::INPUT, {index, buffer});
}

void OnOutputBuffer(OH_AVCodec *, uint32_t index, OH_AVBuffer *buffer, void *data)
{
    static_cast<CodecUserData *>(data)->PushBuffer(BufferPort::OUTPUT, {index, buffer});
}
} // namespace

OH_AVCodecCallback GetVideoDecoderCallbacks()
{
    return {OnError, OnStreamChanged, OnInputBuffer, OnOutputBuffer};
}
} // namespace VideoPlayerWiki
