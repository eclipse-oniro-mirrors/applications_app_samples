# AVCodecSample_Recorder_Wiki

[English](README.md) | 简体中文

## 介绍

本示例使用 Camera Native API 预览和采集相机画面，再经 Native AVCodec 接口编码为 H.264，封装成单视频轨 MP4。应用包名为 `com.samples.avcodecsample_recorder_wiki`。[应用配置](AppScope/app.json5)

在有相机和 H.264 编码器的真机上运行 `entry` 模块。允许访问相机后，等竖屏预览出现。保持默认模式录制几秒，结束并保存。用文件管理打开成品，确认视频能播到片尾。

## 效果预览

![真机上的竖屏相机预览、模式选择和开始录制按钮](screenshots/portrait-preview.jpg)

页面在录制前和录制中显示 9∶16 的实时相机预览。点击「选择录制模式」可切换四种组合。开始录制后，第二个按钮显示「结束录制」。

## 使用说明

1. 在 DevEco Studio 中打开 `AVCodecSample_Recorder_Wiki`，为真机配置调试签名并运行 `entry` 模块。
2. 允许应用访问相机，等待预览出现。默认采用异步模式、Surface 输入。点击「选择录制模式」可更改组合。
3. 点击「开始录制」，录制几秒后点击「结束录制」。在系统保存对话框中选择位置，确认文件名并保存。
4. 在文件管理中打开保存的 MP4。返回示例即可开始下一次录制。

写入保存位置失败时，可点击「重新保存」为本次录制改选位置。[测试步骤](ohosTest.md)

## 工程目录

```text
entry/src/
├── main/
│   ├── cpp/
│   │   ├── capabilities/          # Camera Native会话、视频编码器和MP4封装器
│   │   │   └── include/           # 接口声明
│   │   ├── common/                # 编码回调与Buffer队列
│   │   ├── sample/recorder/
│   │   │   ├── core/              # 录制会话和线程生命周期
│   │   │   ├── input/video/       # Buffer模式的取图、拷贝和编码输入线程
│   │   │   ├── output/video/      # 编码输出和MP4样本写入
│   │   │   └── napi/              # ArkTS和C++之间的异步调用
│   │   └── types/librecorder/     # ArkTS接口声明
│   ├── ets/
│   │   ├── controller/            # 临时文件和保存流程
│   │   ├── entryability/          # 应用入口
│   │   └── pages/Index.ets        # 竖屏预览和两个按钮
│   ├── resources/
│   └── module.json5
└── ohosTest/                      # 真机首页用例
```

## 具体实现

```mermaid
flowchart LR
    Page[ArkTS 页面] --> Bridge[N-API 异步工作项]
    Bridge --> Camera[C++ 相机会话]
    Camera -->|预览输出| Preview[XComponent]
    Camera -->|Surface 模式| Encoder[H.264 编码器]
    Camera -->|Buffer 模式| Receiver[图像接收器]
    Receiver --> Input[视频输入线程]
    Input --> Encoder
    Encoder --> Output[视频输出线程]
    Output --> Muxer[MP4 封装器]
```

### 预览和录制规格

页面取得相机权限与 XComponent 的 Surface ID 后，由 C++ 创建普通录像模式的相机会话。相机优先选支持普通视频输出的后置相机。录像规格优先选 1280×720，缺少这一档时，在所选相机支持的 8 位 YUV 录像规格里选像素面积最小的一档。帧率在该规格范围内尽量接近 30 帧每秒。录制开始和结束时，相机会话短暂停止以增删视频输出，然后恢复预览。[相机会话](entry/src/main/cpp/capabilities/camera_session.cpp) · [Camera Native 开发指南](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/camera-dev-native)

### 编码线程与输入方式

Surface 模式把相机视频输出直接接到编码器窗口。Buffer 模式由图像接收器接收相机帧。输入线程读取原始图像的平面偏移和跨度，将 YUV 420 转成编码器所需的 NV12 布局，再提交输入 Buffer。同步模式由工作线程查询编码器索引。异步模式由回调将 Buffer 和索引交给对应队列。两种模式均由独立的输出线程写入 MP4 视频轨并归还输出索引。[输入线程](entry/src/main/cpp/sample/recorder/input/video/RecorderVideoInput.cpp) · [编码输出](entry/src/main/cpp/sample/recorder/output/video/RecorderVideoOutput.cpp)

### 停止和保存

结束录制时先停止相机录像流。Surface 模式通知编码器输入结束。Buffer 模式由输入线程提交结束标记（EOS）。输出线程写完剩余样本后退出，C++ 解除录像流连接，完成封装并关闭复制的文件描述符。页面随后关闭原文件描述符，再将缓存中的 MP4 复制到用户选定的位置。[录制释放](entry/src/main/cpp/sample/recorder/core/RecorderRelease.cpp) · [输出文件](entry/src/main/ets/controller/RecorderOutputController.ets)

## 相关权限

应用使用 `ohos.permission.CAMERA` 预览和录制。系统文件选择器授予对所选保存位置的写入权限。[模块配置](entry/src/main/module.json5)

## 约束与限制

- 工程采用 Stage 模型及 OpenHarmony SDK 26.0.0。录制需要真机提供 Camera Native、H.264 编码和 MP4 封装能力。[构建配置](build-profile.json5)
- 预览窗口是 9∶16。MP4 包含一条 H.264 视频轨，像素尺寸由相机录像规格决定。封装时写入顺时针 90° 的旋转信息，播放器据此调整显示方向。[封装代码](entry/src/main/cpp/capabilities/muxer.cpp)
- Buffer 模式需要相机输出可由应用读取的 8 位 YUV 420 图像。

## 下载

示例合入 `master` 后，在新建的空目录中执行以下 Bash 命令。检出后，从该目录打开 `code/DocsSample/Media/AVCodec/AVCodecSample_Recorder_Wiki`。

```bash
git init
git config core.sparsecheckout true
mkdir -p .git/info
echo code/DocsSample/Media/AVCodec/AVCodecSample_Recorder_Wiki/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
