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

#include "MediaInspectionNative.h"

#include <algorithm>
#include <array>
#include <chrono>
#include <fcntl.h>
#include <limits>
#include <memory>
#include <new>
#include <sstream>
#include <sys/stat.h>
#include <unistd.h>
#include <multimedia/player_framework/native_avbuffer.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_averrors.h>
#include <multimedia/player_framework/native_avsource.h>
#include "../output/TranscodeSampleValidator.h"

namespace {
constexpr int64_t US_PER_MS = 1000;
constexpr int64_t MAX_TIMESTAMP = 9'007'199'254'740'991;
constexpr int64_t END_LOOKAHEAD_US = 2'000'000;
constexpr int64_t VALIDATION_TOLERANCE_US = 250'000;
constexpr int32_t REPORT_ROWS = 100;
constexpr int32_t SCAN_LIMIT = 2048;
constexpr int32_t SCAN_SECONDS = 3;
constexpr size_t SAMPLE_POSITION_COUNT = 3;
constexpr int64_t SAMPLE_MIDDLE_DIVISOR = 2;
constexpr int32_t SAMPLE_CAPACITY = 16 * 1024 * 1024;
constexpr int32_t MAX_TRACKS = 128;
constexpr int64_t MAX_END_SAMPLE_MARGIN_US = 1'000'000;
constexpr int64_t END_SAMPLE_MARGIN_DIVISOR = 10;

using Source = std::unique_ptr<OH_AVSource, decltype(&OH_AVSource_Destroy)>;
using Format = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;
using Demuxer = std::unique_ptr<OH_AVDemuxer, decltype(&OH_AVDemuxer_Destroy)>;
using Buffer = std::unique_ptr<OH_AVBuffer, decltype(&OH_AVBuffer_Destroy)>;

struct InspectionWork {
    int32_t fd = -1;
    int32_t track = 0;
    int64_t startUs = 0;
    int64_t endUs = 0;
    bool recording = false;
    bool cleanupUnconfirmed = false;
    bool limited = false;
    int32_t code = AV_ERR_UNKNOWN;
    std::string text;
    napi_deferred deferred = nullptr;
    napi_async_work work = nullptr;

