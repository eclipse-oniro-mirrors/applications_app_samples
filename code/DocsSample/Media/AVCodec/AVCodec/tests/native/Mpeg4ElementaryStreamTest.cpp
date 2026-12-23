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

#include <algorithm>
#include <array>
#include <cstddef>
#include <cmath>
#include <cstdio>
#include <limits>
#include <memory>
#include <unistd.h>
#include <vector>

#include "Mpeg4ElementaryStream.h"
#include "TestCheck.h"

namespace {
using TestSupport::Require;
using Bytes = std::vector<uint8_t>;
using SeekMode = Mpeg4ElementaryStream::SeekMode;

constexpr uint8_t VIDEO_OBJECT = 0x00;
constexpr uint8_t VIDEO_OBJECT_LAYER = 0x20;
constexpr uint8_t VISUAL_OBJECT_SEQUENCE = 0xB0;
constexpr uint8_t GROUP_OF_VOPS = 0xB3;
constexpr uint8_t VIDEO_OBJECT_PLANE = 0xB6;
constexpr uint8_t SIMPLE_PROFILE_LEVEL = 0x01;
constexpr uint8_t ADVANCED_SIMPLE_PROFILE_LEVEL = 0xF1;
constexpr uint8_t SIMPLE_OBJECT_TYPE = 0x01;
constexpr uint8_t ADVANCED_SIMPLE_OBJECT_TYPE = 0x11;
constexpr unsigned BITS_PER_BYTE = 8;
constexpr size_t START_CODE_BYTES = 4;
constexpr size_t START_CODE_TYPE_INDEX = START_CODE_BYTES - 1;
constexpr uint32_t INTRA_VOP = 0;
constexpr uint32_t PREDICTED_VOP = 1;
constexpr uint32_t BIDIRECTIONAL_VOP = 2;
constexpr uint32_t RECTANGULAR_SHAPE = 0;
constexpr uint32_t UNSUPPORTED_SHAPE = 1;
constexpr unsigned VOL_OBJECT_TYPE_BITS = 8;
constexpr unsigned VOL_ASPECT_RATIO_BITS = 4;
constexpr unsigned VOL_SHAPE_BITS = 2;
constexpr unsigned VOL_TIME_RESOLUTION_BITS = 16;
constexpr unsigned VOL_DIMENSION_BITS = 13;
constexpr unsigned GOV_HOUR_BITS = 5;
constexpr unsigned GOV_MINUTE_BITS = 6;
constexpr unsigned GOV_SECOND_BITS = 6;
constexpr unsigned VOP_CODING_TYPE_BITS = 2;
constexpr uint32_t TICKS_PER_SECOND = 1000;
constexpr unsigned TICK_BITS = 10;
constexpr uint32_t FIRST_TICK = 73;
constexpr uint32_t FRAME_TICKS = 16;
constexpr uint32_t THIRD_FRAME_INDEX = 2;
constexpr uint32_t FOURTH_FRAME_INDEX = 3;
constexpr uint32_t FIRST_GROUP_FRAME_COUNT = 2;
constexpr uint32_t FIRST_TICK_NEAR_WRAP = TICKS_PER_SECOND - FIRST_GROUP_FRAME_COUNT * FRAME_TICKS;
constexpr int64_t FRAME_US = 16000;
constexpr int64_t THIRD_FRAME_PTS_US = THIRD_FRAME_INDEX * FRAME_US;
constexpr int64_t FOURTH_FRAME_PTS_US = FOURTH_FRAME_INDEX * FRAME_US;
constexpr size_t KEYFRAME_INTERVAL = 2;
constexpr uint32_t FRAME_COUNT = 4;
constexpr size_t SCAN_CHUNK_BYTES = 64 * 1024;
constexpr size_t PREFIX_SPLIT_BYTES = 2;
constexpr size_t SLICE_OFFSET_BYTES = 11;
constexpr int32_t WIDTH = 320;
constexpr int32_t HEIGHT = 192;
constexpr uint8_t PADDING_BYTE = 0x5A;
constexpr int64_t SLICE_OFFSET = static_cast<int64_t>(SLICE_OFFSET_BYTES);
constexpr double EXPECTED_FRAME_RATE = 62.5;
constexpr double FRAME_RATE_TOLERANCE = 0.001;

class BitWriter {
public:
    // 按码流位序追加一个无符号字段，未占满的字节以0补齐。
    void Put(uint32_t value, unsigned width);

