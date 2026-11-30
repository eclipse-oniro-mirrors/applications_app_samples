# AVCodecSample_VideoPlayer_WiKi

[English](README.md) | 简体中文

## 介绍

本示例提取了完整AVCodec工程的视频播放链路。ArkUI页面负责选片和发起播放。Native层沿用独立的输入线程和输出线程，将解封装、解码、送显和资源释放分开。示例只解码和显示一条视频轨，应用包名为`com.samples.videoplayer_wiki`。[应用配置](AppScope/app.json5)

首次运行时，在DevEco Studio中打开本工程并运行`entry`模块。保持默认的「异步模式 · Surface模式」，选一段短的8位H.264 MP4。画面正常播放，片尾「播放」按钮恢复可用，即完成一次播放。

## 效果预览

「选择播放模式」按钮的第二行显示当前模式。「播放」按钮打开视频来源弹窗，可从「图库」或「文件管理」选片。两个按钮上方的XComponent用于显示视频画面。

| 选择播放模式 | 选择视频来源 | 播放画面 |
| --- | --- | --- |
| ![四种播放模式组合](screenshots/playback-modes.jpg) | ![图库和文件管理入口](screenshots/video-source.jpg) | ![同步Buffer模式播放测试色条](screenshots/video-playback.jpg) |

## 使用说明

1. 在DevEco Studio中打开`AVCodecSample_VideoPlayer_WiKi`，为测试设备配置调试签名，运行`entry`模块。
2. 将一段短的8位H.264 MP4放到设备的图库或文件管理中。
3. 点击「选择播放模式」，选中所需组合。按钮第二行显示选中的模式。
4. 点击「播放」，选择「图库」或「文件管理」，选中视频后开始播放。等本次播放结束后，可更改模式或选择下一段视频。

| 解码接口 | Surface送显 | Buffer送显 |
| --- | --- | --- |
| 同步 | 同步模式 · Surface模式 | 同步模式 · buffer模式 |
| 异步 | 异步模式 · Surface模式（默认） | 异步模式 · buffer模式 |

可使用同一段视频核对四种组合。[测试步骤](ohosTest.md)

## 工程目录

```text
AVCodecSample_VideoPlayer_WiKi/
├── AppScope/                           # 应用级配置和资源
├── entry/src/
│   ├── main/
│   │   ├── cpp/
│   │   │   ├── capabilities/           # 媒体源、解封装器和视频解码器封装
│   │   │   │   └── include/            # 能力封装接口
│   │   │   ├── common/                 # 解码回调、Buffer队列和播放状态
│   │   │   ├── sample/player/
│   │   │   │   ├── core/               # 播放状态、线程启动和资源释放
│   │   │   │   ├── napi/               # ArkTS接口和Native任务管理
│   │   │   │   ├── output/
│   │   │   │   │   ├── pipeline/       # 工作线程管理和解码输入
│   │   │   │   │   └── video/          # 解码输出和视频送显
│   │   │   │   │       └── renderer/  # buffer模式的窗口像素拷贝
│   │   │   │   └── sync/               # 按视频时间戳调度送显
│   │   │   ├── types/libentry/          # Native模块的ArkTS接口声明
│   │   │   └── CMakeLists.txt
│   │   ├── ets/
│   │   │   ├── controller/             # 系统选片请求
│   │   │   ├── entryability/           # Stage模型入口
│   │   │   └── pages/Index.ets         # 模式选择和XComponent
│   │   ├── resources/                  # 界面文字和配色
│   │   └── module.json5
│   └── ohosTest/                       # 首页设备测试
└── ohosTest.md                         # 测试步骤
```

## 具体实现

```mermaid
flowchart LR
    Page[ArkTS页面和选片] --> Bridge[N-API播放任务]
    Bridge --> Player
    Player --> Input[视频输入线程]
    Player --> Output[视频输出线程]
    Demuxer[解封装器] -->|压缩视频样本| Input
    Input --> Decoder[视频解码器]
    Decoder -->|解码输出Buffer| Output
    Output -->|安排送显时间| Decoder
    Decoder -->|Surface模式| Window[XComponent窗口]
    Output -->|buffer模式拷贝| Window
```

### 选片和启动

`PlaybackSourceController.ets`使用`@kit.MediaLibraryKit`的`PhotoViewPicker`从图库选片，使用`@kit.CoreFileKit`的`DocumentViewPicker`从文件管理选片。`Index.ets`管理当前模式和XComponent的生命周期。页面只读打开选中的URI，将文件描述符、文件大小、播放模式和XComponent的Surface ID交给N-API桥接层。[PlaybackSourceController.ets](entry/src/main/ets/controller/PlaybackSourceController.ets) · [Index.ets](entry/src/main/ets/pages/Index.ets)

