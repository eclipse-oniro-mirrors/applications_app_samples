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

#include "Mpeg2ElementaryStream.h"

#include <algorithm>
#include <array>
#include <limits>

namespace {
constexpr int64_t START_CODE_SIZE = 4;
constexpr uint32_t START_CODE_PREFIX = 0x000001;
constexpr size_t SCAN_CHUNK_SIZE = 64 * 1024;
constexpr size_t MAX_LEADING_ZERO_BYTES = 32;
constexpr int64_t MAX_CONFIG_SIZE = 64 * 1024;
constexpr int64_t MICROSECONDS_PER_SECOND = 1'000'000;
constexpr uint8_t PICTURE_START = 0x00;
constexpr uint8_t FIRST_SLICE = 0x01;
constexpr uint8_t LAST_SLICE = 0xAF;
constexpr uint8_t USER_DATA = 0xB2;
constexpr uint8_t SEQUENCE_HEADER = 0xB3;
constexpr uint8_t EXTENSION_START = 0xB5;
constexpr uint8_t SEQUENCE_END = 0xB7;
constexpr uint8_t GROUP_START = 0xB8;
constexpr uint32_t SEQUENCE_EXTENSION = 1;
constexpr uint32_t QUANT_MATRIX_EXTENSION = 3;
constexpr uint32_t SEQUENCE_SCALABLE_EXTENSION = 5;
constexpr uint32_t PICTURE_CODING_EXTENSION = 8;
constexpr uint32_t PICTURE_SPATIAL_SCALABLE_EXTENSION = 9;
constexpr uint32_t PICTURE_TEMPORAL_SCALABLE_EXTENSION = 10;
constexpr uint32_t INTRA_PICTURE = 1;
constexpr uint32_t BIDIRECTIONAL_PICTURE = 3;
constexpr uint32_t FRAME_PICTURE = 3;
constexpr int64_t TEMPORAL_REFERENCE_PERIOD = 1'024;
constexpr size_t BITS_PER_BYTE = 8;
constexpr size_t SIZE_FIELD_BITS = 12;
constexpr size_t SEQUENCE_HEADER_BYTES = 8;
constexpr size_t SEQUENCE_EXTENSION_BYTES = 6;
constexpr size_t PICTURE_HEADER_BYTES = 4;
constexpr size_t PICTURE_CODING_EXTENSION_BYTES = 5;
constexpr size_t GROUP_HEADER_BYTES = 4;

struct FrameRate {
    uint32_t numerator = 0;
    uint32_t denominator = 1;
};

constexpr std::array<FrameRate, 9> FRAME_RATES {{
    {0, 1}, {24'000, 1'001}, {24, 1}, {25, 1}, {30'000, 1'001}, {30, 1}, {50, 1}, {60'000, 1'001}, {60, 1}
}};

struct SequenceParameters {
    int32_t width = 0;
    int32_t height = 0;
    FrameRate rate;
    uint32_t chromaFormat = 0;
    bool progressive = false;
};

// 调用方先核对固定长度的头部，再读取ISO/IEC 13818-2定义的位字段。
uint32_t ReadBits(const uint8_t *bytes, size_t offset, size_t count)
{
    uint32_t value = 0;
    for (size_t bit = offset; bit < offset + count; ++bit) {
        const size_t shift = BITS_PER_BYTE - 1 - bit % BITS_PER_BYTE;
        value = (value << 1) | ((bytes[bit / BITS_PER_BYTE] >> shift) & 1U);
    }
    return value;
}

bool ParseSequenceHeader(const uint8_t *bytes, SequenceParameters &sequence)
{
    constexpr size_t frameRateCodeOffset = 28;
    constexpr size_t frameRateCodeBits = 4;
    constexpr size_t bitRateMarkerOffset = 50;
    const uint32_t rateCode = ReadBits(bytes, frameRateCodeOffset, frameRateCodeBits);
    if (rateCode == 0 || rateCode >= FRAME_RATES.size() || ReadBits(bytes, bitRateMarkerOffset, 1) != 1) {
        return false;
    }
    sequence = {};
    sequence.width = static_cast<int32_t>(ReadBits(bytes, 0, SIZE_FIELD_BITS));
    sequence.height = static_cast<int32_t>(ReadBits(bytes, SIZE_FIELD_BITS, SIZE_FIELD_BITS));
    sequence.rate = FRAME_RATES[rateCode];
    return true;
}

bool ParseSequenceExtension(const uint8_t *bytes, SequenceParameters &sequence)
{
    constexpr size_t progressiveSequenceOffset = 12;
    constexpr size_t chromaFormatOffset = 13;
    constexpr size_t chromaFormatBits = 2;
    constexpr size_t horizontalSizeExtensionOffset = 15;
    constexpr size_t verticalSizeExtensionOffset = 17;
    constexpr size_t sizeExtensionBits = 2;
    constexpr size_t extensionMarkerOffset = 31;
    constexpr size_t frameRateNumeratorOffset = 41;
    constexpr size_t frameRateNumeratorBits = 2;
    constexpr size_t frameRateDenominatorOffset = 43;
    constexpr size_t frameRateDenominatorBits = 5;
    if (ReadBits(bytes, extensionMarkerOffset, 1) != 1) {
        return false;
    }
    sequence.progressive = ReadBits(bytes, progressiveSequenceOffset, 1) != 0;
    sequence.chromaFormat = ReadBits(bytes, chromaFormatOffset, chromaFormatBits);
    sequence.width |= static_cast<int32_t>(
        ReadBits(bytes, horizontalSizeExtensionOffset, sizeExtensionBits) << SIZE_FIELD_BITS);
    sequence.height |= static_cast<int32_t>(
        ReadBits(bytes, verticalSizeExtensionOffset, sizeExtensionBits) << SIZE_FIELD_BITS);
    sequence.rate.numerator *= ReadBits(bytes, frameRateNumeratorOffset, frameRateNumeratorBits) + 1;
    sequence.rate.denominator *= ReadBits(bytes, frameRateDenominatorOffset, frameRateDenominatorBits) + 1;
    return sequence.width > 0 && sequence.height > 0 && sequence.chromaFormat != 0;
}

bool MatchesSequence(const SequenceParameters &first, const SequenceParameters &next)
{
    return first.width == next.width && first.height == next.height &&
        first.chromaFormat == next.chromaFormat && first.progressive == next.progressive &&
        static_cast<uint64_t>(first.rate.numerator) * next.rate.denominator ==
        static_cast<uint64_t>(next.rate.numerator) * first.rate.denominator;
}

int64_t UnwrapReference(int64_t reference, int64_t previous)
{
    if (reference <= previous) {
        reference += (1 + (previous - reference) / TEMPORAL_REFERENCE_PERIOD) * TEMPORAL_REFERENCE_PERIOD;
    }
    return reference;
}
} // 匿名命名空间

