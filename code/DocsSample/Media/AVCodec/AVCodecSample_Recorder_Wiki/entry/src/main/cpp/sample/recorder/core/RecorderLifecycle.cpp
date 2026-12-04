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

#include "Recorder.h"

#include <cerrno>
#include <exception>
#include <fcntl.h>
#include "av_codec_sample_log.h"

namespace RecorderWiki {
namespace {
constexpr std::chrono::milliseconds BUFFER_WAIT {20};
} // namespace

bool Recorder::Start(int32_t fd, CameraSession &camera, bool synchronous, bool surface)
{
    const auto config = camera.GetVideoConfig(synchronous, surface);
    const uint64_t surfaceId = Prepare(fd, config);
    if (surfaceId == 0 || !camera.AttachVideo(std::to_string(surfaceId))) {
        return false;
    }
    camera_ = &camera;
    if (!StartThreads() || !camera.StartVideo()) {
        camera.DetachVideo();
        camera_ = nullptr;
        return false;
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG,
        "Recording %{public}dx%{public}d, %{public}s encoder, %{public}s input", config.width, config.height,
        synchronous ? "sync" : "async", surface ? "Surface" : "Buffer");
    return true;
}

uint64_t Recorder::Prepare(int32_t fd, const VideoConfig &config)
{
    config_ = config;
    fd_ = fcntl(fd, F_DUPFD_CLOEXEC, 0);
    if (fd_ < 0) {
        CheckResult(errno, "Duplicate MP4 file descriptor");
        return 0;
    }
    if (!encoder_.Prepare(config, data_)) {
        return 0;
    }
    if (!config.surface) {
        receiver_ = std::make_unique<FrameReceiver>();
    }
    const uint64_t surfaceId = config.surface ? encoder_.GetSurfaceId() : receiver_->Open(config.width, config.height);
    if (surfaceId == 0 || !muxer_.Open(fd_, config) || !encoder_.Start() || !data_.IsRunning()) {
        return 0;
    }
    return surfaceId;
}

bool Recorder::StartThreads()
{
    try {
        videoOutputThread_ = std::thread([this] { VideoOutputThread(); });
        if (receiver_ != nullptr) {
            videoInputThread_ = std::thread([this] { VideoInputThread(); });
        }
    } catch (const std::exception &) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Start encoder worker failed");
        return false;
    }
    return true;
}

CodecBuffer Recorder::TakeBuffer(BufferPort port)
{
    const auto timeout = std::chrono::duration_cast<std::chrono::microseconds>(BUFFER_WAIT);
    return config_.synchronous ? encoder_.Query(port, timeout.count(), data_) : data_.Take(port, BUFFER_WAIT);
}
} // namespace RecorderWiki
