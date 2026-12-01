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

#ifndef AVCODEC_VIDEO_RECORDER_CAMERA_SESSION_H
#define AVCODEC_VIDEO_RECORDER_CAMERA_SESSION_H

#include <string>
#include <type_traits>
#include <ohcamera/camera_manager.h>
#include "video_encoder.h"

namespace VideoRecorder {
// 与相机能力清单中的录像规格使用同一类型。
using CaptureProfile = std::remove_reference_t<decltype(**Camera_OutputCapability::videoProfiles)>;

class CameraSession {
public:
    ~CameraSession();
    bool Open(const std::string &previewId);
    VideoConfig GetVideoConfig(bool synchronous, bool surface) const;
    bool AttachVideo(const std::string &surfaceId);
    bool StartVideo();
    bool StopVideo();
    void DetachVideo();
    void Close();

private:
    bool SelectCamera();
    bool ReadProfiles(Camera_Device &camera);
    bool Configure(bool withVideo);
    bool ReconfigureVideo(bool attach);
    void CloseSession();
    void ReleasePreview();

    std::string previewId_;
    Camera_Manager *manager_ = nullptr;
    Camera_Input *input_ = nullptr;
    Camera_CaptureSession *session_ = nullptr;
    Camera_PreviewOutput *preview_ = nullptr;
    Camera_VideoOutput *video_ = nullptr;
    Camera_Profile previewProfile_ {};
    CaptureProfile captureProfile_ {};
    bool inputOpen_ = false;
    bool sessionRunning_ = false;
    bool videoRunning_ = false;
    bool videoAttached_ = false;
};
} // namespace VideoRecorder
#endif
