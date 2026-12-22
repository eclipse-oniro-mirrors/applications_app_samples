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

#include "NativePlayerContext.h"

#include <array>
#include <cerrno>
#include <cmath>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>
#include <memory>
#include <new>
#include <string>
#include <vector>
#include <multimedia/player_framework/native_avbuffer.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avsource.h>

namespace {
constexpr double MAX_SAFE_JS_INTEGER = 9007199254740991.0;
constexpr size_t MAX_SUBTITLE_BYTES = 1024 * 1024;
constexpr int32_t MAX_SUBTITLE_SAMPLES = 100000;
constexpr int32_t MAX_TRACKS = 64;
constexpr int32_t SAMPLE_CAPACITY = 4096;
constexpr int32_t TX3G_LENGTH_BYTES = 2;
constexpr int64_t LAST_CUE_DURATION_US = 2000000;
constexpr int64_t US_PER_SECOND = 1000000;
constexpr int64_t US_PER_MINUTE = 60 * US_PER_SECOND;
constexpr int64_t US_PER_HOUR = 60 * US_PER_MINUTE;
constexpr int32_t MS_PER_SECOND = 1000;
constexpr size_t TWO_DIGITS = 2;
constexpr size_t THREE_DIGITS = 3;

struct SubtitleSample {
    int64_t ptsUs = 0;
    std::string text;
};

struct SubtitleWork {
    int32_t fd = -1;
    int64_t offset = 0;
    int64_t length = 0;
    std::string text;
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;

    ~SubtitleWork()
    {
        if (fd >= 0) { close(fd); }
    }
};

using Source = std::unique_ptr<OH_AVSource, decltype(&OH_AVSource_Destroy)>;
using Demuxer = std::unique_ptr<OH_AVDemuxer, decltype(&OH_AVDemuxer_Destroy)>;
using Buffer = std::unique_ptr<OH_AVBuffer, decltype(&OH_AVBuffer_Destroy)>;
using Format = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;

// 仅接收纯文本字幕；位图字幕和带排版的ASS/SSA需要专门渲染，不在此处转换。
bool IsTextSubtitle(const char *mime)
{
    return mime != nullptr && (strstr(mime, "subrip") != nullptr || strstr(mime, "vtt") != nullptr ||
        strstr(mime, "tx3g") != nullptr);
}

int32_t FindSubtitleTrack(OH_AVSource *source, int32_t trackCount)
{
    for (int32_t index = 0; index < trackCount; ++index) {
        Format format(OH_AVSource_GetTrackFormat(source, index), OH_AVFormat_Destroy);
        const char *mime = nullptr;
        int32_t type = -1;
        if (format == nullptr) { continue; }
        const bool subtitleType = OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_TRACK_TYPE, &type) &&
            type == MEDIA_TYPE_SUBTITLE;
        if (subtitleType) { return index; }
        if (OH_AVFormat_GetStringValue(format.get(), OH_MD_KEY_CODEC_MIME, &mime) && IsTextSubtitle(mime)) {
            return index;
        }
    }
    return -1;
}

// tx3g样本以两字节大端长度开头，其后是UTF-8文本，结尾可能带样式扩展。
std::string ReadSampleText(const uint8_t *data, int32_t size, bool tx3g)
{
    int32_t begin = 0;
    if (tx3g && size >= TX3G_LENGTH_BYTES) {
        const int32_t length = static_cast<int32_t>((data[0] << 8) | data[1]);
        // 声明长度超过可用载荷时视为损坏样本，避免把长度前缀当成字幕正文。
        if (length > size - TX3G_LENGTH_BYTES) { return std::string(); }
        begin = TX3G_LENGTH_BYTES;
        size = length;
    }
    while (size > begin && data[size - 1] == 0) { --size; }
    return size > begin ? std::string(reinterpret_cast<const char *>(data + begin), size - begin) : std::string();
}

