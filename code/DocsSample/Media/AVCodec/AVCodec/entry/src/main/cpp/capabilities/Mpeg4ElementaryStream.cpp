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

#include "Mpeg4ElementaryStream.h"

#include <algorithm>
#include <array>
#include <limits>

namespace {
constexpr int32_t MICROSECONDS_PER_SECOND = 1'000'000;
constexpr size_t SCAN_CHUNK_SIZE = 64 * 1024;
constexpr int64_t MAX_CONFIG_SIZE = 64 * 1024;
constexpr int64_t START_CODE_SIZE = 4;
constexpr int64_t MAX_LEADING_ZERO_BYTES = 32;
constexpr uint32_t START_CODE_PREFIX = 0x000001;
constexpr uint8_t VIDEO_OBJECT_LAYER_MIN = 0x20;
constexpr uint8_t VIDEO_OBJECT_LAYER_MAX = 0x2F;
constexpr uint8_t VISUAL_OBJECT_SEQUENCE = 0xB0;
constexpr uint8_t VISUAL_OBJECT_SEQUENCE_END = 0xB1;
constexpr uint8_t USER_DATA = 0xB2;
constexpr uint8_t GROUP_OF_VIDEO_OBJECT_PLANES = 0xB3;
constexpr uint8_t VISUAL_OBJECT = 0xB5;
constexpr uint8_t VIDEO_OBJECT_PLANE = 0xB6;
constexpr uint32_t RECTANGULAR_SHAPE = 0;
constexpr uint32_t EXTENDED_PIXEL_ASPECT_RATIO = 15;
constexpr uint32_t CHROMA_FORMAT_420 = 1;
constexpr uint32_t INTRA_VOP = 0;
constexpr uint32_t BIDIRECTIONAL_VOP = 2;
constexpr uint32_t SECONDS_PER_MINUTE = 60;
constexpr uint32_t MINUTES_PER_HOUR = 60;
constexpr uint32_t HOURS_PER_DAY = 24;
constexpr uint32_t VOL_VBV_PARAMETER_BITS = 79;
constexpr uint32_t MAX_VOP_TIME_BASE_INCREMENT = 64;
constexpr size_t MAX_HEADER_BYTES = 32;

class BitReader {
public:
    BitReader(const uint8_t *data, size_t size) : data_(data), sizeBits_(size * 8) {}

    uint32_t Read(uint32_t bits)
    {
        if (bits > 32 || !Skip(bits)) {
            valid_ = false;
            return 0;
        }
        uint32_t result = 0;
        for (size_t i = position_ - bits; i < position_; ++i) {
            result = (result << 1) | ((data_[i / 8] >> (7 - i % 8)) & 1U);
        }
        return result;
    }

    bool Skip(uint32_t bits)
    {
        if (!valid_ || bits > sizeBits_ - position_) {
            valid_ = false;
            return false;
        }
        position_ += bits;
        return true;
    }

