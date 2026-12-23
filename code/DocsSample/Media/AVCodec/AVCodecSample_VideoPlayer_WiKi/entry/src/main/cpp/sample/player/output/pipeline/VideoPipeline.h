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

#ifndef AVCODEC_WIKI_VIDEO_PIPELINE_H
#define AVCODEC_WIKI_VIDEO_PIPELINE_H

#include <thread>
#include "codec_user_data.h"
#include "demuxer.h"
#include "video_decoder.h"

namespace VideoPlayerWiki {
class BufferRenderer;
class VideoFramePacer;

// 输入线程提交视频样本，输出线程读取解码结果和送显。
class VideoPipeline {
public:
    VideoPipeline(CodecUserData &data, Demuxer &demuxer, VideoDecoder &decoder, bool synchronous)
        : data_(data), demuxer_(demuxer), decoder_(decoder), synchronous_(synchronous) {}

    PlaybackState Run(OHNativeWindow *window, bool directSurface, int32_t rotation);

private:
    CodecBuffer WaitForBuffer(BufferPort port);
    void VideoDecInputThread();
    void VideoDecOutputThread(OHNativeWindow *window, bool directSurface, int32_t rotation);
    bool ShowOutput(CodecBuffer output, const OH_AVCodecBufferAttr &attr, VideoFramePacer &pacer,
        BufferRenderer *renderer);
    bool CopyOutput(BufferRenderer &renderer, OH_AVBuffer *buffer, const OH_AVCodecBufferAttr &attr);
    void Join();

    CodecUserData &data_;
    Demuxer &demuxer_;
    VideoDecoder &decoder_;
    const bool synchronous_;
    std::thread inputThread_;
    std::thread outputThread_;
};
} // namespace VideoPlayerWiki

#endif
