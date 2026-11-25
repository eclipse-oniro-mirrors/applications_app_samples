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

#include "avi_audio_timing.h"

#include <array>
#include <cerrno>
#include <cstddef>
#include <cstring>
#include <limits>
#include <new>
#include <unistd.h>
#include <vector>

namespace {
constexpr size_t FOURCC_BYTES = 4;
constexpr size_t CHUNK_HEADER_BYTES = 8;
constexpr uint32_t RIFF_CHUNK_ALIGNMENT = 2;
constexpr size_t RIFF_HEADER_BYTES = CHUNK_HEADER_BYTES + FOURCC_BYTES;
constexpr size_t LIST_HEADER_BYTES = CHUNK_HEADER_BYTES + FOURCC_BYTES;
constexpr size_t AVI_HEADER_PREFIX_BYTES = RIFF_HEADER_BYTES + LIST_HEADER_BYTES;
constexpr size_t STREAM_ID_BYTES = 2;
constexpr size_t MAX_HEADER_BYTES = 1024 * 1024;
constexpr size_t MAX_MEDIA_CHUNKS = 8'192;
constexpr size_t STREAM_TIME_SCALE_OFFSET = 20;
constexpr size_t STREAM_RATE_OFFSET = 24;
constexpr size_t STREAM_START_OFFSET = 28;
constexpr size_t STREAM_SAMPLE_SIZE_OFFSET = 44;
constexpr size_t STREAM_HEADER_BYTES = STREAM_SAMPLE_SIZE_OFFSET + sizeof(uint32_t);
constexpr size_t BLOCK_ALIGN_OFFSET = 12;
constexpr size_t WAVE_FORMAT_BYTES = BLOCK_ALIGN_OFFSET + sizeof(uint16_t);
constexpr uint16_t WAVE_FORMAT_AMR_NB = 0x0038;
constexpr uint32_t AMR_FRAMES_PER_SECOND = 50;
constexpr uint32_t IDENTITY_DIVISOR = 1;
constexpr int32_t MAX_NUMERIC_TRACK_ID = 99;
constexpr std::array<uint8_t, 16> AMR_FRAME_SIZES { 13, 14, 16, 18, 20, 21, 27, 32, 6, 0, 0, 0, 0, 0, 0, 1 };

bool ReadAt(int32_t fd, int64_t position, uint8_t *data, size_t size)
{
    size_t done = 0;
    while (done < size) {
        const ssize_t count = pread(fd, data + done, size - done, position + static_cast<int64_t>(done));
        if (count < 0 && errno == EINTR) {
            continue;
        }
        if (count <= 0) {
            return false;
        }
        done += static_cast<size_t>(count);
    }
    return true;
}

bool MatchesFourCc(const uint8_t *data, const char *fourCc)
{
    return std::memcmp(data, fourCc, FOURCC_BYTES) == 0;
}

uint32_t ReadLe16(const uint8_t *data)
{
    constexpr uint32_t bitsPerByte = 8;
    return data[0] | (static_cast<uint32_t>(data[1]) << bitsPerByte);
}

uint32_t ReadLe32(const uint8_t *data)
{
    constexpr uint32_t bitsPerHalfWord = 16;
    return ReadLe16(data) | (ReadLe16(data + sizeof(uint16_t)) << bitsPerHalfWord);
}

struct AviChunk {
    const uint8_t *name = nullptr;
    const uint8_t *data = nullptr;
    size_t size = 0;
};

struct FileChunk {
    std::array<uint8_t, CHUNK_HEADER_BYTES> header {};
    int64_t data = 0;
    int64_t size = 0;
};

bool ReadFileChunk(int32_t fd, int64_t &position, int64_t end, FileChunk &chunk)
{
    if (end - position < static_cast<int64_t>(chunk.header.size()) ||
        !ReadAt(fd, position, chunk.header.data(), chunk.header.size())) {
        return false;
    }
    chunk.data = position + static_cast<int64_t>(chunk.header.size());
    chunk.size = ReadLe32(chunk.header.data() + FOURCC_BYTES);
    const int64_t paddedSize = chunk.size + chunk.size % RIFF_CHUNK_ALIGNMENT;
    if (paddedSize > end - chunk.data) {
        return false;
    }
    position = chunk.data + paddedSize;
    return true;
}

bool MatchesAudioChunk(const FileChunk &chunk, int32_t trackIndex)
{
    constexpr int32_t decimalBase = 10;
    return chunk.header[0] == '0' + trackIndex / decimalBase &&
        chunk.header[1] == '0' + trackIndex % decimalBase &&
        chunk.header[STREAM_ID_BYTES] == 'w' && chunk.header[STREAM_ID_BYTES + 1] == 'b';
}

uint32_t FindAmrPacketSize(int32_t fd, int64_t position, int64_t end, int32_t trackIndex)
{
    uint32_t packetSize = 0;
    for (size_t index = 0; position < end && index < MAX_MEDIA_CHUNKS; ++index) {
        FileChunk chunk;
        if (!ReadFileChunk(fd, position, end, chunk) || MatchesFourCc(chunk.header.data(), "LIST")) {
            return 0;
        }
        if (!MatchesAudioChunk(chunk, trackIndex) || chunk.size == 0) {
            continue;
        }
        uint8_t header = 0;
        constexpr uint8_t frameTypeShift = 3;
        constexpr uint8_t frameTypeMask = 0x0F;
        constexpr uint8_t paddingMask = 0x83;
        if (!ReadAt(fd, chunk.data, &header, sizeof(header)) || (header & paddingMask) != 0 ||
            chunk.size != AMR_FRAME_SIZES[(header >> frameTypeShift) & frameTypeMask] ||
            (packetSize > 0 && chunk.size != packetSize)) {
            return 0;
        }
        packetSize = static_cast<uint32_t>(chunk.size);
    }
    return position == end ? packetSize : 0;
}

uint32_t FindAmrPacketSizeInMovie(int32_t fd, int64_t position, int64_t end, int32_t trackIndex)
{
    for (size_t index = 0; position < end && index < MAX_MEDIA_CHUNKS; ++index) {
        FileChunk chunk;
        if (!ReadFileChunk(fd, position, end, chunk)) {
            return 0;
        }
        std::array<uint8_t, FOURCC_BYTES> listName;
        if (MatchesFourCc(chunk.header.data(), "LIST") && chunk.size >= static_cast<int64_t>(listName.size()) &&
            ReadAt(fd, chunk.data, listName.data(), listName.size()) && MatchesFourCc(listName.data(), "movi")) {
            const int64_t contents = chunk.data + static_cast<int64_t>(listName.size());
            return FindAmrPacketSize(fd, contents, chunk.data + chunk.size, trackIndex);
        }
    }
    return 0;
}

bool ReadChunk(const uint8_t *&cursor, size_t &remaining, AviChunk &chunk)
{
    if (remaining < CHUNK_HEADER_BYTES) {
        return false;
    }
    const size_t size = ReadLe32(cursor + FOURCC_BYTES);
    const size_t padding = size % RIFF_CHUNK_ALIGNMENT;
    if (size > remaining - CHUNK_HEADER_BYTES || padding > remaining - CHUNK_HEADER_BYTES - size) {
        return false;
    }
    chunk = {cursor, cursor + CHUNK_HEADER_BYTES, size};
    const size_t bytes = CHUNK_HEADER_BYTES + size + padding;
    cursor += bytes;
    remaining -= bytes;
    return true;
}

bool IsStreamList(const AviChunk &chunk)
{
    return MatchesFourCc(chunk.name, "LIST") && chunk.size >= FOURCC_BYTES && MatchesFourCc(chunk.data, "strl");
}

bool UsesAmrFrameClock(const AviChunk &stream, int32_t demuxerBlockAlign)
{
    const uint8_t *streamHeader = nullptr;
    const uint8_t *waveFormat = nullptr;
    const uint8_t *cursor = stream.data + FOURCC_BYTES;
    size_t remaining = stream.size - FOURCC_BYTES;
    AviChunk chunk;
    while (remaining > 0) {
        if (!ReadChunk(cursor, remaining, chunk)) {
            return false;
        }
        if (MatchesFourCc(chunk.name, "strh") && chunk.size >= STREAM_HEADER_BYTES) {
            streamHeader = chunk.data;
        } else if (MatchesFourCc(chunk.name, "strf") && chunk.size >= WAVE_FORMAT_BYTES) {
            waveFormat = chunk.data;
        }
    }
    if (streamHeader == nullptr || waveFormat == nullptr || !MatchesFourCc(streamHeader, "auds") ||
        ReadLe16(waveFormat) != WAVE_FORMAT_AMR_NB || ReadLe32(streamHeader + STREAM_START_OFFSET) != 0) {
        return false;
    }
    const uint64_t scale = ReadLe32(streamHeader + STREAM_TIME_SCALE_OFFSET);
    const uint64_t rate = ReadLe32(streamHeader + STREAM_RATE_OFFSET);
    const uint32_t blockAlign = ReadLe16(waveFormat + BLOCK_ALIGN_OFFSET);
    return scale > 0 && rate == scale * AMR_FRAMES_PER_SECOND &&
        blockAlign == static_cast<uint32_t>(demuxerBlockAlign) &&
        ReadLe32(streamHeader + STREAM_SAMPLE_SIZE_OFFSET) == 0;
}

bool UsesAmrFrameClock(const std::vector<uint8_t> &header, int32_t trackIndex, int32_t demuxerBlockAlign)
{
    const uint8_t *cursor = header.data();
    size_t remaining = header.size();
    AviChunk chunk;
    while (ReadChunk(cursor, remaining, chunk)) {
        if (!IsStreamList(chunk)) {
            continue;
        }
        if (trackIndex == 0) {
            return UsesAmrFrameClock(chunk, demuxerBlockAlign);
        }
        --trackIndex;
    }
    return false;
}

bool ReadAviHeaderPrefix(int32_t fd, int64_t offset, std::array<uint8_t, AVI_HEADER_PREFIX_BYTES> &prefix)
{
    return ReadAt(fd, offset, prefix.data(), prefix.size()) && MatchesFourCc(prefix.data(), "RIFF") &&
        MatchesFourCc(prefix.data() + CHUNK_HEADER_BYTES, "AVI ") &&
        MatchesFourCc(prefix.data() + RIFF_HEADER_BYTES, "LIST") &&
        MatchesFourCc(prefix.data() + RIFF_HEADER_BYTES + CHUNK_HEADER_BYTES, "hdrl");
}
} // 匿名命名空间