    bool Valid() const { return valid_; }

private:
    const uint8_t *data_;
    size_t sizeBits_;
    size_t position_ = 0;
    bool valid_ = true;
};

struct VolHeader {
    int32_t width = 0;
    int32_t height = 0;
    int32_t timeResolution = 0;
    uint32_t incrementBits = 0;
    int32_t fixedIncrement = 0;
};

uint32_t TimeIncrementBits(uint32_t resolution)
{
    uint32_t bits = 1;
    while ((1U << bits) < resolution) {
        ++bits;
    }
    return bits;
}

bool SkipVolAspectAndControl(BitReader &bits)
{
    if (bits.Read(4) == EXTENDED_PIXEL_ASPECT_RATIO && !bits.Skip(16)) {
        return false;
    }
    if (bits.Read(1) != 0) {
        if (bits.Read(2) != CHROMA_FORMAT_420 || !bits.Skip(1)) {
            return false;
        }
        if (bits.Read(1) != 0 && !bits.Skip(VOL_VBV_PARAMETER_BITS)) {
            return false;
        }
    }
    return bits.Valid();
}

bool ReadVol(BitReader &bits, VolHeader &vol)
{
    // 跳过random_accessible_vol、video_object_type_indication和可选的层版本。
    if (!bits.Skip(9) || (bits.Read(1) != 0 && !bits.Skip(7)) || !SkipVolAspectAndControl(bits)) {
        return false;
    }
    if (bits.Read(2) != RECTANGULAR_SHAPE || bits.Read(1) == 0) {
        return false;
    }
    vol.timeResolution = static_cast<int32_t>(bits.Read(16));
    if (vol.timeResolution == 0 || bits.Read(1) == 0) {
        return false;
    }
    vol.incrementBits = TimeIncrementBits(static_cast<uint32_t>(vol.timeResolution));
    if (bits.Read(1) != 0) {
        vol.fixedIncrement = static_cast<int32_t>(bits.Read(vol.incrementBits));
        if (vol.fixedIncrement <= 0 || vol.fixedIncrement >= vol.timeResolution) {
            return false;
        }
    }
    if (bits.Read(1) == 0) {
        return false;
    }
    vol.width = static_cast<int32_t>(bits.Read(13));
    if (bits.Read(1) == 0) {
        return false;
    }
    vol.height = static_cast<int32_t>(bits.Read(13));
    return vol.width > 0 && vol.height > 0 && bits.Read(1) != 0;
}

bool ReadGov(BitReader &bits, int64_t &secondsSinceMidnight)
{
    const uint32_t hours = bits.Read(5);
    const uint32_t minutes = bits.Read(6);
    if (bits.Read(1) == 0) {
        return false;
    }
    const uint32_t seconds = bits.Read(6);
    if (hours >= HOURS_PER_DAY || minutes >= MINUTES_PER_HOUR || seconds >= SECONDS_PER_MINUTE ||
        !bits.Skip(2)) {
        return false;
    }
    secondsSinceMidnight = ((hours * MINUTES_PER_HOUR) + minutes) * SECONDS_PER_MINUTE + seconds;
    return true;
}

struct VopHeader {
    uint32_t type = 0;
    uint32_t moduloTimeBase = 0;
    int32_t timeIncrement = 0;
};

bool ReadVop(BitReader &bits, const VolHeader &vol, VopHeader &vop)
{
    vop.type = bits.Read(2);
    if (vop.type > BIDIRECTIONAL_VOP) {
        return false;
    }
    while (bits.Read(1) != 0) {
        if (++vop.moduloTimeBase > MAX_VOP_TIME_BASE_INCREMENT) {
            return false;
        }
    }
    if (bits.Read(1) == 0) {
        return false;
    }
    vop.timeIncrement = static_cast<int32_t>(bits.Read(vol.incrementBits));
    return vop.timeIncrement < vol.timeResolution && bits.Read(1) != 0 && bits.Read(1) != 0;
}
} // namespace

class Mpeg4ElementaryStream::IndexBuilder {
public:
    IndexBuilder(Mpeg4ElementaryStream &stream, int32_t fd, int64_t start, int64_t end)
        : stream_(stream), fd_(fd), start_(start), end_(end) {}

    bool Build()
    {
        std::array<uint8_t, SCAN_CHUNK_SIZE> chunk;
        uint32_t rollingCode = std::numeric_limits<uint32_t>::max();
        int64_t previousStart = -1;
        uint8_t previousCode = 0;
        for (int64_t offset = start_; offset < end_;) {
            const size_t count = static_cast<size_t>(std::min<int64_t>(end_ - offset, chunk.size()));
            if (!ReadRange(fd_, offset, chunk.data(), count)) {
                return false;
            }
            for (size_t i = 0; i < count; ++i) {
                rollingCode = (rollingCode << 8) | chunk[i];
                if ((rollingCode >> 8) != START_CODE_PREFIX) {
                    if (previousStart < 0 && offset + static_cast<int64_t>(i) - start_ >=
                        MAX_LEADING_ZERO_BYTES + START_CODE_SIZE) {
                        return false;
                    }
                    continue;
                }
                const int64_t position = offset + static_cast<int64_t>(i) - (START_CODE_SIZE - 1);
                if (previousStart < 0) {
                    if (position - start_ > MAX_LEADING_ZERO_BYTES ||
                        std::any_of(chunk.begin(), chunk.begin() + (position - start_),
                            [](uint8_t byte) { return byte != 0; })) {
                        return false;
                    }
                } else if (!HandleStart(previousStart, previousCode, position)) {
                    return false;
                }
                previousStart = position;
                previousCode = static_cast<uint8_t>(rollingCode);
            }
            offset += static_cast<int64_t>(count);
        }
        return previousStart >= 0 && HandleStart(previousStart, previousCode, end_) &&
            CloseSample(end_) && FinishMetadata();
    }

private:
    bool HandleStart(int64_t position, uint8_t code, int64_t nextPosition);
    bool OpenPicture(int64_t position, BitReader &bits);
    bool CloseSample(int64_t end);
    bool SetVolume(BitReader &bits);
    bool ResolvePresentationTicks(const VopHeader &vop, int64_t &ticks);
    bool FinishMetadata();

