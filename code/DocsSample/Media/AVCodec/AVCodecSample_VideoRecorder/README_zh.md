# AVCodecSample_VideoRecorder

[English](README.md) | 简体中文

## 介绍

本示例通过 C++ Camera Native API 预览和采集相机画面，使用 AVCodec Native API 编码为 H.264，再封装成单视频轨 MP4。应用包名为 `com.samples.avcodecsample_videorecorder`。[应用配置](AppScope/app.json5)

在真机上运行 `entry` 模块，授权后等待竖屏预览。用默认模式录制几秒并保存，在文件管理中打开成品。视频能播到片尾即完成一次录制。

## 效果预览

![真机上的竖屏预览、模式选择和开始录制按钮](screenshots/portrait-preview.jpg)

应用用 9∶16 的窗口显示相机画面。模式按钮显示当前组合，录制过程中「开始录制」切换为「结束录制」，预览继续显示相机画面。

## 使用说明

1. 在 DevEco Studio 中打开本工程，为真机配置调试签名并运行 `entry` 模块。
2. 允许访问相机，等待预览出现。默认使用「异步模式 · Surface模式」。点击「选择录制模式」可以切换同步或异步、Surface 或 buffer 的组合。
3. 点击「开始录制」，录制几秒后点击「结束录制」。
4. 在系统保存对话框中选择目录，确认文件名并保存。用文件管理打开 MP4，确认画面方向正确且能播到片尾。[测试步骤和结果](ohosTest.md)

## 工程目录

```text
entry/src/
├── main/
│   ├── cpp/
│   │   ├── capabilities/                 # 相机会话和视频编码器
│   │   ├── napi_init.cpp                 # ArkTS 与 C++ 之间的异步调用
│   │   ├── Recorder.cpp                  # 录制启停、编码工作线程和 MP4 封装
│   │   ├── RecorderFrameReceiver.cpp     # buffer 模式取图与像素拷贝
│   │   └── types/libentry/               # Native 模块的 ArkTS 声明
│   ├── ets/
│   │   ├── controller/                   # 临时文件与导出
│   │   ├── entryability/                 # 应用入口
│   │   └── pages/Index.ets               # 预览、模式选择和录制按钮
│   ├── resources/
│   └── module.json5
└── ohosTest/                             # 首页用例
```

## 具体实现

```mermaid
flowchart LR
    Page[ArkTS 页面] --> Bridge[N-API 工作项]
    Bridge --> Camera[C++ 相机会话]
    Camera -->|预览输出| Preview[XComponent]
    Camera -->|Surface 模式| Encoder[H.264 编码器]
    Camera -->|buffer 模式| Receiver[图像接收器]
    Receiver -->|输入线程拷贝为 NV12| Encoder
    Encoder -->|输出线程写入样本| Muxer[MP4 封装]
```

### 创建预览并选择录像规格

页面请求相机权限，将 XComponent 的窗口 ID 交给 C++。Native 层优先选择支持普通录像的后置相机，优先使用 1280×720。设备缺少这一档时，取所选相机支持的像素面积最小的 8 位 YUV 录像规格。帧率在该规格允许的范围内尽量接近每秒 30 帧。启停录制时，相机会话短暂停止以增删录像输出，随后恢复预览。[相机会话](entry/src/main/cpp/capabilities/camera_session.cpp)

### 提交帧与回收索引

Surface 模式将相机录像输出连接到编码器输入窗口。buffer 模式由图像接收器取帧，输入线程根据各平面的偏移和行步幅拷贝到 NV12 编码输入。同步模式由工作线程查询 Buffer 索引，异步模式下由回调将索引交给队列。输出线程将编码样本写入 MP4，并归还消费完的输出索引。[取帧和拷贝](entry/src/main/cpp/RecorderFrameReceiver.cpp) · [编码与回调](entry/src/main/cpp/capabilities/video_encoder.cpp) · [录制](entry/src/main/cpp/Recorder.cpp)

### 结束录制并保存

结束录制后，Native 层先停止相机供帧，再通知编码器输入结束。buffer 模式由输入线程提交结束标记（EOS）。输出线程排空后，Native 层完成封装并关闭复制的文件描述符。页面关闭原描述符，再打开系统保存对话框。保存完成、取消或写入失败后，页面都会清理本次临时文件。[录制收尾与封装](entry/src/main/cpp/Recorder.cpp) · [文件保存](entry/src/main/ets/controller/RecorderOutputController.ets)

## 相关权限

应用使用 `ohos.permission.CAMERA` 预览和录制。系统文件选择器授予对所选位置的写入权限。[模块配置](entry/src/main/module.json5)

## 约束与限制

- 工程采用 Stage 模型。本例在 DevEco Studio 26.0.0.851 和 API 26 的 SDK 上构建，录制需要真机提供 Camera Native、H.264 编码和 MP4 封装能力。[构建配置](build-profile.json5)
- MP4 只有一条 H.264 视频轨。相机输出横向像素，封装写入顺时针 90° 的旋转信息，播放器据此以竖屏显示。[旋转与封装](entry/src/main/cpp/Recorder.cpp)
- buffer 模式需要相机提供应用可读取的 8 位 YUV 420 图像。

## 下载

本示例合入 `master` 后，可在新建的空目录中执行以下 Bash 命令。检出后，在 DevEco Studio 中打开 `code/DocsSample/Media/AVCodec/AVCodecSample_VideoRecorder`。

```bash
git init
git config core.sparsecheckout true
mkdir -p .git/info
echo code/DocsSample/Media/AVCodec/AVCodecSample_VideoRecorder/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
