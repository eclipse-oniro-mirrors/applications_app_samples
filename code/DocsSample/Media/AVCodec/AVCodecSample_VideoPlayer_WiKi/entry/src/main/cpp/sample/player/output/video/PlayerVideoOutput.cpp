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

#include "VideoPipeline.h"

#include "BufferRenderer.h"
#include "VideoFramePacer.h"
#include "av_codec_sample_log.h"

namespace VideoPlayerWiki {
void VideoPipeline::VideoDecOutputThread(OHNativeWindow *window, bool directSurface, int32_t rotation)
{
    VideoFramePacer pacer;
    BufferRenderer renderer(window, rotation);
    bool shownFrame = false;
    while (data_.State() == PlaybackState::RUNNING) {
        const CodecBuffer output = WaitForBuffer(BufferPort::OUTPUT);
        if (data_.State() != PlaybackState::RUNNING) {
            break;
        }
        if (output.buffer == nullptr) {
            OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Video decoder made no progress");
            data_.Finish(PlaybackState::FAILED);
            break;
        }
        OH_AVCodecBufferAttr attr {};
        if (!CheckResult(OH_AVBuffer_GetBufferAttr(output.buffer, &attr), "Read decoded frame attributes")) {
            data_.Finish(PlaybackState::FAILED);
            break;
        }
        const bool eos = (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
        const bool codecData = (attr.flags & AVCODEC_BUFFER_FLAGS_CODEC_DATA) != 0;
        const bool frame = !codecData && (attr.size > 0 || (directSurface && !eos));
        // EOS如果带图像，先按普通帧送显。空EOS由解码器销毁时回收。
        const bool handled = frame ? ShowOutput(output, attr, pacer, directSurface ? nullptr : &renderer) :
            eos || decoder_.FreeOutput(output.index);
        if (!handled) {
            data_.Finish(PlaybackState::FAILED);
            break;
        }
        shownFrame = shownFrame || frame;
        if (eos) {
            const bool drained = shownFrame && (!directSurface || pacer.WaitForSurfaceTail(data_));
            data_.Finish(drained ? PlaybackState::FINISHED : PlaybackState::FAILED);
            OH_LOG_Print(LOG_APP, LOG_INFO, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Video decoder reached EOS");
            break;
        }
    }
}

bool VideoPipeline::ShowOutput(CodecBuffer output, const OH_AVCodecBufferAttr &attr, VideoFramePacer &pacer,
    BufferRenderer *renderer)
{
    int64_t presentTimeNs = 0;
    if (!pacer.WaitForFrame(attr.pts, renderer == nullptr, data_, presentTimeNs)) {
        return false;
    }
    if (renderer != nullptr) {
        return CopyOutput(*renderer, output.buffer, attr) && decoder_.FreeOutput(output.index);
    }
    if (!decoder_.RenderOutput(output.index, presentTimeNs)) {
        return false;
    }
    pacer.RecordSurfaceFrame(presentTimeNs);
    return true;
}

bool VideoPipeline::CopyOutput(BufferRenderer &renderer, OH_AVBuffer *buffer, const OH_AVCodecBufferAttr &attr)
{
    if (data_.TakeFormatChanged()) {
        const MediaFormat format(decoder_.GetOutputDescription(), OH_AVFormat_Destroy);
        if (format == nullptr || !renderer.Configure(format.get())) {
            return false;
        }
    }
    return renderer.Present(buffer, attr);
}
} // namespace VideoPlayerWiki
