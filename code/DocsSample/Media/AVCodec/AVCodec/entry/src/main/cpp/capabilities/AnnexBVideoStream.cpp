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

#include "AnnexBVideoStream.h"

#include <algorithm>
#include <array>
#include <limits>

namespace {
constexpr size_t SCAN_CHUNK = 64 * 1024;
constexpr size_t HEADER_LIMIT = 1024;
constexpr uint32_t MAX_DIMENSION = 16384;
constexpr int64_t CLOCK_RATE = 1000000;
constexpr int64_t DEFAULT_FRAME_RATE = 30;
constexpr uint32_t UNREADABLE = std::numeric_limits<uint32_t>::max();

class RbspReader {
public:
    RbspReader(const uint8_t *input, size_t size)
    {
        size_t zeros = 0;
        for (size_t i = 0; i < size; ++i) {
            if (zeros == 2 && input[i] == 3) {
                zeros = 0;
                continue;
            }
            bytes_[count_++] = input[i];
            zeros = input[i] == 0 ? zeros + 1 : 0;
        }
    }

    uint32_t Read(size_t count)
    {
        if (count > 32 || !Skip(count)) {
            return UNREADABLE;
        }
        uint32_t value = 0;
        for (size_t position = bit_ - count; position < bit_; ++position) {
            value = (value << 1) | ((bytes_[position / 8] >> (7 - position % 8)) & 1U);
        }
        return value;
    }

    bool Skip(size_t count)
    {
        if (count > count_ * 8 - bit_) {
            return false;
        }
        bit_ += count;
        return true;
    }

    uint32_t Ue()
    {
        size_t zeros = 0;
        uint32_t value = Read(1);
        while (value == 0 && zeros < 31) {
            ++zeros;
            value = Read(1);
        }
        if (value != 1) {
            return UNREADABLE;
        }
        const uint32_t suffix = Read(zeros);
        return suffix == UNREADABLE ? UNREADABLE : ((1U << zeros) - 1) + suffix;
    }

