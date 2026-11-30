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

#ifndef AVCODEC_WIKI_CODEC_USER_DATA_H
#define AVCODEC_WIKI_CODEC_USER_DATA_H

#include <array>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <mutex>
#include <multimedia/player_framework/native_avbuffer.h>

namespace VideoPlayerWiki {
inline constexpr size_t CODEC_QUEUE_CAPACITY = 32;

enum class BufferPort : uint8_t { INPUT, OUTPUT };
enum class PlaybackState : uint8_t { RUNNING, STOPPED, FAILED, FINISHED };

struct CodecBuffer {
    uint32_t index = 0;
    OH_AVBuffer *buffer = nullptr;
};

// 解码器持有Buffer，回调队列只负责把借用的Buffer和索引交接给工作线程。
class CodecUserData {
public:
    using Clock = std::chrono::steady_clock;

    void PushBuffer(BufferPort port, CodecBuffer buffer);
    CodecBuffer TakeBuffer(BufferPort port, Clock::time_point deadline);
    void MarkFormatChanged();
    bool TakeFormatChanged();
    void Finish(PlaybackState state);
    PlaybackState State() const;
    bool WaitUntil(Clock::time_point deadline);

private:
    struct BufferQueue {
        std::array<CodecBuffer, CODEC_QUEUE_CAPACITY> entries {};
        size_t readIndex = 0;
        size_t count = 0;
    };

    mutable std::mutex mutex_;
    std::condition_variable changed_;
    BufferQueue inputBuffers_;
    BufferQueue outputBuffers_;
    PlaybackState state_ = PlaybackState::RUNNING;
    bool formatChanged_ = true;
};
} // namespace VideoPlayerWiki

#endif
