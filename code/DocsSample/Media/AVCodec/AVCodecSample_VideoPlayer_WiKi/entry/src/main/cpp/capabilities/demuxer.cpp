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

#include "demuxer.h"
#include "av_codec_sample_log.h"

namespace VideoPlayerWiki {
MediaFormat Demuxer::Open(int32_t fd, int64_t size)
{
    source_.reset(OH_AVSource_CreateWithFD(fd, 0, size));
    if (source_ == nullptr) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Create video source failed");
        return {nullptr, OH_AVFormat_Destroy};
    }
    demuxer_.reset(OH_AVDemuxer_CreateWithSource(source_.get()));
    if (demuxer_ == nullptr) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Create video demuxer failed");
        return {nullptr, OH_AVFormat_Destroy};
    }
    return SelectVideoTrack();
}

MediaFormat Demuxer::SelectVideoTrack()
{
    const MediaFormat info(OH_AVSource_GetSourceFormat(source_.get()), OH_AVFormat_Destroy);
    int32_t trackCount = 0;
    if (info == nullptr || !OH_AVFormat_GetIntValue(info.get(), OH_MD_KEY_TRACK_COUNT, &trackCount)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Read track count failed");
        return {nullptr, OH_AVFormat_Destroy};
    }
    for (int32_t index = 0; index < trackCount; ++index) {
        const uint32_t track = static_cast<uint32_t>(index);
        MediaFormat format(OH_AVSource_GetTrackFormat(source_.get(), track), OH_AVFormat_Destroy);
        int32_t type = 0;
        if (format == nullptr || !OH_AVFormat_GetIntValue(format.get(), OH_MD_KEY_TRACK_TYPE, &type) ||
            type != MEDIA_TYPE_VID) {
            continue;
        }
        if (!CheckResult(OH_AVDemuxer_SelectTrackByID(demuxer_.get(), track), "Select video track")) {
            return {nullptr, OH_AVFormat_Destroy};
        }
        videoTrack_ = track;
        return format;
    }
    OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG, "Input has no video track");
    return {nullptr, OH_AVFormat_Destroy};
}

bool Demuxer::ReadVideoSample(OH_AVBuffer *buffer) const
{
    return CheckResult(OH_AVDemuxer_ReadSampleBuffer(demuxer_.get(), videoTrack_, buffer), "Read video sample");
}
} // namespace VideoPlayerWiki
