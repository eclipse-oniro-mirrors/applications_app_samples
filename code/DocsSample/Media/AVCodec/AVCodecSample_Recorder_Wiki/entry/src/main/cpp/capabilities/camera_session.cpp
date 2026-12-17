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

#include "camera_session.h"

#include <algorithm>
#include <array>
#include <limits>
#include <ohcamera/camera_input.h>
#include <ohcamera/capture_session.h>
#include <ohcamera/preview_output.h>
#include <ohcamera/video_output.h>
#include "av_codec_sample_log.h"

namespace RecorderWiki {
namespace {
constexpr uint32_t PREFERRED_WIDTH = 1280;
constexpr uint32_t PREFERRED_HEIGHT = 720;
constexpr uint32_t PREFERRED_FPS = 30;

uint64_t Area(const Camera_Size &size)
{
    return static_cast<uint64_t>(size.width) * size.height;
}

bool Supports30Fps(const CaptureProfile &profile)
{
    return profile.range.min <= PREFERRED_FPS && profile.range.max >= PREFERRED_FPS;
}

bool Is720p(const Camera_Size &size)
{
    return size.width == PREFERRED_WIDTH && size.height == PREFERRED_HEIGHT;
}

const CaptureProfile *SelectVideo(const Camera_OutputCapability &caps)
{
    const CaptureProfile *selected = nullptr;
    for (uint32_t index = 0; index < caps.videoProfilesSize; ++index) {
        const auto *profile = caps.videoProfiles[index];
        if (profile == nullptr || profile->format != CAMERA_FORMAT_YUV_420_SP || Area(profile->size) == 0 ||
            profile->size.width > INT32_MAX || profile->size.height > INT32_MAX ||
            profile->range.max == 0 || profile->range.min > profile->range.max || profile->range.max > INT32_MAX) {
            continue;
        }
        const bool preferred = Is720p(profile->size);
        if (preferred && Supports30Fps(*profile)) {
            return profile;
        }
        if (selected == nullptr || preferred ||
            (!Is720p(selected->size) && Area(profile->size) < Area(selected->size))) {
            selected = profile;
        }
    }
    return selected;
}

const Camera_Profile *SelectPreview(const Camera_OutputCapability &caps, const Camera_Size &videoSize)
{
    const Camera_Profile *selected = nullptr;
    uint64_t bestDifference = std::numeric_limits<uint64_t>::max();
    for (uint32_t index = 0; index < caps.previewProfilesSize; ++index) {
        const auto *profile = caps.previewProfiles[index];
        if (profile == nullptr || profile->format != CAMERA_FORMAT_YUV_420_SP || Area(profile->size) == 0) {
            continue;
        }
        if (profile->size.width == videoSize.width && profile->size.height == videoSize.height) {
            return profile;
        }
        const uint64_t profileArea = Area(profile->size);
        const uint64_t videoArea = Area(videoSize);
        const uint64_t difference = std::max(profileArea, videoArea) - std::min(profileArea, videoArea);
        if (difference < bestDifference) {
            bestDifference = difference;
            selected = profile;
        }
    }
    return selected;
}
} // namespace

CameraSession::~CameraSession()
{
    Close();
}

bool CameraSession::ReadProfiles(Camera_Device &camera)
{
    Camera_OutputCapability *caps = nullptr;
    if (OH_CameraManager_GetSupportedCameraOutputCapabilityWithSceneMode(manager_, &camera, NORMAL_VIDEO, &caps) !=
        CAMERA_OK || caps == nullptr) {
        return false;
    }
    const auto *video = SelectVideo(*caps);
    const auto *preview = video == nullptr ? nullptr : SelectPreview(*caps, video->size);
    const bool supported = video != nullptr && preview != nullptr;
    if (supported) {
        captureProfile_ = *video;
        previewProfile_ = *preview;
    }
    OH_CameraManager_DeleteSupportedCameraOutputCapability(manager_, caps);
    return supported;
}

bool CameraSession::SelectCamera()
{
    Camera_Device *devices = nullptr;
    uint32_t count = 0;
    if (!CheckResult(OH_CameraManager_GetSupportedCameras(manager_, &devices, &count), "List cameras") ||
        devices == nullptr) {
        return false;
    }
    Camera_Device *selected = nullptr;
    for (const bool back : {true, false}) {
        for (uint32_t index = 0; index < count; ++index) {
            auto &device = devices[index];
            if ((device.cameraPosition == CAMERA_POSITION_BACK) == back && ReadProfiles(device)) {
                selected = &device;
                break;
            }
        }
        if (selected != nullptr) {
            break;
        }
    }
    const bool created = selected != nullptr &&
        CheckResult(OH_CameraManager_CreateCameraInput(manager_, selected, &input_), "Create camera input");
    OH_CameraManager_DeleteSupportedCameras(manager_, devices, count);
    return created;
}

bool CameraSession::Open(const std::string &previewId)
{
    if (sessionRunning_) {
        return true;
    }
    if (!CheckResult(OH_Camera_GetCameraManager(&manager_), "Get camera manager") || !SelectCamera() ||
        !CheckResult(OH_CameraInput_Open(input_), "Open camera input")) {
        Close();
        return false;
    }
    inputOpen_ = true;
    previewId_ = previewId;
    if (!Configure(false)) {
        Close();
        return false;
    }
    return true;
}

bool CameraSession::Configure(bool withVideo)
{
    if (!CheckResult(OH_CameraManager_CreatePreviewOutput(manager_, &previewProfile_, previewId_.c_str(), &preview_),
        "Create camera preview") ||
        !CheckResult(OH_CameraManager_CreateCaptureSession(manager_, &session_), "Create camera session") ||
        !CheckResult(OH_CaptureSession_SetSessionMode(session_, NORMAL_VIDEO), "Set camera video mode") ||
        !CheckResult(OH_CaptureSession_BeginConfig(session_), "Begin camera configuration") ||
        !CheckResult(OH_CaptureSession_AddInput(session_, input_), "Attach camera input") ||
        !CheckResult(OH_CaptureSession_AddPreviewOutput(session_, preview_), "Attach camera preview") ||
        (withVideo && !CheckResult(OH_CaptureSession_AddVideoOutput(session_, video_), "Attach camera video")) ||
        !CheckResult(OH_CaptureSession_CommitConfig(session_), "Commit camera configuration")) {
        CloseSession();
        ReleasePreview();
        return false;
    }
    Camera_ImageRotation angle = CAMERA_IMAGE_ROTATION_0;
    if (OH_PreviewOutput_GetPreviewRotationWithoutDisplayRotation(preview_, &angle) == CAMERA_OK) {
        CheckResult(OH_PreviewOutput_SetPreviewRotation(preview_, angle, false), "Set preview rotation");
    }
    sessionRunning_ = CheckResult(OH_CaptureSession_Start(session_), "Start camera session");
    return sessionRunning_;
}

VideoConfig CameraSession::GetVideoConfig(bool synchronous, bool surface) const
{
    const auto &range = captureProfile_.range;
    return {static_cast<int32_t>(captureProfile_.size.width), static_cast<int32_t>(captureProfile_.size.height),
        static_cast<int32_t>(std::clamp(PREFERRED_FPS, range.min, range.max)), synchronous, surface};
}

bool CameraSession::AttachVideo(const std::string &surfaceId)
{
    if (!sessionRunning_ ||
        !CheckResult(OH_CameraManager_CreateVideoOutput(manager_, &captureProfile_, surfaceId.c_str(), &video_),
            "Create camera video")) {
        return false;
    }
    if (!ReconfigureVideo(true)) {
        const auto id = previewId_;
        Close();
        Open(id);
        return false;
    }
    return true;
}

bool CameraSession::ReconfigureVideo(bool attach)
{
    if (!CheckResult(OH_CaptureSession_Stop(session_), "Pause preview session")) {
        return false;
    }
    sessionRunning_ = false;
    if (!CheckResult(OH_CaptureSession_BeginConfig(session_), "Reconfigure camera session")) {
        return false;
    }
    const auto result = attach ? OH_CaptureSession_AddVideoOutput(session_, video_) :
        OH_CaptureSession_RemoveVideoOutput(session_, video_);
    if (!CheckResult(result, attach ? "Attach camera video" : "Detach camera video") ||
        !CheckResult(OH_CaptureSession_CommitConfig(session_), "Commit video output change")) {
        return false;
    }
    videoAttached_ = attach;
    sessionRunning_ = CheckResult(OH_CaptureSession_Start(session_), "Resume preview session");
    return sessionRunning_;
}

bool CameraSession::StartVideo()
{
    videoRunning_ = CheckResult(OH_VideoOutput_Start(video_), "Start camera video");
    return videoRunning_;
}

bool CameraSession::StopVideo()
{
    if (!videoRunning_) {
        return true;
    }
    videoRunning_ = false;
    const bool stopped = CheckResult(OH_VideoOutput_Stop(video_), "Stop camera video");
    if (!stopped) {
        CloseSession();
    }
    return stopped;
}

void CameraSession::CloseSession()
{
    if (session_ == nullptr) {
        return;
    }
    if (sessionRunning_) {
        CheckResult(OH_CaptureSession_Stop(session_), "Stop camera session");
        sessionRunning_ = false;
    }
    CheckResult(OH_CaptureSession_Release(session_), "Release camera session");
    session_ = nullptr;
}

void CameraSession::DetachVideo()
{
    if (video_ == nullptr) {
        return;
    }
    if (session_ == nullptr || (videoAttached_ && !ReconfigureVideo(false))) {
        const auto id = previewId_;
        Close();
        Open(id);
        return;
    }
    CheckResult(OH_VideoOutput_Release(video_), "Release camera video");
    video_ = nullptr;
}

void CameraSession::Close()
{
    StopVideo();
    CloseSession();
    videoAttached_ = false;
    if (video_ != nullptr) {
        CheckResult(OH_VideoOutput_Release(video_), "Release camera video");
        video_ = nullptr;
    }
    ReleasePreview();
    if (input_ != nullptr) {
        if (inputOpen_) {
            CheckResult(OH_CameraInput_Close(input_), "Close camera input");
            inputOpen_ = false;
        }
        CheckResult(OH_CameraInput_Release(input_), "Release camera input");
        input_ = nullptr;
    }
    if (manager_ != nullptr) {
        CheckResult(OH_Camera_DeleteCameraManager(manager_), "Release camera manager");
        manager_ = nullptr;
    }
}

void CameraSession::ReleasePreview()
{
    if (preview_ != nullptr) {
        CheckResult(OH_PreviewOutput_Release(preview_), "Release camera preview");
        preview_ = nullptr;
    }
}
} // namespace RecorderWiki
