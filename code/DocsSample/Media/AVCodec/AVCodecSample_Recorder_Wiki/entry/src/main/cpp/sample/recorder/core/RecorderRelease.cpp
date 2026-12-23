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
#include <unistd.h>
#include "av_codec_sample_log.h"

namespace RecorderWiki {
namespace {
constexpr std::chrono::seconds EOS_TIMEOUT {5};
} // namespace

bool Recorder::Stop()
{
    const bool cameraStopped = camera_ != nullptr && camera_->StopVideo();
    if (data_.IsRunning() && !SendEos()) {
        data_.Finish(OutputState::FAILED);
    }
    const bool reachedEos = data_.WaitForEos(EOS_TIMEOUT);
    if (!reachedEos) {
        OH_LOG_Print(LOG_APP, LOG_WARN, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG,
            "Recording stopped without video output EOS");
    }
    const bool released = Release();
    const bool completed = cameraStopped && reachedEos && released && wroteVideoFrame_;
    OH_LOG_Print(LOG_APP, LOG_INFO, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Recording resources released: %{public}s",
        completed ? "completed" : "failed");
    return completed;
}

bool Recorder::SendEos()
{
    if (config_.surface) {
        return encoder_.NotifyEndOfStream();
    }
    // 收尾标记由Buffer输入线程提交，避免与最后一帧争用编码输入索引。
    inputStopping_ = true;
    receiver_->Wake();
    return true;
}

bool Recorder::Release()
{
    if (videoInputThread_.joinable()) {
        videoInputThread_.join();
    }
    if (videoOutputThread_.joinable()) {
        videoOutputThread_.join();
    }
    if (camera_ != nullptr) {
        camera_->DetachVideo();
        camera_ = nullptr;
    }
    receiver_.reset();
    // 相机断开录制输出后释放编码器，最后写入MP4尾部。
    const bool encoderReleased = encoder_.Release();
    const bool muxerReleased = muxer_.Release();
    bool fdClosed = true;
    if (fd_ >= 0) {
        const int32_t result = close(fd_);
        if (result != 0) {
            fdClosed = CheckResult(errno, "Close MP4 file descriptor");
        }
        fd_ = -1;
    }
    return encoderReleased && muxerReleased && fdClosed;
}
} // namespace RecorderWiki
