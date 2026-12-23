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

#include <exception>
#include "av_codec_sample_log.h"

namespace VideoPlayerWiki {
namespace {
using namespace std::chrono_literals;
constexpr auto BUFFER_WAIT_TIMEOUT = 10s;
constexpr auto SYNC_QUERY_TIMEOUT = 5ms;
constexpr int64_t SYNC_QUERY_TIMEOUT_US =
    std::chrono::duration_cast<std::chrono::microseconds>(SYNC_QUERY_TIMEOUT).count();
} // namespace

PlaybackState VideoPipeline::Run(OHNativeWindow *window, bool directSurface, int32_t rotation)
{
    try {
        inputThread_ = std::thread([this] { VideoDecInputThread(); });
        outputThread_ = std::thread([this, window, directSurface, rotation] {
            VideoDecOutputThread(window, directSurface, rotation);
        });
    } catch (const std::exception &) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Start video playback workers failed");
        data_.Finish(PlaybackState::FAILED);
    }
    Join();
    return data_.State();
}

void VideoPipeline::Join()
{
    if (inputThread_.joinable()) {
        inputThread_.join();
    }
    if (outputThread_.joinable()) {
        outputThread_.join();
    }
}

CodecBuffer VideoPipeline::WaitForBuffer(BufferPort port)
{
    const auto deadline = CodecUserData::Clock::now() + BUFFER_WAIT_TIMEOUT;
    if (!synchronous_) {
        return data_.TakeBuffer(port, deadline);
    }
    // 同步查询有超时，取消后可以及时退出工作线程。
    while (data_.State() == PlaybackState::RUNNING && CodecUserData::Clock::now() < deadline) {
        const CodecBuffer buffer = decoder_.QueryBuffer(port, SYNC_QUERY_TIMEOUT_US);
        if (buffer.buffer != nullptr) {
            return buffer;
        }
    }
    return {};
}

void VideoPipeline::VideoDecInputThread()
{
    while (data_.State() == PlaybackState::RUNNING) {
        const CodecBuffer input = WaitForBuffer(BufferPort::INPUT);
        if (input.buffer == nullptr) {
            continue;
        }
        if (data_.State() != PlaybackState::RUNNING) {
            break;
        }
        OH_AVCodecBufferAttr attr {};
        if (!demuxer_.ReadVideoSample(input.buffer) ||
            !CheckResult(OH_AVBuffer_GetBufferAttr(input.buffer, &attr), "Read video sample attributes") ||
            !decoder_.PushInput(input.index)) {
            data_.Finish(PlaybackState::FAILED);
            break;
        }
        if ((attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0) {
            break;
        }
    }
}
} // namespace VideoPlayerWiki