class Mpeg2ElementaryStream::IndexBuilder {
public:
    IndexBuilder(Mpeg2ElementaryStream &stream, int32_t fd, int64_t start, int64_t end);
    bool Build();

private:
    bool Scan();
    bool ValidateFirstStart(int64_t position, uint8_t code) const;
    bool HandleStart(int64_t position, uint8_t code, int64_t nextPosition);
    bool BeginSequence(int64_t position, int64_t nextPosition);
    bool BeginGroup(int64_t position, int64_t nextPosition);
    bool EndSequence(int64_t nextPosition);
    bool ReadExtension(int64_t position, int64_t nextPosition);
    bool SetSequence(const uint8_t *bytes);
    bool ReadPictureExtension(const uint8_t *bytes);
    bool BeginPicture(int64_t position, int64_t nextPosition);
    bool FinishPicture(int64_t end);
    bool SetSampleRange(int64_t pictureStart);
    bool GetDisplayFrame(uint32_t temporalReference, uint32_t pictureType, int64_t &frame);
    int64_t ToMicros(int64_t frame) const;

    Mpeg2ElementaryStream &stream_;
    int32_t fd_;
    int64_t start_;
    int64_t end_;
    SequenceParameters sequence_;
    SequenceParameters pendingSequence_;
    IndexedSample current_;
    int64_t prefixStart_ = -1;
    int64_t groupStart_ = -1;
    int64_t sequenceStart_ = -1;
    int64_t configOffset_ = 0;
    int32_t configSize_ = 0;
    int64_t groupBase_ = 0;
    int64_t firstFrame_ = -1;
    int64_t maxFrame_ = -1;
    int64_t previousReference_ = -1;
    int64_t latestReference_ = -1;
    int64_t lastBFrame_ = -1;
    bool sequenceReady_ = false;
    bool groupPending_ = true;
    bool groupBroken_ = false;
    bool hasPicture_ = false;
    bool hasPictureExtension_ = false;
    bool hasSlice_ = false;
    bool discardPicture_ = false;
};

