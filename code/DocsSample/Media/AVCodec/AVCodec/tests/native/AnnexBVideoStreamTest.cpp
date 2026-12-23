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

#include <cstdio>
#include <algorithm>
#include <array>
#include <cstdio>
#include <cstdlib>
#include <initializer_list>
#include <iterator>
#include <memory>
#include <vector>
#include <unistd.h>
#include "AnnexBVideoStream.h"
#include "TestCheck.h"

namespace {
using Codec = ElementaryVideoStream::Codec;
using Bytes = std::vector<uint8_t>;
using TestSupport::Require;

constexpr int32_t AVC_WIDTH = 1920;
constexpr int32_t AVC_HEIGHT = 1080;
constexpr int32_t HEVC_WIDTH = 320;
constexpr int32_t HEVC_HEIGHT = 240;
constexpr int64_t SECOND_FRAME_US = 33333;
constexpr size_t SCAN_CHUNK_BYTES = 64 * 1024;
constexpr size_t START_CODE_BYTES = 3;
// 起始码的最后一个字节落在下一个读取块内。
constexpr size_t START_CODE_PREFIX_BYTES = 2;
constexpr char TEMPATE[] = "/tmp/avcodec-annexb-XXXXXX";

using TempFile = std::unique_ptr<FILE, decltype(&fclose)>;

TempFile CreateInputFile()
{
    std::array<char, sizeof(TEMPATE)> path {};
    std::copy(std::begin(TEMPATE), std::end(TEMPATE), path.begin());
    const int fd = mkstemp(path.data());
    Require(fd >= 0, "Create a private temporary input");
    // 路径立即删除，文件只通过本次打开的描述符访问。
    (void)unlink(path.data());
    TempFile file(fdopen(fd, "w+"), &fclose);
    if (!file) {
        close(fd);
    }
    Require(file != nullptr, "Open the temporary input");
    return file;
}

void AppendNal(Bytes &stream, std::initializer_list<uint8_t> nal)
{
    stream.insert(stream.end(), {0, 0, 1});
    stream.insert(stream.end(), nal);
}

Bytes MakeStream(Codec codec)
{
    Bytes stream;
    if (codec == Codec::AVC) {
        AppendNal(stream, {0x67, 0x42, 0xc0, 0x28, 0xda, 0x81, 0xe0, 0x08, 0x97, 0x96, 0x6a, 0x02,
            0x02, 0x02, 0x0f, 0x08, 0x04, 0x2a});
        AppendNal(stream, {0x68, 0xce, 0x3c, 0x80});
        AppendNal(stream, {0x65, 0x80});
        AppendNal(stream, {0x65, 0x40});
        return stream;
    }
    AppendNal(stream, {0x40, 0x01, 0x80});
    AppendNal(stream, {0x42, 0x01, 0x01, 0x01, 0x60, 0, 0, 3, 0, 0x90, 0, 0, 3, 0, 0, 3, 0, 0x3c,
        0xa0, 0x0a, 0x08, 0x0f, 0x16, 0x59, 0x2a});
    AppendNal(stream, {0x44, 0x01, 0x80});
    AppendNal(stream, {0x28, 0x01, 0x80});
    AppendNal(stream, {0x28, 0x01, 0x40});
    return stream;
}

void CheckStream(Codec codec, int32_t width, int32_t height)
{
    Bytes bytes = MakeStream(codec);
    bytes.resize(SCAN_CHUNK_BYTES - START_CODE_PREFIX_BYTES, 0xff);
    const auto secondOffset = bytes.size();
    if (codec == Codec::AVC) {
        AppendNal(bytes, {0x65, 0x80});
    } else {
        AppendNal(bytes, {0x28, 0x01, 0x80});
    }
    const auto file = CreateInputFile();
    Require(fwrite(bytes.data(), 1, bytes.size(), file.get()) == bytes.size() && fflush(file.get()) == 0,
        "Write Annex B input");
    AnnexBVideoStream stream(codec);
    const auto fd = fileno(file.get());
    Require(stream.Open(fd, 0, bytes.size()), "Index Annex B stream");
    Require(stream.GetMetadata().width == width && stream.GetMetadata().height == height, "Read SPS dimensions");
    Require(stream.Peek() && stream.Peek()->size == static_cast<int32_t>(secondOffset),
        "Keep both slices in the first picture");
    stream.Advance();
    Require(stream.Peek() && stream.Peek()->ptsUs == SECOND_FRAME_US &&
        stream.Peek()->offset == static_cast<int64_t>(secondOffset), "Read a start code spanning two chunks");
    const int32_t sampleSize = stream.Peek()->size;
    stream.Advance();
    Require(stream.Peek() == nullptr, "End after two pictures");
    Require(stream.Seek(SECOND_FRAME_US, ElementaryVideoStream::SeekMode::PREVIOUS_SYNC), "Seek to second keyframe");
    Require(stream.Peek() && stream.Peek()->size > sampleSize, "Prepend the parameter sets on seek");
    Bytes output(static_cast<size_t>(stream.Peek()->size));
    Require(stream.ReadSample(output.data(), output.size()) && output[START_CODE_BYTES] == bytes[START_CODE_BYTES],
        "Read parameter sets first");
    Require(!stream.Open(fd, 0, bytes.size() - 1) && stream.Peek() == nullptr, "Reject a truncated slice header");
}
}

int main()
{
    CheckStream(Codec::AVC, AVC_WIDTH, AVC_HEIGHT);
    CheckStream(Codec::HEVC, HEVC_WIDTH, HEVC_HEIGHT);
    std::puts("Annex B elementary stream regression passed");
    return 0;
}