    Mpeg4ElementaryStream &stream_;
    int32_t fd_;
    int64_t start_;
    int64_t end_;
    VolHeader vol_;
    int64_t volumePrefix_ = -1;
    int64_t groupPrefix_ = -1;
    int64_t sampleStart_ = -1;
    int64_t configOffset_ = 0;
    int32_t configSize_ = 0;
    int64_t groupTimeBase_ = -1;
    int64_t lastReferenceBase_ = 0;
    int64_t referenceBase_ = 0;
    int64_t previousReferenceTicks_ = -1;
    int64_t referenceTicks_ = -1;
    int64_t lastBTicks_ = -1;
    int64_t firstTicks_ = -1;
    int64_t maxTicks_ = -1;
};

bool Mpeg4ElementaryStream::IndexBuilder::HandleStart(int64_t position, uint8_t code, int64_t nextPosition)
{
    if (nextPosition - position < START_CODE_SIZE) {
        return false;
    }
    const bool isVol = code >= VIDEO_OBJECT_LAYER_MIN && code <= VIDEO_OBJECT_LAYER_MAX;
    if (code <= VIDEO_OBJECT_LAYER_MAX || code == VISUAL_OBJECT_SEQUENCE || code == VISUAL_OBJECT) {
        if (!CloseSample(position)) {
            return false;
        }
        if (sampleStart_ < 0) {
            sampleStart_ = position;
        }
        if (volumePrefix_ < 0) {
            volumePrefix_ = position;
        }
    } else if (code == GROUP_OF_VIDEO_OBJECT_PLANES) {
        if (!CloseSample(position)) {
            return false;
        }
        if (sampleStart_ < 0) {
            sampleStart_ = position;
        }
        groupPrefix_ = position;
    } else if (code != VIDEO_OBJECT_PLANE && code != USER_DATA && code != VISUAL_OBJECT_SEQUENCE_END) {
        return false;
    }
    if (!isVol && code != GROUP_OF_VIDEO_OBJECT_PLANES && code != VIDEO_OBJECT_PLANE) {
        return true;
    }
    std::array<uint8_t, MAX_HEADER_BYTES> data;
    const int64_t payload = position + START_CODE_SIZE;
    const size_t available = static_cast<size_t>(std::min<int64_t>(nextPosition - payload, data.size()));
    if (available == 0 || !ReadRange(fd_, payload, data.data(), available)) {
        return false;
    }
    BitReader bits(data.data(), available);
    if (isVol) {
        return SetVolume(bits);
    }
    if (code == GROUP_OF_VIDEO_OBJECT_PLANES) {
        return ReadGov(bits, groupTimeBase_);
    }
    return OpenPicture(position, bits);
}

bool Mpeg4ElementaryStream::IndexBuilder::SetVolume(BitReader &bits)
{
    VolHeader nextVolume;
    if (!ReadVol(bits, nextVolume)) {
        return false;
    }
    if (vol_.timeResolution != 0 && (vol_.width != nextVolume.width || vol_.height != nextVolume.height ||
        vol_.timeResolution != nextVolume.timeResolution || vol_.fixedIncrement != nextVolume.fixedIncrement)) {
        return false;
    }
    vol_ = nextVolume;
    return true;
}

