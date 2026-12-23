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
constexpr int32_t INVALID_SIGNED_VALUE = std::numeric_limits<int32_t>::min();

// 字节、起始码与防竞争字节
constexpr size_t BITS_PER_BYTE = 8;
constexpr size_t BYTE_MSB_INDEX = BITS_PER_BYTE - 1;
constexpr size_t MAX_READ_BITS = 32;
constexpr size_t EMULATION_PREVENTION_ZEROS = 2;
constexpr uint8_t EMULATION_PREVENTION_BYTE = 3;
constexpr uint8_t ZERO_BYTE = 0;
constexpr uint8_t START_CODE_VALUE = 1;
constexpr size_t START_CODE_MIN_ZEROS = 2;
constexpr size_t START_CODE_MAX_BYTES = 3;
constexpr size_t MAX_LEADING_GARBAGE_BYTES = 64;
constexpr int64_t NEXT_BYTE_OFFSET = 1;
constexpr uint32_t SE_CODE_DIVISOR = 2;
constexpr size_t MAX_UE_LEADING_ZEROS = 31;

// 色度格式与裁剪单位
constexpr uint32_t CHROMA_FORMAT_420 = 1;
constexpr uint32_t CHROMA_FORMAT_422 = 2;
constexpr uint32_t CHROMA_FORMAT_444 = 3;
constexpr uint32_t CROP_UNIT_FULL = 1;
constexpr uint32_t CROP_UNIT_HALF = 2;

// NAL单元头
constexpr uint8_t NAL_FORBIDDEN_BIT_MASK = 0x80U;
constexpr uint32_t AVC_NAL_TYPE_MASK = 0x1FU;
constexpr size_t AVC_NAL_HEADER_BYTES = 1;
constexpr size_t HEVC_NAL_HEADER_BYTES = 2;
constexpr uint32_t HEVC_NAL_TYPE_SHIFT = 1;
constexpr uint32_t HEVC_NAL_TYPE_MASK = 0x3FU;
constexpr uint8_t HEVC_TEMPORAL_ID_PLUS1_MASK = 7U;

// H.264 NAL单元类型
constexpr uint32_t AVC_NON_IDR_SLICE = 1;
constexpr uint32_t AVC_IDR_SLICE = 5;
constexpr uint32_t AVC_SEI = 6;
constexpr uint32_t AVC_SPS = 7;
constexpr uint32_t AVC_PPS = 8;
constexpr uint32_t AVC_AUD = 9;
constexpr uint32_t AVC_FIRST_MB_IN_SLICE = 0;

// H.265 NAL单元类型
constexpr uint32_t HEVC_VCL_NUT_LIMIT = 32;
constexpr uint32_t HEVC_VPS_NUT = 32;
constexpr uint32_t HEVC_SPS_NUT = 33;
constexpr uint32_t HEVC_PPS_NUT = 34;
constexpr uint32_t HEVC_AUD_NUT = 35;
constexpr uint32_t HEVC_PREFIX_SEI_NUT = 39;
constexpr uint32_t HEVC_BLA_W_LP_NUT = 16;
constexpr uint32_t HEVC_CRA_NUT = 21;
constexpr uint32_t HEVC_FIRST_SLICE_IN_PIC = 1;

// 参数集标记
constexpr uint32_t CONFIG_HAS_SPS = 1U;
constexpr uint32_t CONFIG_HAS_PPS = 2U;
constexpr uint32_t CONFIG_HAS_VPS = 4U;

