# AVCodecSample_VideoRecorder

English | [简体中文](README_zh.md)

## Introduction

This sample uses the C++ Camera Native APIs to preview and capture video. It encodes the camera frames with the native AVCodec APIs and writes a single H.264 video track to MP4. The bundle name is `com.samples.avcodecsample_videorecorder`. [App configuration](AppScope/app.json5)

Run the `entry` module on a physical device and grant camera access. When the portrait preview appears, record and save a short clip in the default mode. Open the MP4 in File Manager and check that it plays to the end.

## Preview

![Portrait camera preview, mode selector, and Start recording button on a physical device](screenshots/portrait-preview.jpg)

The app displays a live 9:16 camera preview. The mode button shows the selected combination. **Start recording** changes to **End recording** while the preview continues.

## Usage

1. Open the project in DevEco Studio, configure debug signing for the device, and run the `entry` module.
2. Allow camera access and wait for the preview. The default is asynchronous encoding with Surface input. Tap **Choose recording mode** to select synchronous or asynchronous encoding with Surface or Buffer input.
3. Tap **Start recording**. After a few seconds, tap **End recording**.
4. Choose a folder in the system save dialog, confirm the file name, and save. Open the MP4 in File Manager to check its orientation and play it to the end. [Test steps and results](ohosTest.md)

## Project Structure

```text
entry/src/
├── main/
│   ├── cpp/
│   │   ├── capabilities/                 # Camera session and video encoder
│   │   ├── napi_init.cpp                 # Asynchronous calls from ArkTS to C++
│   │   ├── Recorder.cpp                  # Recording, encoder threads, and MP4 muxing
│   │   ├── RecorderFrameReceiver.cpp     # Frame acquisition and pixel copy for Buffer mode
│   │   └── types/libentry/               # ArkTS declarations for the native module
│   ├── ets/
│   │   ├── controller/                   # Temporary files and export
│   │   ├── entryability/                 # App entry
│   │   └── pages/Index.ets               # Preview, mode selector, and recording button
│   ├── resources/
│   └── module.json5
└── ohosTest/                             # Home screen case
```

## Implementation

```mermaid
flowchart LR
    Page[ArkTS page] --> Bridge[N-API work]
    Bridge --> Camera[C++ camera session]
    Camera -->|Preview output| Preview[XComponent]
    Camera -->|Surface mode| Encoder[H.264 encoder]
    Camera -->|Buffer mode| Receiver[Image receiver]
    Receiver -->|Input thread copies NV12| Encoder
    Encoder -->|Output thread writes samples| Muxer[MP4 muxer]
```

### Open the preview and select the recording profile

The page requests camera permission and passes the XComponent window ID to C++. The camera session prefers a rear camera that supports normal video recording. It selects 1280×720 when available and otherwise uses the selected camera's 8-bit YUV video profile with the smallest pixel area. The frame rate stays as close to 30 fps as the profile allows. The session pauses briefly to add or remove the recording output, then resumes the preview. [Camera session](entry/src/main/cpp/capabilities/camera_session.cpp)

### Submit frames and return indexes

Surface mode connects the camera recording output to the encoder's input window. Buffer mode acquires frames through an image receiver. The input thread copies the planes into NV12 using their offsets and row strides. Synchronous workers query encoder buffer indexes. In asynchronous mode, callbacks place the indexes in queues. The output thread writes the encoded samples to the MP4 muxer and returns the consumed output indexes. [Frame receiver](entry/src/main/cpp/RecorderFrameReceiver.cpp) · [Encoder callbacks](entry/src/main/cpp/capabilities/video_encoder.cpp) · [Recorder](entry/src/main/cpp/Recorder.cpp)

### Finish recording and save the MP4

The native layer stops the camera recording output before signaling end of stream (EOS) to the encoder. In Buffer mode, the input thread submits EOS. After the output thread drains, the recorder finalizes the MP4 and closes its duplicate file descriptor. The page closes the original descriptor and opens the system save dialog. The page removes the temporary file after a successful save, cancellation, or write failure. [Recording finalization and muxing](entry/src/main/cpp/Recorder.cpp) · [File export](entry/src/main/ets/controller/RecorderOutputController.ets)

## Permissions

The app uses `ohos.permission.CAMERA` for preview and recording. The system file picker grants write access to the selected destination. [Module configuration](entry/src/main/module.json5)

## Constraints

- The project uses the Stage model and was built with DevEco Studio 26.0.0.851 and the API 26 SDK. Record on a physical device with Camera Native, H.264 encoder, and MP4 muxer support. [Build configuration](build-profile.json5)
- The MP4 contains one H.264 video track. The camera supplies landscape frames, so the muxer writes 90° clockwise rotation metadata for portrait playback. [Rotation and muxing](entry/src/main/cpp/Recorder.cpp)
- Buffer mode requires CPU-readable, 8-bit YUV 420 camera images.

## Download

After the sample is merged into `master`, run these Bash commands in a new, empty directory. Open `code/DocsSample/Media/AVCodec/AVCodecSample_VideoRecorder` in DevEco Studio.

```bash
git init
git config core.sparsecheckout true
mkdir -p .git/info
echo code/DocsSample/Media/AVCodec/AVCodecSample_VideoRecorder/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