bool ReadSubtitleSamples(OH_AVDemuxer *demuxer, int32_t track, bool tx3g, std::vector<SubtitleSample> &samples)
{
    Buffer buffer(OH_AVBuffer_Create(SAMPLE_CAPACITY), OH_AVBuffer_Destroy);
    if (buffer == nullptr || OH_AVDemuxer_SelectTrackByID(demuxer, track) != AV_ERR_OK) { return false; }
    size_t bytes = 0;
    for (int32_t count = 0; count < MAX_SUBTITLE_SAMPLES; ++count) {
        OH_AVCodecBufferAttr attr {};
        if (OH_AVDemuxer_ReadSampleBuffer(demuxer, track, buffer.get()) != AV_ERR_OK ||
            OH_AVBuffer_GetBufferAttr(buffer.get(), &attr) != AV_ERR_OK) {
            return false;
        }
        if ((attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0) { break; }
        if (attr.size <= 0) { continue; }
        const auto *base = static_cast<const uint8_t *>(OH_AVBuffer_GetAddr(buffer.get()));
        if (base == nullptr || bytes + static_cast<size_t>(attr.size) > MAX_SUBTITLE_BYTES) { return false; }
        const auto *data = base + attr.offset;
        samples.push_back({ attr.pts, ReadSampleText(data, attr.size, tx3g) });
        bytes += static_cast<size_t>(attr.size);
    }
    return true;
}

// 转为定宽十进制，不足时在前面补零。
std::string Digits(int64_t value, size_t width)
{
    std::string text = std::to_string(value);
    return text.size() < width ? std::string(width - text.size(), '0') + text : text;
}

std::string FormatTime(int64_t ptsUs)
{
    const int64_t clamped = ptsUs < 0 ? 0 : ptsUs;
    const int64_t hours = clamped / US_PER_HOUR;
    const int64_t minutes = clamped % US_PER_HOUR / US_PER_MINUTE;
    const int64_t seconds = clamped % US_PER_MINUTE / US_PER_SECOND;
    const int64_t millis = clamped % US_PER_SECOND / (US_PER_SECOND / MS_PER_SECOND);
    return Digits(hours, TWO_DIGITS) + ":" + Digits(minutes, TWO_DIGITS) + ":" + Digits(seconds, TWO_DIGITS) +
        "," + Digits(millis, THREE_DIGITS);
}

// 样本本身已是SRT或WebVTT时直接拼接；否则按下一帧的PTS推算每条字幕的结束时间。
std::string BuildSubtitle(const std::vector<SubtitleSample> &samples)
{
    std::string text;
    for (const auto &sample : samples) {
        text += sample.text;
        text += '\n';
    }
    if (text.find("-->") != std::string::npos) { return text; }
    std::string srt;
    for (size_t index = 0; index < samples.size(); ++index) {
        const int64_t endUs = index + 1 < samples.size() ? samples[index + 1].ptsUs :
            samples[index].ptsUs + LAST_CUE_DURATION_US;
        srt += std::to_string(index + 1) + "\n" + FormatTime(samples[index].ptsUs) + " --> " + FormatTime(endUs) +
            "\n" + samples[index].text + "\n\n";
    }
    return srt;
}

void ExecuteSubtitle(napi_env, void *data)
{
    auto &work = *static_cast<SubtitleWork *>(data);
    try {
        Source source(OH_AVSource_CreateWithFD(work.fd, work.offset, work.length), OH_AVSource_Destroy);
        Format format(source ? OH_AVSource_GetSourceFormat(source.get()) : nullptr, OH_AVFormat_Destroy);
        int32_t tracks = 0;
        if (format == nullptr || !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_TRACK_COUNT, &tracks) ||
            tracks <= 0 || tracks > MAX_TRACKS) {
            return;
        }
        const int32_t track = FindSubtitleTrack(source.get(), tracks);
        if (track < 0) { return; }
        Demuxer demuxer(OH_AVDemuxer_CreateWithSource(source.get()), OH_AVDemuxer_Destroy);
        Format trackFormat(OH_AVSource_GetTrackFormat(source.get(), track), OH_AVFormat_Destroy);
        const char *mime = nullptr;
        const bool tx3g = OH_AVFormat_GetStringValue(trackFormat.get(), OH_MD_KEY_CODEC_MIME, &mime) &&
            mime != nullptr && strstr(mime, "tx3g") != nullptr;
        std::vector<SubtitleSample> samples;
        if (demuxer != nullptr && ReadSubtitleSamples(demuxer.get(), track, tx3g, samples)) {
            work.text = BuildSubtitle(samples);
        }
    } catch (const std::bad_alloc &) {
        work.text.clear();
    }
}

void CompleteSubtitle(napi_env env, napi_status status, void *data)
{
    const std::unique_ptr<SubtitleWork> work(static_cast<SubtitleWork *>(data));
    napi_value result = nullptr;
    if (status != napi_ok || work->text.empty()) {
        (void)napi_get_undefined(env, &result);
    } else {
        (void)napi_create_string_utf8(env, work->text.c_str(), work->text.size(), &result);
    }
    (void)napi_resolve_deferred(env, work->deferred, result);
    (void)napi_delete_async_work(env, work->work);
}
} // namespace

napi_value ExtractEmbeddedSubtitle(napi_env env, napi_callback_info info)
{
    enum ArgumentIndex { FD, OFFSET, LENGTH, COUNT };
    std::array<napi_value, COUNT> args {};
    size_t argc = args.size();
    double values[COUNT] = {};
    bool valid = napi_get_cb_info(env, info, &argc, args.data(), nullptr, nullptr) == napi_ok && argc == args.size();
    for (int32_t index = 0; valid && index < COUNT; ++index) {
        valid = napi_get_value_double(env, args[index], &values[index]) == napi_ok && std::isfinite(values[index]) &&
            values[index] >= 0 && values[index] <= MAX_SAFE_JS_INTEGER && std::floor(values[index]) == values[index];
    }
    napi_value promise = nullptr;
    napi_deferred deferred = nullptr;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) { return nullptr; }
    auto work = std::make_unique<SubtitleWork>();
    work->deferred = deferred;
    work->fd = valid ? fcntl(static_cast<int32_t>(values[FD]), F_DUPFD_CLOEXEC, 0) : -1;
    work->offset = static_cast<int64_t>(values[OFFSET]);
    work->length = static_cast<int64_t>(values[LENGTH]);
    napi_value name = nullptr;
    const bool prepared = work->fd >= 0 && work->length > 0 &&
        napi_create_string_utf8(env, "SubtitleTrack", NAPI_AUTO_LENGTH, &name) == napi_ok;
    const bool created = prepared &&
        napi_create_async_work(env, nullptr, name, ExecuteSubtitle, CompleteSubtitle, work.get(),
            &work->work) == napi_ok;
    const bool queued = created && napi_queue_async_work(env, work->work) == napi_ok;
    if (!queued) {
        napi_value empty = nullptr;
        (void)napi_get_undefined(env, &empty);
        (void)napi_resolve_deferred(env, deferred, empty);
        return promise;
    }
    (void)work.release();
    return promise;
}