// H.264序列参数集
constexpr uint32_t AVC_PROFILE_IDC_BITS = 8;
constexpr uint32_t AVC_CONSTRAINT_AND_LEVEL_BITS = 16;
constexpr uint32_t AVC_MAX_SPS_ID = 31;
constexpr uint32_t AVC_MAX_NUM_REF_FRAMES = 16;
constexpr uint32_t AVC_MAX_POC_LSB_BITS_MINUS4 = 12;
constexpr uint32_t AVC_MAX_NUM_REF_FRAMES_IN_POC_CYCLE = 255;
constexpr uint32_t AVC_POC_TYPE_LSB = 0;
constexpr uint32_t AVC_POC_TYPE_MSB = 1;
constexpr uint32_t AVC_POC_TYPE_UNUSED = 2;
constexpr size_t AVC_MACROBLOCK_PIXELS = 16;
constexpr uint32_t AVC_MBS_PER_FRAME_MBS_ONLY = 1;
constexpr uint32_t AVC_MBS_PER_FRAME_ADAPTIVE = 2;
constexpr uint32_t AVC_MAX_BIT_DEPTH_MINUS8 = 6;
constexpr uint32_t AVC_PROFILE_BASELINE = 66;
constexpr uint32_t AVC_PROFILE_MAIN = 77;
constexpr uint32_t AVC_PROFILE_EXTENDED = 88;

// H.264缩放矩阵
constexpr int32_t AVC_SCALING_LIST_DEFAULT = 8;
constexpr int32_t AVC_SCALING_DELTA_MIN = -128;
constexpr int32_t AVC_SCALING_DELTA_MAX = 127;
constexpr int32_t AVC_SCALING_PERIOD = 256;
constexpr size_t AVC_4X4_LIST_COUNT = 6;
constexpr size_t AVC_SCALING_LIST_4X4 = 16;
constexpr size_t AVC_SCALING_LIST_8X8 = 64;
constexpr size_t AVC_SCALING_LISTS_DEFAULT = 8;
constexpr size_t AVC_SCALING_LISTS_444 = 12;

// H.265序列参数集
constexpr uint32_t HEVC_SPS_VPS_ID_BITS = 4;
constexpr uint32_t HEVC_MAX_SUB_LAYERS_MINUS1_BITS = 3;
constexpr uint32_t HEVC_MAX_SUB_LAYERS = 6;
constexpr uint32_t HEVC_MAX_SPS_ID = 15;
constexpr uint32_t HEVC_PROFILE_TIER_LEVEL_BITS = 96;
constexpr uint32_t HEVC_SUB_LAYER_FLAG_BITS = 2;
constexpr uint32_t HEVC_SUB_LAYER_FLAGS_MAX = 3;
constexpr uint32_t HEVC_FLAG_SLOTS = 8;
constexpr uint32_t HEVC_SUB_LAYER_PROFILE_PRESENT = 2U;
constexpr uint32_t HEVC_SUB_LAYER_LEVEL_PRESENT = 1U;
constexpr size_t HEVC_SUB_LAYER_PROFILE_BITS = 88;
constexpr size_t HEVC_SUB_LAYER_LEVEL_BITS = 8;

class RbspReader {
public:
    RbspReader(const uint8_t *input, size_t size)
    {
        size_t zeros = 0;
        for (size_t i = 0; i < size; ++i) {
            if (zeros == EMULATION_PREVENTION_ZEROS && input[i] == EMULATION_PREVENTION_BYTE) {
                zeros = 0;
                continue;
            }
            bytes_[count_++] = input[i];
            zeros = input[i] == ZERO_BYTE ? zeros + 1 : 0;
        }
    }

    uint32_t Read(size_t count)
    {
        if (count > MAX_READ_BITS || !Skip(count)) {
            return UNREADABLE;
        }
        uint32_t value = 0;
        for (size_t position = bit_ - count; position < bit_; ++position) {
            const size_t shift = BYTE_MSB_INDEX - position % BITS_PER_BYTE;
            value = (value << 1) | ((bytes_[position / BITS_PER_BYTE] >> shift) & 1U);
        }
        return value;
    }

    bool Skip(size_t count)
    {
        if (count > count_ * BITS_PER_BYTE - bit_) {
            return false;
        }
        bit_ += count;
        return true;
    }

