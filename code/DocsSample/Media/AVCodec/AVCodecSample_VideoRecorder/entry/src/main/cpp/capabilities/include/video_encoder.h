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

#ifndef AVCODEC_VIDEO_RECORDER_VIDEO_ENCODER_H
#define AVCODEC_VIDEO_RECORDER_VIDEO_ENCODER_H

#include <cstdint>
#include <multimedia/player_framework/native_avcodec_base.h>
#include <native_window/external_window.h>

namespace VideoRecorder {
class CodecUserData;
enum class BufferPort;
struct CodecBuffer;

struct VideoConfig {
    int32_t width = 0;
    int32_t height = 0;
    int32_t frameRate = 0;
    bool synchronous = false;
    bool surface = true;
};

class VideoEncoder {
public:
    ~VideoEncoder();

    bool Prepare(const VideoConfig &config, CodecUserData &data);
    uint64_t GetSurfaceId() const;
    bool Start();
    bool NotifyEndOfStream() const;
    CodecBuffer Query(BufferPort port, int64_t timeoutUs, CodecUserData &data) const;
    bool ReadInputLayout(int32_t &stride, int32_t &sliceHeight) const;
    bool PushInput(CodecBuffer input, const OH_AVCodecBufferAttr &attr) const;
    bool FreeOutput(uint32_t index) const;
    bool Release();

private:
    OH_AVCodec *encoder_ = nullptr;
    OHNativeWindow *window_ = nullptr;
    bool started_ = false;
};
} // namespace VideoRecorder

#endif