bool Mpeg4ElementaryStream::IndexBuilder::ResolvePresentationTicks(const VopHeader &vop, int64_t &ticks)
{
    const int64_t resolution = vol_.timeResolution;
    if (vop.type == BIDIRECTIONAL_VOP) {
        ticks = (lastReferenceBase_ + vop.moduloTimeBase) * resolution + vop.timeIncrement;
        if (previousReferenceTicks_ < firstTicks_ || previousReferenceTicks_ < 0 || ticks <= previousReferenceTicks_ ||
            ticks >= referenceTicks_ || ticks <= lastBTicks_) {
            return false;
        }
        lastBTicks_ = ticks;
        return true;
    }

    lastReferenceBase_ = referenceBase_;
    if (groupTimeBase_ >= 0) {
        referenceBase_ = groupTimeBase_;
        groupTimeBase_ = -1;
    }
    referenceBase_ += vop.moduloTimeBase;
    ticks = referenceBase_ * resolution + vop.timeIncrement;
    if (ticks <= referenceTicks_) {
        return false;
    }
    previousReferenceTicks_ = referenceTicks_;
    referenceTicks_ = ticks;
    lastBTicks_ = -1;
    return true;
}

bool Mpeg4ElementaryStream::IndexBuilder::OpenPicture(int64_t position, BitReader &bits)
{
    if (vol_.timeResolution == 0 || !CloseSample(position) || stream_.samples_.size() >= MAX_SAMPLE_COUNT) {
        return false;
    }
    VopHeader vop;
    if (!ReadVop(bits, vol_, vop) || (stream_.samples_.empty() && vop.type != INTRA_VOP)) {
        return false;
    }
    int64_t ticks = 0;
    if (!ResolvePresentationTicks(vop, ticks)) {
        return false;
    }
    if (firstTicks_ < 0) {
        firstTicks_ = ticks;
    }
    maxTicks_ = std::max(maxTicks_, ticks);
    IndexedSample sample;
    if (volumePrefix_ >= 0) {
        const int64_t configEnd = groupPrefix_ >= volumePrefix_ ? groupPrefix_ : position;
        const int64_t configSize = configEnd - volumePrefix_;
        if (configSize == 0 || configSize > MAX_CONFIG_SIZE) {
            return false;
        }
        configOffset_ = volumePrefix_;
        configSize_ = static_cast<int32_t>(configSize);
    } else {
        sample.configOffset = configOffset_;
        sample.configSize = configSize_;
    }
    sample.sample.offset = sampleStart_ >= 0 ? sampleStart_ : position;
    sample.sample.ptsUs = (ticks - firstTicks_) * MICROSECONDS_PER_SECOND / vol_.timeResolution;
    sample.sample.keyFrame = vop.type == INTRA_VOP;
    stream_.samples_.push_back(sample);
    sampleStart_ = -1;
    volumePrefix_ = -1;
    groupPrefix_ = -1;
    return true;
}

bool Mpeg4ElementaryStream::IndexBuilder::CloseSample(int64_t end)
{
    if (stream_.samples_.empty() || stream_.samples_.back().sample.size != 0) {
        return true;
    }
    Sample &sample = stream_.samples_.back().sample;
    const int64_t byteCount = end - sample.offset;
    if (byteCount <= START_CODE_SIZE || byteCount > std::numeric_limits<int32_t>::max()) {
        return false;
    }
    sample.size = static_cast<int32_t>(byteCount);
    return true;
}

bool Mpeg4ElementaryStream::IndexBuilder::FinishMetadata()
{
    if (stream_.samples_.empty() || vol_.timeResolution == 0) {
        return false;
    }
    const int64_t spanTicks = maxTicks_ - firstTicks_;
    const int64_t intervals = static_cast<int64_t>(stream_.samples_.size()) - 1;
    const double frameTicks = intervals > 0 ? static_cast<double>(spanTicks) / static_cast<double>(intervals) :
        std::max(1, vol_.fixedIncrement);
    if (frameTicks <= 0) {
        return false;
    }
    stream_.metadata_.width = vol_.width;
    stream_.metadata_.height = vol_.height;
    stream_.metadata_.frameRate = vol_.timeResolution / frameTicks;
    stream_.metadata_.durationUs =
        static_cast<int64_t>((static_cast<double>(spanTicks) + frameTicks) * MICROSECONDS_PER_SECOND /
        vol_.timeResolution + 0.5);
    return true;
}

Mpeg4ElementaryStream::Mpeg4ElementaryStream() : ElementaryVideoStream(Codec::MPEG4_PART2) {}

bool Mpeg4ElementaryStream::BuildIndex(int32_t fd, int64_t offset, int64_t end)
{
    IndexBuilder index(*this, fd, offset, end);
    return index.Build();
}
