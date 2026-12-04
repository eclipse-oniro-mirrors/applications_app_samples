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

#include "Recorder.h"

#include "av_codec_sample_log.h"

namespace RecorderWiki {
namespace {
constexpr int64_t NS_PER_US = 1'000;
} // namespace

void Recorder::VideoOutputThread()
{
    while (data_.IsRunning()) {
        const CodecBuffer output = TakeBuffer(BufferPort::OUTPUT);
        if (output.buffer == nullptr) {
            continue;
        }
        OH_AVCodecBufferAttr attr {};
        const bool read = CheckResult(OH_AVBuffer_GetBufferAttr(output.buffer, &attr),
            "Read video output attributes");
        const bool eos = read && (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
        const bool written = read && (attr.size == 0 || WriteSample(output.buffer, attr));
        // EOS索引在停止编码器时回收。
        const bool returned = eos || encoder_.FreeOutput(output.index);
        if (!written || !returned) {
            data_.Finish(OutputState::FAILED);
            return;
        }
        if (eos) {
            OH_LOG_Print(LOG_APP, LOG_INFO, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Video encoder reached EOS");
            data_.Finish(OutputState::EOS);
            return;
        }
    }
}

bool Recorder::WriteSample(OH_AVBuffer *buffer, OH_AVCodecBufferAttr attr)
{
    if (attr.size < 0 || attr.offset < 0 || attr.pts < 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Invalid encoded sample attributes");
        return false;
    }
    attr.flags &= ~static_cast<uint32_t>(AVCODEC_BUFFER_FLAGS_EOS);
    const bool codecData = (attr.flags & AVCODEC_BUFFER_FLAGS_CODEC_DATA) != 0;
    if (codecData) {
        attr.pts = 0;
    } else if (config_.surface) {
        // 相机Surface时间戳为纳秒，封装接口使用从首帧起算的微秒。
        if (!wroteVideoFrame_) {
            firstFrameTimeNs_ = attr.pts;
        }
        attr.pts = (attr.pts - firstFrameTimeNs_) / NS_PER_US;
    }
    if (!CheckResult(OH_AVBuffer_SetBufferAttr(buffer, &attr), "Set MP4 sample attributes") ||
        !muxer_.WriteVideo(buffer)) {
        return false;
    }
    wroteVideoFrame_ = wroteVideoFrame_ || !codecData;
    return true;
}
} // namespace RecorderWiki
