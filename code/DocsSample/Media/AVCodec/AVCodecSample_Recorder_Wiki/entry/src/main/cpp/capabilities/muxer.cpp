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

#include "muxer.h"

#include <memory>
#include "av_codec_sample_log.h"
#include "video_encoder.h"

namespace RecorderWiki {
namespace {
constexpr int32_t PORTRAIT_ROTATION_DEGREES = 90;
}

Muxer::~Muxer()
{
    Release();
}

bool Muxer::Open(int32_t fd, const VideoConfig &config)
{
    muxer_ = OH_AVMuxer_Create(fd, AV_OUTPUT_FORMAT_MPEG_4);
    using MediaFormat = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;
    const MediaFormat format(OH_AVFormat_CreateVideoFormat(OH_AVCODEC_MIMETYPE_VIDEO_AVC,
        config.width, config.height), OH_AVFormat_Destroy);
    if (muxer_ == nullptr || format == nullptr ||
        !OH_AVFormat_SetDoubleValue(format.get(), OH_MD_KEY_FRAME_RATE, config.frameRate)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG,
            "Create MP4 muxer or video track format failed");
        return false;
    }
    started_ = CheckResult(OH_AVMuxer_AddTrack(muxer_, &videoTrack_, format.get()), "Add video track") &&
        videoTrack_ >= 0 &&
        CheckResult(OH_AVMuxer_SetRotation(muxer_, PORTRAIT_ROTATION_DEGREES), "Set MP4 rotation") &&
        CheckResult(OH_AVMuxer_Start(muxer_), "Start MP4 muxer");
    return started_;
}

bool Muxer::WriteVideo(OH_AVBuffer *buffer) const
{
    return CheckResult(OH_AVMuxer_WriteSampleBuffer(muxer_, static_cast<uint32_t>(videoTrack_), buffer),
        "Write encoded video sample");
}

bool Muxer::Release()
{
    if (muxer_ == nullptr) {
        return true;
    }
    const bool stopped = !started_ || CheckResult(OH_AVMuxer_Stop(muxer_), "Finalize MP4 muxer");
    const bool destroyed = CheckResult(OH_AVMuxer_Destroy(muxer_), "Destroy MP4 muxer");
    muxer_ = nullptr;
    started_ = false;
    return stopped && destroyed;
}
} // namespace RecorderWiki