切换Surface和buffer送显方式时，页面重建XComponent，等新窗口就绪后才开放「播放」。Surface模式将窗口的生产端交给解码器，buffer模式由应用写入窗口，两个模式各用自己的窗口。[Index.ets](entry/src/main/ets/pages/Index.ets)

桥接层复制文件描述符并启动异步任务。任务根据Surface ID获取窗口，再调用`Player`。播放器通过`OH_AVSource`和`OH_AVDemuxer`找到视频轨，根据轨道的MIME类型创建解码器。[PlayerNative.cpp](entry/src/main/cpp/sample/player/napi/PlayerNative.cpp) · [Player.cpp](entry/src/main/cpp/sample/player/core/Player.cpp) · [demuxer.cpp](entry/src/main/cpp/capabilities/demuxer.cpp) · [video_decoder.cpp](entry/src/main/cpp/capabilities/video_decoder.cpp)

### 输入线程和输出线程

输入线程将解封装得到的视频样本送入解码器。输出线程处理解码后的帧，按视频时间戳控制送显时机。同步模式下，两个线程各自向解码器查询对应的Buffer索引。异步模式下，解码器回调将索引放入输入或输出队列，由对应线程取用。[VideoPipeline.cpp](entry/src/main/cpp/sample/player/output/pipeline/VideoPipeline.cpp) · [解码回调](entry/src/main/cpp/common/sample_callback.cpp) · [PlayerVideoOutput.cpp](entry/src/main/cpp/sample/player/output/video/PlayerVideoOutput.cpp)

`VideoFramePacer`根据视频时间戳计算每帧的送显时机。Surface模式调用`OH_VideoDecoder_RenderOutputBufferAtTime`提交画面。buffer模式下，`BufferRenderer`将解码帧拷贝到输出窗口，再由输出线程将索引归还解码器。两种模式均通过`OH_SCALING_MODE_SCALE_FIT_V2`保持画面比例。[VideoFramePacer.cpp](entry/src/main/cpp/sample/player/sync/VideoFramePacer.cpp) · [PlayerVideoOutput.cpp](entry/src/main/cpp/sample/player/output/video/PlayerVideoOutput.cpp) · [BufferRenderer.cpp](entry/src/main/cpp/sample/player/output/video/renderer/BufferRenderer.cpp) · [PlayerLifecycle.cpp](entry/src/main/cpp/sample/player/core/PlayerLifecycle.cpp)

### 播放结束和资源释放

解封装读完视频轨后，输入线程向解码器提交流结束标记（EOS）。输出线程继续处理剩余帧。EOS带有有效图像时，先将该帧送显。Surface模式下，输出线程等到最后一帧的计划送显时间再报告结束。[PlayerVideoOutput.cpp](entry/src/main/cpp/sample/player/output/video/PlayerVideoOutput.cpp)

XComponent销毁时发出取消请求，唤醒正在等待的工作线程。播放完成、失败或取消后，播放器等待两条线程退出，再释放解码器和解封装资源。播放任务随后释放窗口引用和复制的文件描述符，再返回结果。ArkTS关闭原文件描述符，页面仍打开时恢复按钮状态。[PlayerRelease.cpp](entry/src/main/cpp/sample/player/core/PlayerRelease.cpp) · [PlayerNative.cpp](entry/src/main/cpp/sample/player/napi/PlayerNative.cpp) · [Index.ets](entry/src/main/ets/pages/Index.ets)

## 相关权限

系统的图库和文件管理选择器授予对所选文件的访问权。`entry`模块通过该授权读取视频。[模块配置](entry/src/main/module.json5)

## 约束与限制

- 工程采用Stage模型和SDK 26.0.0。使用支持该SDK的DevEco Studio编译，在提供本示例所用媒体和窗口接口的设备上运行。[构建配置](build-profile.json5) · [Native构建配置](entry/src/main/cpp/CMakeLists.txt)
- 文件容器需要能被系统解封装器识别。设备解码器需要支持视频的编码规格及所选模式。验证buffer模式时请使用分辨率固定的视频。此模式接收NV12、NV21和P010解码帧，将源帧提供的色彩空间和HDR元数据传给窗口缓冲区，并依赖系统分配可供CPU写入的窗口缓冲区。[测试结果](ohosTest.md)
- 如果视频时间戳要求送显前等待超过10秒，本次播放结束并提示失败。此时可重新选片。[VideoFramePacer.cpp](entry/src/main/cpp/sample/player/sync/VideoFramePacer.cpp)
- 每次选择一个本地视频，从起点播放一次视频轨，结束后释放本次播放的资源。

## 下载

示例合入`master`后，在新建的空目录中运行以下Bash命令。检出后，从该目录打开`code/DocsSample/Media/AVCodec/AVCodecSample_VideoPlayer_WiKi`。

```bash
git init
git config core.sparsecheckout true
mkdir -p .git/info
echo code/DocsSample/Media/AVCodec/AVCodecSample_VideoPlayer_WiKi/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