    uint32_t Ue()
    {
        size_t zeros = 0;
        uint32_t value = Read(1);
        while (value == 0 && zeros < MAX_UE_LEADING_ZEROS) {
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
        if (value == UNREADABLE) {
            return INVALID_SIGNED_VALUE;
        }
        return (value & 1U) != 0 ? static_cast<int32_t>((value + 1) / SE_CODE_DIVISOR) :
            -static_cast<int32_t>(value / SE_CODE_DIVISOR);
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
    int32_t last = AVC_SCALING_LIST_DEFAULT;
    int32_t next = AVC_SCALING_LIST_DEFAULT;
    for (size_t i = 0; i < count; ++i) {
        if (next != 0) {
            const auto delta = bits.Se();
            if (delta < AVC_SCALING_DELTA_MIN || delta > AVC_SCALING_DELTA_MAX) {
                return false;
            }
            next = (last + delta + AVC_SCALING_PERIOD) % AVC_SCALING_PERIOD;
        }
        last = next == 0 ? last : next;
    }
    return true;
}

bool ReadAvcChroma(RbspReader &bits, uint32_t profile, uint32_t &chroma)
{
    constexpr size_t extendedProfileCount = 14;
    constexpr std::array<uint32_t, extendedProfileCount> extended {
        44, 83, 86, 100, 110, 118, 122, 128, 134, 135, 138, 139, 144, 244};
    const bool simpleProfile = profile == AVC_PROFILE_BASELINE || profile == AVC_PROFILE_MAIN ||
        profile == AVC_PROFILE_EXTENDED;
    if (std::find(extended.begin(), extended.end(), profile) == extended.end()) {
        return simpleProfile;
    }
    chroma = bits.Ue();
    const bool separatePlaneFlag = chroma == CHROMA_FORMAT_444 && !bits.Skip(1);
    const bool lumaDepthInvalid = bits.Ue() > AVC_MAX_BIT_DEPTH_MINUS8;
    const bool chromaDepthInvalid = bits.Ue() > AVC_MAX_BIT_DEPTH_MINUS8;
    if (chroma > CHROMA_FORMAT_444 || separatePlaneFlag || lumaDepthInvalid || chromaDepthInvalid ||
        !bits.Skip(1)) {
        return false;
    }
    const uint32_t scaling = bits.Read(1);
    if (scaling != 1) {
        return scaling == 0;
    }
    const size_t listCount = chroma == CHROMA_FORMAT_444 ? AVC_SCALING_LISTS_444 : AVC_SCALING_LISTS_DEFAULT;
    for (size_t i = 0; i < listCount; ++i) {
        const uint32_t present = bits.Read(1);
        const size_t listSize = i < AVC_4X4_LIST_COUNT ? AVC_SCALING_LIST_4X4 : AVC_SCALING_LIST_8X8;
        if (present > 1 || (present == 1 && !SkipScalingList(bits, listSize))) {
            return false;
        }
    }
    return true;
}

bool SkipAvcOrder(RbspReader &bits)
{
    if (bits.Ue() > AVC_MAX_POC_LSB_BITS_MINUS4) {
        return false;
    }
    const uint32_t type = bits.Ue();
    if (type == AVC_POC_TYPE_LSB) {
        return bits.Ue() <= AVC_MAX_POC_LSB_BITS_MINUS4;
    }
    if (type != AVC_POC_TYPE_MSB) {
        return type == AVC_POC_TYPE_UNUSED;
    }
    if (!bits.Skip(1) || bits.Se() == INVALID_SIGNED_VALUE || bits.Se() == INVALID_SIGNED_VALUE) {
        return false;
    }
    const uint32_t entries = bits.Ue();
    if (entries > AVC_MAX_NUM_REF_FRAMES_IN_POC_CYCLE) {
        return false;
    }
    for (uint32_t i = 0; i < entries; ++i) {
        if (bits.Se() == INVALID_SIGNED_VALUE) {
            return false;
        }
    }
    return true;
}

bool ReadAvcDimensions(RbspReader &bits, ElementaryVideoStream::Metadata &metadata)
{
    const uint32_t profile = bits.Read(AVC_PROFILE_IDC_BITS);
    uint32_t chroma = CHROMA_FORMAT_420;
    if (!bits.Skip(AVC_CONSTRAINT_AND_LEVEL_BITS) || bits.Ue() > AVC_MAX_SPS_ID ||
        !ReadAvcChroma(bits, profile, chroma) || !SkipAvcOrder(bits) || bits.Ue() > AVC_MAX_NUM_REF_FRAMES ||
        !bits.Skip(1)) {
        return false;
    }
    uint64_t width = (static_cast<uint64_t>(bits.Ue()) + 1) * AVC_MACROBLOCK_PIXELS;
    const uint64_t mapUnits = static_cast<uint64_t>(bits.Ue()) + 1;
    const uint32_t frameOnly = bits.Read(1);
    if (frameOnly > 1 || (frameOnly == 0 && !bits.Skip(1)) || !bits.Skip(1) ||
        width > MAX_DIMENSION || mapUnits > MAX_DIMENSION / AVC_MACROBLOCK_PIXELS) {
        return false;
    }
    const uint32_t framesPerMapUnit = frameOnly == 0 ? AVC_MBS_PER_FRAME_ADAPTIVE : AVC_MBS_PER_FRAME_MBS_ONLY;
    uint64_t height = mapUnits * AVC_MACROBLOCK_PIXELS * framesPerMapUnit;
    const bool subsampled = chroma == CHROMA_FORMAT_420 || chroma == CHROMA_FORMAT_422;
    const uint32_t unitX = subsampled ? CROP_UNIT_HALF : CROP_UNIT_FULL;
    const uint32_t unitY = (chroma == CHROMA_FORMAT_420 ? CROP_UNIT_HALF : CROP_UNIT_FULL) * framesPerMapUnit;
    return ReadCrop(bits, bits.Read(1), width, height, unitX, unitY) && SetDimensions(width, height, metadata);
}

bool SkipHevcProfile(RbspReader &bits, uint32_t layers)
{
    if (layers > HEVC_MAX_SUB_LAYERS || !bits.Skip(HEVC_PROFILE_TIER_LEVEL_BITS)) {
        return false;
    }
    std::array<uint32_t, HEVC_MAX_SUB_LAYERS> flags {};
    for (uint32_t i = 0; i < layers; ++i) {
        flags[i] = bits.Read(HEVC_SUB_LAYER_FLAG_BITS);
        if (flags[i] > HEVC_SUB_LAYER_FLAGS_MAX) {
            return false;
        }
    }
    const size_t reservedFlags = HEVC_FLAG_SLOTS - layers;
    if (layers != 0 && !bits.Skip(reservedFlags * HEVC_SUB_LAYER_FLAG_BITS)) {
        return false;
    }
    for (uint32_t i = 0; i < layers; ++i) {
        const bool profilePresent = (flags[i] & HEVC_SUB_LAYER_PROFILE_PRESENT) != 0;
        const bool levelPresent = (flags[i] & HEVC_SUB_LAYER_LEVEL_PRESENT) != 0;
        const size_t profileBits = profilePresent ? HEVC_SUB_LAYER_PROFILE_BITS : 0;
        const size_t levelBits = levelPresent ? HEVC_SUB_LAYER_LEVEL_BITS : 0;
        if (!bits.Skip(profileBits + levelBits)) {
            return false;
        }
    }
    return true;
}

bool ReadHevcDimensions(RbspReader &bits, ElementaryVideoStream::Metadata &metadata)
{
    if (!bits.Skip(HEVC_SPS_VPS_ID_BITS)) {
        return false;
    }
    const uint32_t layers = bits.Read(HEVC_MAX_SUB_LAYERS_MINUS1_BITS);
    if (!bits.Skip(1) || !SkipHevcProfile(bits, layers) || bits.Ue() > HEVC_MAX_SPS_ID) {
        return false;
    }
    const uint32_t chroma = bits.Ue();
    if (chroma > CHROMA_FORMAT_444 || (chroma == CHROMA_FORMAT_444 && !bits.Skip(1))) {
        return false;
    }
    uint64_t width = bits.Ue();
    uint64_t height = bits.Ue();
    const bool subsampled = chroma == CHROMA_FORMAT_420 || chroma == CHROMA_FORMAT_422;
    const uint32_t unitX = subsampled ? CROP_UNIT_HALF : CROP_UNIT_FULL;
    const uint32_t unitY = chroma == CHROMA_FORMAT_420 ? CROP_UNIT_HALF : CROP_UNIT_FULL;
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
    bool ScanChunk(const uint8_t *bytes, size_t size, int64_t position);
    bool OnStartCode(int64_t codeEnd);
    bool FinishScan();
    bool Consume(int64_t start, int64_t payload, int64_t next);
    bool ReadNalHeader(int64_t payload, int64_t next);
    bool TrackParameterSet(int64_t start, RbspReader &bits);
    bool ReadDimensions(RbspReader &bits);
    bool StartPicture(int64_t start, RbspReader &bits);
    bool IsNalType(uint32_t hevcType, uint32_t avcType) const;
    bool StartFrame(int64_t start, bool key);
    bool CloseFrame(int64_t end);

    AnnexBVideoStream &stream_;
    int32_t fd_;
    int64_t end_;
    bool hevc_;
    int64_t scanBegin_ = 0;
    int64_t start_ = -1;
    int64_t payload_ = -1;
    size_t zeros_ = 0;
    int64_t prefix_ = -1;
    int64_t config_ = -1;
    int32_t configSize_ = 0;
    int64_t newConfig_ = -1;
    uint32_t configFlags_ = 0;
    int64_t picture_ = -1;
    std::array<uint8_t, HEADER_LIMIT> nal_ {};
    size_t nalSize_ = 0;
    size_t nalHeaderSize_ = 0;
    uint32_t nalType_ = 0;
};

bool AnnexBVideoStream::IndexBuilder::Scan(int64_t begin)
{
    scanBegin_ = begin;
    std::array<uint8_t, SCAN_CHUNK> buffer {};
    for (int64_t position = begin; position < end_; position += static_cast<int64_t>(buffer.size())) {
        const auto size = static_cast<size_t>(std::min<int64_t>(end_ - position, buffer.size()));
        if (!ReadRange(fd_, position, buffer.data(), size) || !ScanChunk(buffer.data(), size, position)) {
            return false;
        }
    }
    return FinishScan();
}

bool AnnexBVideoStream::IndexBuilder::ScanChunk(const uint8_t *bytes, size_t size, int64_t position)
{
    for (size_t i = 0; i < size; ++i) {
        if (bytes[i] == ZERO_BYTE) {
            ++zeros_;
            continue;
        }
        const bool startCode = bytes[i] == START_CODE_VALUE && zeros_ >= START_CODE_MIN_ZEROS;
        if (startCode) {
            if (!OnStartCode(position + static_cast<int64_t>(i))) {
                return false;
            }
        } else if (start_ < 0) {
            return false;
        }
        zeros_ = 0;
    }
    return true;
}

bool AnnexBVideoStream::IndexBuilder::OnStartCode(int64_t codeEnd)
{
    const int64_t leading = static_cast<int64_t>(std::min<size_t>(zeros_, START_CODE_MAX_BYTES));
    const int64_t next = codeEnd - leading;
    if (start_ < 0 && next - scanBegin_ > MAX_LEADING_GARBAGE_BYTES) {
        return false;
    }
    if (start_ >= 0 && !Consume(start_, payload_, next)) {
        return false;
    }
    start_ = next;
    payload_ = codeEnd + NEXT_BYTE_OFFSET;
    return true;
}

bool AnnexBVideoStream::IndexBuilder::FinishScan()
{
    if (start_ < 0 || !Consume(start_, payload_, end_) || !CloseFrame(prefix_ < 0 ? end_ : prefix_)) {
        return false;
    }
    stream_.metadata_.frameRate = DEFAULT_FRAME_RATE;
    stream_.metadata_.durationUs = static_cast<int64_t>(stream_.samples_.size()) * CLOCK_RATE / DEFAULT_FRAME_RATE;
    return !stream_.samples_.empty();
}

bool AnnexBVideoStream::IndexBuilder::ReadNalHeader(int64_t payload, int64_t next)
{
    nalHeaderSize_ = hevc_ ? HEVC_NAL_HEADER_BYTES : AVC_NAL_HEADER_BYTES;
    nalSize_ = static_cast<size_t>(std::min<int64_t>(next - payload, nal_.size()));
    if (next <= payload || nalSize_ < nalHeaderSize_ || !ReadRange(fd_, payload, nal_.data(), nalSize_)) {
        return false;
    }
    if ((nal_[0] & NAL_FORBIDDEN_BIT_MASK) != 0) {
        return false;
    }
    if (!hevc_) {
        nalType_ = nal_[0] & AVC_NAL_TYPE_MASK;
        return true;
    }
    if ((nal_[1] & HEVC_TEMPORAL_ID_PLUS1_MASK) == 0) {
        return false;
    }
    nalType_ = (nal_[0] >> HEVC_NAL_TYPE_SHIFT) & HEVC_NAL_TYPE_MASK;
    return true;
}

bool AnnexBVideoStream::IndexBuilder::IsNalType(uint32_t hevcType, uint32_t avcType) const
{
    return nalType_ == (hevc_ ? hevcType : avcType);
}

bool AnnexBVideoStream::IndexBuilder::ReadDimensions(RbspReader &bits)
{
    Metadata metadata;
    const bool parsed = hevc_ ? ReadHevcDimensions(bits, metadata) : ReadAvcDimensions(bits, metadata);
    if (!parsed) {
        return false;
    }
    if (stream_.metadata_.width == 0) {
        stream_.metadata_ = metadata;
    }
    return true;
}

bool AnnexBVideoStream::IndexBuilder::TrackParameterSet(int64_t start, RbspReader &bits)
{
    const bool sps = IsNalType(HEVC_SPS_NUT, AVC_SPS);
    const bool pps = IsNalType(HEVC_PPS_NUT, AVC_PPS);
    const bool vps = hevc_ && nalType_ == HEVC_VPS_NUT;
    if (sps || pps || vps) {
        if (newConfig_ < 0) {
            newConfig_ = start;
        }
        configFlags_ |= sps ? CONFIG_HAS_SPS : pps ? CONFIG_HAS_PPS : CONFIG_HAS_VPS;
        if (sps && !ReadDimensions(bits)) {
            return false;
        }
    }
    const bool aud = IsNalType(HEVC_AUD_NUT, AVC_AUD);
    const bool sei = IsNalType(HEVC_PREFIX_SEI_NUT, AVC_SEI);
    if ((sps || pps || vps || aud || sei) && prefix_ < 0) {
        prefix_ = start;
    }
    return true;
}

bool AnnexBVideoStream::IndexBuilder::StartPicture(int64_t start, RbspReader &bits)
{
    const uint32_t first = hevc_ ? bits.Read(1) : bits.Ue();
    if (first == UNREADABLE) {
        return false;
    }
    const uint32_t firstSlice = hevc_ ? HEVC_FIRST_SLICE_IN_PIC : AVC_FIRST_MB_IN_SLICE;
    if (first != firstSlice) {
        return picture_ >= 0 && prefix_ < 0;
    }
    const bool irap = nalType_ >= HEVC_BLA_W_LP_NUT && nalType_ <= HEVC_CRA_NUT;
    const bool key = hevc_ ? irap : nalType_ == AVC_IDR_SLICE;
    return StartFrame(start, key);
}

bool AnnexBVideoStream::IndexBuilder::Consume(int64_t start, int64_t payload, int64_t next)
{
    if (!ReadNalHeader(payload, next)) {
        return false;
    }
    RbspReader bits(nal_.data() + nalHeaderSize_, nalSize_ - nalHeaderSize_);
    const bool avcSlice = nalType_ == AVC_NON_IDR_SLICE || nalType_ == AVC_IDR_SLICE;
    const bool videoSlice = hevc_ ? nalType_ < HEVC_VCL_NUT_LIMIT : avcSlice;
    return videoSlice ? StartPicture(start, bits) : TrackParameterSet(start, bits);
}

bool AnnexBVideoStream::IndexBuilder::StartFrame(int64_t start, bool key)
{
    const int64_t offset = prefix_ < 0 ? start : prefix_;
    const uint32_t required = hevc_ ? CONFIG_HAS_VPS | CONFIG_HAS_SPS | CONFIG_HAS_PPS :
        CONFIG_HAS_SPS | CONFIG_HAS_PPS;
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
