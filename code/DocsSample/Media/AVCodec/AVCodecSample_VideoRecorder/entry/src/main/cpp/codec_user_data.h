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

#ifndef AVCODEC_VIDEO_RECORDER_CODEC_USER_DATA_H
#define AVCODEC_VIDEO_RECORDER_CODEC_USER_DATA_H

#include <array>
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <multimedia/player_framework/native_avbuffer.h>

namespace VideoRecorder {
inline constexpr size_t CODEC_QUEUE_CAPACITY = 32;

enum class OutputState { RUNNING, EOS, FAILED };
enum class BufferPort { INPUT, OUTPUT };

struct CodecBuffer {
    uint32_t index = 0;
    OH_AVBuffer *buffer = nullptr;
};

class CodecUserData {
public:
    void Push(BufferPort port, CodecBuffer buffer);
    CodecBuffer Take(BufferPort port, std::chrono::milliseconds timeout);
    void Finish(OutputState state);
    bool WaitForEos(std::chrono::seconds timeout);
    bool IsRunning();

private:
    struct Queue {
        std::array<CodecBuffer, CODEC_QUEUE_CAPACITY> buffers {};
        size_t first = 0;
        size_t count = 0;
    };

    Queue &GetQueue(BufferPort port);
    std::mutex mutex_;
    std::condition_variable changed_;
    Queue inputs_;
    Queue outputs_;
    OutputState state_ = OutputState::RUNNING;
};
} // namespace VideoRecorder
#endif