uint32_t GetAviAmrTimestampDivisor(int32_t fd, int64_t offset, int64_t length, int32_t trackIndex,
    int32_t demuxerBlockAlign)
{
    const int64_t prefixBytes = static_cast<int64_t>(AVI_HEADER_PREFIX_BYTES);
    if (fd < 0 || offset < 0 || length < prefixBytes || offset > std::numeric_limits<int64_t>::max() - length ||
        trackIndex < 0 || trackIndex > MAX_NUMERIC_TRACK_ID || demuxerBlockAlign <= 0) {
        return IDENTITY_DIVISOR;
    }
    std::array<uint8_t, AVI_HEADER_PREFIX_BYTES> prefix;
    if (!ReadAviHeaderPrefix(fd, offset, prefix)) {
        return IDENTITY_DIVISOR;
    }
    const uint32_t size = ReadLe32(prefix.data() + RIFF_HEADER_BYTES + FOURCC_BYTES);
    const int64_t containerBytes = ReadLe32(prefix.data() + FOURCC_BYTES) + static_cast<int64_t>(CHUNK_HEADER_BYTES);
    const int64_t mediaStart = static_cast<int64_t>(RIFF_HEADER_BYTES + CHUNK_HEADER_BYTES) + size +
        size % RIFF_CHUNK_ALIGNMENT;
    if (size <= FOURCC_BYTES || size > MAX_HEADER_BYTES || containerBytes != length || mediaStart > containerBytes) {
        return IDENTITY_DIVISOR;
    }
    try {
        std::vector<uint8_t> header(size - FOURCC_BYTES);
        if (!ReadAt(fd, offset + prefixBytes, header.data(), header.size()) ||
            !UsesAmrFrameClock(header, trackIndex, demuxerBlockAlign)) {
            return IDENTITY_DIVISOR;
        }
    } catch (const std::bad_alloc &) {
        return IDENTITY_DIVISOR;
    }
    const uint32_t packetSize = FindAmrPacketSizeInMovie(fd, offset + mediaStart, offset + containerBytes, trackIndex);
    const auto blockAlign = static_cast<uint32_t>(demuxerBlockAlign);
    // AVI解封装器将块对齐单位当作样本单位。一个AMR帧占若干块时，用同一比例还原时间戳。
    return packetSize > blockAlign && packetSize % blockAlign == 0 ? packetSize / blockAlign : IDENTITY_DIVISOR;
}