    Bytes bytes;

private:
    unsigned bitInByte_ = 0;
};

void BitWriter::Put(uint32_t value, unsigned width)
{
    while (width != 0) {
        --width;
        if (bitInByte_ == 0) {
            bytes.push_back(0);
        }
        const unsigned shift = BITS_PER_BYTE - 1 - bitInByte_;
        bytes.back() |= static_cast<uint8_t>(((value >> width) & 1U) << shift);
        bitInByte_ = (bitInByte_ + 1) % BITS_PER_BYTE;
    }
}

void AppendStart(Bytes &stream, uint8_t code)
{
    stream.insert(stream.end(), {0x00, 0x00, 0x01, code});
}

void AppendVol(Bytes &stream, bool fixedRate, uint32_t shape, uint8_t objectType)
{
    AppendStart(stream, VIDEO_OBJECT_LAYER);
    BitWriter bits;
    bits.Put(0, 1); // random_accessible_vol
    bits.Put(objectType, VOL_OBJECT_TYPE_BITS);
    bits.Put(0, 1); // is_object_layer_identifier
    bits.Put(1, VOL_ASPECT_RATIO_BITS); // 方形像素
    bits.Put(0, 1); // vol_control_parameters
    bits.Put(shape, VOL_SHAPE_BITS);
    bits.Put(1, 1); // marker_bit
    bits.Put(TICKS_PER_SECOND, VOL_TIME_RESOLUTION_BITS);
    bits.Put(1, 1); // marker_bit
    bits.Put(fixedRate ? 1 : 0, 1);
    if (fixedRate) {
        bits.Put(FRAME_TICKS, TICK_BITS);
    }
    bits.Put(1, 1); // marker_bit
    bits.Put(WIDTH, VOL_DIMENSION_BITS);
    bits.Put(1, 1); // marker_bit
    bits.Put(HEIGHT, VOL_DIMENSION_BITS);
    bits.Put(1, 1); // marker_bit
    bits.Put(0, 1); // interlaced
    bits.Put(1, 1); // obmc_disable
    bits.Put(0, 1); // sprite_enable
    bits.Put(0, 1); // not_8_bit
    bits.Put(0, 1); // quant_type
    bits.Put(1, 1); // complexity_estimation_disable
    bits.Put(1, 1); // resync_marker_disable
    bits.Put(0, 1); // data_partitioned
    bits.Put(0, 1); // scalability
    stream.insert(stream.end(), bits.bytes.begin(), bits.bytes.end());
}

void AppendGov(Bytes &stream, uint32_t seconds)
{
    AppendStart(stream, GROUP_OF_VOPS);
    BitWriter bits;
    bits.Put(0, GOV_HOUR_BITS);
    bits.Put(0, GOV_MINUTE_BITS);
    bits.Put(1, 1); // marker_bit
    bits.Put(seconds, GOV_SECOND_BITS);
    bits.Put(1, 1); // closed_gov
    bits.Put(0, 1); // broken_link
    stream.insert(stream.end(), bits.bytes.begin(), bits.bytes.end());
}

void AppendVop(Bytes &stream, uint32_t codingType, uint32_t ticks)
{
    AppendStart(stream, VIDEO_OBJECT_PLANE);
    BitWriter bits;
    bits.Put(codingType, VOP_CODING_TYPE_BITS);
    bits.Put(0, 1); // modulo_time_base
    bits.Put(1, 1); // marker_bit
    bits.Put(ticks, TICK_BITS);
    bits.Put(1, 1); // marker_bit
    bits.Put(1, 1); // vop_coded
    stream.insert(stream.end(), bits.bytes.begin(), bits.bytes.end());
    stream.push_back(PADDING_BYTE);
}

Bytes MakeHeaders(bool fixedRate, bool advancedSimple = false)
{
    Bytes stream;
    AppendStart(stream, VISUAL_OBJECT_SEQUENCE);
    stream.push_back(advancedSimple ? ADVANCED_SIMPLE_PROFILE_LEVEL : SIMPLE_PROFILE_LEVEL);
    AppendStart(stream, VIDEO_OBJECT);
    AppendVol(stream, fixedRate, RECTANGULAR_SHAPE, advancedSimple ? ADVANCED_SIMPLE_OBJECT_TYPE : SIMPLE_OBJECT_TYPE);
    return stream;
}

using TempFile = std::unique_ptr<std::FILE, decltype(&std::fclose)>;

TempFile WriteFile(const Bytes &bytes)
{
    TempFile file(std::tmpfile(), std::fclose);
    Require(file != nullptr, "Create anonymous temporary input");
    const size_t written = std::fwrite(bytes.data(), 1, bytes.size(), file.get());
    Require(written == bytes.size() && std::fflush(file.get()) == 0, "Write the test stream");
    return file;
}

bool OpenStream(Mpeg4ElementaryStream &reader, const TempFile &file, const Bytes &stream, int64_t offset = 0)
{
    return reader.Open(fileno(file.get()), offset, static_cast<int64_t>(stream.size()));
}

const Mpeg4ElementaryStream::Sample &CurrentSample(const Mpeg4ElementaryStream &stream)
{
    const auto *sample = stream.Peek();
    Require(sample != nullptr, "Read an indexed video sample");
    return *sample;
}

void CheckPlayback(Mpeg4ElementaryStream &reader, const Bytes &stream, const std::array<size_t, FRAME_COUNT> &starts)
{
    for (size_t index = 0; index < FRAME_COUNT; ++index) {
        const size_t end = index + 1 < starts.size() ? starts[index + 1] : stream.size();
        const auto &sample = CurrentSample(reader);
        Require(sample.offset == SLICE_OFFSET + static_cast<int64_t>(starts[index]), "Use absolute file offsets");
        Require(sample.size == static_cast<int32_t>(end - starts[index]), "Keep frame spans inside the FD slice");
        Require(sample.ptsUs == static_cast<int64_t>(index) * FRAME_US, "Normalize the presentation time");
        Require(sample.keyFrame == (index % KEYFRAME_INTERVAL == 0), "Distinguish I-VOP and P-VOP sync flags");
        Bytes destination(static_cast<size_t>(sample.size));
        Require(!reader.ReadSample(destination.data(), sample.size - 1), "Reject an undersized input buffer");
        Require(reader.ReadSample(destination.data(), sample.size), "Read the complete indexed frame");
        Require(std::equal(destination.begin(), destination.end(), stream.data() + starts[index]),
            "Read the original bytes, including headers for the next frame");
        reader.Advance();
    }
    Require(reader.Peek() == nullptr, "Reach EOS after all video samples");
}

void CheckSeek(Mpeg4ElementaryStream &reader, int64_t positionUs, SeekMode mode, int64_t expectedPtsUs)
{
    Require(reader.Seek(positionUs, mode), "Seek to a sync sample");
    const auto &sample = CurrentSample(reader);
    Require(sample.ptsUs == expectedPtsUs && sample.keyFrame, "Select the expected I-VOP during seek");
    Require(sample.size > 0, "Provide the full size of the sync sample");
    Bytes destination(static_cast<size_t>(sample.size));
    Require(reader.ReadSample(destination.data(), sample.size), "Read the sync sample after seek");
    Require(destination.size() >= START_CODE_BYTES && destination[START_CODE_TYPE_INDEX] == VISUAL_OBJECT_SEQUENCE,
        "Restore the configuration prefix when restarting at a later I-VOP");
}

void TestSliceAndSeek(bool fixedRate)
{
    Bytes stream = MakeHeaders(fixedRate);
    AppendVop(stream, INTRA_VOP, FIRST_TICK);
    stream.resize(SCAN_CHUNK_BYTES - PREFIX_SPLIT_BYTES, PADDING_BYTE);
    const size_t second = stream.size();
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK + FRAME_TICKS);
    const size_t third = stream.size();
    AppendGov(stream, 0);
    AppendVop(stream, INTRA_VOP, FIRST_TICK + THIRD_FRAME_INDEX * FRAME_TICKS);
    const size_t fourth = stream.size();
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK + FOURTH_FRAME_INDEX * FRAME_TICKS);

    Bytes input(SLICE_OFFSET_BYTES, PADDING_BYTE);
    input.insert(input.end(), stream.begin(), stream.end());
    AppendVop(input, PREDICTED_VOP, FIRST_TICK + FRAME_COUNT * FRAME_TICKS);
    const auto file = WriteFile(input);
    Mpeg4ElementaryStream reader;
    Require(OpenStream(reader, file, stream, SLICE_OFFSET), "Identify a rectangular stream by bytes");
    const auto &metadata = reader.GetMetadata();
    Require(metadata.width == WIDTH && metadata.height == HEIGHT, "Read the dimensions from the VOL header");
    Require(std::abs(metadata.frameRate - EXPECTED_FRAME_RATE) < FRAME_RATE_TOLERANCE,
        "Derive frame rate from the elementary stream timing");
    Require(metadata.durationUs == FRAME_US * static_cast<int64_t>(FRAME_COUNT), "Account for the final frame");
    CheckPlayback(reader, stream, {0, second, third, fourth});

    CheckSeek(reader, FRAME_US, SeekMode::PREVIOUS_SYNC, 0);
    CheckSeek(reader, FRAME_US, SeekMode::NEXT_SYNC, THIRD_FRAME_PTS_US);
    CheckSeek(reader, FRAME_US + 1, SeekMode::CLOSEST_SYNC, THIRD_FRAME_PTS_US);
    CheckSeek(reader, 0, SeekMode::NEXT_SYNC, 0);
}

