# AVCodecSample_VideoPlayer_WiKi

English | [简体中文](README_zh.md)

## Introduction

This sample shows the video playback pipeline used by the full AVCodec sample. The ArkUI page selects and plays a local video. The Native player separates the input thread, output thread, decoder and demuxer wrappers, and resource release. The sample decodes and displays one video track. Its application bundle name is `com.samples.videoplayer_wiki`. [App configuration](AppScope/app.json5)

For a first run, open this project in DevEco Studio and run `entry`. Select a short 8-bit H.264 MP4 with **Asynchronous mode · Surface mode**, the default. A successful run displays the video and makes **Play** available again at the end.

## Preview

The **Choose playback mode** button shows the active mode on its second line. **Play** opens the Gallery and File Manager options. The XComponent above the buttons is the video display area.

| Playback modes | Video source | Video playback |
| --- | --- | --- |
| ![Four playback mode combinations](screenshots/playback-modes.jpg) | ![Gallery and File Manager options](screenshots/video-source.jpg) | ![Color bars playing in synchronous Buffer mode](screenshots/video-playback.jpg) |

## Usage

1. Open `AVCodecSample_VideoPlayer_WiKi` in DevEco Studio. Configure debug signing for your device and run the `entry` module.
2. Put a short 8-bit H.264 MP4 in Gallery or File Manager on the device.
3. Tap **Choose playback mode**, then tap the combination you want. Check the selected mode on the second line of the button.
4. Tap **Play**, choose **Gallery** or **File Manager**, and select the video. Let it finish before choosing another mode or file.

| Decoder API | Surface output | Buffer output |
| --- | --- | --- |
| Synchronous | Synchronous mode · Surface mode | Synchronous mode · Buffer mode |
| Asynchronous | Asynchronous mode · Surface mode (default) | Asynchronous mode · Buffer mode |

Use the same video in all four combinations to compare the paths. [Test steps](ohosTest.md)

## Project Structure

```text
AVCodecSample_VideoPlayer_WiKi/
├── AppScope/                           # Application configuration and resources
├── entry/src/
│   ├── main/
│   │   ├── cpp/
│   │   │   ├── capabilities/           # Media source, demuxer, and video decoder wrappers
│   │   │   │   └── include/            # Wrapper interfaces
│   │   │   ├── common/                 # Decoder callbacks, buffer queues, and playback state
│   │   │   ├── sample/player/
│   │   │   │   ├── core/               # Player state, thread startup, and resource release
│   │   │   │   ├── napi/               # ArkTS entry points and Native task ownership
│   │   │   │   ├── output/
│   │   │   │   │   ├── pipeline/       # Worker threads and decoder input
│   │   │   │   │   └── video/          # Decoder output and display
│   │   │   │   │       └── renderer/  # Pixel copy to the window in Buffer mode
│   │   │   │   └── sync/               # Frame scheduling from video timestamps
│   │   │   ├── types/libentry/          # ArkTS declarations for the Native module
│   │   │   └── CMakeLists.txt
│   │   ├── ets/
│   │   │   ├── controller/             # System video picker requests
│   │   │   ├── entryability/           # Stage model entry point
│   │   │   └── pages/Index.ets         # Mode selection and XComponent
│   │   ├── resources/                  # UI text and colors
│   │   └── module.json5
│   └── ohosTest/                       # On-device home page test
└── ohosTest.md                         # Test steps
```

## Implementation

```mermaid
flowchart LR
    Page[ArkTS page and picker] --> Bridge[N-API playback task]
    Bridge --> Player
    Player --> Input[Video input thread]
    Player --> Output[Video output thread]
    Demuxer[Demuxer] -->|Compressed video samples| Input
    Input --> Decoder[Video decoder]
    Decoder -->|Decoded buffers| Output
    Output -->|Schedule rendering| Decoder
    Decoder -->|Surface mode| Window[XComponent window]
    Output -->|Buffer mode copy| Window
```

### Select a video and start playback

`PlaybackSourceController.ets` uses `PhotoViewPicker` from `@kit.MediaLibraryKit` and `DocumentViewPicker` from `@kit.CoreFileKit`. `Index.ets` manages the selected mode and XComponent lifecycle. The page opens the selected URI read-only and passes the file descriptor, file size, mode, and XComponent Surface ID to the Native API (N-API) bridge. [PlaybackSourceController.ets](entry/src/main/ets/controller/PlaybackSourceController.ets) · [Index.ets](entry/src/main/ets/pages/Index.ets)

Switching between Surface and Buffer output recreates the XComponent. The Play button becomes available when the new window is ready. In Surface mode the decoder produces the window buffers, while in Buffer mode the app writes to them. [Index.ets](entry/src/main/ets/pages/Index.ets)

