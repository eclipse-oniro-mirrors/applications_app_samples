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

#ifndef AVCODEC_VIDEO_RECORDER_RECORDER_H
#define AVCODEC_VIDEO_RECORDER_RECORDER_H

#include <atomic>
#include <memory>
#include <thread>
#include "camera_session.h"
#include "codec_user_data.h"
#include "muxer.h"
#include "RecorderFrameReceiver.h"
#include "video_encoder.h"

namespace VideoRecorder {
class Recorder {
public:
    ~Recorder();

    bool Start(int32_t fd, CameraSession &camera, bool synchronous, bool surface);
    bool Stop();

private:
    uint64_t Prepare(int32_t fd, const VideoConfig &config);
    bool StartThreads();
    bool SendEos();
    CodecBuffer TakeBuffer(BufferPort port);
    CodecBuffer TakeInput();
    void VideoInputThread();
    bool SubmitImage(OH_ImageNative *image, CodecBuffer input);
    bool SubmitInputEos();
    void VideoOutputThread();
    bool WriteSample(OH_AVBuffer *buffer, OH_AVCodecBufferAttr attr);
    bool Release();

    // 编码器持有回调上下文的地址，销毁编码器后才能释放上下文。
    CodecUserData data_;
    VideoEncoder encoder_;
    Muxer muxer_;
    CameraSession *camera_ = nullptr;
    std::unique_ptr<FrameReceiver> receiver_;
    std::thread videoInputThread_;
    std::thread videoOutputThread_;
    std::atomic<bool> inputStopping_ {false};
    VideoConfig config_ {};
    int32_t fd_ = -1;
    int32_t inputStride_ = 0;
    int32_t inputSliceHeight_ = 0;
    int64_t firstInputTimeNs_ = -1;
    int64_t lastInputPtsUs_ = -1;

    // 输出线程在归还Buffer前更新这些字段。停止线程在Join后读取。
    bool wroteVideoFrame_ = false;
    int64_t firstFrameTimeNs_ = 0;
};
} // namespace VideoRecorder

#endif