void TestInvalidStream()
{
    const Bytes randomData {0x6D, 0x70, 0x34, 0x76};
    const auto randomFile = WriteFile(randomData);
    Mpeg4ElementaryStream reader;
    Require(!OpenStream(reader, randomFile, randomData), "Reject data without VOL and VOP headers");

    Bytes stream = MakeHeaders(false);
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK);
    const auto predictedOnly = WriteFile(stream);
    Require(!OpenStream(reader, predictedOnly, stream), "Require an initial I-VOP");

    stream = MakeHeaders(false);
    AppendStart(stream, VIDEO_OBJECT_PLANE);
    const auto truncated = WriteFile(stream);
    Require(!OpenStream(reader, truncated, stream), "Reject a truncated VOP header");
    Require(!OpenStream(reader, truncated, stream, -1), "Reject a negative slice offset");
    Require(!OpenStream(reader, truncated, stream, std::numeric_limits<int64_t>::max()),
        "Reject an offset and size that overflow");
    Require(reader.Peek() == nullptr, "Leave no pending sample after a rejected stream");

    stream.clear();
    AppendVol(stream, false, UNSUPPORTED_SHAPE, SIMPLE_OBJECT_TYPE);
    AppendVop(stream, INTRA_VOP, FIRST_TICK);
    const auto unsupported = WriteFile(stream);
    Require(!OpenStream(reader, unsupported, stream), "Reject unsupported nonrectangular VOL");
}