Mpeg2ElementaryStream::IndexBuilder::IndexBuilder(Mpeg2ElementaryStream &stream, int32_t fd, int64_t start,
    int64_t end)
    : stream_(stream), fd_(fd), start_(start), end_(end)
{
}

bool Mpeg2ElementaryStream::IndexBuilder::Scan()
{
    std::array<uint8_t, SCAN_CHUNK_SIZE> chunk;
    uint32_t window = std::numeric_limits<uint32_t>::max();
    int64_t previous = -1;
    uint8_t previousCode = 0;
    for (int64_t begin = start_; begin < end_;) {
        const size_t count = static_cast<size_t>(std::min<int64_t>(end_ - begin, chunk.size()));
        if (!ReadRange(fd_, begin, chunk.data(), count)) {
            return false;
        }
        for (size_t i = 0; i < count; ++i) {
            window = (window << BITS_PER_BYTE) | chunk[i];
            if ((window >> BITS_PER_BYTE) != START_CODE_PREFIX) {
                continue;
            }
            const int64_t position = begin + static_cast<int64_t>(i) - (START_CODE_SIZE - 1);
            const bool valid = previous < 0 ?
                ValidateFirstStart(position, chunk[i]) : HandleStart(previous, previousCode, position);
            if (!valid) {
                return false;
            }
            previous = position;
            previousCode = chunk[i];
        }
        if (previous < 0) {
            return false;
        }
        begin += static_cast<int64_t>(count);
    }
    return previous >= 0 && HandleStart(previous, previousCode, end_) && FinishPicture(end_);
}

bool Mpeg2ElementaryStream::IndexBuilder::ValidateFirstStart(int64_t position, uint8_t code) const
{
    std::array<uint8_t, MAX_LEADING_ZERO_BYTES> leading;
    const size_t prefix = static_cast<size_t>(position - start_);
    return code == SEQUENCE_HEADER && prefix <= leading.size() && ReadRange(fd_, start_, leading.data(), prefix) &&
        std::all_of(leading.begin(), leading.begin() + prefix, [](uint8_t byte) { return byte == 0; });
}

