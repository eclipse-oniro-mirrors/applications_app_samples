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

#include "codec_user_data.h"
#include "av_codec_sample_log.h"

namespace VideoPlayerWiki {
void CodecUserData::PushBuffer(BufferPort port, CodecBuffer buffer)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (state_ != PlaybackState::RUNNING) {
            return;
        }
        BufferQueue &queue = port == BufferPort::INPUT ? inputBuffers_ : outputBuffers_;
        if (buffer.buffer == nullptr || queue.count == queue.entries.size()) {
            OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Invalid decoder buffer callback");
            state_ = PlaybackState::FAILED;
        } else {
            queue.entries[(queue.readIndex + queue.count) % queue.entries.size()] = buffer;
            ++queue.count;
        }
    }
    changed_.notify_all();
}

CodecBuffer CodecUserData::TakeBuffer(BufferPort port, Clock::time_point deadline)
{
    std::unique_lock<std::mutex> lock(mutex_);
    BufferQueue &queue = port == BufferPort::INPUT ? inputBuffers_ : outputBuffers_;
    changed_.wait_until(lock, deadline, [this, &queue] {
        return state_ != PlaybackState::RUNNING || queue.count != 0;
    });
    if (state_ != PlaybackState::RUNNING || queue.count == 0) {
        return {};
    }
    CodecBuffer buffer = queue.entries[queue.readIndex];
    queue.readIndex = (queue.readIndex + 1) % queue.entries.size();
    --queue.count;
    return buffer;
}

void CodecUserData::MarkFormatChanged()
{
    std::lock_guard<std::mutex> lock(mutex_);
    formatChanged_ = true;
}

bool CodecUserData::TakeFormatChanged()
{
    std::lock_guard<std::mutex> lock(mutex_);
    const bool changed = formatChanged_;
    formatChanged_ = false;
    return changed;
}

void CodecUserData::Finish(PlaybackState state)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (state_ == PlaybackState::RUNNING) {
            state_ = state;
        }
    }
    changed_.notify_all();
}

PlaybackState CodecUserData::State() const
{
    std::lock_guard<std::mutex> lock(mutex_);
    return state_;
}

bool CodecUserData::WaitUntil(Clock::time_point deadline)
{
    std::unique_lock<std::mutex> lock(mutex_);
    return !changed_.wait_until(lock, deadline, [this] { return state_ != PlaybackState::RUNNING; });
}
} // namespace VideoPlayerWiki
