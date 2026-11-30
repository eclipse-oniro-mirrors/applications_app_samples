# AVCodecSample_Recorder_Wiki

English | [简体中文](README_zh.md)

## Introduction

The sample previews and captures camera frames with the Camera Native APIs. Native AVCodec encodes the frames as H.264 and writes a single video track to an MP4 file. The bundle name is `com.samples.avcodecsample_recorder_wiki`. [App configuration](AppScope/app.json5)

Run the `entry` module on a physical device with a camera and an H.264 encoder. Grant camera access and wait for the portrait preview. Keep the default mode, record for a few seconds, then end and save the recording. Open the MP4 in File Manager and play it to the end.

## Preview

![Portrait camera preview, recording mode selector, and Start recording on a physical device](screenshots/portrait-preview.jpg)

The 9:16 camera preview is live before and during recording. **Choose recording mode** opens the four encoder combinations. When recording starts, **Start recording** changes to **End recording**.

## Usage

1. Open `AVCodecSample_Recorder_Wiki` in DevEco Studio. Configure debug signing for the physical device and run the `entry` module.
2. Grant camera access and wait for the preview. The default is asynchronous encoding with Surface input. Tap **Choose recording mode** to select another combination.
3. Tap **Start recording**. After a few seconds, tap **End recording**. Choose a destination and confirm the file name in the system save dialog.
4. Open the MP4 in File Manager. Return to the sample to make another recording.

If the write to the selected destination fails, tap **Save again** and choose a new destination. [Test steps](ohosTest.md)

## Project Structure

```text
entry/src/
├── main/
│   ├── cpp/
│   │   ├── capabilities/          # Native camera, video encoder, and MP4 muxer
│   │   │   └── include/           # Capability interfaces
│   │   ├── common/                # Encoder callbacks and buffer queues
│   │   ├── sample/recorder/
│   │   │   ├── core/              # Recording and worker lifecycle
│   │   │   ├── input/video/       # Buffer-mode image capture, copy, and encoder input
│   │   │   ├── output/video/      # Encoder output and MP4 sample writes
│   │   │   └── napi/              # Asynchronous bridge between ArkTS and C++
│   │   └── types/librecorder/     # ArkTS declarations for the native module
│   ├── ets/
│   │   ├── controller/            # Temporary files and saving
│   │   ├── entryability/          # Application entry point
│   │   └── pages/Index.ets        # Portrait preview and two buttons
│   ├── resources/
│   └── module.json5
└── ohosTest/                      # On-device home screen test
```

## Implementation

```mermaid
flowchart LR
    Page[ArkTS page] --> Bridge[Asynchronous N-API work]
    Bridge --> Camera[C++ camera session]
    Camera -->|Preview output| Preview[XComponent]
    Camera -->|Surface mode| Encoder[H.264 encoder]
    Camera -->|Buffer mode| Receiver[Image receiver]
    Receiver --> Input[Video input thread]
    Input --> Encoder
    Encoder --> Output[Video output thread]
    Output --> Muxer[MP4 muxer]
```

### Preview and camera profile

After the page obtains camera permission and the XComponent Surface ID, C++ starts a normal-video camera session. It prefers a rear camera and selects a 1280×720 video profile when available. Otherwise it uses the 8-bit YUV video profile with the smallest pixel area on the selected camera. The target frame rate is as close to 30 fps as the profile allows. To add or remove the recording output, the session pauses briefly and resumes preview after the configuration change. [Camera session](entry/src/main/cpp/capabilities/camera_session.cpp) · [Camera Native development guide](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/camera-dev-native)

### Input and output threads

Surface mode connects the camera video output directly to the encoder input window. In Buffer mode, an image receiver supplies camera frames to a dedicated input thread. The thread uses the source plane offsets and strides to copy YUV 420 images into the encoder's NV12 layout. Synchronous workers query the encoder for buffer indexes. In asynchronous mode, encoder callbacks place the buffers and indexes in queues. A dedicated output thread writes video samples to the MP4 muxer and returns output indexes. [Input thread](entry/src/main/cpp/sample/recorder/input/video/RecorderVideoInput.cpp) · [Output thread](entry/src/main/cpp/sample/recorder/output/video/RecorderVideoOutput.cpp)

### Stop and save

Stopping a recording first stops the camera video output. Surface mode signals end of stream (EOS) directly to the encoder. In Buffer mode, the video input thread submits EOS. The output thread writes the remaining samples and exits. C++ detaches the recording output, finalizes the MP4, and closes the duplicate file descriptor. ArkTS closes the original descriptor before copying the MP4 from the cache to the selected destination. [Recording release](entry/src/main/cpp/sample/recorder/core/RecorderRelease.cpp) · [File output](entry/src/main/ets/controller/RecorderOutputController.ets)

## Permissions

The app uses `ohos.permission.CAMERA` to preview and record. The system file picker grants write access to the destination selected by the user. [Module configuration](entry/src/main/module.json5)

## Constraints

- The project uses the Stage model and OpenHarmony SDK 26.0.0. Recording requires a physical device that provides the Camera Native, H.264 encoder, and MP4 muxer APIs. [Build configuration](build-profile.json5)
- The preview window uses a 9:16 aspect ratio. Each MP4 contains one H.264 video track at the dimensions selected by the camera video profile. The muxer writes 90° clockwise rotation metadata for playback. [Muxer code](entry/src/main/cpp/capabilities/muxer.cpp)
- Buffer mode requires CPU-readable, 8-bit YUV 420 camera output.

## Download

After the sample is merged into `master`, run these Bash commands from a new, empty directory. Then open `code/DocsSample/Media/AVCodec/AVCodecSample_Recorder_Wiki` relative to that directory.

```bash
git init
git config core.sparsecheckout true
mkdir -p .git/info
echo code/DocsSample/Media/AVCodec/AVCodecSample_Recorder_Wiki/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
