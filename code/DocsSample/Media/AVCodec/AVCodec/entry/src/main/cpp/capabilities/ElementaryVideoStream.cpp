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

#include "ElementaryVideoStream.h"

#include <cerrno>
#include <limits>
#include <new>
#include <unistd.h>

namespace {
constexpr int64_t MAX_STREAM_SIZE = 512 * 1024 * 1024;
}

bool ElementaryVideoStream::ReadRange(int32_t fd, int64_t offset, uint8_t *destination, size_t size)
{
    size_t done = 0;
    while (done < size) {
        const ssize_t result = pread(fd, destination + done, size - done, offset + static_cast<int64_t>(done));
        if (result < 0 && errno == EINTR) {
            continue;
        }
        if (result <= 0) {
            return false;
        }
        done += static_cast<size_t>(result);
    }
    return true;
}

ElementaryVideoStream::ElementaryVideoStream(Codec codec) : codec_(codec) {}

bool ElementaryVideoStream::Open(int32_t fd, int64_t offset, int64_t size)
{
    metadata_ = {};
    samples_.clear();
    cursor_ = 0;
    currentConfigSize_ = 0;
    seekStartPtsUs_ = 0;
    fd_ = -1;
    if (fd < 0 || offset < 0 || size <= 0 || size > MAX_STREAM_SIZE ||
        offset > std::numeric_limits<int64_t>::max() - size) {
        return false;
    }
    bool indexed = false;
    try {
        indexed = BuildIndex(fd, offset, offset + size);
    } catch (const std::bad_alloc &) {
        indexed = false;
    }
    if (!indexed) {
        metadata_ = {};
        samples_.clear();
        return false;
    }
    fd_ = fd;
    SetCurrent(true);
    return true;
}

const ElementaryVideoStream::Metadata &ElementaryVideoStream::GetMetadata() const
{
    return metadata_;
}

ElementaryVideoStream::Codec ElementaryVideoStream::GetCodec() const
{
    return codec_;
}

const ElementaryVideoStream::Sample *ElementaryVideoStream::Peek() const
{
    return cursor_ < samples_.size() ? &current_ : nullptr;
}

bool ElementaryVideoStream::ReadSample(uint8_t *destination, int32_t capacity) const
{
    if (Peek() == nullptr) {
        return false;
    }
    return ReadIndexedSample(fd_, samples_[cursor_], currentConfigSize_, destination, capacity);
}

bool ElementaryVideoStream::ReadIndexedSample(int32_t fd, const IndexedSample &indexed, int32_t configSize,
    uint8_t *destination, int32_t capacity)
{
    if (destination == nullptr || capacity < indexed.sample.size + configSize) {
        return false;
    }
    if (configSize > 0 && !ReadRange(fd, indexed.configOffset, destination, static_cast<size_t>(configSize))) {
        return false;
    }
    return ReadRange(fd, indexed.sample.offset, destination + configSize,
        static_cast<size_t>(indexed.sample.size));
}

void ElementaryVideoStream::Advance()
{
    if (cursor_ < samples_.size()) {
        do {
            ++cursor_;
        } while (cursor_ < samples_.size() && samples_[cursor_].sample.ptsUs < seekStartPtsUs_);
        SetCurrent(false);
    }
}

void ElementaryVideoStream::SetCurrent(bool restart)
{
    if (cursor_ < samples_.size()) {
        const IndexedSample &indexed = samples_[cursor_];
        current_ = indexed.sample;
        currentConfigSize_ = restart ? indexed.configSize : 0;
        current_.size += currentConfigSize_;
    }
}

size_t ElementaryVideoStream::FindSyncSample(int64_t positionUs, SeekMode mode) const
{
    if (positionUs < 0) {
        return samples_.size();
    }
    size_t previous = samples_.size();
    size_t next = samples_.size();
    for (size_t i = 0; i < samples_.size(); ++i) {
        const Sample &sample = samples_[i].sample;
        if (!sample.keyFrame) {
            continue;
        }
        if (sample.ptsUs <= positionUs) {
            previous = i;
        }
        if (sample.ptsUs >= positionUs) {
            next = i;
            break;
        }
    }
    if (mode == SeekMode::NEXT_SYNC ||
        (mode == SeekMode::CLOSEST_SYNC && next < samples_.size() &&
        (previous == samples_.size() || samples_[next].sample.ptsUs - positionUs <
        positionUs - samples_[previous].sample.ptsUs))) {
        return next;
    }
    return previous;
}

bool ElementaryVideoStream::Seek(int64_t positionUs, SeekMode mode)
{
    const size_t chosen = FindSyncSample(positionUs, mode);
    if (chosen == samples_.size()) {
        return false;
    }
    cursor_ = chosen;
    // 跳转后的前导B帧还依赖跳转前的参考帧，跳过这些帧。
    seekStartPtsUs_ = samples_[chosen].sample.ptsUs;
    SetCurrent(true);
    return true;
}

bool ElementaryVideoStream::ReadClosestSyncSample(int32_t fd, int64_t positionUs, uint8_t *destination,
    int32_t capacity, Sample &sample) const
{
    const size_t chosen = FindSyncSample(positionUs, SeekMode::CLOSEST_SYNC);
    if (chosen == samples_.size()) {
        return false;
    }
    const IndexedSample &indexed = samples_[chosen];
    if (!ReadIndexedSample(fd, indexed, indexed.configSize, destination, capacity)) {
        return false;
    }
    sample = indexed.sample;
    sample.size += indexed.configSize;
    return true;
}