The bridge duplicates the descriptor and starts an asynchronous task. That task acquires the native window for the Surface ID and calls `Player`. The player uses `OH_AVSource` and `OH_AVDemuxer` to find the video track and creates a decoder for its MIME type. [PlayerNative.cpp](entry/src/main/cpp/sample/player/napi/PlayerNative.cpp) · [Player.cpp](entry/src/main/cpp/sample/player/core/Player.cpp) · [demuxer.cpp](entry/src/main/cpp/capabilities/demuxer.cpp) · [video_decoder.cpp](entry/src/main/cpp/capabilities/video_decoder.cpp)

### Feed the decoder and display frames

The input thread reads demuxed samples into decoder input buffers. The output thread handles decoded frames and controls when to display each frame. In synchronous mode, each thread queries the decoder for its own buffer indexes. In asynchronous mode, decoder callbacks put indexes in the input and output queues for the corresponding thread to consume. [VideoPipeline.cpp](entry/src/main/cpp/sample/player/output/pipeline/VideoPipeline.cpp) · [Decoder callbacks](entry/src/main/cpp/common/sample_callback.cpp) · [PlayerVideoOutput.cpp](entry/src/main/cpp/sample/player/output/video/PlayerVideoOutput.cpp)

`VideoFramePacer` schedules frames from the video timestamps. For Surface output, the decoder queues each frame with `OH_VideoDecoder_RenderOutputBufferAtTime`. For Buffer output, `BufferRenderer` copies each decoded frame to the window and the output thread returns its index to the decoder. Both modes configure the window with `OH_SCALING_MODE_SCALE_FIT_V2` to preserve the aspect ratio. [VideoFramePacer.cpp](entry/src/main/cpp/sample/player/sync/VideoFramePacer.cpp) · [PlayerVideoOutput.cpp](entry/src/main/cpp/sample/player/output/video/PlayerVideoOutput.cpp) · [BufferRenderer.cpp](entry/src/main/cpp/sample/player/output/video/renderer/BufferRenderer.cpp) · [PlayerLifecycle.cpp](entry/src/main/cpp/sample/player/core/PlayerLifecycle.cpp)

### Finish and release playback

When the demuxer reaches the end of the video track, the input thread submits end of stream (EOS). The output thread drains the remaining frames. An EOS buffer carrying a frame goes through the display path first. In Surface mode, the output thread waits for the final scheduled display time before reporting completion. [PlayerVideoOutput.cpp](entry/src/main/cpp/sample/player/output/video/PlayerVideoOutput.cpp)

Destroying the XComponent requests cancellation and wakes the worker threads. On completion, error, or cancellation, the player joins the threads and releases the decoder and demuxer. The task releases the window reference and duplicate descriptor before resolving the playback result. ArkTS closes the original descriptor and restores the buttons if the page is still open. [PlayerRelease.cpp](entry/src/main/cpp/sample/player/core/PlayerRelease.cpp) · [PlayerNative.cpp](entry/src/main/cpp/sample/player/napi/PlayerNative.cpp) · [Index.ets](entry/src/main/ets/pages/Index.ets)

## Permissions

The system Gallery and File Manager pickers grant the app access to the selected file. The `entry` module uses these grants to read the video. [Module configuration](entry/src/main/module.json5)

## Constraints

- The app uses the Stage model and SDK 26.0.0. Build with a version of DevEco Studio that supports this SDK and run on a device that provides the media and window APIs used by the sample. [Build profile](build-profile.json5) · [Native build configuration](entry/src/main/cpp/CMakeLists.txt)
- The system demuxer must recognize the input container, and the device decoder must support the video format and selected mode. For Buffer mode, use a fixed-resolution clip. The renderer accepts decoded NV12, NV21 and P010 frames, copies the source color and HDR metadata when available, and requires a CPU-writable window buffer. [Test results](ohosTest.md)
- If a timestamp requires waiting more than 10 seconds before submitting a frame, the task ends with a playback error. You can then choose another file. [VideoFramePacer.cpp](entry/src/main/cpp/sample/player/sync/VideoFramePacer.cpp)
- Select one local video per run. Each run plays the video track once from the start and releases its resources at the end.

## Download

After the sample is merged into `master`, run these Bash commands in a new, empty directory. Then open `code/DocsSample/Media/AVCodec/AVCodecSample_VideoPlayer_WiKi` relative to that directory.

```bash
git init
git config core.sparsecheckout true
mkdir -p .git/info
echo code/DocsSample/Media/AVCodec/AVCodecSample_VideoPlayer_WiKi/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
