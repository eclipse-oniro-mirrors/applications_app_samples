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

#include <algorithm>
#include <chrono>
#include <limits>
#include "av_codec_sample_log.h"

namespace RecorderWiki {
namespace {
constexpr int64_t NS_PER_US = 1000;
constexpr int32_t YUV420_SUBSAMPLING = 2;
constexpr std::chrono::seconds INPUT_TIMEOUT {5};
using CameraImage = std::unique_ptr<OH_ImageNative, decltype(&OH_ImageNative_Release)>;
} // namespace

void Recorder::VideoInputThread()
{
    auto lastFrame = std::chrono::steady_clock::now();
    while (data_.IsRunning()) {
        const CameraImage image(receiver_->ReadLatest(), OH_ImageNative_Release);
        if (image != nullptr) {
            const auto input = TakeInput();
            if (input.buffer != nullptr) {
                if (!SubmitImage(image.get(), input)) {
                    data_.Finish(OutputState::FAILED);
                    return;
                }
                lastFrame = std::chrono::steady_clock::now();
            }
        }
        if (inputStopping_) {
            if (!SubmitInputEos()) {
                data_.Finish(OutputState::FAILED);
            }
            return;
        }
        if (std::chrono::steady_clock::now() - lastFrame > INPUT_TIMEOUT) {
            OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Camera buffer input timed out");
            data_.Finish(OutputState::FAILED);
        }
    }
}

bool Recorder::SubmitImage(OH_ImageNative *image, CodecBuffer input)
{
    if (inputStride_ == 0 && !encoder_.ReadInputLayout(inputStride_, inputSliceHeight_)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Read encoder input layout failed");
        return false;
    }
    int64_t timestampNs = 0;
    if (!CheckResult(OH_ImageNative_GetTimestamp(image, &timestampNs), "Read camera timestamp") ||
        timestampNs < 0 || !receiver_->Copy(image, input.buffer, inputStride_, inputSliceHeight_)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Copy camera frame failed");
        return false;
    }
    if (firstInputTimeNs_ < 0) {
        firstInputTimeNs_ = timestampNs;
    }
    lastInputPtsUs_ = std::max(lastInputPtsUs_ + 1, (timestampNs - firstInputTimeNs_) / NS_PER_US);
    const int64_t lumaSize = static_cast<int64_t>(inputStride_) * inputSliceHeight_;
    const int64_t size = lumaSize + lumaSize / YUV420_SUBSAMPLING;
    if (size <= 0 || size > std::numeric_limits<int32_t>::max()) {
        return false;
    }
    OH_AVCodecBufferAttr attr {};
    attr.pts = lastInputPtsUs_;
    attr.size = static_cast<int32_t>(size);
    return encoder_.PushInput(input, attr);
}

bool Recorder::SubmitInputEos()
{
    const auto deadline = std::chrono::steady_clock::now() + INPUT_TIMEOUT;
    while (data_.IsRunning() && std::chrono::steady_clock::now() < deadline) {
        const auto input = TakeBuffer(BufferPort::INPUT);
        if (input.buffer != nullptr) {
            OH_AVCodecBufferAttr attr {};
            attr.pts = std::max<int64_t>(lastInputPtsUs_, 0);
            attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
            return encoder_.PushInput(input, attr);
        }
    }
    OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Submit video Buffer EOS timed out");
    return false;
}

CodecBuffer Recorder::TakeInput()
{
    const auto deadline = std::chrono::steady_clock::now() + INPUT_TIMEOUT;
    while (data_.IsRunning() && !inputStopping_ && std::chrono::steady_clock::now() < deadline) {
        const auto input = TakeBuffer(BufferPort::INPUT);
        if (input.buffer != nullptr) {
            return input;
        }
    }
    return {};
}
} // namespace RecorderWiki
