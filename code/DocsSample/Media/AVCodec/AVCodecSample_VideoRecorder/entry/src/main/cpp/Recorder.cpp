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

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <exception>
#include <fcntl.h>
#include <limits>
#include <unistd.h>
#include "av_codec_sample_log.h"

namespace VideoRecorder {
namespace {
using CameraImage = std::unique_ptr<OH_ImageNative, decltype(&OH_ImageNative_Release)>;
constexpr int64_t NS_PER_US = 1'000;
constexpr int32_t YUV420_SUBSAMPLING = 2;
constexpr std::chrono::milliseconds BUFFER_WAIT {20};
constexpr std::chrono::seconds INPUT_TIMEOUT {5};
constexpr std::chrono::seconds EOS_TIMEOUT {5};
} // namespace

Recorder::~Recorder()
{
    data_.Finish(OutputState::FAILED);
    Release();
}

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

void Recorder::VideoInputThread()
{
    auto lastFrame = std::chrono::steady_clock::now();
    while (data_.IsRunning()) {
        const CameraImage image(receiver_->ReadLatest(), OH_ImageNative_Release);
        const auto input = image != nullptr ? TakeInput() : CodecBuffer {};
        if (input.buffer != nullptr) {
            if (!SubmitImage(image.get(), input)) {
                data_.Finish(OutputState::FAILED);
                return;
            }
            lastFrame = std::chrono::steady_clock::now();
        }
        if (inputStopping_) {
            if (!SubmitInputEos()) {
                data_.Finish(OutputState::FAILED);
            }
            return;
        }
        if (std::chrono::steady_clock::now() - lastFrame > INPUT_TIMEOUT) {
            OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Camera buffer input timed out");
            data_.Finish(OutputState::FAILED);
        }
    }
}

bool Recorder::SubmitImage(OH_ImageNative *image, CodecBuffer input)
{
    if (inputStride_ == 0 && !encoder_.ReadInputLayout(inputStride_, inputSliceHeight_)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Read encoder input layout failed");
        return false;
    }
    int64_t timestampNs = 0;
    if (!CheckResult(OH_ImageNative_GetTimestamp(image, &timestampNs), "Read camera timestamp") ||
        timestampNs < 0 || !receiver_->Copy(image, input.buffer, inputStride_, inputSliceHeight_)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Copy camera frame failed");
        return false;
    }
    if (firstInputTimeNs_ < 0) {
        firstInputTimeNs_ = timestampNs;
    }
    lastInputPtsUs_ = std::max(lastInputPtsUs_ + 1, (timestampNs - firstInputTimeNs_) / NS_PER_US);
    const int64_t lumaSize = static_cast<int64_t>(inputStride_) * inputSliceHeight_;
    const int64_t size = lumaSize + lumaSize / YUV420_SUBSAMPLING;
    if (size <= 0 || size > std::numeric_limits<int32_t>::max()) {
        return false;
    }
    OH_AVCodecBufferAttr attr {};
    attr.pts = lastInputPtsUs_;
    attr.size = static_cast<int32_t>(size);
    return encoder_.PushInput(input, attr);
}

bool Recorder::SubmitInputEos()
{
    const auto deadline = std::chrono::steady_clock::now() + INPUT_TIMEOUT;
    while (data_.IsRunning() && std::chrono::steady_clock::now() < deadline) {
        const auto input = TakeBuffer(BufferPort::INPUT);
        if (input.buffer != nullptr) {
            OH_AVCodecBufferAttr attr {};
            attr.pts = std::max<int64_t>(lastInputPtsUs_, 0);
            attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
            return encoder_.PushInput(input, attr);
        }
    }
    OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Submit video Buffer EOS timed out");
    return false;
}

CodecBuffer Recorder::TakeInput()
{
    const auto deadline = std::chrono::steady_clock::now() + INPUT_TIMEOUT;
    while (data_.IsRunning() && !inputStopping_ && std::chrono::steady_clock::now() < deadline) {
        const auto input = TakeBuffer(BufferPort::INPUT);
        if (input.buffer != nullptr) {
            return input;
        }
    }
    return {};
}

void Recorder::VideoOutputThread()
{
    while (data_.IsRunning()) {
        const CodecBuffer output = TakeBuffer(BufferPort::OUTPUT);
        if (output.buffer == nullptr) {
            continue;
        }
        OH_AVCodecBufferAttr attr {};
        const bool read = CheckResult(OH_AVBuffer_GetBufferAttr(output.buffer, &attr),
            "Read video output attributes");
        const bool eos = read && (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
        const bool written = read && (attr.size == 0 || WriteSample(output.buffer, attr));
        // EOS索引在停止编码器时回收。
        const bool returned = eos || encoder_.FreeOutput(output.index);
        if (!written || !returned) {
            data_.Finish(OutputState::FAILED);
            return;
        }
        if (eos) {
            OH_LOG_Print(LOG_APP, LOG_INFO, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Video encoder reached EOS");
            data_.Finish(OutputState::EOS);
            return;
        }
    }
}

bool Recorder::WriteSample(OH_AVBuffer *buffer, OH_AVCodecBufferAttr attr)
{
    if (attr.size < 0 || attr.offset < 0 || attr.pts < 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG, "Invalid encoded sample attributes");
        return false;
    }
    attr.flags &= ~static_cast<uint32_t>(AVCODEC_BUFFER_FLAGS_EOS);
    const bool codecData = (attr.flags & AVCODEC_BUFFER_FLAGS_CODEC_DATA) != 0;
    if (codecData) {
        attr.pts = 0;
    } else if (config_.surface) {
        // 相机Surface时间戳为纳秒，封装接口使用从首帧起算的微秒。
        if (!wroteVideoFrame_) {
            firstFrameTimeNs_ = attr.pts;
        }
        attr.pts = (attr.pts - firstFrameTimeNs_) / NS_PER_US;
    }
    if (!CheckResult(OH_AVBuffer_SetBufferAttr(buffer, &attr), "Set MP4 sample attributes") ||
        !muxer_.WriteVideo(buffer)) {
        return false;
    }
    wroteVideoFrame_ = wroteVideoFrame_ || !codecData;
    return true;
}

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
} // namespace VideoRecorder
