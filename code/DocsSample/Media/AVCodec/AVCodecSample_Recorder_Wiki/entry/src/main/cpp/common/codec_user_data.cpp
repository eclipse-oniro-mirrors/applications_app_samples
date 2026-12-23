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

namespace RecorderWiki {
CodecUserData::Queue &CodecUserData::GetQueue(BufferPort port)
{
    return port == BufferPort::INPUT ? inputs_ : outputs_;
}

void CodecUserData::Push(BufferPort port, CodecBuffer buffer)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (state_ != OutputState::RUNNING) {
            return;
        }
        auto &queue = GetQueue(port);
        if (buffer.buffer == nullptr || queue.count == queue.buffers.size()) {
            OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Invalid encoder buffer callback");
            state_ = OutputState::FAILED;
        } else {
            queue.buffers[(queue.first + queue.count) % queue.buffers.size()] = buffer;
            ++queue.count;
        }
    }
    changed_.notify_all();
}

CodecBuffer CodecUserData::Take(BufferPort port, std::chrono::milliseconds timeout)
{
    std::unique_lock<std::mutex> lock(mutex_);
    auto &queue = GetQueue(port);
    changed_.wait_for(lock, timeout, [this, port] { return state_ != OutputState::RUNNING || GetQueue(port).count; });
    if (state_ != OutputState::RUNNING || queue.count == 0) {
        return {};
    }
    const CodecBuffer buffer = queue.buffers[queue.first];
    queue.first = (queue.first + 1) % queue.buffers.size();
    --queue.count;
    return buffer;
}

void CodecUserData::Finish(OutputState state)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (state_ == OutputState::RUNNING) {
            state_ = state;
        }
    }
    changed_.notify_all();
}

bool CodecUserData::WaitForEos(std::chrono::seconds timeout)
{
    std::unique_lock<std::mutex> lock(mutex_);
    if (!changed_.wait_for(lock, timeout, [this] { return state_ != OutputState::RUNNING; })) {
        state_ = OutputState::FAILED;
        lock.unlock();
        changed_.notify_all();
        return false;
    }
    return state_ == OutputState::EOS;
}

bool CodecUserData::IsRunning()
{
    std::lock_guard<std::mutex> lock(mutex_);
    return state_ == OutputState::RUNNING;
}
} // namespace RecorderWiki