void TestPreviewKeepsPlaybackCursor()
{
    Bytes stream = MakeHeaders(false);
    AppendVop(stream, INTRA_VOP, FIRST_TICK);
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK + FRAME_TICKS);
    AppendVop(stream, INTRA_VOP, FIRST_TICK + THIRD_FRAME_INDEX * FRAME_TICKS);
    const auto file = WriteFile(stream);
    Mpeg4ElementaryStream reader;
    Require(OpenStream(reader, file, stream), "Index the playback source");
    reader.Advance();
    Bytes output(stream.size());
    const int32_t capacity = static_cast<int32_t>(output.size());
    const int fd = fileno(file.get());
    Mpeg4ElementaryStream::Sample preview;
    Require(!reader.ReadClosestSyncSample(fd, THIRD_FRAME_PTS_US, output.data(), 0, preview),
        "Reject a preview buffer that cannot hold the keyframe and its headers");
    Require(reader.ReadClosestSyncSample(fd, THIRD_FRAME_PTS_US, output.data(), capacity, preview),
        "Read the nearest keyframe using an independent position");
    Require(preview.ptsUs == THIRD_FRAME_PTS_US && preview.keyFrame,
        "Report the source timestamp of the chosen keyframe");
    Require(output[START_CODE_TYPE_INDEX] == VISUAL_OBJECT_SEQUENCE, "Supply the header before the keyframe");
    Require(CurrentSample(reader).ptsUs == FRAME_US, "Keep the playback cursor at the same sample");
}

