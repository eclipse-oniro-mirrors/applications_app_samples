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
constexpr uint32_t BITS_PER_BYTE = std::numeric_limits<uint8_t>::digits;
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
constexpr uint32_t VOL_ACCESS_AND_TYPE_BITS = 9;
constexpr uint32_t VOL_LAYER_IDENTIFIER_BITS = 7;
constexpr uint32_t VOL_ASPECT_RATIO_BITS = 4;
constexpr uint32_t VOL_EXTENDED_ASPECT_RATIO_BITS = 16;
constexpr uint32_t VOL_CHROMA_FORMAT_BITS = 2;
constexpr uint32_t VOL_VBV_PARAMETER_BITS = 79;
constexpr uint32_t VOL_SHAPE_BITS = 2;
constexpr uint32_t VOL_TIME_RESOLUTION_BITS = 16;
constexpr uint32_t VOL_DIMENSION_BITS = 13;
constexpr uint32_t GOV_HOUR_BITS = 5;
constexpr uint32_t GOV_MINUTE_BITS = 6;
constexpr uint32_t GOV_SECOND_BITS = 6;
constexpr uint32_t GOV_FLAGS_BITS = 2;
constexpr uint32_t VOP_CODING_TYPE_BITS = 2;
constexpr uint32_t MAX_VOP_TIME_BASE_INCREMENT = 64;
constexpr size_t MAX_HEADER_BYTES = 32;
constexpr double DURATION_ROUNDING_OFFSET_US = 0.5;

static_assert(SCAN_CHUNK_SIZE >= MAX_LEADING_ZERO_BYTES + START_CODE_SIZE);

bool CheckLeadingBytes(const uint8_t *chunk, int64_t count)
{
    return count <= MAX_LEADING_ZERO_BYTES &&
        std::all_of(chunk, chunk + count, [](uint8_t byte) { return byte == 0; });
}

class BitReader {
public:
    BitReader(const uint8_t *data, size_t size) : data_(data), sizeBits_(size * BITS_PER_BYTE) {}

    uint32_t Read(uint32_t bits);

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

uint32_t BitReader::Read(uint32_t bits)
{
    if (bits > std::numeric_limits<uint32_t>::digits || !Skip(bits)) {
        valid_ = false;
        return 0;
    }
    uint32_t result = 0;
    for (size_t i = position_ - bits; i < position_; ++i) {
        const size_t shift = BITS_PER_BYTE - 1 - i % BITS_PER_BYTE;
        result = (result << 1) | ((data_[i / BITS_PER_BYTE] >> shift) & 1U);
    }
    return result;
}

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
    if (bits.Read(VOL_ASPECT_RATIO_BITS) == EXTENDED_PIXEL_ASPECT_RATIO &&
        !bits.Skip(VOL_EXTENDED_ASPECT_RATIO_BITS)) {
        return false;
    }
    if (bits.Read(1) != 0) {
        if (bits.Read(VOL_CHROMA_FORMAT_BITS) != CHROMA_FORMAT_420 || !bits.Skip(1)) {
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
    if (!bits.Skip(VOL_ACCESS_AND_TYPE_BITS) || (bits.Read(1) != 0 && !bits.Skip(VOL_LAYER_IDENTIFIER_BITS)) ||
        !SkipVolAspectAndControl(bits)) {
        return false;
    }
    if (bits.Read(VOL_SHAPE_BITS) != RECTANGULAR_SHAPE || bits.Read(1) == 0) {
        return false;
    }
    vol.timeResolution = static_cast<int32_t>(bits.Read(VOL_TIME_RESOLUTION_BITS));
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
    vol.width = static_cast<int32_t>(bits.Read(VOL_DIMENSION_BITS));
    if (bits.Read(1) == 0) {
        return false;
    }
    vol.height = static_cast<int32_t>(bits.Read(VOL_DIMENSION_BITS));
    return vol.width > 0 && vol.height > 0 && bits.Read(1) != 0;
}

bool ReadGov(BitReader &bits, int64_t &secondsSinceMidnight)
{
    const uint32_t hours = bits.Read(GOV_HOUR_BITS);
    const uint32_t minutes = bits.Read(GOV_MINUTE_BITS);
    if (bits.Read(1) == 0) {
        return false;
    }
    const uint32_t seconds = bits.Read(GOV_SECOND_BITS);
    if (hours >= HOURS_PER_DAY || minutes >= MINUTES_PER_HOUR || seconds >= SECONDS_PER_MINUTE ||
        !bits.Skip(GOV_FLAGS_BITS)) {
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
    vop.type = bits.Read(VOP_CODING_TYPE_BITS);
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

    bool Build();

private:
    bool UpdateSamplePrefix(int64_t position, uint8_t code);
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

bool Mpeg4ElementaryStream::IndexBuilder::Build()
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
            rollingCode = (rollingCode << BITS_PER_BYTE) | chunk[i];
            const int64_t byteOffset = offset + static_cast<int64_t>(i);
            const bool hasStartCode = (rollingCode >> BITS_PER_BYTE) == START_CODE_PREFIX;
            if (!hasStartCode && previousStart < 0 && byteOffset - start_ >=
                MAX_LEADING_ZERO_BYTES + START_CODE_SIZE) {
                return false;
            }
            if (!hasStartCode) {
                continue;
            }
            const int64_t position = byteOffset - (START_CODE_SIZE - 1);
            const bool validStart = previousStart < 0 ? CheckLeadingBytes(chunk.data(), position - start_) :
                HandleStart(previousStart, previousCode, position);
            if (!validStart) {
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

bool Mpeg4ElementaryStream::IndexBuilder::UpdateSamplePrefix(int64_t position, uint8_t code)
{
    const bool isVolumePrefix = code <= VIDEO_OBJECT_LAYER_MAX || code == VISUAL_OBJECT_SEQUENCE ||
        code == VISUAL_OBJECT;
    const bool isGroupPrefix = code == GROUP_OF_VIDEO_OBJECT_PLANES;
    if (!isVolumePrefix && !isGroupPrefix) {
        return code == VIDEO_OBJECT_PLANE || code == USER_DATA || code == VISUAL_OBJECT_SEQUENCE_END;
    }
    if (!CloseSample(position)) {
        return false;
    }
    if (sampleStart_ < 0) {
        sampleStart_ = position;
    }
    if (isGroupPrefix) {
        groupPrefix_ = position;
    } else if (volumePrefix_ < 0) {
        volumePrefix_ = position;
    }
    return true;
}

bool Mpeg4ElementaryStream::IndexBuilder::HandleStart(int64_t position, uint8_t code, int64_t nextPosition)
{
    if (nextPosition - position < START_CODE_SIZE || !UpdateSamplePrefix(position, code)) {
        return false;
    }
    const bool isVol = code >= VIDEO_OBJECT_LAYER_MIN && code <= VIDEO_OBJECT_LAYER_MAX;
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
        vol_.timeResolution + DURATION_ROUNDING_OFFSET_US);
    return true;
}

Mpeg4ElementaryStream::Mpeg4ElementaryStream() : ElementaryVideoStream(Codec::MPEG4_PART2) {}

bool Mpeg4ElementaryStream::BuildIndex(int32_t fd, int64_t offset, int64_t end)
{
    IndexBuilder index(*this, fd, offset, end);
    return index.Build();
}