    int32_t Se()
    {
        const uint32_t value = Ue();
        return value == UNREADABLE ? std::numeric_limits<int32_t>::min() :
            ((value & 1U) != 0 ? static_cast<int32_t>((value + 1) / 2) : -static_cast<int32_t>(value / 2));
    }

private:
    std::array<uint8_t, HEADER_LIMIT> bytes_ {};
    size_t count_ = 0;
    size_t bit_ = 0;
};

bool ReadCrop(RbspReader &bits, uint32_t present, uint64_t &width, uint64_t &height,
    uint32_t unitX, uint32_t unitY)
{
    if (present == 0) {
        return true;
    }
    const auto left = bits.Ue();
    const auto right = bits.Ue();
    const auto top = bits.Ue();
    const auto bottom = bits.Ue();
    const uint64_t cropX = (static_cast<uint64_t>(left) + right) * unitX;
    const uint64_t cropY = (static_cast<uint64_t>(top) + bottom) * unitY;
    if (present != 1 || cropX >= width || cropY >= height) {
        return false;
    }
    width -= cropX;
    height -= cropY;
    return true;
}

bool SetDimensions(uint64_t width, uint64_t height, ElementaryVideoStream::Metadata &metadata)
{
    if (width == 0 || height == 0 || width > MAX_DIMENSION || height > MAX_DIMENSION) {
        return false;
    }
    metadata.width = static_cast<int32_t>(width);
    metadata.height = static_cast<int32_t>(height);
    return true;
}

bool SkipScalingList(RbspReader &bits, size_t count)
{
    int32_t last = 8;
    int32_t next = 8;
    for (size_t i = 0; i < count; ++i) {
        if (next != 0) {
            const auto delta = bits.Se();
            if (delta < -128 || delta > 127) {
                return false;
            }
            next = (last + delta + 256) % 256;
        }
        last = next == 0 ? last : next;
    }
    return true;
}

bool ReadAvcChroma(RbspReader &bits, uint32_t profile, uint32_t &chroma)
{
    constexpr std::array<uint32_t, 14> extended {44, 83, 86, 100, 110, 118, 122, 128, 134, 135, 138, 139, 144, 244};
    if (std::find(extended.begin(), extended.end(), profile) == extended.end()) {
        return profile == 66 || profile == 77 || profile == 88;
    }
    chroma = bits.Ue();
    if (chroma > 3 || (chroma == 3 && !bits.Skip(1)) || bits.Ue() > 6 || bits.Ue() > 6 || !bits.Skip(1)) {
        return false;
    }
    const uint32_t scaling = bits.Read(1);
    if (scaling != 1) {
        return scaling == 0;
    }
    for (size_t i = 0; i < (chroma == 3 ? 12U : 8U); ++i) {
        const uint32_t present = bits.Read(1);
        if (present > 1 || (present == 1 && !SkipScalingList(bits, i < 6 ? 16 : 64))) {
            return false;
        }
    }
    return true;
}

bool SkipAvcOrder(RbspReader &bits)
{
    if (bits.Ue() > 12) {
        return false;
    }
    const uint32_t type = bits.Ue();
    if (type == 0) {
        return bits.Ue() <= 12;
    }
    if (type != 1) {
        return type == 2;
    }
    constexpr int32_t invalidSigned = std::numeric_limits<int32_t>::min();
    if (!bits.Skip(1) || bits.Se() == invalidSigned || bits.Se() == invalidSigned) {
        return false;
    }
    const uint32_t entries = bits.Ue();
    if (entries > 255) {
        return false;
    }
    for (uint32_t i = 0; i < entries; ++i) {
        if (bits.Se() == invalidSigned) {
            return false;
        }
    }
    return true;
}

bool ReadAvcDimensions(RbspReader &bits, ElementaryVideoStream::Metadata &metadata)
{
    const uint32_t profile = bits.Read(8);
    uint32_t chroma = 1;
    if (!bits.Skip(16) || bits.Ue() > 31 || !ReadAvcChroma(bits, profile, chroma) ||
        !SkipAvcOrder(bits) || bits.Ue() > 16 || !bits.Skip(1)) {
        return false;
    }
    uint64_t width = (static_cast<uint64_t>(bits.Ue()) + 1) * 16;
    const uint64_t mapUnits = static_cast<uint64_t>(bits.Ue()) + 1;
    const uint32_t frameOnly = bits.Read(1);
    if (frameOnly > 1 || (frameOnly == 0 && !bits.Skip(1)) || !bits.Skip(1) ||
        width > MAX_DIMENSION || mapUnits > MAX_DIMENSION / 16) {
        return false;
    }
    const uint32_t framesPerMapUnit = 2 - frameOnly;
    uint64_t height = mapUnits * 16 * framesPerMapUnit;
    const uint32_t unitX = chroma == 1 || chroma == 2 ? 2 : 1;
    const uint32_t unitY = (chroma == 1 ? 2 : 1) * framesPerMapUnit;
    return ReadCrop(bits, bits.Read(1), width, height, unitX, unitY) && SetDimensions(width, height, metadata);
}

bool SkipHevcProfile(RbspReader &bits, uint32_t layers)
{
    if (layers > 6 || !bits.Skip(96)) {
        return false;
    }
    std::array<uint32_t, 6> flags {};
    for (uint32_t i = 0; i < layers; ++i) {
        flags[i] = bits.Read(2);
        if (flags[i] > 3) {
            return false;
        }
    }
    if (layers != 0 && !bits.Skip((8 - layers) * 2)) {
        return false;
    }
    for (uint32_t i = 0; i < layers; ++i) {
        const size_t profileBits = (flags[i] & 2U) != 0 ? 88 : 0;
        const size_t levelBits = (flags[i] & 1U) != 0 ? 8 : 0;
        if (!bits.Skip(profileBits + levelBits)) {
            return false;
        }
    }
    return true;
}

bool ReadHevcDimensions(RbspReader &bits, ElementaryVideoStream::Metadata &metadata)
{
    if (!bits.Skip(4)) {
        return false;
    }
    const uint32_t layers = bits.Read(3);
    if (!bits.Skip(1) || !SkipHevcProfile(bits, layers) || bits.Ue() > 15) {
        return false;
    }
    const uint32_t chroma = bits.Ue();
    if (chroma > 3 || (chroma == 3 && !bits.Skip(1))) {
        return false;
    }
    uint64_t width = bits.Ue();
    uint64_t height = bits.Ue();
    const uint32_t unitX = chroma == 1 || chroma == 2 ? 2 : 1;
    const uint32_t unitY = chroma == 1 ? 2 : 1;
    return width <= MAX_DIMENSION && height <= MAX_DIMENSION &&
        ReadCrop(bits, bits.Read(1), width, height, unitX, unitY) && SetDimensions(width, height, metadata);
}
} // namespace

class AnnexBVideoStream::IndexBuilder {
public:
    IndexBuilder(AnnexBVideoStream &stream, int32_t fd, int64_t end)
        : stream_(stream), fd_(fd), end_(end), hevc_(stream.GetCodec() == Codec::HEVC) {}

    bool Scan(int64_t begin);

private:
    bool Consume(int64_t start, int64_t payload, int64_t next);
    bool StartFrame(int64_t start, bool key);
    bool CloseFrame(int64_t end);

    AnnexBVideoStream &stream_;
    int32_t fd_;
    int64_t end_;
    bool hevc_;
    int64_t prefix_ = -1;
    int64_t config_ = -1;
    int32_t configSize_ = 0;
    int64_t newConfig_ = -1;
    uint32_t configFlags_ = 0;
    int64_t picture_ = -1;
};

