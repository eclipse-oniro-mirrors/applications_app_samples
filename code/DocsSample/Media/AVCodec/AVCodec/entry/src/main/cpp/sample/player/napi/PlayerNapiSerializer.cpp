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

#include "CleanupProgressNapi.h"
#include "PlayerNapiSerializer.h"

namespace {
const char *GetCompletionReasonName(PlaybackCompletionReason reason)
{
    switch (reason) {
        case PlaybackCompletionReason::COMPLETED:
            return "completed";
        case PlaybackCompletionReason::STOPPED:
            return "stopped";
        case PlaybackCompletionReason::ERROR:
        default:
            return "error";
    }
}

bool SetInt32Property(napi_env env, napi_value object, const char *name, int32_t value)
{
    napi_value property = nullptr;
    return napi_create_int32(env, value, &property) == napi_ok &&
        napi_set_named_property(env, object, name, property) == napi_ok;
}

bool SetInt64Property(napi_env env, napi_value object, const char *name, int64_t value)
{
    napi_value property = nullptr;
    return napi_create_int64(env, value, &property) == napi_ok &&
        napi_set_named_property(env, object, name, property) == napi_ok;
}

bool SetDoubleProperty(napi_env env, napi_value object, const char *name, double value)
{
    napi_value property = nullptr;
    return napi_create_double(env, value, &property) == napi_ok &&
        napi_set_named_property(env, object, name, property) == napi_ok;
}

bool SetBoolProperty(napi_env env, napi_value object, const char *name, bool value)
{
    napi_value property = nullptr;
    return napi_get_boolean(env, value, &property) == napi_ok &&
        napi_set_named_property(env, object, name, property) == napi_ok;
}

bool SetStringProperty(napi_env env, napi_value object, const char *name, const std::string &value)
{
    napi_value property = nullptr;
    return napi_create_string_utf8(env, value.c_str(), value.length(), &property) == napi_ok &&
        napi_set_named_property(env, object, name, property) == napi_ok;
}

bool PopulateDiagnostics(napi_env env, napi_value object, const PlaybackDiagnosticsInfo &info)
{
    napi_value diagnostics = nullptr;
    napi_value events = nullptr;
    if (napi_create_array_with_length(env, info.events.size(), &events) != napi_ok) {
        return false;
    }
    for (size_t index = 0; index < info.events.size(); ++index) {
        const auto &event = info.events[index];
        napi_value entry = nullptr;
        if (napi_create_object(env, &entry) != napi_ok ||
            !SetInt64Property(env, entry, "sequence", static_cast<int64_t>(event.sequence)) ||
            !SetInt64Property(env, entry, "seekId", static_cast<int64_t>(event.seekId)) ||
            !SetInt64Property(env, entry, "elapsedUs", event.elapsedUs) ||
            !SetInt64Property(env, entry, "mediaUs", event.mediaUs) ||
            !SetStringProperty(env, entry, "stage", event.stage) ||
            napi_set_element(env, events, static_cast<uint32_t>(index), entry) != napi_ok) {
            return false;
        }
    }
    return napi_create_object(env, &diagnostics) == napi_ok &&
        SetStringProperty(env, diagnostics, "sessionId", info.sessionId) &&
        SetStringProperty(env, diagnostics, "requestedConfiguration", info.requestedConfiguration) &&
        SetStringProperty(env, diagnostics, "observedConfiguration", info.observedConfiguration) &&
        napi_set_named_property(env, diagnostics, "events", events) == napi_ok &&
        SetDoubleProperty(env, diagnostics, "presentCallP95Us", info.presentCallP95Us) &&
        SetDoubleProperty(env, diagnostics, "presentCallMaxUs", info.presentCallMaxUs) &&
        SetInt64Property(env, diagnostics, "presentCallSamples", static_cast<int64_t>(info.presentCallSamples)) &&
        SetBoolProperty(env, diagnostics, "syncAvailable", info.syncAvailable) &&
        SetInt64Property(env, diagnostics, "avOffsetUs", info.avOffsetUs) &&
        SetDoubleProperty(env, diagnostics, "averageAbsoluteOffsetUs", info.averageAbsoluteOffsetUs) &&
        SetInt64Property(env, diagnostics, "maxAbsoluteOffsetUs", info.maxAbsoluteOffsetUs) &&
        SetInt64Property(env, diagnostics, "audioDevicePendingUs", info.audioDevicePendingUs) &&
        SetInt64Property(env, diagnostics, "audioQueueDurationUs", info.audioQueueDurationUs) &&
        SetInt64Property(env, diagnostics, "audioUnderruns", static_cast<int64_t>(info.audioUnderruns)) &&
        SetInt64Property(env, diagnostics, "syncDrops", static_cast<int64_t>(info.syncDrops)) &&
        SetInt64Property(env, diagnostics, "seekRebuildUs", info.seekRebuildUs) &&
        SetInt64Property(env, diagnostics, "seekFirstOutputUs", info.seekFirstOutputUs) &&
        SetBoolProperty(env, diagnostics, "audioInterrupted", info.audioInterrupted) &&
        SetInt64Property(env, diagnostics, "audioInterruptions", static_cast<int64_t>(info.audioInterruptions)) &&
        SetInt32Property(env, diagnostics, "lastAudioInterruptHint", info.lastAudioInterruptHint) &&
        SetBoolProperty(env, diagnostics, "backgroundPaused", info.backgroundPaused) &&
        napi_set_named_property(env, object, "diagnostics", diagnostics) == napi_ok;
}

bool PopulatePlaybackFailure(napi_env env, napi_value object, const PlaybackInfo &info)
{
    napi_value failure = nullptr;
    napi_value cleanup = nullptr;
    if (napi_create_object(env, &cleanup) != napi_ok ||
        !SetStringProperty(env, cleanup, "stage", info.cleanupFailure.stage) ||
        !SetInt32Property(env, cleanup, "code", info.cleanupFailure.code) ||
        !SetStringProperty(env, cleanup, "message", info.cleanupFailure.message) ||
        napi_set_named_property(env, object, "cleanupFailure", cleanup) != napi_ok) {
        return false;
    }
    if (napi_create_object(env, &failure) != napi_ok ||
        !SetStringProperty(env, failure, "stage", info.failure.stage) ||
        !SetInt32Property(env, failure, "code", info.failure.code) ||
        !SetStringProperty(env, failure, "message", info.failure.message) ||
        !SetStringProperty(env, failure, "mime", info.failure.mime) ||
        !SetStringProperty(env, failure, "codecName", info.failure.codecName) ||
        !SetInt32Property(env, failure, "runMode", info.failure.runMode) ||
        napi_set_named_property(env, object, "failure", failure) != napi_ok) {
        return false;
    }
    return true;
}

bool PopulateSinkDiagnostics(napi_env env, napi_value object, const PlaybackInfo &info)
{
    napi_value sinkDiagnostics = nullptr;
    if (napi_create_object(env, &sinkDiagnostics) != napi_ok ||
        !SetBoolProperty(env, sinkDiagnostics, "available", info.videoSinkDiagnostics.available) ||
        !SetInt64Property(env, sinkDiagnostics, "frames", static_cast<int64_t>(info.videoSinkDiagnostics.frames)) ||
        !SetInt64Property(env, sinkDiagnostics, "failures", static_cast<int64_t>(info.videoSinkDiagnostics.failures)) ||
        !SetInt64Property(env, sinkDiagnostics, "cacheHits",
            static_cast<int64_t>(info.videoSinkDiagnostics.cacheHits)) ||
        !SetInt64Property(env, sinkDiagnostics, "cacheMisses",
            static_cast<int64_t>(info.videoSinkDiagnostics.cacheMisses)) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageFrameUs", info.videoSinkDiagnostics.averageFrameUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageNativeImageWaitUs",
            info.videoSinkDiagnostics.averageNativeImageWaitUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageNativeImageAcquireUs",
            info.videoSinkDiagnostics.averageNativeImageAcquireUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageAcquireFenceWaitUs",
            info.videoSinkDiagnostics.averageAcquireFenceWaitUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageImportUs", info.videoSinkDiagnostics.averageImportUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageGpuWaitUs", info.videoSinkDiagnostics.averageGpuWaitUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageCommandRecordUs",
            info.videoSinkDiagnostics.averageCommandRecordUs) ||
        !SetDoubleProperty(env, sinkDiagnostics, "averageSubmitUs", info.videoSinkDiagnostics.averageSubmitUs) ||
        napi_set_named_property(env, object, "videoSinkDiagnostics", sinkDiagnostics) != napi_ok) {
        return false;
    }
    return true;
}

