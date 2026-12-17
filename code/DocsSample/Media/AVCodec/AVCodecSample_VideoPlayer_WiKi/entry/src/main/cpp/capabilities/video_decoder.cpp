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

#include "video_decoder.h"

#include <memory>
#include <multimedia/player_framework/native_avcodec_videodecoder.h>
#include "av_codec_sample_log.h"
#include "sample_callback.h"

namespace VideoPlayerWiki {
namespace {
using FormatPtr = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;

bool SetDecodeFormat(OH_AVFormat *format, OH_AVFormat *trackFormat, bool synchronous, bool directSurface)
{
    if (synchronous && !OH_AVFormat_SetIntValue(format, OH_MD_KEY_ENABLE_SYNC_MODE, true)) {
        return false;
    }
    uint8_t *codecConfig = nullptr;
    size_t codecConfigSize = 0;
    if (OH_AVFormat_GetBuffer(trackFormat, OH_MD_KEY_CODEC_CONFIG, &codecConfig, &codecConfigSize) &&
        codecConfig != nullptr && codecConfigSize > 0 &&
        !OH_AVFormat_SetBuffer(format, OH_MD_KEY_CODEC_CONFIG, codecConfig, codecConfigSize)) {
        return false;
    }
    if (directSurface) {
        int32_t rotation = 0;
        OH_AVFormat_GetIntValue(trackFormat, OH_MD_KEY_ROTATION, &rotation);
        return OH_AVFormat_SetIntValue(format, OH_MD_KEY_ROTATION, rotation);
    }
    return OH_AVFormat_SetIntValue(format, OH_MD_KEY_PIXEL_FORMAT, AV_PIXEL_FORMAT_NV12);
}
} // namespace

VideoDecoder::~VideoDecoder()
{
    Release();
}

bool VideoDecoder::Configure(OH_AVFormat *trackFormat, bool synchronous, OHNativeWindow *surface)
{
    const char *mime = nullptr;
    int32_t width = 0;
    int32_t height = 0;
    if (!OH_AVFormat_GetStringValue(trackFormat, OH_MD_KEY_CODEC_MIME, &mime) || mime == nullptr ||
        !OH_AVFormat_GetIntValue(trackFormat, OH_MD_KEY_WIDTH, &width) || width <= 0 ||
        !OH_AVFormat_GetIntValue(trackFormat, OH_MD_KEY_HEIGHT, &height) || height <= 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Read video track format failed");
        return false;
    }
    decoder_ = OH_VideoDecoder_CreateByMime(mime);
    const FormatPtr format(OH_AVFormat_CreateVideoFormat(mime, width, height), OH_AVFormat_Destroy);
    if (decoder_ == nullptr || format == nullptr || !SetDecodeFormat(format.get(), trackFormat, synchronous,
        surface != nullptr)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Create video decoder or format failed");
        return false;
    }
    if (!CheckResult(OH_VideoDecoder_Configure(decoder_, format.get()), "Configure video decoder")) {
        return false;
    }
    if (surface != nullptr && !CheckResult(OH_VideoDecoder_SetSurface(decoder_, surface), "Set decoder surface")) {
        return false;
    }
    if (!synchronous && !CheckResult(OH_VideoDecoder_RegisterCallback(decoder_, GetVideoDecoderCallbacks(), &data_),
        "Register decoder callbacks")) {
        return false;
    }
    return CheckResult(OH_VideoDecoder_Prepare(decoder_), "Prepare video decoder");
}

bool VideoDecoder::Start()
{
    started_ = CheckResult(OH_VideoDecoder_Start(decoder_), "Start video decoder");
    return started_;
}

bool VideoDecoder::Release()
{
    if (decoder_ == nullptr) {
        return true;
    }
    const bool stopped = !started_ || CheckResult(OH_VideoDecoder_Stop(decoder_), "Stop video decoder");
    const bool destroyed = CheckResult(OH_VideoDecoder_Destroy(decoder_), "Destroy video decoder");
    decoder_ = nullptr;
    started_ = false;
    return stopped && destroyed;
}

CodecBuffer VideoDecoder::QueryBuffer(BufferPort port, int64_t timeoutUs)
{
    CodecBuffer result;
    const bool input = port == BufferPort::INPUT;
    const int32_t code = input ? OH_VideoDecoder_QueryInputBuffer(decoder_, &result.index, timeoutUs) :
        OH_VideoDecoder_QueryOutputBuffer(decoder_, &result.index, timeoutUs);
    if (code == AV_ERR_STREAM_CHANGED && !input) {
        data_.MarkFormatChanged();
        return {};
    }
    if (code == AV_ERR_TRY_AGAIN_LATER) {
        return {};
    }
    if (!CheckResult(code, input ? "Query decoder input" : "Query decoder output")) {
        data_.Finish(PlaybackState::FAILED);
        return {};
    }
    result.buffer = input ? OH_VideoDecoder_GetInputBuffer(decoder_, result.index) :
        OH_VideoDecoder_GetOutputBuffer(decoder_, result.index);
    if (result.buffer == nullptr) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Get queried decoder buffer failed");
        data_.Finish(PlaybackState::FAILED);
    }
    return result;
}

bool VideoDecoder::PushInput(uint32_t index) const
{
    return CheckResult(OH_VideoDecoder_PushInputBuffer(decoder_, index), "Submit video sample");
}

bool VideoDecoder::FreeOutput(uint32_t index) const
{
    return CheckResult(OH_VideoDecoder_FreeOutputBuffer(decoder_, index), "Return decoded buffer");
}

bool VideoDecoder::RenderOutput(uint32_t index, int64_t targetNs) const
{
    return CheckResult(OH_VideoDecoder_RenderOutputBufferAtTime(decoder_, index, targetNs), "Render surface frame");
}

OH_AVFormat *VideoDecoder::GetOutputDescription() const
{
    return OH_VideoDecoder_GetOutputDescription(decoder_);
}
} // namespace VideoPlayerWiki