void TestGovTimeWrap()
{
    Bytes stream = MakeHeaders(false);
    AppendGov(stream, 0);
    AppendVop(stream, INTRA_VOP, FIRST_TICK_NEAR_WRAP);
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK_NEAR_WRAP + FRAME_TICKS);
    AppendGov(stream, 1);
    AppendVop(stream, INTRA_VOP, 0);
    AppendVop(stream, PREDICTED_VOP, FRAME_TICKS);
    const auto file = WriteFile(stream);
    Mpeg4ElementaryStream reader;
    Require(OpenStream(reader, file, stream), "Read a stream spanning a time-base wrap");
    for (size_t index = 0; index < FRAME_COUNT; ++index) {
        Require(CurrentSample(reader).ptsUs == static_cast<int64_t>(index) * FRAME_US,
            "Keep PTS continuous across the group time-code boundary");
        reader.Advance();
    }
    Require(reader.Peek() == nullptr, "Reach EOS after the second group");
}

void TestReadAfterTruncation()
{
    Bytes stream = MakeHeaders(false);
    AppendVop(stream, INTRA_VOP, FIRST_TICK);
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK + FRAME_TICKS);
    const auto file = WriteFile(stream);
    const int fd = fileno(file.get());
    Mpeg4ElementaryStream reader;
    Require(OpenStream(reader, file, stream), "Index the complete input before it changes");
    const auto &sample = CurrentSample(reader);
    Require(sample.size > 0, "The indexed sample has payload bytes");
    const int32_t sampleSize = sample.size;
    Bytes destination(static_cast<size_t>(sampleSize));
    Require(ftruncate(fd, 0) == 0, "Shorten the input after indexing");
    Require(!reader.ReadSample(destination.data(), sampleSize), "Report a short file read");
    Require(CurrentSample(reader).size == sampleSize && CurrentSample(reader).ptsUs == 0,
        "Keep the current sample after a failed read");
}

void TestBPictureTiming()
{
    Bytes stream = MakeHeaders(false, true);
    AppendVop(stream, INTRA_VOP, FIRST_TICK);
    AppendVop(stream, PREDICTED_VOP, FIRST_TICK + FOURTH_FRAME_INDEX * FRAME_TICKS);
    AppendVop(stream, BIDIRECTIONAL_VOP, FIRST_TICK + FRAME_TICKS);
    AppendVop(stream, BIDIRECTIONAL_VOP, FIRST_TICK + THIRD_FRAME_INDEX * FRAME_TICKS);
    const auto file = WriteFile(stream);
    Mpeg4ElementaryStream reader;
    Require(OpenStream(reader, file, stream), "Read a stream with bidirectional prediction");
    const std::array<int64_t, FRAME_COUNT> decodeOrderPts {0, FOURTH_FRAME_PTS_US, FRAME_US, THIRD_FRAME_PTS_US};
    for (const int64_t ptsUs : decodeOrderPts) {
        Require(CurrentSample(reader).ptsUs == ptsUs, "Preserve decoder input order and presentation timestamps");
        reader.Advance();
    }
    Require(reader.Peek() == nullptr, "Reach EOS after the reordered pictures");
    Require(reader.GetMetadata().durationUs == FRAME_US * static_cast<int64_t>(FRAME_COUNT),
        "Use the maximum presentation timestamp for duration");
}
}

int main()
{
    TestSliceAndSeek(false);
    TestSliceAndSeek(true);
    TestGovTimeWrap();
    TestBPictureTiming();
    TestInvalidStream();
    TestPreviewKeepsPlaybackCursor();
    TestReadAfterTruncation();
    std::puts("MPEG-4 elementary stream regression passed");
    return 0;
}