bool PopulatePlaybackInfo(napi_env env, napi_value object, const PlaybackInfo &info)
{
    if (!PopulatePlaybackFailure(env, object, info) || !PopulateSinkDiagnostics(env, object, info)) {
        return false;
    }
    return SetCleanupProgress(env, object, info.cleanupProgress) &&
        SetInt32Property(env, object, "state", static_cast<int32_t>(info.state)) &&
        SetDoubleProperty(env, object, "speed", info.speed) &&
        SetInt64Property(env, object, "durationUs", info.durationUs) &&
        SetInt64Property(env, object, "positionUs", info.positionUs) &&
        SetBoolProperty(env, object, "hasVideo", info.hasVideo) &&
        SetBoolProperty(env, object, "hasAudio", info.hasAudio) &&
        SetBoolProperty(env, object, "isSmartFluencyAvailable", info.smartFluencyAvailable) &&
        SetBoolProperty(env, object, "isHdrVividConfirmed", info.hdrVividConfirmed) &&
        SetBoolProperty(env, object, "isSoftwareDecoderFallbackUsed", info.softwareDecoderFallbackUsed) &&
        SetBoolProperty(env, object, "isBufferMode", info.isBufferMode) &&
        SetInt64Property(env, object, "videoOutputFrames", static_cast<int64_t>(info.videoOutputFrames)) &&
        SetInt64Property(env, object, "videoRenderedFrames", static_cast<int64_t>(info.videoRenderedFrames)) &&
        SetInt64Property(env, object, "videoDroppedFrames", static_cast<int64_t>(info.videoDroppedFrames)) &&
        SetInt64Property(env, object, "audioOutputBuffers", static_cast<int64_t>(info.audioOutputBuffers)) &&
        SetInt64Property(env, object, "bufferPresentFrames", static_cast<int64_t>(info.bufferPresentFrames)) &&
        SetInt64Property(env, object, "bufferPresentFailures", static_cast<int64_t>(info.bufferPresentFailures)) &&
        SetDoubleProperty(env, object, "bufferPresentAverageUs", info.bufferPresentAverageUs) &&
        PopulateDiagnostics(env, object, info.diagnostics);
}

