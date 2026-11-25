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
#include <cstdint>
#include <cstdio>
#include <memory>
#include <vector>

#include "Mpeg2ElementaryStream.h"
#include "TestCheck.h"

namespace {
using TestSupport::Require;
using Bytes = std::vector<uint8_t>;
using SeekMode = Mpeg2ElementaryStream::SeekMode;
using TempFile = std::unique_ptr<std::FILE, decltype(&std::fclose)>;

constexpr uint8_t PICTURE_START = 0x00;
constexpr uint8_t FIRST_SLICE = 0x01;
constexpr uint8_t SEQUENCE_HEADER = 0xB3;
constexpr uint8_t EXTENSION_START = 0xB5;
constexpr uint8_t SEQUENCE_END = 0xB7;
constexpr uint8_t GOP_START = 0xB8;
constexpr uint32_t SEQUENCE_EXTENSION = 1;
constexpr uint32_t PICTURE_CODING_EXTENSION = 8;
constexpr uint32_t FRAME_PICTURE = 3;
constexpr uint32_t TOP_FIELD = 1;
constexpr uint32_t INTRA_PICTURE = 1;
constexpr uint32_t PREDICTED_PICTURE = 2;
constexpr uint32_t BIDIRECTIONAL_PICTURE = 3;
constexpr uint32_t PAL_RATE_CODE = 3;
constexpr int32_t WIDTH = 320;
constexpr int32_t HEIGHT = 192;
constexpr int64_t FRAME_US = 40'000;
constexpr int64_t FPS = 25;
constexpr uint8_t PADDING = 0x5A;
constexpr size_t BITS_PER_BYTE = 8;
constexpr size_t FILE_PREFIX_BYTES = 11;
constexpr size_t SCAN_CHUNK_BYTES = 64 * 1024;
constexpr size_t START_PREFIX_SPLIT_BYTES = 2;

class BitWriter {
public:
    // 按码流位序将字段写入指定缓冲区。
    void Put(uint32_t value, size_t width, Bytes &bytes);

private:
    size_t bitInByte_ = 0;
};

void BitWriter::Put(uint32_t value, size_t width, Bytes &bytes)
{
    while (width != 0) {
        --width;
        if (bitInByte_ == 0) {
            bytes.push_back(0);
        }
        const size_t shift = BITS_PER_BYTE - 1 - bitInByte_;
        bytes.back() |= static_cast<uint8_t>(((value >> width) & 1U) << shift);
        bitInByte_ = (bitInByte_ + 1) % BITS_PER_BYTE;
    }
}

void AppendStart(Bytes &stream, uint8_t startCode)
{
    stream.insert(stream.end(), {0x00, 0x00, 0x01, startCode});
}

void AppendSequenceHeader(Bytes &stream)
{
    AppendStart(stream, SEQUENCE_HEADER);
    BitWriter bits;
    bits.Put(WIDTH, 12, stream); // horizontal_size_value
    bits.Put(HEIGHT, 12, stream); // vertical_size_value
    bits.Put(1, 4, stream); // aspect_ratio_information
    bits.Put(PAL_RATE_CODE, 4, stream); // frame_rate_code
    bits.Put(2500, 18, stream); // bit_rate_value
    bits.Put(1, 1, stream); // marker_bit
    bits.Put(112, 10, stream); // vbv_buffer_size_value
    bits.Put(0, 1, stream); // constrained_parameters_flag
    bits.Put(0, 2, stream); // load_intra_quantiser_matrix和load_non_intra_quantiser_matrix
}

void AppendSequenceExtension(Bytes &stream)
{
    AppendStart(stream, EXTENSION_START);
    BitWriter bits;
    bits.Put(SEQUENCE_EXTENSION, 4, stream);
    bits.Put(0x48, 8, stream); // Main Profile at Main Level
    bits.Put(1, 1, stream); // progressive_sequence
    bits.Put(1, 2, stream); // chroma_format，4:2:0
    bits.Put(0, 4, stream); // horizontal_size_extension和vertical_size_extension
    bits.Put(0, 12, stream); // bit_rate_extension
    bits.Put(1, 1, stream); // marker_bit
    bits.Put(0, 8, stream); // vbv_buffer_size_extension
    bits.Put(0, 1, stream); // low_delay
    bits.Put(0, 7, stream); // frame_rate_extension_n和frame_rate_extension_d
}

void AppendGop(Bytes &stream, uint32_t startFrame, bool closed)
{
    AppendStart(stream, GOP_START);
    BitWriter bits;
    bits.Put(0, 1, stream); // drop_frame_flag
    bits.Put(0, 11, stream); // time_code_hours和time_code_minutes
    bits.Put(1, 1, stream); // marker_bit
    bits.Put(0, 6, stream); // time_code_seconds
    bits.Put(startFrame, 6, stream); // time_code_pictures
    bits.Put(closed, 1, stream); // closed_gop
    bits.Put(0, 1, stream); // broken_link
}

void AppendPictureCodingExtension(Bytes &stream, uint32_t structure)
{
    AppendStart(stream, EXTENSION_START);
    BitWriter bits;
    bits.Put(PICTURE_CODING_EXTENSION, 4, stream);
    bits.Put(0x1111, 16, stream); // f_code
    bits.Put(0, 2, stream); // intra_dc_precision
    bits.Put(structure, 2, stream); // picture_structure
    bits.Put(0, 1, stream); // top_field_first
    bits.Put(1, 1, stream); // frame_pred_frame_dct
    bits.Put(0, 5, stream); // concealment_motion_vectors至repeat_first_field
    bits.Put(1, 1, stream); // chroma_420_type
    bits.Put(1, 1, stream); // progressive_frame
    bits.Put(0, 1, stream); // composite_display_flag
}

// 构造分帧所需的图像头和片起始码。
void AppendPicture(Bytes &stream, uint32_t type, uint32_t temporalReference, uint32_t structure = FRAME_PICTURE)
{
    AppendStart(stream, PICTURE_START);
    BitWriter bits;
    bits.Put(temporalReference, 10, stream);
    bits.Put(type, 3, stream);
    bits.Put(0xFFFF, 16, stream); // vbv_delay
    if (type == PREDICTED_PICTURE || type == BIDIRECTIONAL_PICTURE) {
        bits.Put(0, 1, stream); // full_pel_forward_vector
        bits.Put(7, 3, stream); // forward_f_code
    }
    if (type == BIDIRECTIONAL_PICTURE) {
        bits.Put(0, 1, stream); // full_pel_backward_vector
        bits.Put(7, 3, stream); // backward_f_code
    }
    bits.Put(0, 1, stream); // extra_bit_picture
    AppendPictureCodingExtension(stream, structure);
    AppendStart(stream, FIRST_SLICE);
    stream.push_back(PADDING);
}

Bytes MakeSequence()
{
    Bytes stream;
    AppendSequenceHeader(stream);
    AppendSequenceExtension(stream);
    return stream;
}

void AppendClosedGopWithBFrames(Bytes &stream)
{
    AppendGop(stream, 0, true);
    AppendPicture(stream, INTRA_PICTURE, 0);
    // 让下一图像起始码跨越扫描块边界。
    stream.resize(SCAN_CHUNK_BYTES - START_PREFIX_SPLIT_BYTES, PADDING);
    AppendPicture(stream, PREDICTED_PICTURE, 3);
    AppendPicture(stream, BIDIRECTIONAL_PICTURE, 1);
    AppendPicture(stream, BIDIRECTIONAL_PICTURE, 2);
}

TempFile WriteFile(const Bytes &bytes)
{
    TempFile file(std::tmpfile(), std::fclose);
    Require(file != nullptr, "Create the elementary stream input");
    const size_t written = std::fwrite(bytes.data(), 1, bytes.size(), file.get());
    Require(written == bytes.size() && std::fflush(file.get()) == 0, "Write the elementary stream input");
    return file;
}

const Mpeg2ElementaryStream::Sample &Current(const Mpeg2ElementaryStream &stream)
{
    const auto *sample = stream.Peek();
    Require(sample != nullptr, "Read the indexed picture");
    return *sample;
}

void CheckDisplayTimes(Mpeg2ElementaryStream &reader, const std::array<int64_t, 8> &displayFrames)
{
    for (size_t index = 0; index < displayFrames.size(); ++index) {
        const auto &sample = Current(reader);
        Require(sample.ptsUs == displayFrames[index] * FRAME_US, "Keep decode order and presentation timestamps");
        Require(sample.keyFrame == (index == 0 || index == 4), "Mark each group's I picture as a sync frame");
        reader.Advance();
    }
    Require(reader.Peek() == nullptr, "Read every indexed picture before EOS");
}

// 打开跨块的切片，检查开GOP的前导B帧和跳转后的配置头。
void TestTimingAndSeek()
{
    Bytes stream = MakeSequence();
    const size_t configSize = stream.size();
    AppendClosedGopWithBFrames(stream);
    const size_t secondGopOffset = stream.size();
    AppendGop(stream, 4, false);
    AppendPicture(stream, INTRA_PICTURE, 2);
    AppendPicture(stream, BIDIRECTIONAL_PICTURE, 0);
    AppendPicture(stream, BIDIRECTIONAL_PICTURE, 1);
    AppendPicture(stream, PREDICTED_PICTURE, 3);
    AppendStart(stream, SEQUENCE_END);

    Bytes input(FILE_PREFIX_BYTES, PADDING);
    input.insert(input.end(), stream.begin(), stream.end());
    AppendPicture(input, PREDICTED_PICTURE, 4);
    const auto file = WriteFile(input);
    const int32_t fd = fileno(file.get());
    Mpeg2ElementaryStream reader;
    Require(reader.Open(fd, FILE_PREFIX_BYTES, static_cast<int64_t>(stream.size())), "Index the selected FD range");
    Require(reader.GetCodec() == ElementaryVideoStream::Codec::MPEG2, "Identify the MPEG-2 video codec");
    const auto &metadata = reader.GetMetadata();
    Require(metadata.width == WIDTH && metadata.height == HEIGHT, "Parse the sequence dimensions");
    Require(metadata.frameRate == FPS, "Read 25 frames per second from the sequence");
    const std::array<int64_t, 8> displayFrames {0, 3, 1, 2, 6, 4, 5, 7};
    Require(metadata.durationUs == static_cast<int64_t>(displayFrames.size()) * FRAME_US,
        "Include the last picture in the duration");
    Require(Current(reader).offset == FILE_PREFIX_BYTES, "Use file-relative sample offsets");
    CheckDisplayTimes(reader, displayFrames);

    constexpr int64_t secondGopSync = 6 * FRAME_US;
    Require(reader.Seek(5 * FRAME_US, SeekMode::NEXT_SYNC), "Find the next I picture");
    const auto &sync = Current(reader);
    Require(sync.ptsUs == secondGopSync && sync.keyFrame, "Find the open GOP restart timestamp");
    Require(sync.offset == static_cast<int64_t>(FILE_PREFIX_BYTES + secondGopOffset), "Preserve the GOP header");
    Bytes output(static_cast<size_t>(sync.size));
    Require(!reader.ReadSample(output.data(), sync.size - 1), "Reject a buffer smaller than the restart sample");
    Require(reader.ReadSample(output.data(), sync.size), "Read the restart sample and configuration");
    Require(output.size() >= configSize &&
        std::equal(stream.cbegin(), stream.cbegin() + configSize, output.cbegin()),
        "Prepend the sequence header and extension on seek");
    reader.Advance();
    Require(Current(reader).ptsUs == 7 * FRAME_US, "Skip leading B pictures whose references are before the seek");

    Mpeg2ElementaryStream::Sample preview;
    Require(reader.ReadClosestSyncSample(fd, 5 * FRAME_US, output.data(), static_cast<int32_t>(output.size()), preview),
        "Read the nearest I picture with an independent FD position");
    Require(preview.ptsUs == secondGopSync && Current(reader).ptsUs == 7 * FRAME_US,
        "Keep the playback cursor when reading a preview");
}

void CheckRejected(Mpeg2ElementaryStream &reader, const Bytes &stream, const char *message)
{
    const auto file = WriteFile(stream);
    Require(!reader.Open(fileno(file.get()), 0, static_cast<int64_t>(stream.size())), message);
    Require(reader.Peek() == nullptr, "Clear the sample cursor for an invalid stream");
}

void TestInvalidStream()
{
    Mpeg2ElementaryStream reader;
    Bytes stream;
    AppendSequenceHeader(stream);
    AppendPicture(stream, INTRA_PICTURE, 0);
    CheckRejected(reader, stream, "Require the MPEG-2 sequence extension");

    stream = MakeSequence();
    AppendStart(stream, PICTURE_START);
    stream.push_back(PADDING);
    CheckRejected(reader, stream, "Reject a truncated picture header");

    stream = MakeSequence();
    AppendPicture(stream, INTRA_PICTURE, 0, TOP_FIELD);
    CheckRejected(reader, stream, "Reject field pictures that need paired access units");
}
} // 匿名命名空间

int main()
{
    TestTimingAndSeek();
    TestInvalidStream();
    std::puts("MPEG-2 elementary stream regression passed");
    return 0;
}