bool Mpeg2ElementaryStream::IndexBuilder::Build()
{
    if (!Scan() || stream_.samples_.empty() || sequenceStart_ >= 0) {
        return false;
    }
    stream_.metadata_ = {sequence_.width, sequence_.height,
        static_cast<double>(sequence_.rate.numerator) / sequence_.rate.denominator,
        ToMicros(maxFrame_ - firstFrame_ + 1)};
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::HandleStart(int64_t position, uint8_t code, int64_t nextPosition)
{
    if (nextPosition - position < START_CODE_SIZE) {
        return false;
    }
    if (code >= FIRST_SLICE && code <= LAST_SLICE) {
        if (!hasPictureExtension_ || nextPosition - position <= START_CODE_SIZE) {
            return false;
        }
        hasSlice_ = true;
        return true;
    }
    switch (code) {
        case SEQUENCE_HEADER:
            return BeginSequence(position, nextPosition);
        case EXTENSION_START:
            return ReadExtension(position, nextPosition);
        case GROUP_START:
            return BeginGroup(position, nextPosition);
        case PICTURE_START:
            return BeginPicture(position, nextPosition);
        case SEQUENCE_END:
            return EndSequence(nextPosition);
        case USER_DATA:
            return sequenceStart_ >= 0 || sequenceReady_;
        default:
            return false;
    }
}

bool Mpeg2ElementaryStream::IndexBuilder::BeginSequence(int64_t position, int64_t nextPosition)
{
    std::array<uint8_t, SEQUENCE_HEADER_BYTES> header;
    if (sequenceStart_ >= 0 || !FinishPicture(position) ||
        nextPosition - position - START_CODE_SIZE < static_cast<int64_t>(header.size()) ||
        !ReadRange(fd_, position + START_CODE_SIZE, header.data(), header.size()) ||
        !ParseSequenceHeader(header.data(), pendingSequence_)) {
        return false;
    }
    prefixStart_ = position;
    sequenceStart_ = position;
    sequenceReady_ = false;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::BeginGroup(int64_t position, int64_t nextPosition)
{
    constexpr size_t GROUP_MARKER_OFFSET = 12;
    constexpr size_t BROKEN_LINK_OFFSET = 26;
    std::array<uint8_t, GROUP_HEADER_BYTES> header;
    if (!sequenceReady_ || groupStart_ >= 0 || !FinishPicture(position) ||
        nextPosition - position - START_CODE_SIZE < static_cast<int64_t>(header.size()) ||
        !ReadRange(fd_, position + START_CODE_SIZE, header.data(), header.size()) ||
        ReadBits(header.data(), GROUP_MARKER_OFFSET, 1) != 1) {
        return false;
    }
    groupStart_ = position;
    groupPending_ = true;
    groupBroken_ = ReadBits(header.data(), BROKEN_LINK_OFFSET, 1) != 0;
    if (prefixStart_ < 0) {
        prefixStart_ = position;
    }
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::EndSequence(int64_t nextPosition)
{
    if (sequenceStart_ >= 0 || !sequenceReady_ || !FinishPicture(nextPosition)) {
        return false;
    }
    sequenceReady_ = false;
    groupPending_ = true;
    groupBroken_ = true;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::SetSequence(const uint8_t *bytes)
{
    if (sequenceStart_ < 0 || sequenceReady_ || !ParseSequenceExtension(bytes, pendingSequence_)) {
        return false;
    }
    if (sequence_.rate.numerator != 0 && !MatchesSequence(sequence_, pendingSequence_)) {
        return false;
    }
    sequence_ = pendingSequence_;
    sequenceReady_ = true;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::ReadPictureExtension(const uint8_t *bytes)
{
    constexpr size_t pictureStructureOffset = 22;
    constexpr size_t pictureStructureBits = 2;
    constexpr size_t repeatFirstFieldOffset = 30;
    if (!hasPicture_ || hasPictureExtension_ ||
        ReadBits(bytes, pictureStructureOffset, pictureStructureBits) != FRAME_PICTURE ||
        ReadBits(bytes, repeatFirstFieldOffset, 1) != 0) {
        return false;
    }
    hasPictureExtension_ = true;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::ReadExtension(int64_t position, int64_t nextPosition)
{
    std::array<uint8_t, SEQUENCE_EXTENSION_BYTES> header;
    const int64_t payload = position + START_CODE_SIZE;
    const size_t count = static_cast<size_t>(std::min<int64_t>(nextPosition - payload, header.size()));
    if (count == 0 || !ReadRange(fd_, payload, header.data(), count)) {
        return false;
    }
    const uint32_t kind = ReadBits(header.data(), 0, 4);
    if (kind == SEQUENCE_EXTENSION) {
        return count >= SEQUENCE_EXTENSION_BYTES && SetSequence(header.data());
    }
    if (kind == PICTURE_CODING_EXTENSION) {
        return count >= PICTURE_CODING_EXTENSION_BYTES && ReadPictureExtension(header.data());
    }
    if (kind == SEQUENCE_SCALABLE_EXTENSION || kind == PICTURE_SPATIAL_SCALABLE_EXTENSION ||
        kind == PICTURE_TEMPORAL_SCALABLE_EXTENSION) {
        return false;
    }
    // 逐图像修改量化矩阵会让跳转依赖更早的图片配置。
    return sequenceReady_ && (kind != QUANT_MATRIX_EXTENSION || (sequenceStart_ >= 0 && groupStart_ < 0));
}

bool Mpeg2ElementaryStream::IndexBuilder::SetSampleRange(int64_t pictureStart)
{
    current_.sample.offset = prefixStart_ < 0 ? pictureStart : prefixStart_;
    if (sequenceStart_ >= 0) {
        const int64_t size = (groupStart_ >= 0 ? groupStart_ : pictureStart) - sequenceStart_;
        if (size <= 0 || size > MAX_CONFIG_SIZE) {
            return false;
        }
        configOffset_ = sequenceStart_;
        configSize_ = static_cast<int32_t>(size);
    } else {
        current_.configOffset = configOffset_;
        current_.configSize = configSize_;
    }
    prefixStart_ = -1;
    groupStart_ = -1;
    sequenceStart_ = -1;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::GetDisplayFrame(uint32_t temporalReference, uint32_t pictureType,
    int64_t &frame)
{
    if (groupPending_) {
        if (pictureType != INTRA_PICTURE) {
            return false;
        }
        groupBase_ = maxFrame_ + 1;
        if (groupBroken_) {
            latestReference_ = -1;
        }
        groupPending_ = false;
    }
    const int64_t reference = groupBase_ + temporalReference;
    if (pictureType == BIDIRECTIONAL_PICTURE) {
        if (previousReference_ < 0 && reference < latestReference_) {
            // 开放GOP的前导B帧可能引用首个I帧之前、当前文件中缺失的图像。
            discardPicture_ = true;
            return true;
        }
        frame = UnwrapReference(reference, previousReference_);
        if (previousReference_ < 0 || frame >= latestReference_ || frame <= lastBFrame_) {
            return false;
        }
        lastBFrame_ = frame;
        return true;
    }
    frame = UnwrapReference(reference, latestReference_);
    if (latestReference_ >= 0 && frame - latestReference_ >= TEMPORAL_REFERENCE_PERIOD) {
        return false;
    }
    previousReference_ = latestReference_;
    latestReference_ = frame;
    lastBFrame_ = -1;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::BeginPicture(int64_t position, int64_t nextPosition)
{
    constexpr size_t TEMPORAL_REFERENCE_BITS = 10;
    constexpr size_t PICTURE_TYPE_BITS = 3;
    std::array<uint8_t, PICTURE_HEADER_BYTES> header;
    if (!sequenceReady_ || !FinishPicture(position) || stream_.samples_.size() >= MAX_SAMPLE_COUNT ||
        nextPosition - position - START_CODE_SIZE < static_cast<int64_t>(header.size()) ||
        !ReadRange(fd_, position + START_CODE_SIZE, header.data(), header.size())) {
        return false;
    }
    current_ = {};
    discardPicture_ = false;
    const uint32_t type = ReadBits(header.data(), TEMPORAL_REFERENCE_BITS, PICTURE_TYPE_BITS);
    const uint32_t reference = ReadBits(header.data(), 0, TEMPORAL_REFERENCE_BITS);
    int64_t frame = 0;
    if (type < INTRA_PICTURE || type > BIDIRECTIONAL_PICTURE || !GetDisplayFrame(reference, type, frame) ||
        !SetSampleRange(position)) {
        return false;
    }
    if (!discardPicture_) {
        if (firstFrame_ < 0) {
            firstFrame_ = frame;
        }
        maxFrame_ = std::max(maxFrame_, frame);
        current_.sample.ptsUs = ToMicros(frame - firstFrame_);
        current_.sample.keyFrame = type == INTRA_PICTURE;
    }
    hasPicture_ = true;
    return true;
}

bool Mpeg2ElementaryStream::IndexBuilder::FinishPicture(int64_t end)
{
    if (!hasPicture_) {
        return true;
    }
    const int64_t bytes = end - current_.sample.offset;
    if (!hasPictureExtension_ || !hasSlice_ || bytes <= START_CODE_SIZE ||
        bytes > std::numeric_limits<int32_t>::max() - current_.configSize) {
        return false;
    }
    if (!discardPicture_) {
        current_.sample.size = static_cast<int32_t>(bytes);
        stream_.samples_.push_back(current_);
    }
    hasPicture_ = false;
    hasPictureExtension_ = false;
    hasSlice_ = false;
    return true;
}

int64_t Mpeg2ElementaryStream::IndexBuilder::ToMicros(int64_t frame) const
{
    const int64_t ticks = frame * sequence_.rate.denominator;
    const int64_t rate = sequence_.rate.numerator;
    return ticks / rate * MICROSECONDS_PER_SECOND + ticks % rate * MICROSECONDS_PER_SECOND / rate;
}

Mpeg2ElementaryStream::Mpeg2ElementaryStream() : ElementaryVideoStream(Codec::MPEG2)
{
}

bool Mpeg2ElementaryStream::BuildIndex(int32_t fd, int64_t offset, int64_t end)
{
    IndexBuilder index(*this, fd, offset, end);
    return index.Build();
}