bool PopulateVideoMediaInfo(napi_env env, napi_value object, const MediaInfo &info)
{
    return SetStringProperty(env, object, "codecMime", info.videoCodecMime) &&
        SetInt32Property(env, object, "width", info.videoWidth) &&
        SetInt32Property(env, object, "height", info.videoHeight) &&
        SetDoubleProperty(env, object, "frameRate", info.frameRate) &&
        SetInt64Property(env, object, "bitrate", info.videoBitrate) &&
        SetInt32Property(env, object, "profile", info.codecProfile) &&
        SetInt32Property(env, object, "rotation", info.rotation) &&
        SetBoolProperty(env, object, "isHdrVividContainerSignaled", info.hdrVividContainerSignaled) &&
        SetBoolProperty(env, object, "isHdrVividConfirmed", info.hdrVividConfirmed);
}

bool PopulateAudioMediaInfo(napi_env env, napi_value object, const MediaInfo &info)
{
    return SetStringProperty(env, object, "codecMime", info.audioCodecMime) &&
        SetInt32Property(env, object, "sampleFormat", info.audioSampleFormat) &&
        SetInt32Property(env, object, "sampleRate", info.audioSampleRate) &&
        SetInt32Property(env, object, "channelCount", info.audioChannelCount) &&
        SetInt64Property(env, object, "channelLayout", info.audioChannelLayout) &&
        SetInt64Property(env, object, "bitrate", info.audioBitrate) &&
        SetInt32Property(env, object, "aacAdts", info.aacAdts) &&
        SetInt64Property(env, object, "codecConfigLength", info.codecConfigLength);
}

bool PopulateDecoderInfo(napi_env env, napi_value object, const MediaInfo &info)
{
    return SetInt32Property(env, object, "type", info.decoderType) &&
        SetInt32Property(env, object, "runMode", info.decoderRunMode) &&
        SetInt32Property(env, object, "syncMode", info.decoderSyncMode) &&
        SetBoolProperty(env, object, "videoDumpEnabled", info.videoDumpEnabled) &&
        SetBoolProperty(env, object, "softwareDecoderFallbackUsed", info.softwareDecoderFallbackUsed);
}

bool SetMediaSection(napi_env env, napi_value target, const char *name, const MediaInfo &info,
    bool (*populate)(napi_env, napi_value, const MediaInfo &))
{
    napi_value section = nullptr;
    return napi_create_object(env, &section) == napi_ok && populate(env, section, info) &&
        napi_set_named_property(env, target, name, section) == napi_ok;
}

bool CreateTrackInfo(napi_env env, const MediaTrackFormatInfo &trackInfo, napi_value &object)
{
    return napi_create_object(env, &object) == napi_ok &&
        SetInt32Property(env, object, "index", trackInfo.trackIndex) &&
        SetInt32Property(env, object, "type", trackInfo.trackType) &&
        SetStringProperty(env, object, "codecMime", trackInfo.codecMime) &&
        SetInt32Property(env, object, "audioSampleRate", trackInfo.audioSampleRate) &&
        SetInt32Property(env, object, "audioChannelCount", trackInfo.audioChannelCount) &&
        SetInt64Property(env, object, "bitrate", trackInfo.bitrate) &&
        SetStringProperty(env, object, "formatDump", trackInfo.formatDump);
}