    ~InspectionWork();
    void CloseFile();
};

InspectionWork::~InspectionWork()
{
    CloseFile();
}

void InspectionWork::CloseFile()
{
    if (fd >= 0) {
        // 关闭后不重试，fd可能已经被系统复用。
        cleanupUnconfirmed = close(fd) != 0 || cleanupUnconfirmed;
        fd = -1;
    }
}

void WriteSample(std::ostringstream &report, int32_t index, const OH_AVCodecBufferAttr &sample)
{
    report << index << ',' << sample.pts << ',' << sample.size << ','
        << ((sample.flags & AVCODEC_BUFFER_FLAGS_SYNC_FRAME) != 0) << ','
        << ((sample.flags & AVCODEC_BUFFER_FLAGS_CODEC_DATA) != 0) << ','
        << ((sample.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0) << '\n';
}

void ReadCompressedSamples(Demuxer &demuxer, Buffer &buffer, InspectionWork &work)
{
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(SCAN_SECONDS);
    std::ostringstream report;
    report << "read_index,pts_us,bytes,sync_frame,codec_data,eos\n";
    int32_t rows = 0;
    work.limited = true;
    for (int32_t index = 0; index < SCAN_LIMIT && std::chrono::steady_clock::now() < deadline; ++index) {
        OH_AVCodecBufferAttr sample {};
        work.code = OH_AVDemuxer_ReadSampleBuffer(demuxer.get(), work.track, buffer.get());
        if (work.code != AV_ERR_OK) {
            break;
        }
        work.code = OH_AVBuffer_GetBufferAttr(buffer.get(), &sample);
        if (work.code != AV_ERR_OK) {
            break;
        }
        const bool eos = (sample.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
        if ((sample.pts >= work.startUs && sample.pts <= work.endUs) || eos) {
            WriteSample(report, index, sample);
            ++rows;
        }
        if (eos || sample.pts > work.endUs + END_LOOKAHEAD_US) {
            work.limited = false;
            break;
        }
        if (rows >= REPORT_ROWS) {
            break;
        }
    }
    work.text = report.str();
}

void InspectSamples(const Source &source, int32_t tracks, InspectionWork &work)
{
    if (work.track >= tracks) {
        work.code = AV_ERR_INVALID_VAL;
        return;
    }
    Demuxer demuxer(OH_AVDemuxer_CreateWithSource(source.get()), OH_AVDemuxer_Destroy);
    Buffer buffer(OH_AVBuffer_Create(SAMPLE_CAPACITY), OH_AVBuffer_Destroy);
    if (!demuxer || !buffer) {
        work.code = AV_ERR_NO_MEMORY;
        return;
    }
    work.code = OH_AVDemuxer_SelectTrackByID(demuxer.get(), work.track);
    if (work.code == AV_ERR_OK && work.startUs >= US_PER_MS) {
        work.code = OH_AVDemuxer_SeekToTime(demuxer.get(), work.startUs / US_PER_MS, SEEK_MODE_PREVIOUS_SYNC);
    }
    if (work.code == AV_ERR_OK) {
        ReadCompressedSamples(demuxer, buffer, work);
    }
}

int32_t FindVideoTrack(const Source &source, int32_t tracks)
{
    for (int32_t track = 0; track < tracks; ++track) {
        Format format(OH_AVSource_GetTrackFormat(source.get(), track), OH_AVFormat_Destroy);
        int32_t type = -1;
        if (format && OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_TRACK_TYPE, &type) && type == MEDIA_TYPE_VID) {
            return track;
        }
    }
    return -1;
}

void InspectRecording(const Source &source, int32_t tracks, int64_t duration, InspectionWork &work)
{
    const int32_t videoTrack = FindVideoTrack(source, tracks);
    if (videoTrack < 0 || duration <= 0) {
        work.code = AV_ERR_INVALID_VAL;
        return;
    }
    const int64_t tailMargin = std::clamp(duration / END_SAMPLE_MARGIN_DIVISOR, int64_t{1}, MAX_END_SAMPLE_MARGIN_US);
    const std::array<int64_t, SAMPLE_POSITION_COUNT> targets {0, duration / SAMPLE_MIDDLE_DIVISOR,
        duration - tailMargin};
    const std::atomic<bool> cancelled{false};
    std::ostringstream report;
    int64_t last = -1;
    work.code = AV_ERR_OK;
    for (const auto target : targets) {
        if (target == last) {
            continue;
        }
        last = target;
        const auto sample = ValidateTranscodeOutputSample(work.fd, videoTrack, target, duration,
            VALIDATION_TOLERANCE_US, cancelled);
        report << "PTS(us) " << target << " -> " << sample.actualPtsUs << '\n';
        if (!sample.failure.empty()) {
            report << sample.failure << '\n';
            work.code = AV_ERR_UNKNOWN;
        }
        if (sample.stopCode != AV_ERR_OK || sample.destroyCode != AV_ERR_OK) {
            report << "Stop=" << sample.stopCode << " Destroy=" << sample.destroyCode << '\n';
            work.code = AV_ERR_UNKNOWN;
        }
        if (sample.destroyCode != AV_ERR_OK) {
            work.cleanupUnconfirmed = true;
            break;
        }
    }
    work.text = report.str();
}

void ExecuteInspection(napi_env, void *data)
{
    auto &work = *static_cast<InspectionWork *>(data);
    struct stat file {};
    if (fstat(work.fd, &file) != 0 || !S_ISREG(file.st_mode) || file.st_size <= 0) {
        work.code = AV_ERR_INVALID_VAL;
        return;
    }
    try {
        Source source(OH_AVSource_CreateWithFD(work.fd, 0, file.st_size), OH_AVSource_Destroy);
        Format format(source ? OH_AVSource_GetSourceFormat(source.get()) : nullptr, OH_AVFormat_Destroy);
        int32_t tracks = 0;
        if (!format || !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_TRACK_COUNT, &tracks) ||
            tracks <= 0 || tracks > MAX_TRACKS) {
            work.code = AV_ERR_INVALID_VAL;
            return;
        }
        if (work.recording) {
            int64_t duration = 0;
            OH_AVFormat_GetLongValue(format.get(), OH_MD_KEY_DURATION, &duration);
            InspectRecording(source, tracks, duration, work);
        } else {
            InspectSamples(source, tracks, work);
        }
    } catch (const std::bad_alloc &) {
        work.code = AV_ERR_NO_MEMORY;
    }
}

void CompleteInspection(napi_env env, napi_status status, void *data)
{
    std::unique_ptr<InspectionWork> work(static_cast<InspectionWork *>(data));
    work->CloseFile();
    napi_value output = nullptr;
    napi_value text = nullptr;
    napi_value code = nullptr;
    napi_value cleanup = nullptr;
    napi_value limited = nullptr;
    if (napi_create_object(env, &output) == napi_ok &&
        napi_create_string_utf8(env, work->text.c_str(), work->text.size(), &text) == napi_ok &&
        napi_create_int32(env, status == napi_ok ? work->code : AV_ERR_UNKNOWN, &code) == napi_ok &&
        napi_get_boolean(env, work->cleanupUnconfirmed, &cleanup) == napi_ok &&
        napi_get_boolean(env, work->limited, &limited) == napi_ok &&
        napi_set_named_property(env, output, "text", text) == napi_ok &&
        napi_set_named_property(env, output, "code", code) == napi_ok &&
        napi_set_named_property(env, output, "cleanupUnconfirmed", cleanup) == napi_ok &&
        napi_set_named_property(env, output, "limited", limited) == napi_ok) {
        napi_resolve_deferred(env, work->deferred, output);
    } else {
        napi_value error = nullptr;
        if (napi_get_undefined(env, &error) == napi_ok) {
            napi_reject_deferred(env, work->deferred, error);
        }
    }
    napi_delete_async_work(env, work->work);
}

bool ReadInspection(napi_env env, napi_callback_info info, InspectionWork &work)
{
    enum Field { FD, TRACK, START, END, COUNT };
    std::array<napi_value, COUNT> args {};
    size_t argc = args.size();
    int32_t fd = -1;
    if (napi_get_cb_info(env, info, &argc, args.data(), nullptr, nullptr) != napi_ok ||
        argc != (work.recording ? 1U : args.size()) ||
        napi_get_value_int32(env, args[FD], &fd) != napi_ok || fd < 0) {
        return false;
    }
    if (!work.recording && (napi_get_value_int32(env, args[TRACK], &work.track) != napi_ok || work.track < 0 ||
        napi_get_value_int64(env, args[START], &work.startUs) != napi_ok ||
        napi_get_value_int64(env, args[END], &work.endUs) != napi_ok ||
        work.startUs < 0 || work.endUs < work.startUs || work.endUs > MAX_TIMESTAMP)) {
        return false;
    }
    work.fd = fcntl(fd, F_DUPFD_CLOEXEC, 0);
    return work.fd >= 0;
}

napi_value QueueInspection(napi_env env, napi_callback_info info, bool recording)
{
    std::unique_ptr<InspectionWork> work;
    try {
        work = std::make_unique<InspectionWork>();
    } catch (const std::bad_alloc &) {
        napi_throw_error(env, nullptr, "Allocate media inspection");
        return nullptr;
    }
    work->recording = recording;
    if (!ReadInspection(env, info, *work)) {
        napi_throw_type_error(env, nullptr, "Invalid media inspection arguments");
        return nullptr;
    }
    napi_value promise = nullptr;
    napi_value resource = nullptr;
    if (napi_create_promise(env, &work->deferred, &promise) != napi_ok ||
        napi_create_string_utf8(env, "mediaInspection", NAPI_AUTO_LENGTH, &resource) != napi_ok ||
        napi_create_async_work(env, nullptr, resource, ExecuteInspection, CompleteInspection, work.get(),
            &work->work) != napi_ok || napi_queue_async_work(env, work->work) != napi_ok) {
        if (work->work != nullptr) {
            napi_delete_async_work(env, work->work);
        }
        napi_throw_error(env, nullptr, "Queue media inspection");
        return nullptr;
    }
    (void)work.release();
    return promise;
}
} // namespace

napi_value InspectCompressedSamples(napi_env env, napi_callback_info info)
{
    return QueueInspection(env, info, false);
}

napi_value InspectRecordingFrames(napi_env env, napi_callback_info info)
{
    return QueueInspection(env, info, true);
}