bool AnnexBVideoStream::IndexBuilder::Scan(int64_t begin)
{
    std::array<uint8_t, SCAN_CHUNK> buffer {};
    int64_t start = -1;
    int64_t payload = -1;
    size_t zeros = 0;
    for (int64_t position = begin; position < end_;) {
        const auto size = static_cast<size_t>(std::min<int64_t>(end_ - position, buffer.size()));
        if (!ReadRange(fd_, position, buffer.data(), size)) {
            return false;
        }
        for (size_t i = 0; i < size; ++i) {
            if (buffer[i] == 0) {
                ++zeros;
                continue;
            }
            if (buffer[i] == 1 && zeros >= 2) {
                const int64_t next = position + static_cast<int64_t>(i) -
                    static_cast<int64_t>(std::min<size_t>(zeros, 3));
                if ((start < 0 && next - begin > 64) || (start >= 0 && !Consume(start, payload, next))) {
                    return false;
                }
                start = next;
                payload = position + static_cast<int64_t>(i) + 1;
            } else if (start < 0) {
                return false;
            }
            zeros = 0;
        }
        position += size;
    }
    if (start < 0 || !Consume(start, payload, end_) || !CloseFrame(prefix_ < 0 ? end_ : prefix_)) {
        return false;
    }
    stream_.metadata_.frameRate = DEFAULT_FRAME_RATE;
    stream_.metadata_.durationUs = static_cast<int64_t>(stream_.samples_.size()) * CLOCK_RATE / DEFAULT_FRAME_RATE;
    return !stream_.samples_.empty();
}

bool AnnexBVideoStream::IndexBuilder::Consume(int64_t start, int64_t payload, int64_t next)
{
    const auto headerSize = hevc_ ? 2U : 1U;
    std::array<uint8_t, HEADER_LIMIT> bytes {};
    const auto count = static_cast<size_t>(std::min<int64_t>(next - payload, bytes.size()));
    if (next <= payload || count < headerSize || !ReadRange(fd_, payload, bytes.data(), count) ||
        (bytes[0] & 0x80U) != 0 || (hevc_ && (bytes[1] & 7U) == 0)) {
        return false;
    }
    const uint32_t type = hevc_ ? (bytes[0] >> 1) & 63U : bytes[0] & 31U;
    const bool sps = type == (hevc_ ? 33U : 7U);
    const bool pps = type == (hevc_ ? 34U : 8U);
    const bool vps = hevc_ && type == 32;
    const bool vcl = hevc_ ? type < 32 : type == 1 || type == 5;
    RbspReader bits(bytes.data() + headerSize, count - headerSize);
    if (sps || pps || vps) {
        if (newConfig_ < 0) {
            newConfig_ = start;
        }
        configFlags_ |= sps ? 1U : pps ? 2U : 4U;
        if (sps) {
            Metadata metadata;
            if (!(hevc_ ? ReadHevcDimensions(bits, metadata) : ReadAvcDimensions(bits, metadata))) {
                return false;
            }
            if (stream_.metadata_.width == 0) {
                stream_.metadata_ = metadata;
            }
        }
    }
    if ((sps || pps || vps || type == (hevc_ ? 35U : 9U) || type == (hevc_ ? 39U : 6U)) && prefix_ < 0) {
        prefix_ = start;
    }
    if (!vcl) {
        return true;
    }
    const uint32_t first = hevc_ ? bits.Read(1) : bits.Ue();
    if (first == UNREADABLE) {
        return false;
    }
    if (!(hevc_ ? first == 1 : first == 0)) {
        return picture_ >= 0 && prefix_ < 0;
    }
    return StartFrame(start, hevc_ ? type >= 16 && type <= 21 : type == 5);
}

bool AnnexBVideoStream::IndexBuilder::StartFrame(int64_t start, bool key)
{
    const int64_t offset = prefix_ < 0 ? start : prefix_;
    const uint32_t required = hevc_ ? 7 : 3;
    bool containsConfig = false;
    if (newConfig_ >= 0 && configFlags_ == required) {
        const int64_t size = start - newConfig_;
        if (size <= 0 || size > static_cast<int64_t>(SCAN_CHUNK)) {
            return false;
        }
        config_ = newConfig_;
        configSize_ = static_cast<int32_t>(size);
        containsConfig = true;
    }
    newConfig_ = -1;
    configFlags_ = 0;
    if (config_ < 0 || !CloseFrame(offset) || stream_.samples_.size() >= MAX_SAMPLE_COUNT ||
        (stream_.samples_.empty() && !key)) {
        return false;
    }
    IndexedSample sample;
    sample.sample.offset = offset;
    sample.sample.ptsUs = static_cast<int64_t>(stream_.samples_.size()) * CLOCK_RATE / DEFAULT_FRAME_RATE;
    sample.sample.keyFrame = key;
    if (key && !containsConfig) {
        sample.configOffset = config_;
        sample.configSize = configSize_;
    }
    stream_.samples_.push_back(sample);
    picture_ = start;
    prefix_ = -1;
    return true;
}

bool AnnexBVideoStream::IndexBuilder::CloseFrame(int64_t end)
{
    if (stream_.samples_.empty()) {
        return true;
    }
    auto &frame = stream_.samples_.back();
    const int64_t size = end - frame.sample.offset;
    if (size <= 0 || size > std::numeric_limits<int32_t>::max() - frame.configSize) {
        return false;
    }
    frame.sample.size = static_cast<int32_t>(size);
    return true;
}

bool AnnexBVideoStream::BuildIndex(int32_t fd, int64_t offset, int64_t end)
{
    return IndexBuilder(*this, fd, end).Scan(offset);
}