bool SetTrackFormats(napi_env env, napi_value target, const std::vector<MediaTrackFormatInfo> &trackFormats)
{
    napi_value tracks = nullptr;
    if (napi_create_array_with_length(env, trackFormats.size(), &tracks) != napi_ok) {
        return false;
    }
    for (size_t index = 0; index < trackFormats.size(); index++) {
        napi_value track = nullptr;
        if (!CreateTrackInfo(env, trackFormats[index], track) ||
            napi_set_element(env, tracks, static_cast<uint32_t>(index), track) != napi_ok) {
            return false;
        }
    }
    return napi_set_named_property(env, target, "tracks", tracks) == napi_ok;
}

bool PopulateMediaInfo(napi_env env, napi_value object, const MediaInfo &info)
{
    return SetBoolProperty(env, object, "available", info.available) &&
        SetBoolProperty(env, object, "elementaryStream", info.elementaryStream) &&
        SetInt64Property(env, object, "fileSize", info.fileSize) &&
        SetInt64Property(env, object, "durationUs", info.durationUs) &&
        SetInt32Property(env, object, "trackCount", info.trackCount) &&
        SetStringProperty(env, object, "sourceFormatDump", info.sourceFormatDump) &&
        SetMediaSection(env, object, "video", info, PopulateVideoMediaInfo) &&
        SetMediaSection(env, object, "audio", info, PopulateAudioMediaInfo) &&
        SetMediaSection(env, object, "decoder", info, PopulateDecoderInfo) &&
        SetTrackFormats(env, object, info.trackFormats);
}

bool SetStateValue(napi_env env, napi_value stateObject, const char *name, PlayerState state)
{
    napi_value value = nullptr;
    return napi_create_int32(env, static_cast<int32_t>(state), &value) == napi_ok &&
        napi_set_named_property(env, stateObject, name, value) == napi_ok;
}
} // 匿名命名空间

bool PlayerNapiSerializer::CreatePlaybackResult(napi_env env, const PlaybackCompletion &completion,
    bool structuredResult, napi_value &result)
{
    if (!structuredResult) {
        return napi_get_boolean(env, completion.success, &result) == napi_ok;
    }
    napi_value successValue = nullptr;
    napi_value reasonValue = nullptr;
    return napi_create_object(env, &result) == napi_ok &&
        napi_get_boolean(env, completion.success, &successValue) == napi_ok &&
        napi_create_string_utf8(env, GetCompletionReasonName(completion.reason), NAPI_AUTO_LENGTH,
            &reasonValue) == napi_ok &&
        napi_set_named_property(env, result, "success", successValue) == napi_ok &&
        napi_set_named_property(env, result, "reason", reasonValue) == napi_ok &&
        SetBoolProperty(env, result, "rendererReleasePending", completion.rendererReleasePending);
}

bool PlayerNapiSerializer::CreatePlaybackInfo(napi_env env, const PlaybackInfo &info, napi_value &result)
{
    return napi_create_object(env, &result) == napi_ok && PopulatePlaybackInfo(env, result, info);
}

bool PlayerNapiSerializer::CreateMediaInfo(napi_env env, const MediaInfo &info, napi_value &result)
{
    return napi_create_object(env, &result) == napi_ok && PopulateMediaInfo(env, result, info);
}

bool PlayerNapiSerializer::ExportPlayerState(napi_env env, napi_value exports)
{
    napi_value stateObject = nullptr;
    if (napi_create_object(env, &stateObject) != napi_ok ||
        !SetStateValue(env, stateObject, "IDLE", PLAYER_STATE_IDLE) ||
        !SetStateValue(env, stateObject, "INITIALIZING", PLAYER_STATE_INITIALIZING) ||
        !SetStateValue(env, stateObject, "READY", PLAYER_STATE_READY) ||
        !SetStateValue(env, stateObject, "PLAYING", PLAYER_STATE_PLAYING) ||
        !SetStateValue(env, stateObject, "STOPPING", PLAYER_STATE_STOPPING) ||
        !SetStateValue(env, stateObject, "SEEKING", PLAYER_STATE_SEEKING) ||
        !SetStateValue(env, stateObject, "PAUSED", PLAYER_STATE_PAUSED) ||
        !SetStateValue(env, stateObject, "CLEANUP_PENDING", PLAYER_STATE_CLEANUP_PENDING)) {
        return false;
    }
    return napi_set_named_property(env, exports, "PlayerState", stateObject) == napi_ok;
}
