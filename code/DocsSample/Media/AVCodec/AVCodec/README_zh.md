# AVCodecSample

[English](./README.md) | 简体中文

应用包名为 `com.samples.avcodecsample`，构建入口为 `entry` 模块。包名、启动 Ability 和设备类型以工程配置为准。[应用配置](AppScope/app.json5) · [模块配置](entry/src/main/module.json5)

| 阅读目标 | 入口 |
|---|---|
| 第一次安装并播放 | [快速上手](#quick-start) |
| 查看支持的模式和限制 | [功能概览](#feature-navigation) |
| 理解模块和资源交接 | [代码架构](#architecture) · [页面与控制器调用图](#page-decomposition) |
| 查找编解码、线程和文件实现 | [播放](#playback-entry) · [录制](#recording-entry) · [转码](#transcode-call-flow) |
| 重跑测试或定位故障 | [测试指南](ohosTest.md) · [自动验证与回归记录](tests/README.md) |

<a id="quick-start"></a>

### 快速上手

1. 下载后，在 DevEco Studio 中打开 `code/DocsSample/Media/AVCodec/AVCodec`，使用工程配置的 SDK `26.0.0` 目录同步工程，该目录须装有更新后的 Native SDK。连接系统 API 版本为 `26.1.0` 或更高的标准系统设备，为 `entry` 配置本机调试签名，再选择该模块运行。[下载命令](#下载) · [环境要求](#环境配置)
2. 在设备的文件管理或图库中准备一段 H.264 + AAC 的 MP4。打开应用，点击“播放”，选择文件来源和视频。
3. 视频在播放窗口显示，音频可听见且进度向前变化，即可确认基础音视频路径正常。点击“停止”后可以再次选片或播放。

### 介绍

本示例在系统 API 版本为 `26.1.0` 或更高的标准系统设备上演示音视频播放、相机录制、视频转码和原码流转封装。

- 视频播放的主要流程是将媒体文件解封装、解码，再送显和播放音频。
- 视频录制的主要流程是相机和麦克风采集、编码，再封装为 MP4 或 FLV 文件。
- 视频转码从文件管理器或图库读取媒体，经解封装、解码、可选像素处理和编码后生成 MP4；原码流转封装保留压缩数据，跳过解码和编码。
- API 26 设备上的录制还可以在编码器 Surface 前启用降采样、中心裁剪和目标帧率丢帧，或用一个相机输入驱动 Primary/Secondary 两路视频编码器并生成两个文件。

常见播放场景及对应设置如下：

| 目的 | 推荐设置 | 说明 |
|---|---|---|
| 日常播放 | 自动选择 + Surface 模式直接送显 + 异步模式 | 默认组合，图像不经过应用层拷贝，适合优先保证功耗和流畅度的场景。 |
| 排查硬解兼容性 | 软件解码 + Surface 模式直接送显 | 用于确认问题是否只出现在设备硬解；软件解通常更占 CPU。 |
| 检查像素、色彩或 HDR 元数据 | 自动选择 + Buffer 模式拷贝送显 | 应用可以读取解码输出并透传 HDR 元数据，但会增加一次像素拷贝。 |
| 导出原始解码帧 | Buffer 模式拷贝送显 + 保存解码帧 | Dump 只用于调试，文件会写入应用沙箱，不建议在常规播放中长期开启。 |
| 验证 GLES 图形链路 | Surface模式 OpenGL送显 | 普通 8 bit 视频优先输出到 NativeImage Surface，由 EGL/GLES 外部纹理绘制；NativeImage 建链失败时回退为 Buffer 拷贝路径。该模式不支持 HDR Vivid 转 BT.709。 |
| 验证 Vulkan 图形链路 | Surface模式 Vulkan送显 | 解码输出先进入 NativeImage producer Surface，再将每个 NativeBuffer 作为 OHOS Vulkan 外部内存导入，最后由 Vulkan Swapchain 按 rotation 等比呈现并留黑边；链路建不起来时本次 Vulkan 播放失败，不切到 Buffer。该模式不支持 HDR Vivid 转 BT.709。 |
| 高帧率倍速 | 自动选择 + 智能流畅可用 | 倍速始终可用；智能流畅是否生效取决于当前设备、SDK 和解码器能力。 |

### 基本概念

| 术语 | 在本示例中的含义 |
|---|---|
| 封装格式 | 文件的组织方式，例如 MP4、MKV、MPEG-TS、FLV。一个封装文件可以包含多个音频、视频或字幕轨道。 |
| 编码格式（码流） | 音视频内容的压缩方式，例如 H.264、H.265、AAC、MP3。播放器需要为每条轨道创建对应的解码器。 |
| 轨道 | 容器内的一路独立数据，例如一路视频、四路音频。音轨切换就是切换容器中的音频轨。 |
| 解封装 | 从文件中读出轨道信息和压缩帧的过程；本示例使用 `OH_AVSource` 和 `OH_AVDemuxer` 完成。 |
| PTS | 内容应播放或显示的媒体时间。进度条、字幕、音画同步和 Seek 都以它为基础。 |
| Surface 模式 | 解码器直接把画面交给 XComponent 对应的 Surface，应用不能读取每帧像素。 |
| Buffer 模式 | 解码器把输出 Buffer 交给应用，应用拷贝到 NativeWindow 后送显，因此可 Dump 图像和处理 HDR 元数据。 |
| OpenGL 模式 | 普通 8 bit 视频先输出到 NativeImage 的 producer Surface；应用在帧到达后把外部纹理绘制到 XComponent 窗口。NativeImage 或 EGL 初始化失败时，才回退为 Buffer 输出。 |
| Vulkan 模式 | 解码器输出到 NativeImage 的 producer Surface；应用取得 NativeWindowBuffer 对应的 NativeBuffer，用 OHOS 外部内存导入 Vulkan 图像，再通过 Swapchain 绘制到 XComponent 窗口；Surface 或外部内存链路初始化失败时结束本次 Vulkan 播放。 |
| 同步/异步模式 | codec Buffer 的获取方式：同步模式由工作线程查询，异步模式由回调入队。它不表示“是否进行音画同步”。 |
| EOS | End Of Stream。输入结束后仍要等待 codec 输出缓存帧，再释放播放器或封装器。 |

<a id="feature-navigation"></a>

### 功能概览与实现导航

本示例把文件选择、解封装、四种送显路径、音画同步、相机录制和视频转码接入页面操作。下表按功能列出行为和实现入口。

#### 配置、诊断与工程结构

| 功能 | 示例中的行为 | 实现说明 |
|---|---|---|
| 配置保存与预设 | 自动保存已应用的播放、录制和 Dump 限额；提供四套内置预设和一个自定义槽位 | [配置与预设](#configuration-presets) |
| 配置能力反馈 | 选项改变后刷新限制说明，可查询当前录制尺寸与帧率组合，不把查询成功当作实际创建成功 | [能力反馈](#configuration-feedback) |
| Dump 管理与清理 | 按会话查看、导出和清理应用生成的 Dump 文件，不删除源媒体和已导出的副本 | [Dump 管理与清理](#dump-sessions) |
| 会话报告 | 用会话 ID 关联播放和转码的请求配置、实际结果、错误与耗时 | [会话报告](#session-report) |
| 页面与控制器拆分 | 按播放、录制和转码流程划分页面、组件与控制器职责 | [页面拆分](#page-decomposition) |
| 任务协调与恢复 | 媒体任务互斥，取消后等待实际结束；恢复中断记录和暂停的转码队列 | [会话与队列](#task-recovery) |
| 本地状态文件 | 配置、队列、报告和临时输出的目录、写入及恢复边界 | [存储位置](#state-files) |
| 配置逐层映射 | 对照 UI 请求、模型字段、Native 配置和实际结果 | [配置映射](#configuration-mapping) |
| 资源与线程 | 区分 codec Buffer、窗口 Buffer、GPU 引用、fence 和文件描述符 | [所有权与交接](#buffer-ownership) |
| 指标与性能基线 | 区分媒体时间、执行耗时和等待区间，按相同配置比较已完成会话 | [指标定义](#diagnostic-definitions) |
| 设备能力对比 | 保存或导入 codec 能力快照，查看新增、移除和字段变化 | [能力快照](#capability-snapshots) |
| 解码器回收演练 | 逐个启动硬件H.264解码器并统计被系统回收的实例数，报告第一个失败会话的阶段和错误码 | [回收演练](#decoder-reclaim-drill) |

#### 播放能力

| 功能 | 示例中的行为 | 实现说明 |
|---|---|---|
| 文件选择与异常校验 | 支持从文件管理器或图库选择媒体；空文件和无效文件给出可识别提示 | [播放入口与结构化配置](#playback-entry) |
| 解封装 | 解析媒体源、音视频轨、时长、码率、分辨率、帧率、Profile、Codec Config 等信息 | [解封装](#demuxer) |
| 解码器选择 | 支持自动选择、硬件解码器和软件解码器。自动选择可为扩展 AVC 档次优先尝试软件解码，系统默认解码器初始化失败时也可尝试软件解码 | [视频解码](#video-decoding) |
| 同步/异步 Codec 模式 | 异步模式使用回调队列，Sync 模式由工作线程主动查询输入和输出 Buffer | [视频解码](#video-decoding) |
| SurfaceMode 送显 | 解码器直接输出到 XComponent Surface，并按目标时间释放送显 | [SurfaceMode 送显](#surface-output) |
| 停止时最后一帧处理 | 可选择停止/销毁 SurfaceMode 解码器时保留最后一帧或输出黑帧 | [SurfaceMode 送显](#surface-output) |
| BufferMode 送显 | 应用取得解码 Buffer，按 stride 拷贝到 NativeWindowBuffer 后调用图形接口送显 | [BufferMode 送显](#buffer-output) |
| OpenGL 送显 | 普通 8 bit 视频通过 NativeImage Surface 进入 EGL/GLES 外部纹理；建链失败时才把解码 Buffer 转为 RGBA 绘制 | [OpenGL/Vulkan 送显](#gpu-output) |
| Vulkan 送显 | Surface → NativeImage → NativeBuffer → Vulkan OHOS 外部内存图像 → Swapchain | [OpenGL/Vulkan 送显](#gpu-output) |
| HDR Vivid 确认 | 从实际输出 Buffer 确认 HDR 类型和动态元数据，确认后在播放窗口右上角显示水印 | [HDR Vivid 检测与送显](#hdr-vivid-output) |
| 解码帧 Dump | 仅 Buffer 模式可开启；按大小/时长限额，附帧布局和会话状态，支持整组导出 | [Buffer Dump](#buffer-dump)、[Dump 管理](#dump-sessions) |
| 音频解码与播放 | 解码压缩音频为 PCM，通过 AudioRenderer 回调持续播放 | [音频解码与播放](#audio-playback) |
| 系统音频中断与前后台恢复 | 响应来电、系统音频抢占以及应用进出后台，按设置暂停或恢复播放 | [系统中断与前后台恢复](#audio-interruption) |
| 多音轨选择 | 展示编码、采样率、声道和码率；切换前预检候选轨，成功后实时切换且不重启视频 | [音频解码与播放](#audio-playback) |
| 静音 | 播放中可静音或恢复到应用设置的音量 | [音频解码与播放](#audio-playback) |
| 外挂SRT/WebVTT字幕 | 按播放位置显示、合并重叠字幕；支持自定义毫秒偏移、显示开关、字号、颜色、背景和位置 | [字幕](#subtitle-playback) |
| 内嵌字幕轨 | 读取容器内首条纯文本字幕轨（SRT、WebVTT、tx3g）并转换为SRT，复用外挂字幕的偏移、样式和过期请求检查 | [字幕](#subtitle-playback) |
| 长按倍速 | 播放时长按窗口进入 X2，松开恢复 X1 | [倍速播放](#playback-speed) |
| 倍速菜单 | 支持在播放过程中选择 X1、X2、X3 | [倍速播放](#playback-speed) |
| 智能流畅 | X2/X3 使用 ADAPTIVE 保帧策略，X1 恢复 FULL；温控告警时可切换 UNIFORM | [智能流畅](#smart-fluency) |
| 音画同步 | 以 AudioRenderer 实际播放位置为主时钟，对视频帧执行等待、定时送显或丢帧 | [音画同步](#av-sync) |
| 画面变换 | 播放中支持旋转、水平/垂直翻转及组合变换 | [画面变换](#video-transform) |
| 播放进度与拖动跳转 | 显示当前位置和总时长；异步合并连续请求，从同步帧恢复解码，并丢弃目标时间之前的音视频输出 | [播放进度与 Seek](#playback-seek) |
| 播放控制 | 支持单击暂停/继续、双击左右侧精准跳转 15 秒、上一帧/下一帧和重播；自动隐藏后第一次触摸只显示控件，控件按钮操作也会重置隐藏计时 | [播放进度与 Seek](#playback-seek) |
| 播放队列、断点续播与恢复 | 支持顺序、单曲循环、列表循环、随机播放；记录最近位置，并可在运行期异常后恢复一次 | [播放队列与断点续播](#playback-queue) |
| 全屏与显示比例 | 根据媒体 rotation 和窗口尺寸计算居中适应或铺满裁剪，窗口变化时重新布局 | [全屏与显示比例](#display-mode) |
| 播放性能诊断 | 查看输出/送显/丢帧、同步决策偏差、PCM 与设备待播量、音频欠载、中断次数、Seek 耗时和 Buffer/GPU 送显耗时；另显示最早的 Native 失败阶段与返回码 | [播放性能诊断](#playback-diagnostics) |
| 操作时间线 | 按会话记录初始化、暂停恢复、Seek 各阶段和结束事件；提供 Present 调用 P95/最大耗时，支持复制到诊断报告 | [操作时间线](#diagnostic-timeline) |
| A-B 循环与单帧控制 | 设置 A/B 时间点循环播放，按视频帧率逐帧前进或后退 | [A-B 循环与单帧控制](#ab-frame-control) |
| 画中画与后台播放 | 使用系统 PiP 窗口继续观看，可选择返回桌面时自动进入 PiP | [画中画与后台播放](#pip-background) |
| 系统媒体控制 | 将当前媒体和播放状态发布到 AVSession，支持锁屏、通知栏和耳机按键控制播放、Seek、倍速及队列切换 | [系统媒体控制](#av-session) |
| 播放状态 | 显示状态、目标倍速、音视频轨和智能流畅可用性 | [播放状态与媒体信息](#playback-info) |
| 媒体详情 | 展示媒体源、音视频轨、解码配置和原始 Source/Track Format 信息 | [播放状态与媒体信息](#playback-info) |
| Stop 与资源释放 | 支持主动停止、自然结束和异常结束，并通过统一状态机完成线程和资源回收 | [播放线程与释放生命周期](#player-lifecycle) |

#### 录制能力

| 功能 | 示例中的行为 | 实现说明 |
|---|---|---|
| 相机预览与页面跳转 | 主页面初始化编码器或 ImageReceiver 输入 Surface，携带 SurfaceId 和配置跳转录制页；录制页创建相机输出流 | [相机采集与录制](#camera-recording) |
| 视频编码 | 支持相机 Surface 直连和复制 YUV 到编码 Buffer，两种输入均可选同步／异步模式，并配置 H.264/H.265、码率和关键帧间隔 | [视频编码](#video-encoding) |
| 相机 Buffer 编码 | Native ImageReceiver 接收相机 YUV，按实际布局填充编码输入 Buffer；复用原有音频、封装、Dump 和分段流程 | [Buffer 录制](#recorder-buffer-input) |
| 录制抓拍 | Buffer输入录制中读取下一帧NV12像素，去掉跨距填充后编码为JPEG，由用户选择保存位置；Surface输入没有可读帧，不显示入口 | [Buffer 录制](#recorder-buffer-input) |
| SDR录制色彩 | 相机、NativeBuffer检查和编码元数据统一为BT.709有限范围 | [色彩配置](#recorder-color) |
| 暂停与继续 | 单路SDR Buffer录制在同一文件内暂停，计时排除暂停时长 | [录制暂停](#recorder-pause) |
| 编码视频码流 Dump | 可选将编码器输出的 H.264/H.265 原始码流保存到应用私有目录；双路录制时主、副路分别保存 | [视频编码](#video-encoding) |
| 结构化录制参数 | 按视频、音频、前处理、副路、Dump、输出分组传入 Native，启动前完成快照和类型校验 | [录制参数结构](#recorder-options) |
| 录制中调整参数 | 主、副路可分别请求调整码率或产生关键帧，无需重建录制会话 | [动态录制参数](#recorder-live-parameters) |
| 录制实时诊断 | 分路显示短时和全程码率、输出节奏、关键帧、取输出等待与写入耗时、文件和 Dump 状态，并区分配置与实测来源 | [录制实时诊断](#recorder-diagnostics) |
| 录制时间线 | 记录初始化、首帧、停止、实际 EOS、排空、资源释放和文件关闭阶段 | [时间线与结果](#recording-session-results) |
| 录制分段 | 按时长或大小生成独立 MP4，历史按同次录制归组 | [分段保存](#recording-segments) |
| 录制结果与历史 | 播放已完成的文件并查看基础收尾状态和成品信息；详细诊断只在录制过程中显示 | [录制结果与历史](#recording-session-results) |
| 音频诊断与存储保护 | 查看 PCM 积压、AAC 输出、相对 PTS 进度和写入耗时，估算剩余时间，可选低空间安全停止 | [音频与存储](#recorder-audio-storage) |
| 录制页面职责 | 用统一阶段管理准备、录制与收尾，划分相机会话、诊断、结果展示和文件管理的职责 | [录制页面职责](#recorder-controller-ownership) |
| 前处理示意 | 设置页即时显示源画幅、裁剪区域和主副路目标尺寸，可调整裁剪比例和降采样高度 | [前处理可视化](#preprocess-preview) |
| 编码前处理 | API 26+ 支持降采样、中心裁剪和目标帧率丢帧；降采样与裁剪互斥，丢帧可与其中一种组合 | [编码前处理](#video-preprocessing) |
| 一入二出 | 一个 Primary Surface 驱动主、副视频编码器，分别写入两个文件；当前副路默认降到 720P | [一入二出](#dual-output) |
| 音频采集与编码 | AudioCapturer 采集 PCM，AudioCodec 编码 AAC 后写入封装器；可配置采样率、声道数与 AAC 码率 | [音频采集与编码](#audio-encoding) |
| HDR Vivid 录制 | 根据设备能力选择 P010 和对应色彩空间，配置 HDR 视频编码参数 | [相机采集与录制](#camera-recording) |
| MP4/FLV 封装 | 将音视频编码输出并发写入 Muxer，MP4 同时写入旋转信息 | [封装](#muxing) |
| 停止与文件收尾 | 等待 CameraKit、编码 EOS、Muxer 释放和输出描述符关闭，再按退出方式打开结果页或返回 | [录制停止流程](#recording-stop) |
| 最近录制与结果 | 提供主、副路播放入口、基础收尾状态和成品文件信息；输出帧率与码率仅在录制中展示 | [录制统计](#output-management) |
| 设备能力检查 | 按当前尺寸/帧率检查 codec，普通录制可指定 name；录制诊断不加入设备页报告 | [设备诊断](#output-management) |
| 自动化与真机测试 | Hypium 覆盖纯逻辑，真机用例覆盖编解码、送显、同步、录制及异常场景 | [测试](#testing) |

录制设置采用“先编辑、后应用”的方式。页面里的选择器只修改草稿值，点击“应用”时才一次性写入 `CameraDataModel`，随后再执行 CameraKit profile 检查。这样切换分辨率、帧率或前处理方式时，界面显示的值和即将传给 Native 的值保持一致；点击“取消”则丢弃草稿，保留原配置。

选择器确认后，面板上的值和前处理示意立即更新，不必先应用再重新进入设置。此时更新的仍是草稿，当前录制不会被改动。

录制编码器配置会先查询设备能力。B 帧属于可选特性，本示例默认不启用，也不查询或下发 `VIDEO_ENCODER_B_FRAME`；设备未暴露该能力时，不会因此产生告警或影响默认录制初始化。设置页按系统版本开放 API 26 的前处理和一入二出选项。Native 代码查询编码器是否支持降采样或裁剪，双路录制能否启动取决于 SDK 创建接口和编码器配置的返回结果。

录制设置项会沿着下面的路径传到 Native：

| 页面选项 | ArkTS 草稿值 | `SampleInfo` 字段 | Native 配置位置 |
|---|---|---|---|
| 前处理方式 | `preprocMode` | `video.preprocMode` | `VideoEncoder::ValidateVideoFeatureConfiguration()`，再写入降采样或裁剪 Key |
| 丢帧目标帧率 | `dropToFrameRate` | `video.dropToFrameRate` | `OH_MD_KEY_VIDEO_ENCODER_PREPROC_DROP_TO_FRAME_RATE` |
| 保存编码视频码流 | `enableVideoDump` | `output.enableVideoDump`、`output.videoDumpPath` | `Recorder::DumpVideoOutput()`，在写入封装器前执行 |
| 一入二出 | `enableDualOutput` | `output.enableDualOutput` | 创建 Primary、Secondary 和第二个 `Muxer` |
| 副路文件描述符 | 媒体库创建的第二个 fd | `output.secondaryOutputFd` | `secondaryMuxer_->Create()` |

前处理改变了编码后的有效画面尺寸，所以 `Muxer::AddVideoTrack()` 不直接照抄相机 profile 的宽高，而是根据降采样尺寸或裁剪矩形重新登记视频轨道。双路模式则为每一路分别创建轨道和文件；音频仍只编码一次，再在归还音频 Buffer 前依次写入两个封装器。

### 播放支持的原子能力规格

| 媒体格式 | 封装格式             | 码流格式                                                                                                                                             |
|------|:-----------------|:-------------------------------------------------------------------------------------------------------------------------------------------------|
| 视频   | mp4、mkv、mpeg-ts等 | 视频码流：<br/>- 硬解：AVC(H.264)、HEVC(H.265)<br/>- 软解：MPEG2、MPEG4、H.263、AVC(H.264)<br/> 音频码流:<br/>AAC、MPEG(MP3)、Flac、Vorbis、AMR(amrnb、amrwb)、G711mu、APE |

上表用于说明本示例已覆盖的常见组合，并不表示任意同类文件都能在所有设备上播放。一次播放是否成功还取决于封装格式、编码格式、分辨率、帧率、Profile、像素格式以及设备当前可用的硬件/软件 codec。播放器会先查询能力，再以 codec 的 `Configure()` 结果作为最终判断；不支持时会提示失败或在“自动选择”下尝试一次软件解码回退。

### 录制支持的原子能力规格

| 封装格式 |      视频编解码类型        |      音频编解码类型     |
| :-----: | :-----------------------: | :-------------------: |
|   mp4   | HEVC(H.265)、 AVC(H.264)  |    AAC、MPEG（MP3）    |

更多格式请参考[AVCodec支持的格式](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/media/avcodec/avcodec-support-formats.md#avcodec%E6%94%AF%E6%8C%81%E7%9A%84%E6%A0%BC%E5%BC%8F)

录制支持的具体封装、视频和音频编码组合仍以设备能力为准。相机可输出的 profile、编码器可接受的分辨率/帧率/码率组合以及所选封装格式必须同时成立；设置页会先做可查询的校验，Native `Configure()` 继续负责最终校验。

#### 转码能力

| 功能 | 示例中的行为 | 实现说明 |
|---|---|---|
| 输入与输出 | 从文件管理或图库选择一个或多个视频，逐项或批量导出完成的 MP4 | [视频转码](#transcoding)、[批量操作](#transcode-batch) |
| Buffer 处理 | 解码得到 YUV，按需缩小或转为灰度，再填入编码器输入 Buffer | [Buffer 链路](#transcode-buffer) |
| Surface 对接 | 解码器直接输出到编码器输入 Surface，保留原始尺寸 | [Surface 链路](#transcode-surface) |
| GPU 处理 | SDR 画面经 NativeImage/OpenGL 裁剪、缩放、补边和灰度后送编码 Surface | [OpenGL 链路](#transcode-gpu) |
| 同步与异步调度 | 视频解码和编码均支持同步查询或异步回调队列，可搭配 Buffer 或 Surface 输入 | [编解码调度](#transcode-codec-mode) |
| 编码参数 | 编码器选择、帧率上限、CBR/VBR 和关键帧间隔 | [编码质量](#transcode-quality) |
| 处理预览 | 选择时间，同一解码帧的原图／处理图切换，显示实际几何和算法 | [处理前后预览](#transcode-preview) |
| 采样质量 | 面积缩小与流式低通音频降采样，同时保留快速档 | [采样质量](#transcode-sampling) |
| MP4 转封装 | 不创建 codec；可选单条或全部音轨。识别字幕轨但明确提示 MP4 输出不包含字幕 | [原码流转封装](#transcode-remux)、[音频处理](#transcode-audio) |
| 输出校验 | 重开成品检查容器元数据；可选在开头、中段、结尾抽样解码并检查 PTS，报告失败时间点 | [任务与校验](#transcode-lifecycle) |
| 能力检查与诊断 | 读取媒体描述，检查尺寸/帧率、码率、输入布局，统计分阶段耗时与 Buffer 等待 | [转码诊断](#transcode-diagnostics) |
| 音频策略 | 保留选定音轨、转 AAC-LC（全部音轨各转一条，可调增益）或无音频 | [音频处理](#transcode-audio) |
| 结果与存储 | 历史、结果播放、报告导出、空间保护、私有占用统计、单项删除和孤立临时文件清理 | [结果管理](#transcode-results) |
| 转码实现追踪 | 页面到工作线程、逐帧 Buffer 交接、EOS、取消、转封装与预览 | [函数级调用链](#transcode-call-flow) |

<a id="transcoding"></a>

### 视频转码

底部页面顺序为播放、媒体库、录制、转码、设备。进入转码页后，先从文件管理或图库选择视频，设置输出参数，再点击“开始转码”。完成后可选择“保存到文件”或“保存到图库”。输入文件始终以只读方式打开。

转码使用独立的 `libtranscoder.so`，不借用 Player、Recorder 单例。`TranscodeModel.ets` 管理请求配置和任务状态；`TranscodePreviewController` 管预览请求、取消和图片生命周期，`TranscodeQueueRunner` 管队列推进，`TranscodeExportController` 管文件导出。`TranscodePage.ets` 负责展示；Index 持有模型，切换 Tab 后任务和结果仍保留。离开主页面会取消其转码任务，本示例没有注册后台转码任务。

| 参数 | 选项与行为 |
|---|---|
| 编码与封装 | H.264 或 H.265，统一封装为 MP4，设备须提供对应编码器 |
| 编码输入 | Buffer、Surface 直连或 OpenGL → Surface，均可选择同步查询与异步回调 |
| 编解码调度 | 默认同步；异步同时作用于视频解码和编码，随队列任务保存 |
| 输出尺寸 | 原始尺寸，或限制长边为 1920、1080、720 像素，Buffer 与 GPU 可选 |
| 目标码率 | 2、4、8、16 Mbps，可选 VBR 或 CBR，实际码率可能有波动 |
| 帧率上限 | 跟随源视频，或限制为 24、30、60、120 fps；不提高源帧率 |
| 关键帧间隔 | 1、2、3、5 秒，实际落点由编码器决定 |
| 缩放滤镜 | 最近邻、双线性；Buffer 额外支持面积采样缩小 |
| 灰度处理 | Buffer 保留 Y 并中和 UV；GPU 在 RGB 纹理上计算亮度 |
| 编码器 | 自动、硬件、软件；检查所选类别对应的 codec name，按同一个名称创建实例 |
| 音轨 | 首条或指定音轨：保留压缩码流、配置 AAC-LC 输出参数，或无音频；AAC模式下可把全部音轨各编码为一条输出轨 |
| 时间段 | Buffer 与 GPU 可用；开始时间必填，结束时间可留空表示源文件结尾 |

尺寸选项限制的是长边。1920 × 1080 的视频选长边 720 后，输出为 720 × 404；竖屏对应为 404 × 720。YUV 4:2:0 的宽高需为偶数，所以计算结果会向下对齐。源视频比限制值小时保持原尺寸，不放大。

可选时间段使用秒为单位，最多三位小数，结束点不包含在输出中。Native 从不晚于开始点的关键帧处解码，按 PTS 丢弃区间外画面并把输出时间戳归零。为保留 B 帧重排结果，解码仍运行到源文件的 EOS；短片段也可能需要较长处理时间。Buffer 与 GPU 支持此筛选，Surface 直连和原码流转封装处理完整文件。

复制音轨时按压缩包的 PTS 边界取样，边界精度受源编码包长限制。选择 AAC 转码时，会裁切解码后的 PCM 样本，再编码 AAC-LC；最后一帧不足 1024 个样本时补零，输出尾部可能多出不足一帧 AAC 的静音。

```mermaid
flowchart LR
  Source[选中的视频] --> Demux[解封装]
  Demux --> Decoder[视频解码器]
  Decoder --> Buffer[YUV Buffer：缩放 / 灰度]
  Buffer --> Encoder[视频编码器]
  Decoder --> Surface[编码器输入 Surface]
  Surface --> Encoder
  Decoder --> Image[NativeImage 外部纹理]
  Image --> GPU[OpenGL 裁剪 / 缩放 / 留边 / 灰度]
  GPU --> Surface
  Encoder --> Mux[MP4 封装器]
  Demux --> Audio[可选音轨：原码流透传或转 AAC]
  Audio --> Mux
  Mux --> Result[应用内完整文件]
  Result --> Export[文件管理 / 图库]
```

<a id="transcode-buffer"></a>

#### Buffer 链路

`TranscodeJob` 选择首条视频轨，将解码输出配置为 NV12，并创建接收 NV12 Buffer 的编码器。工作线程按“编解码调度”选项同步查询解码输出，或从异步回调队列取帧，两种模式共用像素处理和提交代码。`TranscodeFrameProcessor.h` 分别读取解码侧和编码侧的实际宽高、stride、sliceHeight，两块 Buffer 的行跨距和填充行数不必一致。

支持 8 bit NV12、NV21、I420 输入布局，处理后写成 NV12。默认最近邻，另有双线性和面积采样，计算代价和缩小效果见[采样质量](#transcode-sampling)。灰度保留 Y，把 UV 填成 128。这条链路会读写和拷贝像素，用来展示解码后的图像处理。

布局只在首帧读取，解码输出格式变化后重新读取，避免每帧重复申请和销毁 Format。同尺寸 NV12 按行复制 Y、UV，两边 stride 不同时分别计算行地址，不复制源填充区。只有目标 padding 和灰度 UV 需要额外填充，正常彩色像素不再先清空再覆盖。缩放、NV21 和 I420 仍走各自分支。没有增加整帧中间副本，也不将解码 Buffer 的所有权转给编码器。

等待编码器输入时，最多持有一帧解码输出。处理后的图像提交给编码器后，再归还普通解码输出索引；带EOS的输出由解码器销毁时回收。每轮先尝试取走编码输出，避免输入、输出队列互相堵住。输入遇到 EOS 只结束投喂，仍要等编码输出 EOS 才能结束。最后一帧同时带有像素和 EOS 时，先送像素，再单独送一个空 EOS，避免漏掉尾帧。

<a id="transcode-preview"></a>

#### 同一帧的处理前后对比

几何示意图展示裁剪范围、输出尺寸与留边。选择所选时间段内的位置后，预览任务用一个同步解码器取到请求 PTS 或其后的画面，从同一个解码输出生成原图与处理图，两张图的长边均不超过 640 像素。界面可切换原图／处理后，显示实际取帧时间、裁剪与内容区域、输出尺寸和算法。`TranscodePreviewController` 负责两个 PixelMap、请求失效与释放，取消或退出后晚到的图片也会释放。

Buffer 与 GPU 的预览都在 CPU 上按缩略图尺寸处理，不包含压缩损失、容器旋转或 HDR 转换。预览共用任务互斥，15 秒超时；源文件或处理配置变化时清除两张旧图。完成转码后，可用原文件／结果文件入口比较实际编码效果。原文件入口绑定当前结果；从历史打开结果时，未保留源授权便不提供该入口。

<a id="transcode-sampling"></a>

#### 视频与音频的采样质量

Buffer 视频提供最近邻、双线性和面积采样。最近邻是默认快速模式；双线性分别对亮度与色度做邻域插值。面积采样按每个目标像素覆盖的源区域累加权重，区域边缘保留小数覆盖率，Y 与 UV 分别处理，适合细节较多的 4K 画面缩到 1080p、720p。任一方向放大时改用双线性；同尺寸 NV12 仍走逐行精确复制。算法沿用裁剪范围和两侧独立的 stride/sliceHeight，不增加完整分辨率的中间图像。

AAC 转换另有“快速线性”和“低通滤波降采样”两档。后者使用 65 抽头的 Blackman 窗 sinc 滤波器，截止频率为输出奈奎斯特频率的 94%。`TranscodeLowPassResampler` 跨解码 Buffer 保存 67 个双声道采样帧的有界历史，并保留 32 个源采样帧的前瞻；混音后的 S16LE 数据进入滤波器。EOS 时用边缘延拓排空尾部，输出数量严格为 `ceil(输入采样数 × 目标采样率 / 源采样率)`，不额外追加一段滤波延迟。之后仍按 AAC 帧长补零。同采样率与升采样继续用快速路径。

这两项设置保存在每个队列任务的质量快照中。高质量档会增加 CPU 计算，不改变码率控制，也不做视频插帧。频谱检查同时验证高频混叠抑制和低频保留，采样数量检查则覆盖跨 Buffer 与 EOS 尾部。

<a id="transcode-quality"></a>

#### 帧率、码率模式与关键帧

帧率限制位于 CPU 处理或 Surface 提交之前，按目标帧率划分 PTS 时间桶，每桶最多保留一帧。保留帧减去源文件的公共起始偏移和所选片段开始时间，保留帧间的相对时间；不补帧，也不改变播放速度。编码器使用源帧率和上限中的较小值。丢弃帧单独计数，带 EOS 的帧即使被丢弃，也会继续触发编码结束流程。

默认 VBR。CBR 请求编码器的恒定码率模式，不保证每个短时间窗口都输出相同字节数。预检检查所选编码器的模式、帧率和码率范围，参数组合最终仍由 Configure 校验。关键帧间隔以毫秒传入编码器，应用不强制某个精确时间点产生关键帧。

`TranscodeQualityModel.ets` 集中保存这些参数、编解码调度与 AAC 配置。队列项持有独立的命名快照，后续修改不会改变已排队任务。旧队列缺少质量配置时沿用默认值：同步视频编解码、最近邻、源帧率、VBR、两秒关键帧间隔、源音频布局和 128 kbps AAC。

<a id="transcode-surface"></a>

#### Surface 链路

编码器 `Configure()` 后、`Prepare()` 前取得输入 Surface，再通过 `OH_VideoDecoder_SetSurface()` 交给解码器。应用将解码输出渲染到这块 Surface，不读取或拷贝帧像素。解码输出 EOS 后，调用 `OH_VideoEncoder_NotifyEndOfStream()`，继续取编码输出，直至编码器也返回 EOS。

这条链路保留原始尺寸。切换到 Surface 时恢复原尺寸和默认滤镜，关闭灰度及时间段，禁用 CPU 处理、实际画面预览和时间段选项。帧率限制仍可用，因为可以直接归还不需要渲染的帧。容器旋转写入输出 MP4，解码器旋转设为零，避免两次旋转。释放时先销毁借用窗口的解码器，再销毁编码器和窗口引用。

<a id="transcode-gpu"></a>

#### OpenGL 处理链路

选择“OpenGL 处理 → Surface”后，转码走独立的 GPU 路径：

```text
解码 Surface → NativeImage 外部纹理 → OpenGL 裁剪 / 缩放 / 补边 / 灰度
    → 编码器输入 Surface → 编码输出 → MP4
```

`ConnectSurface()` 先取得已配置编码器的输入窗口。`TranscodeGpuProcessor` 在转码工作线程创建 EGL 上下文、窗口 Surface、着色器、外部纹理和 NativeImage，解码器在 Prepare/Start 前接入 NativeImage 的生产者窗口。EGL 和 shader 工具放在 `common/graphics`；处理器不依赖播放器的 VideoSink，也不共用播放器的生命周期。

每帧先经过时间段与帧率筛选。`SubmitGpuFrame()` 保存归零后的 PTS，再 Render 解码输出索引，最多保留一帧等待 NativeImage 通知。等待期间，工作线程仍可取走编码输出、处理音轨。帧可用回调只增加原子计数，不操作 GL。工作线程执行 `UpdateSurfaceImage()`，叠加 NativeImage 纹理矩阵与共用的 `PlanGeometry()` 裁剪范围，清空黑边、按内容区域绘制，然后用纳秒单位的展示时间戳提交编码 Surface。纹理采样支持最近邻与双线性；面积采样保留在 Buffer 路径。

带画面的EOS要等绘制提交后才通知编码器结束；空EOS不绘制，由解码器销毁时回收。GPU 提交的 PTS 已经归零，封装时不会再减一次起点。释放时先停止并销毁解码器，再完成 GPU 在途工作、注销监听、释放 NativeImage 与 GL/EGL 对象，最后销毁编码器和窗口引用。

源文件检查会拒绝 HDR Vivid、PQ/HLG 和不支持的 HEVC Profile。GPU 路径也拒绝明确标为非 BT.709 的 SDR 色域、传递函数或矩阵；缺少或未指定这些描述时，按 BT.709 工作空间处理。编码输入窗口使用 RGBA8888、BT.709 全范围标签，保留原有分配用途并增加 GPU 绘制用途。输入 YUV 到 RGB 的采样由 NativeImage 处理，这里没有通用色彩空间转换、色调映射或动态 HDR 元数据保留。流中分辨率变化会明确失败，不沿用旧裁剪坐标。

EGL、NativeImage、编码 Surface 初始化或帧处理失败时结束当前任务，不自动切换到缺少处理效果的路径。NativeWindow 申请 Buffer 的等待设为 100 ms，帧通知长期不到则由任务停滞检查报错；这些限制不代表测量了 GPU 执行延迟。CPU 拷贝字节数为零，只说明应用没有读写 YUV 像素。

GPU 模式的预览仍使用 CPU 处理同一张源画面，用来确认几何和基本效果。GPU 的颜色转换、编码器处理和压缩损失需要播放生成文件确认。

<a id="transcode-remux"></a>

#### 原码流 MP4 转封装

选择“原码流转封装”后，读取首条视频轨和一条可选音轨；也可以选择复制全部音轨。每条源轨描述分别加入 MP4，之后按轨复制压缩样本及其包属性，保留各轨样本顺序和相对时间。音视频在写入封装器前减去同一个源文件起始偏移。不创建音视频 codec，不读写像素。MP4 是否接受每种源格式，以 AddTrack 结果为准，失败时直接报告，不自动重编码；音频不兼容时，可关闭音频，或回到普通转码选择 AAC。

只处理完整文件。尺寸调整、裁剪留边、灰度、滤镜、帧率修改、时间段裁切和 AAC 转码均不可用，切换模式时重置不兼容设置。编码器、码率和关键帧控件隐藏，因为它们不能改变复制的码流。额外视频轨和附件不复制。源字幕会列入报告，但当前 Native MP4 muxer API 只说明音视频轨，不能通过该 API 安全地写入 MP4 字幕轨，因此不复制且结果会提示缺失。此路径不会仅因源视频是 HDR 就拒绝，但复制压缩样本不保证封装器完整保留所有格式特有的 HDR 元数据。

工作线程复用一个 32 MiB 视频包 Buffer 和一个 1 MiB 音频包 Buffer，遇到超大样本明确失败，不无限扩容。取消、私有 `.mp4.pending` 文件、空间保护、收尾校验和导出沿用任务流程。`TranscodeOperations.cpp` 将转封装、预览和 PTS 选帧从 codec 初始化中拆开。

<a id="transcode-lifecycle"></a>

#### 任务、导出与当前范围

新视频轨使用编码器实际输出描述创建，不能沿用源文件的 AVC/HEVC 配置。部分设备的输出描述不包含 MIME 等封装必填项，因此添加轨道前会写入本次编码的 MIME、有效宽高和帧率，保留编码器提供的其余配置。重编码保留所选的一条音轨，使用源描述和压缩样本；若 MP4 不接受该格式，可改选转 AAC 或无音频重试。原码流转封装可选单条或全部音轨。额外视频轨、字幕和附件不复制。

Native 在异步任务入队前复制输入、输出 fd，工作线程只使用自己持有的描述符，释放 codec 和封装器后再关闭它们。页面每 250 ms 查询一次媒体进度、已编码帧数、视频码流字节数和输出尺寸。字节数不包含音频和 MP4 开销。链路连续 30 秒没有进展会报错；取消请求在 codec 操作之间检查。

`ReadSourceMetadata()` 从源描述读取 `OH_MD_KEY_START_TIME`。正值作为音视频共用的时间原点，缺失或非正值按零处理。例如，MPEG-TS 文件的音频从 1,405,333 微秒开始，视频从 1,440,000 微秒开始，换算后的 PTS 分别为 0 和 34,667 微秒。这样既保留音视频相对偏移，也避免把起始偏移的约 1.4 秒计入 MP4 时长。

Buffer 编码在提交编码器输入前换算 PTS，Surface 编码和原码流转封装在写入封装器前换算。AAC 转码在处理完整文件时也会减去同一时间原点。片段选择以文件开头为零点，`ConfigureTimeRange()` 比较原始解码 PTS 前会加上源文件起点。

源起始时间为正值时，区间转码从头解码，再按区间筛选画面。TS 的近似 Seek 即使用 `PREVIOUS_SYNC` 也可能落在非关键帧上，从头解码能保留参考帧，代价是增加解码耗时。源起始时间为零时，继续向 Seek 接口传入文件内的相对时间。

输出先写入 `filesDir/transcodes/transcoded_<时间戳>.mp4.pending`，等输出 EOS、封装结束和文件刷新均成功后，重新打开 MP4 检查正时长、轨道数量、音视频 MIME 和视频尺寸。结构错误会阻止发布。另外比对所选时长、旋转、源文件中可用的色彩描述，以及目标音频采样率、声道数。时长容差取 250 ms 与两帧输出间隔中的较大值；视频轨与每条音轨都提供开始时间时，逐条比较，偏差超过 100 ms 会在报告中注明音轨序号。转码设置中的“抽样解码校验成品”会额外重开输出，在开头、中段和结尾附近分别 seek 到前一同步帧并解码至目标时间，检查解码是否成功、PTS 是否单调不减，以及目标附近是否有帧。允许偏差取两个标称帧间隔，限制在 100 ms 到 2 s。报告记录目标 PTS、最接近的实际 PTS 和允许偏差。目标附近无帧时记为警告。解码器 Stop 或 Destroy 失败时另记清理阶段和错误码，保留已校验的暂存 MP4，重启后可重试发布。

元数据或抽样解码差异记为警告，不删除结构有效的文件；结果卡片、TXT 和会话报告都保留明细。源文件未提供的元数据保留为空；缺少轨道起点时无法据此确认同步。可选抽样只覆盖三个时间点，不重新解码整段码流，不证明逐帧完整性或完整音画同步。失败、取消清理未完成文件。导出时复制到系统对话框授权的 URI，不申请全量图库写权限；导出失败保留应用内副本，可再次重试。

PQ/HLG、HDR10、HDR Vivid、BT.2020 10/12-bit 传递特性和 HEVC Main 10 重编码均明确拒绝。当前链路无法验证高位深 Surface 协商，也不能保证色彩及 HDR 元数据完整保留；codec 声明支持某个 profile 并不足以证明转换安全。预览不模拟 HDR 色彩处理。无法确认 HEVC profile 时同样拒绝，不按 SDR 处理。SDR 输入依据色彩描述和设备能力检查。原码流转封装适用前文单独列出的限制。编解码器及 Surface 组合支持仍以设备和 Native `Configure()` 结果为准。

`tests/native/TranscodeFrameProcessorTest.cpp` 覆盖横竖尺寸、两侧不同的 stride/sliceHeight、色度顺序、灰度、短 Buffer 校验和同尺寸快路径。`TranscodeDiagnosticsTest.cpp` 检查有界采样和等待计时；`TranscodeAudioPipelineTest.cpp` 用模拟 codec 检查 PCM 拼帧、背压、输出格式事件、首包、尾帧补零、EOS 和失败回收。`tests/host/TranscodeModels.test.cjs` 检查预检请求覆盖、任务互斥、取消、文件清理和报告。上述检查不代替真机 codec 调度、播放观感、文件管理或图库导出验证。

音频管线测试还会检查用户声明的5.1侧环绕/后环绕顺序、混音系数，以及六声道源未选择布局时的拒绝行为。

<a id="transcode-diagnostics"></a>

#### 媒体分析、能力检查与分阶段诊断

`TranscodeQualityTest.cpp` 检查双线性亮度/色度、面积缩小、同尺寸精确复制、Buffer 边界和 64 种采样率/声道/滤波组合的采样数；频谱测试检查混叠抑制、通带幅度及短音频的低通尾部。音频管线测试还覆盖目标布局、输出采样时钟、尾部和时间戳跳变；`TranscodeCodecCallbacksTest.cpp` 检查四路回调隔离、格式与 EOS 顺序、缓冲借用、队列上限、错误来源，以及取消和晚到回调。模型测试覆盖质量快照、旧队列兼容、同步/异步选项恢复、PixelMap 创建中取消预览、队列暂停与失败策略，以及批量导出的部分失败。这些 Host 检查不代表已确认真机回调时序、转封装兼容性、编码画质或实际音画同步。

选源和修改输出配置后，Native 异步读取媒体描述，显示源 MIME、宽高、帧率、时长、可选音轨和预计输出尺寸。检查覆盖解码和编码的尺寸/帧率组合、编码码率范围，以及 Buffer 输入所需的 NV12 布局。指定硬件或软件时不静默换类别，查询到的名称也用于创建实例。预检不启动 codec；启动时重新检查，最终以 Configure、Prepare、Start 结果为准。

运行页显示平均输出 fps、媒体时间与墙钟时间之比、已用时间和预计剩余时间。没有时长、没有有效输出或运行不足一秒时，剩余时间未知。报告记录有效编码视频样本的起始到达时间，codec config 不计入帧数。速度和 ETA 包含初始化影响，只能作为参考。

| 统计项 | 计时范围 |
|---|---|
| demux | 视频压缩样本读取调用 |
| decode-submit | 向视频解码器提交输入的调用 |
| process-copy | 布局读取、YUV 处理和拷贝 |
| encode-submit | Buffer 输入提交；Surface 模式为向编码器 Surface 提交解码帧 |
| mux | 视频或直通音频写入封装器的调用 |
| audio | AAC 管线一轮处理（含查询、PCM 拼帧和音频写入），或直通音频样本读取 |

各阶段显示调用数、总耗时、平均值、最大值，以及最近 256 次调用的 P95；另列解码输出、编码输入和编码输出的跨轮询等待。统计窗口、时间单位和重叠区间的解释集中在[指标定义](#diagnostic-definitions)，不要把这些调用耗时相加当成一帧的硬件处理延迟。

报告分别记录视频编码字节、音频输出字节、实际文件大小和目标有效像素写入字节。像素字节不含 padding，不代表内存总线带宽；Surface 视频路径不做 CPU 像素复制，该项为零。

#### 画面旋转与文字水印

OpenGL处理路径可以按顺时针选择0°、90°、180°或270°旋转，并添加一行文字水印。旋转作用于解码后的画面，输出文件沿用源的旋转元数据；旋转90°或270°时，输出宽高按旋转后的画面计算。水印文字由页面在离屏画布上绘制成位图后交给Native，以白色半透明文字显示在右下角，支持中文，最多32个字符。两项设置随队列任务保存，只在OpenGL模式下可用。同帧预览图不包含旋转和水印。

<a id="transcode-audio"></a>

#### 音轨选择与 AAC 转码

普通重编码默认保留首条音轨，也可选择一个指定轨道；开启“全部音轨编码为AAC”后，每条音轨各建一套解码、重采样和AAC编码，并写入独立的MP4音轨，该选项只在AAC模式下可用。转封装支持保留首条、指定单条或全部音轨。列表显示轨道号、MIME、声道数和采样率。无音频模式不创建音频 codec，也不向 MP4 加音轨。源文件包含字幕时，会在分析和结果报告中标记；当前 MP4 muxer API 不支持写入字幕轨，成品不会包含字幕。

保留原轨直接转封装压缩样本。转AAC使用独立的音频解码器和编码器，两者均采用选定的同步或异步调度，解码输出为交错S16LE PCM。输出采样率可跟随源或选择44.1/48 kHz；输出声道在支持时跟随源，也可选择单/双声道。六声道输入默认输出双声道，并要求用户声明源音频是5.1侧环绕还是5.1后环绕。SDK用于编码器配置的声道布局字段不能可靠证明源文件中的声道顺序，因此不会仅凭声道数推断布局；用户选择代表明确声明的假设，不代表系统已验证解码顺序。缺少该选择或遇到未支持的多声道布局时，会在启动codec前失败。码率可选64、128、192 kbps。AAC编码前可对S16LE采样施加-12到+12 dB的增益，Native接受的范围为-24到+24 dB，超出范围在启动前拒绝；增益逐采样缩放并截断到int16范围，不做响度归一化。部分AAC解码器会先交出时间轴之前的起始样本（对应编码器延时），管线最多丢弃4个这样的PCM块以保持音画起点一致；之后的向前或向后跳变仍按失败处理。能力检查使用最终输出参数，设备不支持或解码实际PCM格式不符合要求时明确失败。

“编解码调度”同时控制视频和AAC链路。音频使用独立的`TranscodeCodecCallbacks`，不会把视频事件与音频事件混入同一队列。回调只保存借用的Buffer和索引，业务处理仍由转码工作线程推进。

| 环节 | 同步入口 | 异步入口 |
|---|---|---|
| 读取压缩音频 | `FeedSync()`主动Query/Get解码输入 | `FeedAsync()`消费解码输入回调 |
| 获取PCM | `DecodeSync()`主动Query/Get解码输出 | `DecodeAsync()`消费解码输出回调 |
| 提交AAC输入 | `EncodeSync()`主动Query/Get编码输入 | `EncodeAsync()`消费编码输入回调 |
| 写入AAC输出 | `DrainSync()`主动Query/Get编码输出 | `DrainAsync()`消费编码输出回调 |

两种模式共用PCM拼帧、重采样、时间戳、首包保留和封装逻辑，获取Buffer的方式分别展示。格式变化事件按顺序消费；回调错误保留解码端或编码端来源。失败或取消先关闭事件队列，再停止、销毁音频codec，上下文一直保留到Destroy返回，拒绝晚到回调。画面预览仍使用同步解码，原码流转封装不创建codec。

解码器每次输出的PCM长度不必等于AAC帧长。`TranscodePcmConverter.h`可选快速线性插值或[低通降采样](#transcode-sampling)，转换状态跨Buffer保留。单声道转双声道复制采样，双声道转单声道取均值。对于用户声明的5.1 PCM，中心和左右环绕声以-3 dB混入左右声道，LFE不参与混音，结果裁剪到S16LE范围后再重采样。布局选择保存在队列任务参数中，切换源文件或音轨时清空，并写入会话配置摘要。转换器支持交错S16LE单声道、双声道和两种标准5.1排列，不处理任意多声道混音。

`TranscodeAudioPipeline` 最多借用一个解码输出，并保留一帧每声道 1024 采样点的 AAC-LC 拼帧区。输出 PTS 从第一个保留的 PCM 时间戳和整数输出采样时钟计算，避免逐包取整累积误差。源 PCM 时间戳跳变超过 2 ms 与两个源采样间隔中的较大值时，任务失败并报告时间戳异常。EOS 用末采样保持补齐重采样的小数尾部，再为不足一帧的 AAC 输入补零；额外静音仍小于一帧，随后单独送空 EOS，继续排空编码输出。

视频和 AAC 输出描述都就绪后才启动封装，等待期间暂存第一个 AAC 数据包，避免丢失开头音频。背压不积累无限 PCM；取消和失败都会释放全部音频管线。开启全部音轨编码时，各管线在同一工作线程轮流推进，任一管线失败即结束任务，所有管线输出EOS后任务才完成；空间估算按音轨数累加AAC预算。字幕转封装、响度归一化和无缝尾部裁切未实现。

<a id="transcode-results"></a>

#### 结果、历史和存储保护

成品 MP4 已保存但缺少可读取的任务报告时，转码历史会显示一条找回记录。打开记录后检查视频元数据，通过后可以播放或导出。成品保留在应用私有目录，同一成品编号只显示一次。导出时每个目标只关闭一次。关闭结果不明时，应用提示重启并暂停该批次，剩余文件显示为未尝试。

如果前一条找回记录还在校验时选了另一条历史，结果区会保留最后一次选择。删除视频后，如果报告仍可读取，仍可导出 TXT，播放入口和已完成队列会移除该视频。TXT 导出在保存选择器返回后再次检查文件关闭状态。若关闭结果仍不明，应用保留目标文件原有内容并提示重启。

结果区可以播放、导出视频和保存 TXT 诊断报告。最近转码从应用内任务报告恢复，重启后仍可查看；页面先加载最近 100 条，也可继续加载更早的记录，不自动删除旧视频。页面显示私有转码文件占用和未完成文件数；可逐条删除私有视频及其报告，也可只清理孤立的 `.part` 和 `.json.pending`。删除只接受应用管理的精确文件名，不影响源文件或已导出的副本。点击历史卡片加载对应状态；成功结果有播放按钮，失败和取消保留最终诊断。JSON 报告先写 pending 文件，刷新后改名。导出的 TXT 不含源 URI、源文件名和本地文件系统路径，本地历史保留文件名供查找。

重编码启动前按时长、视频目标码率和音频预算估算大小，另加 15% 余量；AAC 预算至少覆盖所选码率。转封装在 Native 启动时按源文件大小加 15% 估算，预检页面暂将该估算显示为未知。估算不保证最终大小。Native 启动前检查空间，运行中每秒复查，保留 64 MiB；不足时失败并清理未完成文件。导出前检查本地空间能否再容纳一份结果。提供方或云盘 URI 不一定支持空间查询，复制仍可能失败，但不删除应用内副本。

转码要求播放、录制空闲，并在异步文件操作前占用任务标记。转码期间不能启动播放、录制或清理；暂停播放仍占用资源，需先结束。取消后要等 Native 退出、文件关闭和报告保存完成，才释放标记。

文件管理只扫描应用私有 transcodes 目录中本功能生成的 MP4、part 和报告文件。逐条删除和清理未完成文件都需要确认；检查目录和文件类型，不跟随符号链接，不接收外部任意路径，保留源文件和已导出的视频。运行或导出时不能删除或清理；进程异常退出留下的 part 文件也能在空闲时清理。

### 效果预览

| 播放 | 媒体库 | 录制 | 转码 |
|---|---|---|---|
| ![播放](screenshots/playback-main.png) | ![媒体库](screenshots/media-library.png) | ![录制](screenshots/recording-preview.png) | ![转码设置](screenshots/transcoding-page.png) |

转码截图展示了选源、编码格式、Buffer/Surface 输入、尺寸限制、目标码率、灰度和音轨保留选项。处理链路与文件导出步骤见[视频转码](#transcoding)。

<a id="output-management"></a>

### 显示、诊断与输出文件管理

设备诊断页可以按当前配置检查 codec 能力、查看播放失败并导出 Dump 文件。录制完成后，“最近录制”保留主、副路文件入口和基础结果，不保存诊断摘要。

#### 适应窗口与铺满窗口

显示比例由播放窗口外层的 `PlayerSurface` 处理。它先拿解封装得到的宽、高和 rotation，按 90/270 度交换几何尺寸，再根据窗口大小计算：

- **适应窗口**：XComponent 保持父窗口大小，NativeWindow 自己完成等比适应。
- **铺满窗口**：按窗口和视频的最大缩放因子放大 XComponent，外层 `Stack` 裁剪超出部分并保持居中。

这样四条链路共用一套窗口几何计算：Surface 直出、Buffer 拷贝、OpenGL NativeImage 和 Vulkan NativeImage 不需要各自维护一套裁剪公式。旋转和 HDR 仍由 Native 送显链路负责，UI 只改变可见区域，避免重复旋转或改写颜色元数据。窗口尺寸变化通过 `onAreaChange` 重新计算，横竖屏和全屏切换不需要重建解码器。

#### 播放失败信息和诊断报告

播放失败不再只显示统一的“文件无效”。Native 侧保留最早的失败阶段，包含：

- 阶段：解封装、送显链路准备、解码器创建/配置/启动、codec 异步回调或最终送显；
- 返回码：封装层错误码或 codec 回调传回的系统码；
- MIME、指定 codec name、当前送显模式；
- 面向用户的原因说明。

`getPlaybackInfo()` 返回 `failure`，播放页在画面内给出简短提示，设备诊断页和可复制/保存的报告保留完整字段。释放线程产生的后续错误不会覆盖最早的根因；这样能区分“能力不支持”“Surface 建链失败”和“送显归还失败”。

#### 一入二出入口与录制统计

录制页只创建一个 CameraKit 编码输入 Surface。Native 侧创建 Primary 编码器，按设备支持情况再从 Primary 创建 Secondary 编码器；两个编码器分别连接自己的 Muxer 和文件描述符。副路默认使用较低分辨率，适合预览或快速上传，主路保留原始录制规格。

两路分别统计成功写入 Muxer 的视频帧和字节数，实际帧率、平均视频码率按输出 PTS 的间隔计算，不使用相机配置帧率代替。实时面板中的字节数只统计视频样本，不等于整个容器文件大小。`stopEndNative()` 返回后，`RecordingSessionController` 确认当前会话记录了 `native.released`，关闭输出描述符，再读取最终诊断并校验已关闭文件的元数据；最近录制只保存主、副文件入口及基础结果，不保存详细诊断。

<a id="decoder-reclaim-drill"></a>

#### 按当前配置做组合能力检查

设备能力页仍先按视频解码器、视频编码器、音频解码器、音频编码器分组。展开具体 codec 卡片后，可以看到宽高、帧率、对齐、像素格式、Profile/Level、码率或声道范围。

组合检查把当前视频或录制配置带入 `OH_AVCapability_IsVideoSizeSupported` 和尺寸/帧率组合查询。检查结果明确区分：

- codec name 或 MIME 不存在；
- 宽高不支持；
- 该尺寸不支持当前帧率；
- 能力声明允许，但最终仍需 `Configure()` 验证的情况。

点击“用于下次解码/编码”会保存具体 codec name。播放器随后通过按 name 创建的入口使用它，不支持时直接报告失败；按 name 创建编码器目前只用于普通录制。前处理、丢帧和一入二出需要专用创建入口，与指定 codec name 同时使用时，初始化会报错；使用这些功能前需恢复自动选择。

<a id="configuration-presets"></a>

“解码器回收演练”在工作线程上逐个创建、配置并启动硬件H.264解码器，每个实例启动后等待200 ms，最多64个，不送入码流。实例注册了回收回调，结束时统计被系统回收的数量；创建、配置或启动失败时记录第一个失败会话的阶段和错误码。实例创建完毕后按设定的时长保持，可选15、30、45、60秒或自定义10到600秒，默认30秒。开始前会弹出底部面板，显示保持时长、分步操作和两种结果的含义。

触发回收需要三个条件：本应用持有解码器并退到后台，另一个前台应用需要解码器，并且系统选择回收这些后台实例。操作时先开始演练，页面显示创建进度并提示“解码器已就绪”后，按Home键退到后台，再在其他应用（例如图库）播放一段视频，最后回到设备页查看结果。回收数量大于0说明系统回收了后台实例；为0表示本次没有触发回收，不能据此断言设备不支持回收。演练期间不播放、不录制，结束后释放全部实例。

#### 配置持久化与预设

设备诊断页提供“配置与预设”。播放或录制设置点击“应用”后，会自动保存已应用的值；Dump 容量和时长按钮的选择也会保存。下次进入应用时读取这份配置，不需要重新设置链路、帧率和限额。设置弹窗内尚未应用的草稿不参与保存，取消编辑不会改动下次启动的配置。

内置预设有默认、Buffer 检查、720P 录制和 1080P / 60 四种。预设同时替换播放和录制设置，只能在任务结束后载入；不会在播放中途更换解码器，也不会重配正在录像的相机。Buffer 检查只选择 Buffer 链路，不自动打开裸帧 Dump。自定义槽位保存当前已应用的一整套设置，方便在常用方案与排查方案之间切换。

`UserConfiguration` 负责把模型转成设置快照，并在恢复时逐组检查数组长度、整数范围和枚举值。文件描述符、媒体 URI、音轨索引、运行状态和手动指定的 codec name 不会被持久化；切换预设还会清除当前手选的 codec，避免同一份预设意外绑定设备上的某个实现。配置只表达用户请求，能否实际运行仍由当前设备决定。

`ConfigurationStore` 使用 Preferences，当前配置和自定义配置各占一个版本化的值。播放、录制和 Dump 限额打包写入同一个值，避免一次写入中途失败后拼出新旧混杂的设置。连续点击应用时，写入按顺序执行，每次入队前复制数组，后续编辑不能改变已入队的内容。读取或保存失败会显示提示，不阻断本次播放；初始化读取返回得较晚时，也不会覆盖用户刚应用的设置或活动任务的配置。

<a id="configuration-feedback"></a>

#### 设置页的能力反馈

播放设置会说明保存解码帧只适用于 Buffer，保留尾帧和 HDR 转 BT.709 只适用于直接 Surface 送显。录制设置每次更改草稿后，都会清掉上一组参数的查询结果，重新显示 API 版本、异步 Surface 编码、指定 codec name、封装格式和丢帧目标的约束，避免页面仍显示旧配置的查询结论。

点击“检查当前组合能力”，会按 MIME 和所选 codec 查询实际输出尺寸与帧率。裁剪、降采样使用计算后的主路尺寸；开启双路时，副路也单独查询。查询失败会明确显示尚不能判断，不会当作设备不支持。尺寸与帧率查询通过只说明这组声明匹配，不能证明相机输入、HDR、编码前处理或两路并发一定可用，最终仍检查创建和 `Configure()` 的返回值。启动控制器在创建媒体文件前还会执行同一份明确约束检查，页面与启动入口共用规则。

<a id="session-report"></a>

#### 用会话 ID 对齐诊断材料

每次播放或录制初始化都会生成独立的会话 ID。请求配置、系统日志和该次 Dump 的 `.session.txt` 使用同一个 ID。可分享的会话报告只包含播放和转码；播放记录最终链路、输出尺寸和软件解码回退。录制的请求配置、编码器输出描述及实测帧率、码率只在实时面板展示，不加入会话报告。编码器没返回的字段注明不可用，不用请求值填充成实际结果。

会话配置摘要不写文件描述符、URI、文件名或完整路径。播放时间线最多保留 128 条；录制时间线和最近 128 次参数变更只用于实时诊断，不在结束后保存或分享。录制历史仅保留文件关联和基础结果。播放、转码报告仍可从设备页导出，分享前应检查设备和媒体信息。

<a id="dump-sessions"></a>

#### Dump 管理和解码帧布局

设备诊断页的“Dump 文件”按会话分组，显示文件数、累计大小、停止原因和当前可用空间。一次解码的裸帧、布局文本和状态文本归到同组；一次双路录制的主、副路码流也放在同组。列表只扫描应用私有目录中以 `VideoDecoderOut_` 或 `recording_` 开头的文件，不扫描用户媒体库。旧版 Dump 没有状态文本，仍可列出并逐文件导出。

展开会话可以查看各个文件；“整组导出”将相关文件打包成 ZIP，再通过系统文件选择器保存。打包采用无压缩模式，不再额外复制一份源目录，也不把整段 4K 数据读入 ArkTS 堆。临时 ZIP 位于缓存目录，成功或失败后都会尝试清理，不删除原始 Dump；取消文件选择时不创建 ZIP。导出前和文件选择器返回后会检查播放、录制状态，活动任务未结束时要求先结束任务；打包前重新读取文件大小，并检查缓存空间。

“清理这组 Dump”会再次确认，并重新扫描应用私有目录，按文件名白名单和会话分组删除数据及其布局、状态、PTS 文本。它不接受页面传来的任意路径，不跟随符号链接，不处理 `.pending` 临时文件，也不会删除 MP4/FLV 录像或已经导出的副本。清理前和每个文件删除前都会检查任务是否空闲；清理期间禁止新播放、录制进入启动阶段，异步启动尚未结束时也不能开始清理。失败时刷新列表显示剩余文件，不把部分完成显示为全部成功。这个入口不需要媒体库删除权限。

每份数据文件附带 `.session.txt`，记录写入字节数、最近 PTS、会话经过时间和配置。编码 Dump 还记录源尺寸、有效输出尺寸、帧率、码率和裁剪坐标。状态包括正常结束、达到容量/时长限制、空间不足、写入失败和布局变化。状态文本先写临时文件再替换，每秒最多刷新一次，最终关闭时补写结束状态；最后一次快照仍显示“写入中”但任务已经结束时，表示上次可能没有正常收尾。

解码 Dump 每次会同时生成 `.layout.txt`，说明：

- 实际输出格式、宽高、源 stride 和 slice height；
- 文件中的行字节数、分量存储字节数、rotation；
- I420、NV12、NV21 或 RGBA 的平面顺序；
- 文件已去除 padding，不能按源 stride 直接当作连续图像读取。

播放和录制 Dump 按单文件限制大小和时长，默认 256 MiB、30 秒。设备诊断页可在 64 MiB、256 MiB、不限之间切换大小上限，在 10 秒、30 秒、不限之间切换时长上限；两项独立生效，供下次任务使用，重启应用后保留已保存的选择。计时从第一次写入开始，包含中途暂停的时间；达到任一已设置的上限后停止写入，不影响正常播放或录制。两项都选不限仍有空间保护：写入器定期查询可用空间，接近阈值时立即复查，尽量保留 128 MiB；空间不足或无法查询时只停止 Dump。这个阈值不能阻止其余应用同时占用存储，写入错误仍需单独处理。Buffer 未归还前由当前输出线程完成写入，不把 codec 裸地址交给异步任务。播放设置只保留一个“保存解码帧”开关，仅 Buffer 模式可开启；切换到其余模式会清除该设置。Surface 直出和 NativeImage 路径不提供可读像素；Vulkan 要求完整 Surface 链路，不回退到 Buffer。

在“设备诊断 → Dump 文件”展开录制会话，对 `.h264` 或 `.h265` 文件点击“播放码流”。播放器沿用当前的解码和送显设置。系统无法创建媒体源时，播放器从 Annex B 参数集读取尺寸，按访问单元送入解码器。裸流没有容器时间戳，示例按 30 fps 生成播放时间线，适用于解码顺序与显示顺序一致的录制 Dump。文件须从带完整参数集的随机访问帧开始。 [Annex B 播放实现](entry/src/main/cpp/capabilities/AnnexBVideoStream.cpp)

#### 播放截图

在

#### 页面与控制器拆分

`Index.ets`组合主页各标签，提供配置和播放Surface，并将界面事件交给控制器。播放、录制和转码各有对应的ArkTS启动入口。

```mermaid
flowchart TD
  Index["Index.ets（标签状态与界面事件）"]
  Index --> Flow["PlaybackFlowController（起播、停止与续播）"]
  Flow --> Runtime["SystemPlaybackFlowRuntime（系统接口调用）"]
  Runtime --> Startup["PlaybackStartupController（输入文件与任务租约）"]
  Startup --> Player["libplayer.so"]
  Index --> Launch["RecorderLaunchController（录制启动和路由交接）"]
  Launch --> Output["RecorderOutputController（输出文件和Native初始化）"]
  Launch -->|路由成功后移交fd| RecorderPage["Recorder.ets（相机与录制界面）"]
  RecorderPage --> Recording["RecordingSessionController（暂停、停止与文件关闭）"]
  RecorderPage --> Camera["CameraSessionController（相机会话和输出流）"]
  Output --> Recorder["librecorder.so"]
  Recording --> Recorder
  Index --> TranscodePage["TranscodePage.ets（转码操作）"]
  TranscodePage --> TranscodeModel["TranscodeModel（设置、队列与结果）"]
  TranscodeModel --> Execution["TranscodeExecutionController（预检、执行与成品发布）"]
  Execution --> Transcoder["libtranscoder.so"]
```

`PlaybackStartupController`负责只读输入fd、播放任务租约、Native启动和完成报告；初始化失败但Native仍在释放时，fd和租约一直保留到完成回调。`ConfigurationController`负责配置加载、保存和预设读取，页面在异步读取后检查是否仍允许应用。`RecorderCapabilityController`查询相机规格，回退规格时保留录制声音等选项。

`TranscodeJob.cpp`保留任务推进和快照；`TranscodeInitialization.cpp`负责源文件、轨道和codec初始化，`TranscodeFramePipeline.cpp`负责解码、像素处理、编码和音频复制，`TranscodeFinalization.cpp`负责成品检查与资源释放。同步查询和异步回调的独立接口仍在codec层保留。

控制器职责如下：

- `SeekPreviewController` 管理拖动预览的节流、请求代次和 PixelMap 释放；
- `PlaybackQueueController` 管理队列路径、当前索引、循环/随机计算；
- `RecorderLaunchController` 管理媒体库创建资源、打开主副 fd、Native 初始化、失败回收和路由跳转；
- `recorder/core/RecorderVideoSession.cpp` 集中录制会话的编码器、前处理、双路 Muxer 和 Dump 初始化。
- `PlaybackSubtitleController`负责字幕文件读取和Cue定位，`PlaybackControlsController`管理控制条自动隐藏计时；
- `PlaybackWindowController`负责全屏方向和系统栏切换，`PlaybackAudioController`负责音轨选择和静音状态；
- `PlaybackAbLoopController`负责A-B点、检查定时器和Seek代次保护；
- `PlayerViewport`负责稳定的XComponent画面、状态/HDR/字幕叠加和诊断叠加，`PlayerPage`负责手势层组合；
- `TranscodeExecutionController`根据任务快照执行预检和Native任务。输入和输出文件确认关闭后发布MP4，并记录任务结果。
- `TranscodeHistoryController`管理历史分页、占用统计和请求失效。`TranscodeHistoryPanel`通过`@ObjectLink`观察历史状态并刷新列表。
- `recorder/output/audio/RecorderAudio.cpp`集中音频编码器创建、PCM输入与AAC输出，同步查询和异步回调消费仍各自保留独立方法。
- `recorder/output/video/RecorderVideoOutput.cpp`负责主路视频输出和PTS转换，`recorder/output/video/RecorderSecondaryOutput.cpp`保留副路独立的同、异步取Buffer循环。`recorder/diagnostics/RecorderDiagnostics.cpp`读取转换后的时间戳、更新统计，不修改媒体数据。
- `recorder/core/RecorderRelease.cpp`负责EOS提交、排空等待和资源释放。`recorder/core/RecorderWorker.h`捕获编码工作线程创建失败，在通知退出后回收各线程。

Native目录沿用播放器按职责分层的方式。录制和转码的`core/`负责会话协调，`napi/`负责ArkTS接口边界，`diagnostics/`保存统计实现。录制将相机Buffer输入放在`input/video/`，音频线程放在`output/audio/`，视频输出放在`output/video/`，码流保存放在`output/dump/`。转码的`codec/`负责同步取Buffer和异步回调队列，`process/`分别处理音频、视频与GPU像素流程，`output/`负责成品文件校验。同步和异步示例仍保留独立入口。

播放和录制的设置草稿进一步移到 `SettingsDraftModels.ets`。两个 `@Observed` 模型分别负责加载、校验和应用；Index 只保存两个 `@State` 草稿对象，不再维护几十个独立字段。Picker 修改对象属性后，子组件通过对应的 `@Prop` 值刷新，录制能力提示也随草稿变化清掉旧结果。点击应用才写入正式模型，预设恢复和取消编辑沿用同一套加载入口。

持久化、能力说明、Dump 文件操作和动态录制参数分别由 `ConfigurationStore`、`ConfigurationFeedback`、`DumpFilesModel` 和 `RecorderLiveParameters` 承担。页面保留编排职责，Preferences和文件删除由对应模型处理，UI不持有运行中的codec指针。播放页的`XComponentController`仍由`Index.ets`唯一持有，再传给`PlayerViewport`；切换Tab或打开抽屉不会重新创建Surface控制器。

播放使用`PlayOptions`，录制启动接口返回成功标志，由页面检查后更新状态。文件描述符在路由成功后转移给录制会话；初始化或路由失败时由启动控制器关闭。`Recorder.ets`展示状态，协调相机、诊断与分段控制器；`RecordingSessionController`管理暂停与收尾顺序、文件关闭和历史保存。编码器与封装器的建链集中在Native会话文件中。

### 使用说明

点击“录制”时应用检查相机权限，开启录音时再检查麦克风权限。授权后进入录制流程。录制的默认容器为 MP4，可在“封装格式”中切换为 FLV。

如果用户拒绝授权，系统不会允许应用再次通过普通动态授权接口拉起相同弹窗。应用会调用 `requestPermissionOnSetting()` 拉起权限设置弹窗，引导用户重新授权。相关流程可参考 OpenHarmony 应用权限管理中的用户授权指南。

可用系统文件传输功能把测试素材放入设备的文件管理或图库。素材准备完成后，在应用中使用对应的选择器授权访问。

#### 播放

1. 推送文件到本地(可单独音频、单独视频、视频含音频)或点击下方“录制”，录制一个视频文件（含音频）

2. 点击播放按钮，选择从文件管理选取或从图库选取，点击确定，选择文件播放

3. 播放过程中，控件可在设置中选择自动隐藏或常驻。自动隐藏时，窗口无操作 5 秒后隐藏进度条和按钮，并显示提示；第一次触摸只重新显示控件，下一次单击才暂停或继续。触摸、拖动进度条和点击控制按钮都会重置 5 秒计时。双击窗口左侧或右侧可精准快退或快进 15 秒；长按窗口临时进入 2 倍速，松开恢复原速，也可通过倍速菜单选择 X1/X2/X3。

#### 录制

1. （可选）在录制区域点击“设置”，配置封装格式、编码格式、分辨率、帧率、同步模式、视频码率、码率模式、关键帧间隔、AAC 音频采样率、声道数和码率。打开“保存编码视频码流”后，会额外保存一份 H.264/H.265 原始码流。API 26 设备还可以在“编码前处理”中选择降采样、中心裁剪和丢帧目标帧率；打开“一入二出”后，同一份相机输入会生成主文件和较小的副文件。

2. 点击“录制”

3. 点击“保存”

4. 点击“开始录制”

5. 点击“停止录制”

启用前处理时，应按实际输出轨道尺寸检查文件，不要直接假设它仍等于相机 profile 的宽高。启用一入二出时，两个媒体库资源都完成封装后再打开文件；主、副文件会一起收尾。

码流 Dump 与 MP4/FLV 录像是两份不同的输出：Dump 文件只包含编码后的视频数据，不含 AAC 音频，也没有容器索引。AVC 文件扩展名为 `.h264`，HEVC 为 `.h265`，保存在应用私有文件目录中。文件名为 `recording_<时间戳>_primary.<扩展名>`；双路录制还会生成 `recording_<时间戳>_secondary.<扩展名>`。日常录制不需要排查码流时，可以关闭此开关。

#### 建议素材

做基础播放检查时，推荐准备一段 **M01**：MP4、H.264 + AAC、1920×1080、30 fps。它覆盖最常见的音视频播放路径。需要继续验证更多功能时，可按下表准备素材；完整素材表和每项测试步骤见 [手工测试用例](./ohosTest.md)。

| 目的 | 建议素材 |
|---|---|
| 纯音频播放 | M04：AAC、MP3、FLAC 或 M4A 文件 |
| 非 MP4 解封装 | M05：MKV，或 M06：MPEG-TS |
| 竖屏与缩放 | M07：带旋转信息的竖屏视频 |
| 音画同步、倍速 | M08：带时间码和音频报时，或 M11：240 fps 素材 |
| HDR Vivid | M13：带有效动态元数据的 HDR Vivid 视频 |
| 精确 Seek | M16：长 GOP、带连续时间码和音频报时的视频 |

<a id="testing"></a>

### 测试

自动化测试位于 `entry/src/ohosTest/ets/test`，使用 Hypium 覆盖以下可重复验证的逻辑：

- 时间和录制计时格式化；
- 文件选择索引、索引边界和空文件判断；
- 相机录制参数默认值及编码格式、分辨率更新；
- 播放、录制设置的完整解析和非法值拒绝；
- 播放状态、倍速、轨道、媒体时间和 Seek 位置边界的格式化；
- 媒体源、音视频轨、解码配置和原始 Format 信息的面板格式化；
- 播放、录制、封装格式、Dump 和 NativeWindow 变换配置；
- 播放模式、异常恢复策略、Seek 请求合并和字幕样式。

可在 DevEco Studio 中选择 `entry > ohosTest` 目标并执行测试。当前入口注册 13 个套件、49 个用例。

`tests/host`中的回归使用SDK的TypeScript加载器和系统接口替身，检查录制、转码、历史保存和媒体会话交错调用；另有验证入口测试检查进程失败、日志和超时清理。`tests/native`中的20个C++测试入口检查编解码封装的错误分支、Buffer布局、几何变换、帧处理、PCM转换、回调队列、统计计算及生命周期组件；其中部分系统接口由测试替身实现。Host测试通过不能代替ArkTS构建，Native替身也不验证设备codec和驱动的内部行为。

音视频解封装、软硬件编解码、送显、权限、相机流和文件提供方需要结合目标设备验证。[测试指南](./ohosTest.md)记录了324条通过的手工用例，覆盖播放、时钟、录制与成品校验回归。结果适用于本轮测试环境，跨设备和跨系统版本的兼容性仍需分别验证。

也可运行 `node scripts/verify.mjs --only device --studio <DevEco安装目录>`，完成构建、安装和默认设备测试。脚本对照清单检查 49 条用例的套件名和用例名，并列出缺失和多出的用例。报告缺失、过期或用例失败时，命令返回失败。单轮报告和日志保存在 `.validation/device-run-*/`。最近一次的结构化结果见 `.validation/device-result.json`。[默认用例清单](scripts/DefaultDeviceCases.mjs) · [验证说明](tests/README.md#设备报告校验)

也可以连接设备后通过命令行构建并执行：

```text
hvigorw --mode module -p product=default -p module=entry@ohosTest assembleHap
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc install -r entry/build/default/outputs/ohosTest/entry-ohosTest-signed.hap
ability_command=$(printf '\141\141')
hdc shell "${ability_command} test -b com.samples.avcodecsample -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 300000"
```

### 目录

与本示例功能相关的主要目录结构如下：

```
AVCodec/
├── README.md                                 # 英文示例说明和实现文档
├── README_zh.md                              # 示例说明和实现文档
├── ohosTest.md                               # 真机手工测试用例
└── entry/src/
    ├── main/
    │   ├── cpp                               # Native 层
    │   │   ├── capabilities                  # 媒体能力接口和实现
    │   │   │   ├── include                   # 音视频编解码、封装和解封装接口
    │   │   │   ├── audio_capturer.cpp        # 音频采集实现
    │   │   │   ├── audio_decoder.cpp         # 音频解码实现
    │   │   │   ├── audio_encoder.cpp         # 音频编码实现
    │   │   │   ├── demuxer.cpp               # 解封装实现
    │   │   │   ├── muxer.cpp                 # 封装实现
    │   │   │   ├── video_decoder.cpp         # 视频解码实现
    │   │   │   └── video_encoder.cpp         # 视频编码实现
    │   │   ├── common                        # Native 公共模块
    │   │   │   ├── dfx                       # 日志和错误码
    │   │   │   ├── graphics                  # 公用EGL上下文与OpenGL辅助代码
    │   │   │   ├── codec_buffer.h            # codec Buffer 描述和线程安全队列
    │   │   │   ├── CleanupProgress.h         # 收尾阶段与耗时快照
    │   │   │   ├── CleanupProgressNapi.cpp/.h # 播放和录制的收尾快照序列化
    │   │   │   ├── NativeHandle.h            # Native SDK 句柄的独占所有权封装
    │   │   │   ├── PcmQueue.h                # 播放音频使用的字节环形队列
    │   │   │   ├── SessionReport.cpp/.h       # 会话标识与诊断事件
    │   │   │   ├── codec_user_data.h         # codec 回调与工作线程的运行时上下文
    │   │   │   ├── sample_callback.cpp       # codec 和 AudioRenderer 回调实现
    │   │   │   ├── sample_callback.h         # 公共回调定义
    │   │   │   ├── sample_config.h           # 输入源、音视频和编解码配置结构
    │   │   │   └── sample_info.h             # 公共媒体类型的兼容聚合入口
    │   │   ├── render                        # XComponent 和 NativeWindow 送显模块
    │   │   │   ├── include                   # 送显模块接口
    │   │   │   ├── plugin_manager.cpp        # XComponent 与窗口管理
    │   │   │   └── plugin_render.cpp         # Surface 生命周期和交互回调
    │   │   ├── sample
    │   │   │   ├── player                    # Native 播放模块
    │   │   │   │   ├── core                  # 播放器控制、生命周期和 Seek 协调
    │   │   │   │   │   ├── Player.cpp/.h     # 对外控制、查询和音轨切换
    │   │   │   │   │   ├── PlayerLifecycle.cpp # 初始化及解码器、工作线程启动
    │   │   │   │   │   ├── PlayerRelease.cpp # 释放线程及原生资源回收
    │   │   │   │   │   └── PlayerSeek.cpp    # Seek 时间线切换、视频 Flush 和音频链路重建
    │   │   │   │   ├── output                # 音视频输出和送显实现
    │   │   │   │   │   ├── audio             # 音频输出线程和 PCM 数据泵
    │   │   │   │   │   │   ├── AudioOutputPump.cpp/.h
    │   │   │   │   │   │   └── PlayerAudioOutput.cpp
    │   │   │   │   │   ├── pipeline          # 解码工作线程生命周期辅助
    │   │   │   │   │   │   ├── AudioPipeline.h
    │   │   │   │   │   │   └── VideoPipeline.cpp/.h
    │   │   │   │   │   └── video             # 视频调度和送显
    │   │   │   │   │       ├── PlayerVideoPresentation.cpp
    │   │   │   │   │       ├── PlayerVideoOutput.cpp
    │   │   │   │   │       ├── sink          # Surface/Buffer 送显策略
    │   │   │   │   │       │   ├── VideoSink.h
    │   │   │   │   │       │   ├── SurfaceVideoSink.h
    │   │   │   │   │       │   └── BufferVideoSink.h
    │   │   │   │   │       ├── renderer      # NativeWindow 拷贝和 HDR 元数据
    │   │   │   │   │       │   ├── BufferRenderer.cpp/.h
    │   │   │   │   │       │   └── HdrMetadataHelper.cpp/.h
    │   │   │   │   │       └── gpu           # YUV/RGBA 转换及 GPU 后端
    │   │   │   │   │           ├── VideoFrameConverter.cpp/.h
    │   │   │   │   │           ├── VideoPresentationGeometry.cpp/.h
    │   │   │   │   │           ├── OpenGLVideoSink.cpp/.h
    │   │   │   │   │           ├── VulkanVideoSink.cpp/.h
    │   │   │   │   │           └── VulkanVideoSurfaceOutput.cpp
    │   │   │   │   ├── sync                  # 播放时钟和同步策略
    │   │   │   │   │   ├── PlaybackClock.cpp/.h # 统一音频播放时钟状态
    │   │   │   │   │   ├── AvSyncController.cpp/.h # 音画同步等待和丢帧决策
    │   │   │   │   │   ├── PlaybackDiagnostics.cpp/.h # 音画、PCM 和 Seek 诊断快照
    │   │   │   │   │   ├── SeekController.cpp/.h # 精确 Seek 帧/PCM 处理策略
    │   │   │   │   │   └── PlayerStateMachine.cpp/.h # 播放状态迁移约束
    │   │   │   │   └── napi                  # ArkTS 与 Native 的接口边界
    │   │   │   │       ├── PlayerNative.cpp/.h # NAPI 注册、回调和业务分发
    │   │   │   │       ├── NativePlayerContext.h # NAPI 环境播放会话持有者
    │   │   │   │       ├── PlayerAsyncSeek.cpp # Promise 异步 Seek 和切轨工作项
    │   │   │   │       ├── PlayerControlParser.cpp, PlayerStartup.cpp
    │   │   │   │       ├── PlayerNapiParser.cpp/.h # 播放和 Seek 参数解析
    │   │   │   │       └── PlayerNapiSerializer.cpp/.h # 播放状态和媒体信息序列化
    │   │   │   ├── transcoder/
    │   │   │   │   ├── core/ # 会话生命周期与协调
    │   │   │   │   │   ├── TranscodeInspection.cpp
    │   │   │   │   │   ├── TranscodeJob.cpp/.h
    │   │   │   │   │   ├── TranscodeInitialization.cpp
    │   │   │   │   │   ├── TranscodeFramePipeline.cpp
    │   │   │   │   │   ├── TranscodeFinalization.cpp
    │   │   │   │   │   ├── TranscodeOperations.cpp
    │   │   │   │   │   └── TranscodeTimeRange.cpp
    │   │   │   │   ├── napi/ # ArkTS接口入口与参数解析
    │   │   │   │   │   └── TranscoderNative.cpp
    │   │   │   │   ├── codec/ # 同步取Buffer与异步回调队列
    │   │   │   │   │   ├── TranscodeCodecCallbacks.cpp/.h
    │   │   │   │   │   └── TranscodeCodecIO.cpp
    │   │   │   │   ├── process/
    │   │   │   │   │   ├── audio/ # 音频解码、PCM转换与AAC编码
    │   │   │   │   │   │   ├── TranscodeAudioPipeline.cpp/.h
    │   │   │   │   │   │   ├── TranscodeLowPassResampler.h
    │   │   │   │   │   │   └── TranscodePcmConverter.h
    │   │   │   │   │   └── video/ # YUV布局、缩放、裁剪与灰度
    │   │   │   │   │       ├── gpu/ # NativeImage/OpenGL处理
    │   │   │   │   │       │   └── TranscodeGpuProcessor.cpp/.h
    │   │   │   │   │       └── TranscodeFrameProcessor.cpp/.h
    │   │   │   │   ├── output/ # 成品MP4元数据校验与抽帧解码
    │   │   │   │   │   ├── TranscodeOutputValidation.cpp
    │   │   │   │   │   └── TranscodeSampleValidator.cpp/.h
    │   │   │   │   └── diagnostics/ # 统计与计时
    │   │   │   │       └── TranscodeDiagnostics.h
    │   │   │   └── recorder/
    │   │   │       ├── core/ # 会话生命周期与协调
    │   │   │       │   ├── Recorder.cpp/.h
    │   │   │       │   ├── RecorderRelease.cpp
    │   │   │       │   ├── RecorderVideoSession.cpp
    │   │   │       │   └── RecorderWorker.h
    │   │   │       ├── napi/ # ArkTS接口入口与参数解析
    │   │   │       │   ├── RecorderNative.cpp/.h
    │   │   │       │   └── RecorderOptionsParser.cpp/.h
    │   │   │       ├── input/
    │   │   │       │   └── video/ # 相机图像接收与编码Buffer输入
    │   │   │       │       ├── RecorderFrameCopy.cpp/.h
    │   │   │       │       ├── RecorderFrameEffects.cpp/.h
    │   │   │       │       ├── RecorderFrameReceiver.cpp/.h
    │   │   │       │       └── RecorderVideoInput.cpp
    │   │   │       ├── output/
    │   │   │       │   ├── audio/ # PCM输入与AAC输出线程
    │   │   │       │   │   └── RecorderAudio.cpp
    │   │   │       │   ├── dump/ # 编码码流保存
    │   │   │       │   │   └── RecorderDumpWriter.h
    │   │   │       │   └── video/ # 主副路视频输出
    │   │   │       │       ├── RecorderSecondaryOutput.cpp
    │   │   │       │       └── RecorderVideoOutput.cpp
    │   │   │       └── diagnostics/ # 统计与计时
    │   │   │           ├── RecorderAudioStats.h
    │   │   │           ├── RecorderDiagnostics.cpp
    │   │   │           ├── RecorderOutputStats.h
    │   │   │           └── RecorderStreamMetrics.h
    │   │   ├── types                         # Native 模块对 ArkTS 暴露的类型
    │   │   │   ├── libplayer                 # 播放模块类型声明
    │   │   │   ├── librecorder               # 录制模块类型声明
    │   │   │   └── libtranscoder             # 转码请求、结果和诊断类型声明
    │   │   └── CMakeLists.txt                # 构建player、recorder和transcoder三个动态库
    │   ├── ets                               # ArkTS UI 和业务逻辑
    │   │   ├── common
    │   │   │   ├── CommonConstants.ets       # 播放、录制和选择器常量
    │   │   │   └── utils
    │   │   │       ├── CameraCheck.ets       # 相机能力查询
    │   │   │       ├── DateTimeUtil.ets      # 时间格式化
    │   │   │       ├── Logger.ets            # 日志工具
    │   │   │       ├── MediaUtils.ets        # 文件选择和媒体文件校验
    │   │   │       └── PermissionUtil.ets    # 相机、麦克风权限处理
    │   │   ├── entryability/EntryAbility.ets # 应用入口 Ability
    │   │   ├── model                         # UI 状态和设置模型
    │   │   │   ├── CameraDataModel.ets       # 相机录制参数模型
    │   │   │   ├── MediaInfoModel.ets        # 解封装媒体信息面板格式化
    │   │   │   ├── PlaybackInfoModel.ets     # 播放信息显示格式化
    │   │   │   ├── PlaybackHistoryModel.ets  # 最近播放和断点续播位置
    │   │   │   ├── PlaybackModeModel.ets     # 队列播放模式计算
    │   │   │   ├── PlaybackRecoveryModel.ets # 单次异常恢复快照
    │   │   │   ├── PlayerSettingsModel.ets   # 播放设置解析和 NAPI 参数构建
    │   │   │   ├── SubtitleStyleModel.ets    # 字幕显示样式状态
    │   │   │   ├── RecorderSettingsModel.ets # 录制设置解析
    │   │   │   ├── TranscodeModel.ets        # 转码请求、队列和页面结果
    │   │   │   └── TranscodeQueueStore.ets   # 带版本的队列和失败策略
    │   │   ├── controller                    # 应用流程和资源归属
    │   │   │   ├── PlaybackFlowController.ets # 起播、停止和续播
    │   │   │   ├── PlaybackStartupController.ets # 播放输入文件和任务租约
    │   │   │   ├── PlaybackSessionController.ets # AVSession 媒体信息和系统控制
    │   │   │   ├── SeekRequestController.ets # 最新目标合并和取消
    │   │   │   ├── RecorderLaunchController.ets # 录制输出初始化和路由交接
    │   │   │   ├── RecordingSessionController.ets # 录制控制和收尾
    │   │   │   └── TranscodeExecutionController.ets # 转码预检、Native执行和成品发布
    │   │   ├── viewmodel
    │   │   │   └── PlaybackViewModel.ets      # 播放状态轮询、进度和 HDR 状态
    │   │   ├── components
    │   │   │   ├── AvDiagnosticsPanel.ets     # 音画和 Seek 诊断显示
    │   │   │   ├── MediaInfoPanel.ets         # 媒体信息滚动面板
    │   │   │   ├── PlaybackProgressPanel.ets  # 播放状态、进度条和 Seek 预览
    │   │   │   └── SubtitleSettingsPanel.ets  # 字幕样式设置面板
    │   │   ├── pages/
    │   │   │   ├── Index.ets                 # 主页标签和界面事件处理
    │   │   │   ├── RecorderPage.ets          # 录制入口和历史
    │   │   │   └── TranscodePage.ets         # 转码设置、队列和结果
    │   │   └── recorder/pages/
    │   │       ├── Recorder.ets             # 相机预览和录制控制
    │   │       └── RecordingResult.ets      # 录制结果
    │   ├── resources                         # 主模块资源
    │   │   ├── base                          # 默认语言和公共资源
    │   │   ├── en_US                         # 美式英文资源
    │   │   └── zh_CN                         # 简体中文资源
    │   └── module.json5                      # 主模块配置
    └── ohosTest/                             # Hypium 自动化测试模块
        ├── ets
        │   ├── test
        │   │   ├── CameraDataModel.test.ets  # 相机参数模型测试
        │   │   ├── CommonConstants.test.ets  # 播放和录制常量测试
        │   │   ├── DateTimeUtil.test.ets     # 时间格式化测试
        │   │   ├── List.test.ets             # 测试套件统一入口
        │   │   ├── MediaUtils.test.ets       # 文件选择和空文件判断测试
        │   │   ├── MediaInfoModel.test.ets   # 媒体信息面板格式化测试
        │   │   ├── PlaybackInfoModel.test.ets # 播放信息格式化测试
        │   │   ├── PlaybackHistoryModel.test.ets # 播放队列和历史记录辅助测试
        │   │   ├── PlaybackPolicy.test.ets    # 模式、恢复和字幕样式测试
        │   │   ├── PlaybackViewModel.test.ets # 播放 ViewModel 初始化和重置测试
        │   │   ├── PlayerSettingsModel.test.ets # 播放设置模型测试
        │   │   ├── SubtitleModel.test.ets       # SRT / WebVTT 字幕解析和时间定位测试
        │   │   ├── SeekRequestController.test.ets # Seek 请求合并和取消测试
        │   │   ├── RecorderSettingsModel.test.ets # 录制设置模型测试
        │   │   └── TestCaseLogger.ets         # 用例名称、起止和断言日志
        │   ├── testability
        │   │   ├── TestAbility.ets           # 测试 Ability
        │   │   └── pages/Index.ets            # 测试页面
        │   └── testrunner
        │       └── OpenHarmonyTestRunner.ts   # Hypium 测试运行器
        ├── resources                         # 测试模块资源
        └── module.json5                      # 测试模块配置
```

转码及会话公共模块可从下列文件继续阅读，表中职责与上方目录树互补：

| 文件入口 | 负责的实现 |
|---|---|
| [PlaybackFlowController.ets](entry/src/main/ets/controller/PlaybackFlowController.ets)和[PlaybackStartupController.ets](entry/src/main/ets/controller/PlaybackStartupController.ets) | 播放顺序、输入文件有效期和完成处理 |
| [RecorderLaunchController.ets](entry/src/main/ets/controller/RecorderLaunchController.ets)和[RecordingSessionController.ets](entry/src/main/ets/controller/RecordingSessionController.ets) | 输出初始化、路由交接、录制控制和收尾 |
| [TranscodePage.ets](entry/src/main/ets/pages/TranscodePage.ets)和[TranscodeModel.ets](entry/src/main/ets/model/TranscodeModel.ets) | 转码界面、请求生成、队列编排和结果展示 |
| [TranscodeExecutionController.ets](entry/src/main/ets/controller/TranscodeExecutionController.ets) | 预检、Native执行、文件关闭、MP4发布和历史保存 |
| [TranscodePreviewController.ets](entry/src/main/ets/controller/TranscodePreviewController.ets)、[TranscodeQueueRunner.ets](entry/src/main/ets/controller/TranscodeQueueRunner.ets)、[TranscodeExportController.ets](entry/src/main/ets/controller/TranscodeExportController.ets) | 原图与处理图生命周期、队列串行推进与失败策略、逐文件导出结果 |
| [TranscodeGpuProcessor.cpp](entry/src/main/cpp/sample/transcoder/process/video/gpu/TranscodeGpuProcessor.cpp)、[EglWindowContext.cpp](entry/src/main/cpp/common/graphics/EglWindowContext.cpp) | 独立于播放器的 NativeImage/OpenGL 处理，工作线程持有图形资源并提交编码窗口 |
| [RecorderSegmentController.ets](entry/src/main/ets/controller/RecorderSegmentController.ets)、[RecorderOutputController.ets](entry/src/main/ets/controller/RecorderOutputController.ets)、[RecorderSettingsController.ets](entry/src/main/ets/controller/RecorderSettingsController.ets) | 切段条件与结果汇总、输出资产和 fd 初始化、从 Index 拆出的设置选择 |
| [TranscodeQualityModel.ets](entry/src/main/ets/model/TranscodeQualityModel.ets)和[TranscodeQueueModel.ets](entry/src/main/ets/model/TranscodeQueueModel.ets) | 质量快照、队列状态和恢复校验 |
| [TranscodeQueueStore.ets](entry/src/main/ets/model/TranscodeQueueStore.ets) | 队列快照持久化和旧格式读取 |
| [TranscodeSourcePicker.ets](entry/src/main/ets/model/TranscodeSourcePicker.ets)、[TranscodeFilesModel.ets](entry/src/main/ets/model/TranscodeFilesModel.ets) | 源选择、导出、历史与私有文件管理 |
| [MediaTaskCoordinator.ets](entry/src/main/ets/model/MediaTaskCoordinator.ets)、[MediaFileActivity.ets](entry/src/main/ets/model/MediaFileActivity.ets) | 任务租约和启动、清理兼容入口 |
| [MediaStateFiles.ets](entry/src/main/ets/model/MediaStateFiles.ets)、[MediaSessionStore.ets](entry/src/main/ets/model/MediaSessionStore.ets)、[MediaRecoveryFiles.ets](entry/src/main/ets/model/MediaRecoveryFiles.ets) | 状态文件顺序写入、会话登记和残留文件清理 |
| [MediaSessionReport.ets](entry/src/main/ets/model/MediaSessionReport.ets)、[MediaPerformanceBaseline.ets](entry/src/main/ets/model/MediaPerformanceBaseline.ets)、[CodecCapabilityMatrix.ets](entry/src/main/ets/model/CodecCapabilityMatrix.ets) | 错误分类、分享过滤、基线比较和能力快照 |

### 具体实现

<a id="architecture"></a>

#### 代码架构

工程按播放、录制、转码组织三条业务链。三条链在 ArkTS 侧共用任务协调与存储规则，由各自的 Native 库管理编解码与线程。应用的 `EntryAbility` 加载 `Index.ets`，由 `MainTabsPage` 组织播放、媒体库、录制、转码和设备页。录制启动准备完成后进入相机预览页。点击“停止”且获得结果时进入录制结果页。[EntryAbility.ets](entry/src/main/ets/entryability/EntryAbility.ets) · [页面路由](entry/src/main/resources/base/profile/main_pages.json)

| 层次 | 负责什么 | 源码入口 |
|---|---|---|
| ArkTS 页面与组件 | 接收用户操作、传递 URI 和参数、展示进度与结果。播放窗口的 XComponent 控制器由 `Index.ets` 持有。 | [Index.ets](entry/src/main/ets/pages/Index.ets) · [MainTabsPage.ets](entry/src/main/ets/pages/MainTabsPage.ets) |
| ArkTS 流程控制 | 播放处理起播、停止、换源和续播。录制处理授权后的准备、路由交接和收尾。转码处理预检、执行、进度和成品发布。 | [播放流程](entry/src/main/ets/controller/PlaybackFlowController.ets) · [录制启动](entry/src/main/ets/controller/RecorderLaunchController.ets) · [录制会话](entry/src/main/ets/controller/RecordingSessionController.ets) · [转码执行](entry/src/main/ets/controller/TranscodeExecutionController.ets) |
| ArkTS 数据与存储 | 模型维护设置、历史和队列。任务协调器通过租约统一处理播放、录制、转码和清理之间的互斥。会话记录、队列快照与中断恢复保存在应用私有目录。 | [任务协调](entry/src/main/ets/model/MediaTaskCoordinator.ets) · [状态文件](entry/src/main/ets/model/MediaStateFiles.ets) · [会话记录](entry/src/main/ets/model/MediaSessionStore.ets) · [转码队列存储](entry/src/main/ets/model/TranscodeQueueStore.ets) |
| NAPI 接口与构建 | 三个共享库的声明提供请求、状态和结果类型。C++ 入口校验参数、分派 Native 操作并把结果转换回 ArkTS。 | [libplayer](entry/src/main/cpp/types/libplayer/index.d.ts) · [librecorder](entry/src/main/cpp/types/librecorder/index.d.ts) · [libtranscoder](entry/src/main/cpp/types/libtranscoder/index.d.ts) · [CMakeLists.txt](entry/src/main/cpp/CMakeLists.txt) · [PlayerNative.cpp](entry/src/main/cpp/sample/player/napi/PlayerNative.cpp) · [RecorderNative.cpp](entry/src/main/cpp/sample/recorder/napi/RecorderNative.cpp) · [TranscoderNative.cpp](entry/src/main/cpp/sample/transcoder/napi/TranscoderNative.cpp) |
| C++ 核心与系统能力 | `Player` 管理播放会话、音画同步、解码与送显。`Recorder` 管理相机输入、音视频编码与封装。`TranscodeJob` 管理转码或原码流转封装。三个模块分别调用系统的 AVCodec、OHAudio 和图形等接口。 | [PlayerLifecycle.cpp](entry/src/main/cpp/sample/player/core/PlayerLifecycle.cpp) · [Recorder.cpp](entry/src/main/cpp/sample/recorder/core/Recorder.cpp) · [TranscodeJob.cpp](entry/src/main/cpp/sample/transcoder/core/TranscodeJob.cpp) |

播放启动控制器持有打开的输入文件，Native 借用文件描述符，完成回调确认释放后再关闭。录制启动控制器先准备输出，路由成功后把资源交给录制会话，录制会话在 Native 停止完成后关闭原始描述符。转码执行控制器持有原始文件对象，Native 工作项使用各自复制的描述符。完成编码并校验输出后，ArkTS 确认原始文件关闭，再把 `.mp4.pending` 改名为正式成品。[播放生命周期](#player-lifecycle) · [录制控制器交接](#recorder-controller-ownership) · [转码调用链](#transcode-call-flow)

取消请求和资源释放是两个时点。ArkTS 用任务身份和请求代次约束迟到结果，Native 负责工作线程、codec Buffer 和图形资源的释放顺序。发生关闭结果不明时保留文件相关的任务门控，避免新任务复用尚未确认释放的资源。播放和录制的 Native 诊断通过 `cleanupProgress` 返回停止阶段、耗时和收尾状态。[会话协调与恢复](#task-recovery) · [Buffer 所有权](#buffer-ownership)

跳转或切换音轨时，如果音频渲染器释放失败，播放进入收尾，再次释放同一渲染器。报告保留 SDK 原始错误码。若新音轨启动与回滚都失败，报告分别记录启动错误和回滚时的释放错误。最终释放失败时，播放器进入 `CLEANUP_PENDING`，把已停用的回调上下文保留到进程退出。完成回调保留本段播放结果，并通过 `rendererReleasePending` 报告释放状态。应用继续持有媒体任务租约，停止自动续播，并提示用户重启。

音频解码器销毁失败时也结束切轨或跳转，并保留 SDK 原始错误码。销毁调用消耗解码器句柄，播放收尾清理旧回调上下文。

AVSession 销毁失败时，应用确认旧会话销毁后才创建新会话。如果立即重试后仍有服务异常，当前素材最多再重试两轮，每轮等待 500 毫秒。新会话激活后同步最新播放状态。停止播放或切换素材时取消旧素材的延迟重试。

录制结束时如果无法确认 Native 录制器已释放，页面会提示重启应用后再执行媒体任务。输出描述符和本次录制的任务占用会保留。

#### 主要处理链路

| 场景 | UI入口 | Native入口 | 主要能力模块 | 数据去向 |
|------|--------|------------|--------------|----------|
| 播放 | `entry/src/main/ets/pages/Index.ets` 中的播放按钮和 `XComponent` | `PlayerNative.cpp`、`Player.cpp` | `Demuxer`、`VideoDecoder`、`AudioDecoder`、`AudioOutputPump`、`BufferRenderer`、`PluginRender` | 视频送到 XComponent 对应的 NativeWindow，音频送到 AudioRenderer |
| 录制 | `Index.ets` 中的录制按钮、`recorder/pages/Recorder.ets` 中的预览页 | `recorder/napi/RecorderNative.cpp`、`recorder/core/Recorder.cpp` | `VideoEncoder`、`AudioCapturer`、`AudioEncoder`、`Muxer` | 相机视频流和麦克风音频流封装成 mp4/flv 文件 |
| 转码与转封装 | `TranscodePage.ets`、`TranscodeModel.ets` | `TranscoderNative.cpp`、`TranscodeJob.cpp`、`TranscodeOperations.cpp` | `OH_AVDemuxer`、视频 decoder/encoder、`TranscodeFrames`、`TranscodeAudioPipeline`、`OH_AVMuxer` | 先生成应用沙箱内的 MP4，再按用户选择导出到图库或文件管理器 |
| 图形显示 | 播放窗口或相机预览 | `PluginManager`、`PluginRender`、播放侧的 `VideoSink` | `SurfaceVideoSink`、`BufferVideoSink`、`OpenGLVideoSink`、`VulkanVideoSink` | 播放将解码画面送到 XComponent 窗口。CameraKit 提供录制预览。 |
| 解封装 | 播放前打开媒体文件后进入 Native | `Demuxer.cpp` | `OH_AVSource`、`OH_AVDemuxer` | 读取音视频 track 信息并向解码器输入压缩帧 |
| 封装 | 录制前创建媒体库输出文件后进入 Native | `Muxer.cpp` | `OH_AVMuxer` | 写入音视频编码后数据并生成目标媒体文件 |

阅读 Native 部分时，最常遇到的对象如下：

- `SampleInfo`：Native 媒体任务参数的组合对象，定义在 `sample_config.h`。它按职责组合 `MediaSourceInfo`、`VideoSampleInfo`、`AudioSampleInfo`、`CodecOptions`、`OutputOptions` 和 `PlaybackCallbackInfo`，分别保存输入源、视频、音频、编解码运行选项、输出选项和播放回调。
- `CodecUserData`：定义在 `codec_user_data.h`，是 codec 回调和工作线程之间共享的运行时上下文，包含输入/输出 Buffer 队列、音频播放/采集缓存、首帧标记、宽高步长等状态。播放侧由 `Player` 使用 `unique_ptr` 独占，传给 C 接口时仅临时使用 `.get()`。
- `CodecBufferInfo` / `CodecBufferQueue`：定义在 `codec_buffer.h`，分别封装 codec buffer 信息和线程安全队列，便于在解封装、编解码、送显、封装之间传递数据。`sample_info.h` 保留为兼容聚合入口，让原有调用方无需改变包含方式。
- `SampleCallback`：异步模式下 codec 的统一回调入口，负责接收 `OnNeedInputBuffer` / `OnNewOutputBuffer` 并放入 `CodecUserData` 的队列。
- `AudioOutputPump` 处理异步输出队列和同步查询。它在归还 Buffer 前将 PCM 复制到 `renderQueue`，再把实际入队的字节数和时间戳交给 `Player` 更新音频时钟。

`CodecBufferInfo` 保存 codec 借出的 `OH_AVBuffer*`、交还所需 index 和属性快照，不拥有 SDK Buffer，也不缓存像素地址。队列只传递描述对象；输入提交后停止访问，输出处理完后按所属 codec 交还。各模式的交接时点、线程和图形资源寿命见[所有权与释放顺序](#buffer-ownership)。

播放PCM使用`PcmQueue`字节环形缓冲区。解码工作线程在持有`outputMutex`时写入，AudioRenderer回调一次读取当前可用数据，缺少的部分填静音。队列初始容量为64KiB，数据生产侧按需扩容，音频回调不分配内存。`tests/native/PcmQueueBenchmark.cpp`将该实现与旧有`std::queue`逐字节操作对比；Host基准只测队列操作，不代表设备codec、AudioRenderer或GPU性能。

转码任务使用`NativeHandle`独占持有Native SDK句柄。调用方通过`Close()`检查销毁结果，提前返回时析构函数兜底释放。`TranscodeJob`还把带版本号的唤醒信号共享给codec回调和GPU处理，让工作线程在有新任务或状态变化时及时醒来。

#### 播放、录制和转码的处理顺序

后续章节按模块展开接口细节。先从一次操作的过程看起：页面负责准备参数和显示结果，Native 负责创建媒体对象、调度线程并回收资源。出现失败时，页面恢复可操作状态，Native 不保留半初始化的 codec 或线程。

| 功能 | 触发与输入 | 核心处理 | 完成、失败和状态边界 |
|---|---|---|---|
| 打开媒体 | 用户从文件管理器或图库确认文件 | `PlaybackStartupController` 打开文件、检查大小并将 `PlayOptions` 传给 `playAsync`。NAPI 校验参数后把 `Player::Init()` 和 `Player::Start()` 交给工作线程。 | 取消时关闭选择器，空文件会提示用户。初始化失败时清理已取得的资源。 |
| 转码或原码流转封装 | 转码页选择源文件和参数，或执行队列项 | `TranscodeModel` → `TranscodeExecutionController` → `transcoder.start()` → `TranscodeJob::Run()`，按模式处理解码/编码或直接复制压缩样本 | 收齐输出并完成 MP4 校验后才将 `.mp4.pending` 改名；取消等待 Native 清理，完整顺序见[转码调用链](#transcode-call-flow) |
| 解封装与媒体信息 | Native 收到 fd、offset、size | `OH_AVSource` 读取源格式，`OH_AVDemuxer` 枚举轨道；常用字段写入结构化快照，原始 Format 文本复制后保存 | 信息面板读取冻结快照，不会在播放中重复读文件；没有可播放视频或音频轨时初始化失败，页面恢复操作按钮 |
| 视频解码 | 选定视频轨和播放设置 | 根据自动/硬件/软件策略创建解码器，写入经过能力校验的格式字段，按 Sync/Async 路径持续推送压缩帧和取回输出帧 | 自动模式在创建、能力或配置失败时仅尝试一次软件回退；显式硬解失败直接反馈，避免用户以为正在使用硬解 |
| 视频送显 | 解码器产生一帧输出 Buffer | `AvSyncController` 先给出等待、立即显示或丢帧决策；`VideoSink` 通过 Surface 直送、Buffer 拷贝、OpenGL 或 Vulkan 送显 | 普通帧在送显、丢弃或送显失败后完成 Buffer 交还。带图像的 EOS 先走送显流程。空 EOS 和工作线程退出时留存的 Buffer 由随后的销毁或 Seek Flush 回收。Surface 销毁后清空借用的窗口引用 |
| HDR Vivid 与 Dump | BufferMode 取得输出帧 | `HdrMetadataHelper` 检查动态元数据并透传色彩/HDR 信息；若开启 Dump，按有效行和像素格式写文件，再送显 | 元数据透传属于增强能力，单帧不支持只降级为普通像素显示；Dump 关闭时不创建文件，Dump 或送显均不会延长 codec Buffer 的持有期 |
| 音频与音轨 | 解封装发现音频轨，或用户切换轨道 | AudioDecoder 输出 PCM，`AudioOutputPump` 写入受锁保护的队列，AudioRenderer 回调取数据；切轨前用临时解码器完成 Create + Configure 预检 | 预检失败不拆除旧解码器、Renderer 或时钟，当前声音和 Seek 继续可用；音视频文件的音频初始化失败时降级为纯视频，纯音频文件则明确失败；切换成功后只重建音频链路，视频位置与播放任务不从头开始 |
| 字幕 | 用户选择外部 `.srt` / `.vtt` 文件或调整样式 | UI 解析 Cue 的起止时间和多行文本，轮询播放位置后按字幕偏移查找命中项；样式模型单独保存显示开关、字号、颜色、背景和上下位置 | 文件读取、格式或时间轴无效只提示，不改变 Native 播放；媒体切换、停止或无 Cue 时清空文本，防止旧字幕残留 |
| 倍速、智能流畅和同步 | 长按窗口或选择 X1/X2/X3 | 页面下发目标倍速；支持时解码器在 X2/X3 使用 ADAPTIVE 保帧；`PlaybackClock` 用 AudioRenderer 时间戳建立音频主时钟 | 保帧策略不改写 PTS，也不等同于音频倍速；带音频时视频等待/丢帧以音频实际进度为准，纯视频改用视频送显 PTS 维护进度 |
| 暂停、单帧和 Seek | 暂停、快进/退、拖动进度条或逐帧按钮 | 页面把 Native Seek 放入异步工作项；一个执行中的请求之外只保留最新目标；Native 通常 Flush 并复用视频 Decoder，只重建音频链路 | 目标前的视频帧只归还、不送显；音频丢弃或裁剪到目标采样帧；失败统一进入释放路径，暂停下的单帧只放行目标帧 |
| 队列、断点、恢复和 A-B 循环 | 多文件选择、再次打开历史文件或设置 A/B 点 | 队列在自然 EOS 后按顺序、单曲循环、列表循环或随机模式计算下一项；偏好设置异步保存位置；A-B 到达 B 时复用精确 Seek | 主动停止和错误不自动接播；运行期错误仅在已经有输出和有效位置快照时恢复一次，失败输入不会反复重试 |
| 显示模式、PiP 和控件隐藏 | 用户切换全屏/比例/画中画，或长时间无操作 | UI 控制窗口布局、方向和控件可见性；PiP 使用同一个 XComponent 控制器，并把系统动作转发给播放器 | 显示模式不改写解码图像和时间戳；PiP 不支持或创建失败只提示，原页面保持正常播放；任何触摸或控件操作均会重置隐藏计时 |
| 系统媒体控制 | 锁屏、通知栏或耳机媒体按键 | `PlaybackSessionController` 将 Native 状态镜像到 `AVSession`，并把系统命令转发给页面控制入口 | 会话服务异常只记录日志，不中断本地播放；停止或页面退出时停用并销毁会话 |
| 诊断、状态机和释放 | 周期查询、自然结束、停止或错误 | Native 原子计数提供只读快照；页面记录一次异常恢复的原因、次数和结果；状态机约束转换；`ReleaseWorker` 按固定顺序停止 worker、释放 renderer/codec 和通知 UI | 诊断不参与调度；重复 Stop 可安全返回；初始化失败、主动停止和离开页面不会被记录为异常恢复；完成回调在 Player 锁外触发，避免 UI 回调反向调用播放器造成死锁 |
| 相机录制和封装 | 用户确认录制配置、获取权限并进入录制页 | UI 创建媒体库 fd；相机预览流和编码 Surface 分流，视频/音频编码输出在 Muxer 中串行写入 | 配置先经相机和 codec 能力检查；停止时先结束输入，再等待双路 EOS、停止封装并关闭 fd |

**播放起播。** 文件选定后，`PlaybackStartupController` 打开 URI 并传入 fd、offset 和 size。图库和文件管理器的内容因此共用同一条 Native 输入路径。`PlayerNapiParser` 校验字段的类型和范围，再填充按职责拆分的 `SampleInfo`。控制器调用 `playAsync`，由 `PlayerNative` 把 `Player::Init()` 和 `Player::Start()` 放入 NAPI 工作线程。`Init()` 只允许从 `IDLE` 进入：先建立 Source/Demuxer 和媒体快照，选择有效轨道，再创建视频/音频解码器、AudioRenderer 和输出策略。成功后进入 `READY`；任一步失败都走同一条释放路径，并将原因返回 ArkTS，下一轮播放不会复用残缺对象。

初始化只负责准备资源，不会在 `Init()` 里提前读完整个文件。`Start()` 会先让 Demuxer 回到 0 位置，再按实际存在的轨道启动 Decoder 和输入/输出线程；有音频时，AudioRenderer 在音频流水线启动后才开始消费 PCM，全部启动步骤成功后状态才变成 `PLAYING`。没有视频轨时不会创建视频 Decoder、视频线程或视频送显资源；没有音频轨时也不会创建 AudioRenderer。任一侧启动失败，已经启动的另一侧会被停止，并交给和 Stop 相同的释放路径。`playAsync()`返回启动是否成功，完成回调会在资源释放后另行到达；当`completionOwned`为`true`时，输入fd要保留到该回调执行。

每个 NAPI 环境的`NativePlayerSession`会串行化起播、Seek和切轨操作。操作进行中收到 Stop 时，会先记下停止请求，待当前操作到达安全边界后再调用`Player::Stop()`。`stop()`返回只表示请求已受理；完成回调才表示播放资源已经收尾。

起播最初几帧的音频硬件时间戳可能还是 0 或尚未稳定。此时视频暂时按名义帧间隔推进，等 AudioRenderer 提供有效的时间戳和已消费帧数后，才切换到音频主时钟。纯视频没有音频主时钟，进度直接使用成功送显帧的 PTS。解码输出计数与播放位置分开统计：音频进度以Renderer实际消费的数据为准。

```text
选择文件 -> fd 与 PlayOptions -> playAsync -> NAPI 工作线程
                                      -> Init / 解封装 / 能力校验 -> READY
                                      -> Start / Decoder 与 Worker -> PLAYING
起播、Seek或切轨期间收到 Stop -> 记录请求 -> Player::Stop()
PLAYING -> EOS、Stop或错误 -> ReleaseWorker -> 完成回调 -> IDLE
```

**解码与队列。** Async 模式中，系统回调只负责把 buffer 索引和地址写入线程安全队列，避免在 codec 回调线程执行文件 I/O、睡眠或图形调用；Sync 模式由 worker 主动查询 buffer。两种模式最终都会走同一组输入、输出和释放函数。输入 worker 从 Demuxer 读取一个压缩样本，保留它的 PTS、flags 和 EOS 标志后推给 codec；输入侧 EOS 只表示不会再有压缩样本，codec 仍可能把内部缓存的帧继续输出，因此必须等输出 worker 也收到 EOS 后才能把对应轨道标记为完成。输出 worker 取得解码结果后先识别 EOS、Seek 预滚或普通帧，再进行音画同步与送显。队列结束、错误、Stop 和 Surface 销毁都会唤醒等待者，防止线程永久等待一个不可能到来的 Buffer。

**图形与Buffer所有权。** SurfaceMode下，应用通过Render把解码输出交给Surface，或通过Free归还索引。BufferMode下，输出线程借用decoder Buffer直至归还索引。异步模式从回调队列取出索引和Buffer，同步模式主动查询解码器。`BufferRenderer`向NativeWindow申请单独的目标Buffer，等待fence、映射、逐行拷贝、解除映射、设置期望显示时间，再通过flush把目标Buffer交给图形系统。随后输出线程向解码器归还源索引。正常送显、同步丢帧、Seek预滚和布局或送显失败的普通输出索引都归还一次。EOS携带的图像走同一送显及归还流程。空EOS及输出线程停止时仍借用的Buffer由codec Destroy或Seek时的Flush回收。

**音频主时钟。** PCM 被写入 `renderQueue` 并不代表已经播放。只有 AudioRenderer 的写回调实际从队列取走的完整采样帧才会累计到 `audioFramesWritten`。播放器同时读取 AudioRenderer 的时间戳、硬件已消费帧数和单调时钟锚点，估算真实播放位置；当时间戳刚启动、路由切换或 Flush 后尚不可靠时，临时退回名义视频间隔，避免用无效值大量丢帧。视频 PTS 相对音频落后过多会被丢弃，提前则等待到接近显示时刻；所有墙上等待时间都按目标倍速换算，避免 X2/X3 把媒体时间误当作真实时间。

**控制操作。** 滑动条拖动期间，UI 显示独立的预览时间与缩略图，轮询到的真实位置不会覆盖手势；松手才提交一次 Native Seek。缩略图通过单独的文件描述符读取，取帧独立于播放解码器和解封装游标。快进、快退、重播、上一帧和下一帧共用精确Seek入口。字幕、A-B、诊断、播放队列和断点记录都使用实际播放位置。

##### 从界面到 Native 的入口

下面列出阅读代码时最常遇到的入口。除了日志，还可通过“媒体信息”“性能诊断”、播放位置、按钮状态和提示确认当前链路是否按预期运行。

播放和录制入口按下面各项展开；转码的 `TranscodeRequest`、异步工作项和文件收尾见[函数级调用链](#transcode-call-flow)，不经过播放 `SampleInfo` 或实时送显 worker。

1. **设置的事务式应用。** `Index.ets` 打开播放或录制设置时不会直接修改运行中模型，而是复制临时值给底部面板。Picker、Switch 和 Slider 只改临时值；点击“应用”时 `PlayerSettingsModel` 或 `RecorderSettingsModel` 一次性解析和校验，成功后才写回页面状态。这样取消设置、打开面板后切换媒体，或某一组合参数不合法时，不会把半组配置传到 Native。已经开始播放的音量调用 `setVolume` 立即生效；会改变 codec/AudioRenderer 创建方式的选项在下一次播放时生效。

2. **媒体快照的构建和展示。** `Demuxer::Create()` 先读取 Source Format，再逐个读取 Track Format。结构化字段会填入 `MediaSourceInfo`、`VideoSampleInfo` 和每条音轨快照；原始 `OH_AVFormat_DumpInfo()` 结果立即复制为字符串，不能持有 SDK 返回的临时地址。`PlayerNapiSerializer` 将冻结结果转换为 `MediaInfo`，`MediaInfoModel` 负责把它分成媒体源、视频、音频、解码与输出分区。因而点击“信息”不会与解封装 worker 竞争，也不会在250 ms的实时轮询中重复传输原始Format文本。

3. **轨道选择和输入推进。** 默认选中的有效视频轨和音频轨记录为容器 track id。视频、音频输入 worker 分别调用 `OH_AVDemuxer_ReadSampleBuffer()`，不能用同一个 track id 交替读取。每个样本的 `pts`、`size`、`offset` 和 `flags` 原样随输入 Buffer 进入对应 decoder；EOS 也作为普通输入 Buffer 的 flag 推入，使输出线程可在 codec 清空内部缓存后再结束。多音轨切换先读取候选轨格式并预检，成功后才切换 Demuxer 的音频选择集，失败时不改变旧选择集。

4. **解码器创建和软件回退。** 自动选择先使用系统推荐 decoder，并用它自己的能力对象校验宽高、帧率和像素格式。创建失败、查询不到能力或 `Configure` 失败时，`Player` 才销毁这次失败实例，按 SOFTWARE 类别重新查询、创建和校验一次。回退结果会写入播放信息和媒体信息；它不是每帧重试，也不会覆盖用户明确选择的硬件/软件策略。低时延、按解码顺序输出、停止黑帧等可选 Key 在其适用模式和能力前提满足时才写入 Format，避免将某机型不支持的增强项变成全局播放失败。

5. **Sync/Async 的统一输出。** Async 回调由 `SampleCallback` 把 `CodecBufferInfo` 放进 `inputBufferQueue` 或 `outputBufferQueue`；Sync worker 以可中断的超时主动查询。`VideoPipeline`、`AudioPipeline` 只封装线程创建、启动回滚和 join，不改变两种 codec 模式的处理策略。无论来源如何，视频帧都会进入 `ProcessVideoWithAudio()` 或 `ProcessVideoWithoutAudio()`，音频帧都会经 `AudioOutputPump`；普通帧、Seek预滚和送显错误共用普通输出Buffer归还路径。同步和异步视频输出循环分别判断EOS。带图像的EOS先处理尾帧，再结束线程。空EOS及视频线程停止时仍持有的Buffer由后续codec Destroy或Seek时的Flush回收。音频保留原有输出Buffer归还逻辑。

6. **SurfaceMode、BufferMode 和画面变换。** SurfaceMode 在准备 decoder 前取得 `PluginManager` 中当前 XComponent window 并调用 `OH_VideoDecoder_SetSurface()`；输出帧使用 render/free 接口完成交接。BufferMode 故意不设置这个 Surface，`BufferVideoSink` 才能读取 `OH_AVBuffer` 的图像内容并委托 `BufferRenderer` 拷贝到 XComponent window。旋转与镜像不会重新编码或修改 Dump 文件，而是通过当前 window 的 `SET_TRANSFORM` hint 改变合成方式。模式切换只能在下一次播放前应用，避免在运行中改变 decoder 输出所有权。

7. **HDR、色彩和诊断的计数范围。** `HdrMetadataHelper` 只有在实际输出 Buffer 同时表明 HDR Vivid 类型且携带非空动态元数据时，才确认本次 HDR Vivid；容器 Format 的声明仅显示为媒体信息，不单独触发水印。BufferMode 直接检查解码输出，SurfaceMode 在送显后尽力检查 XComponent 最近一次 flush 的 Buffer；读取失败不会误触发水印。确认后，BufferMode 将可读到的 ColorSpace、静态/动态元数据设置给目标 NativeBuffer；不能设置的元数据只降级，不影响像素 flush。BufferMode 的“送显次数、平均耗时和失败数”只覆盖 `VideoSink::Present()` 的实际拷贝送显，丢帧和 Seek 前滚帧不计入；Stop 或新任务会把原子计数清零。

8. **音频队列、静音和切轨。** 音频线程在写入`renderQueue`前检查解码输出的偏移、长度和容量。写入、`OnRenderWriteData()`读取和水位等待共用`CodecUserData::outputMutex`。AudioRenderer请求的数据不足时用静音补齐，补齐部分不计入媒体播放采样数。静音只改变renderer音量，输入和时钟继续运行。音频初始化失败时，如果视频轨可用，就继续播放视频。纯音频文件会报告初始化失败。切轨后，播放器丢弃当前位置之前的PCM，并用首批可播放样本建立新时钟。

9. **倍速、智能流畅与温控。** `setPlaybackSpeed()` 向音频输出和视频调度同时更新目标倍速。若本次 decoder 实际支持智能流畅，X2/X3 下发 ADAPTIVE 及速度 Key；普通 X1 回到 FULL。温控回调只在需要降载时使用 UNIFORM 与保帧比例，恢复后还原用户请求的速度策略。应用不会把“实际保留下来的帧数”当成音频速度，也不会为 240 fps 输入人为改写 PTS；渲染服务自己的刷新率限制仍由 `renderAtTime` 处理。

10. **Seek、缩略图、单帧和 A-B。** Native Seek 从目标之前的同步帧开始，保证可解出目标帧所依赖的参考帧。它会停止并 Join 工作线程、等待 sink 送显完成、清理队列并 Flush 可复用的视频 Decoder；音频 Decoder 和 AudioRenderer 会重新创建。目标前的视频只归还、不送显，音频只丢弃或裁剪，不写 Dump。带旋转信息的 10-bit HEVC 前向 Seek 遇到不完整的前序同步索引时会改用后一个同步帧，确保从可解码位置恢复。预览控制器按视频尺寸和旋转角度设置缩略图大小，松手或切换媒体后会释放迟到的图片。上一帧/下一帧利用帧率推导目标并保持暂停态，A-B 到 B 时调用同一接口回到 A，因此诊断、字幕和进度显示不会出现两套位置。

11. **队列、历史、全屏、PiP 与自动隐藏。** `PlaybackHistoryModel` 以 URI 为键保存最近位置、时长和更新时间，并限制写入频率；再次播放时只有初始化成功后才恢复位置。全屏改变窗口布局和方向，但控制按钮仍复用同一套事件；PiP 的播放、暂停、快进和快退回调也映射到这些事件。播放窗口的单击手势仅在 `PLAYING` 和 `PAUSED` 间切换，不与长按倍速同时触发。控件自动隐藏只改变 ArkUI 可见性，不停止 Native worker；单击或长按 XComponent、拖动进度条和点击任意控制都会重新显示并重置 5 秒计时。

12. **状态机和释放顺序。** `PlayerStateMachine` 拒绝不合法的重复 Start、错误状态下 Seek 等调用；`Player` 用当前状态决定按钮查询的真实结果。`ReleaseWorker` 会先置停止标志并通知所有条件变量，随后 join 视频/音频 worker，标记 `CodecUserData` 已销毁，再释放 AudioRenderer、builder、decoder、BufferRenderer 与 Dump 文件。完成回调在锁外投递到 ArkTS，因此完成后立即选择下一文件、刷新 UI 或销毁页面也不会与 Native 释放锁互相等待。

#### 编解码能力查询与配置反馈

编解码器在写入 `OH_AVFormat` 前，会先通过 `OH_AVCodec_GetCapability()` 查询系统推荐 codec 的能力；视频用户选择硬件或软件解码时，改用 `OH_AVCodec_GetCapabilityByCategory()` 查询对应类别。`CodecCapability`（`entry/src/main/cpp/capabilities/codec_capability.cpp`）统一检查：

- 视频宽高是否支持，以及宽高与整数帧率的组合是否支持；
- 视频像素格式是否出现在 `OH_AVCapability_GetVideoSupportedPixelFormats()` 返回列表中；
- 视频编码的码率模式、码率范围和 Profile；
- 音频采样率列表和声道数范围。

查询结果由实际创建的 codec 类型决定，不会把编码器能力错误用于解码器。能力对象由系统管理，sample 不释放该指针。查询失败或参数不支持时，配置流程会在创建格式对象前返回错误，并在 HiLog 中打印 MIME、方向、类别和具体参数；UI 收到录制初始化失败结果后提示“当前录制配置不受设备支持”。旋转角度、同步模式、HDR Vivid 元数据、Codec Config 等没有通用 Capability 查询接口，由对应的`Configure`返回值判定，并记录错误码。

#### 可选 CodecBase Key 与设置映射

播放设置提供 `OH_MD_KEY_VIDEO_DECODER_BLANK_FRAME_ON_SHUTDOWN`，可决定 SurfaceMode 停止或销毁时保留最后一帧还是输出黑帧；`OH_MD_KEY_ENABLE_SYNC_MODE` 由同步/异步选项控制。智能流畅的保帧模式、目标倍速和温控保留比例属于运行时策略，不放进静态设置。

高级选项包括低时延解码、按解码顺序输出和 HDR Vivid 转 BT.709。前两项会先通过 `OH_AVCapability_IsFeatureSupported()` 查询；设备或 codec 不支持时，页面会拒绝该配置并记录原因。第三项只在 HDR Vivid 媒体使用 decoder Surface 时下发 `OH_MD_KEY_VIDEO_DECODER_OUTPUT_COLOR_SPACE=OH_COLORSPACE_BT709_LIMIT`。OpenGL 的 NativeImage 直连路径和 Vulkan 的 NativeImage/外部内存路径没有通用的 HDR Vivid 转 BT.709 能力约定，页面会禁用该选项，而不是依赖应用层处理 4K HDR 色调映射。解码请求格式与实际输出格式分别保存：跳转重建时仍使用原请求格式；送显和 Dump 使用解码器返回的输出格式。

Native 构建默认开启以下可选能力。

- `AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY`：仅作用于 `player`，编译智能流畅解码的帧保留模式、倍速参数和温控参数下发能力。支持该能力的视频在 X1 时使用 FULL；切换到 X2/X3 时，无论是否包含音频轨，都下发 ADAPTIVE 和目标倍速；恢复 X1 时切回 FULL。
- `AVCODEC_SAMPLE_ENABLE_TEMPORAL_LAYER_ID`：仅作用于 `recorder`，从视频编码输出 Buffer 的参数中读取时域层级 ID。

如需使用不包含相应接口的旧版 Native SDK 构建，可在 CMake 参数中分别设置 `-DAVCODEC_SAMPLE_ENABLE_SMART_FLUENCY=OFF` 或 `-DAVCODEC_SAMPLE_ENABLE_TEMPORAL_LAYER_ID=OFF`。

播放器直接调用`OH_VideoDecoder_RegisterReclaimCallback`，同步和异步解码器都在`Prepare`前注册。构建要求 Native SDK 具备26.1.0引入的接口声明，系统解码库也需要导出该接口。

同步和异步解码器都在 `Prepare` 前注册。回调标记当前实例和播放失败状态，停止继续送流，并唤醒等待解码 Buffer 的线程。收尾线程在被唤醒或 100 毫秒等待到期后检查失败状态，等在途解码操作退出后直接调用 `OH_VideoDecoder_Destroy`。原实例的 Buffer 随实例回收。重试时创建新实例，重新配置和注册。SDK 返回的错误码按各接口原有的失败路径处理，包括 `AV_ERR_RECLAIM`（13）。回调触发收尾时，可在播放报告中查看 `video.decoder.reclaim`。

<a id="playback-entry"></a>

#### 播放入口与结构化配置

ArkUI 在 [main_pages.json](entry/src/main/resources/base/profile/main_pages.json) 中声明首页、录制预览页和录制结果页。

ArkUI 组件、状态和页面构建方式可参考当前 SDK 随附的 ArkUI 开发指南。

```json
{
  "src": [
    "pages/Index",
    "recorder/pages/Recorder",
    "recorder/pages/RecordingResult"
  ]
}
```

主页面 `Index.ets` 同时承载播放和录制入口：

- 播放区域使用 `XComponent({ id: 'player', type: XComponentType.SURFACE, libraryname: 'player' })`。`libraryname: 'player'` 会加载 `libplayer.so`，Native 侧在模块初始化时通过 `PluginManager::Export()` 取得 XComponent 对象并注册 Surface 回调。
- 播放设置使用可滚动的 ArkUI `bindSheet` 底部面板。解码器类型、送显模式和同步模式各占一行，点击后打开单列 Picker；保存解码帧使用独立开关。界面使用“自动选择”“硬件解码”“软件解码”“Surface模式直接送显”等名称，应用时仍按选项索引映射为 Native 层原始配置值，接口协议不变。
- 页面打开面板时从 `PlayerSettingsModel` 复制临时配置，修改不会影响当前播放。“应用”才会将整组配置写回模型；“取消”放弃修改，“恢复默认”只重置面板内的临时值。`PlayerSettingsModel` 负责校验文本并构造结构化 `PlayOptions`。保存解码帧只在 BufferMode 下生效，默认关闭。音量支持 0%～100%，点击应用后通过 `OH_AudioRenderer_SetVolume()` 立即作用于当前音频输出；普通/低时延在下一次创建 AudioRenderer 时通过 `OH_AudioStreamBuilder_SetLatencyMode()` 生效。低时延会减少输出缓冲，也更容易欠载。
- 选片后，`PlaybackStartupController` 通过 `fileIo.openSync()` 打开 URI，再用 `statSync()` 读取文件大小，调用 `player.playAsync(options, callback)`。`PlayOptions` 将 fd、offset、size 和解码、送显等设置按字段传入 Native。
- 播放完成回调返回 `{ success, reason }`，其中 `reason` 为 `completed`、`stopped` 或 `error`。只有 `error` 会触发文件无效提示，用户主动 Stop 按正常结束处理。
- 播放过程中主按钮切换为“停止”。点击后调用 `player.stop()`，按钮进入“停止中”状态，等待 Native 统一释放资源并触发完成回调后恢复。
- 播放启动成功后，UI 调用 `player.isSmartFluencyAvailable()` 查询本次播放是否可使用智能流畅。设备和 Native SDK 支持该能力，并且当前媒体包含可用视频轨时返回 true，是否包含音频轨不影响该结果。
- 播放期间 UI 每秒调用 `player.getPlaybackInfo()`，在操作区上方显示状态、倍速、当前位置/总时长、音视频轨和智能流畅状态，同时读取实际输出 Buffer 确认的 HDR Vivid 状态。页面离开或播放完成时会清理定时器和水印状态。
- 状态行右侧提供“信息”入口。点击后调用 `player.getMediaInfo()` 打开可滚动面板，按媒体源、视频轨、音频轨、解码与输出、Source Format 原始信息和各 Track Format 原始信息分区展示，效果类似播放器的详细媒体信息页。视频轨区域会显示 HDR Vivid 相关信息。大段原始字段不会参与每秒轮询，播放完成或开始下一次播放时会清理面板缓存。
- 当实际输出帧同时携带 `OH_VIDEO_HDR_VIVID` 类型和非空 `OH_HDR_DYNAMIC_METADATA` 后，播放窗口右上角显示浅色半透明 `HDR Vivid` 水印。BufferMode 直接读取解码输出；SurfaceMode 在送显后尽力从 XComponent 最近一次 flush 的 Buffer 中确认。确认状态在本次播放期间保持有效；普通 SDR、HDR10、只有封装声明的文件，或无法读取有效元数据的输出均不会触发水印。
- 播放过程中，长按播放窗口会临时调用 `player.setPlaybackSpeed(2)`，松手恢复 `player.setPlaybackSpeed(1)`；点击“倍速”按钮可选择 1/2/3 倍速。本次播放可使用智能流畅时，X2/X3 提示会额外显示“智能流畅”。
- 播放过程中点击 Flip 按钮会调用 `player.setTransform(transformHint)`，Native 侧再通过 `OH_NativeWindow_NativeWindowHandleOpt(..., SET_TRANSFORM, ...)` 作用到当前显示 window。

播放设置由 `PlayerSettingsModel` 统一解析，最终形成结构化 `PlayOptions`。播放设置还提供“播放控件自动隐藏”开关，普通模式和全屏模式共用这一设置。开启后，5 秒无操作会隐藏进度条和按钮，并在每次隐藏时显示提示；播放画面被触摸、进度条被拖动或任一控制按钮被点击，都会重新显示控件并重新计时。控件隐藏时，第一次触摸只显示界面，不执行暂停、继续或快进；关闭自动隐藏后，控件保持显示。

```ts
{
  inputFileFd,
  inputFileOffset,
  inputFileSize,
  videoDecoderType,
  videoDecoderRunMode,
  videoDecoderSyncMode,
  isSmartFluencySupported,
  enableVideoDump,
  retainLastFrame,
  enableLowLatency,
  outputInDecodingOrder,
  convertHdrVividToBt709,
  audioVolume,
  enableAudioLowLatency
}
```

音频播放设置还提供音量（0%～100%）和输出时延模式。音量通过 `OH_AudioRenderer_SetVolume()` 设置，点击“应用”后可立即作用于当前音频输出；输出时延可选择普通或低时延，在下一次创建 `AudioRenderer` 时通过 `OH_AudioStreamBuilder_SetLatencyMode()` 生效。低时延会减少输出缓冲，但可能增加欠载风险。采样率、声道数、声道布局和采样格式仍以解封装轨道为准，不由 UI 覆盖。

`PlayerNapiParser` 按字段读取对象并填充 `SampleInfo`，`PlayerControlParser` 校验控制接口参数；`PlayerStartup` 在`playAsync`工作线程中协调`Player::Init()`和`Player::Start()`。每个 NAPI 环境的`NativePlayerSession`负责串行化起播、Seek和切轨，并把操作期间收到的 Stop 延后到安全边界。`PlayerNative`负责NAPI注册和完成回调，`PlayerNapiSerializer`把播放结果、状态和媒体信息转换为 ArkTS 对象。同步`play(options, callback)`和旧的九参数`playNative(...)`仍供兼容调用，主页面使用`playAsync`。Native初始化失败或播放过程中发生错误时，完成回调返回`reason: 'error'`，页面恢复按钮并显示媒体文件异常提示。

<a id="recording-entry"></a>

#### 录制入口、页面跳转与交互

录制入口也在 `Index.ets` 中：

- 点击录制区域的“设置”后，页面打开高度为屏幕 85% 的可滚动底部面板。设置分为“封装与输出、视频编码、音频编码、编码控制”四组；每个参数独占一行，点击后使用单列 Picker 选择。
- 面板可选择 MP4 或 FLV、“H.264 编码”“1080P（1920×1080）”“30 帧/秒”等视频选项，以及 44.1/48 kHz、单/双声道、32/64/128 kbps AAC、普通/低时延音频采集和关闭/自动视频防抖。应用时仍按索引映射为编码器和 CameraKit 所需的原始配置值。
- 面板提供恢复默认、取消和应用。点击应用后，`RecorderSettingsModel` 校验临时值并更新 `CameraDataModel`，随后执行相机 profile 能力检查并提示结果。新增录制选项时只需放入对应分组。
- `checkIsProfileSupport()` 使用 `camera.getCameraManager()` 查询所选 profile。Surface 模式不支持时回退到默认 1080P，或相机支持的第一个 video profile；Buffer 模式要求支持所选 YUV 预览规格，不会静默更改输入方式或分辨率。
- 点击“录制”后，`RecorderLaunchController`登记待处理会话。`RecorderOutputController`按当前封装格式调用`photoAccessHelper.createAsset()`创建媒体库目标，再用`fileIo.open()`获取输出描述符。
- 交给录制页前如果启动失败，应用先释放 Native 资源并关闭输出描述符，再由系统确认是否删除本次预建的图库条目。条目未删除时，应用会提示它们仍在图库中。
- UI 调用 `recorder.initNative(...)`。Native 侧创建编码器和封装器后，Surface 模式通过 `OH_NativeWindow_GetSurfaceId()` 返回编码器输入 SurfaceId；Buffer 模式返回 Native ImageReceiver 的接收 SurfaceId。
- `RecorderOutputController`将输入Surface ID保存到`CameraDataModel.outputId`，`RecorderLaunchController`通过`pushUrl()`把配置传给`recorder/pages/Recorder`。

录制页 `Recorder.ets` 的职责是连接相机和两个输出 Surface：

- 页面加载时，`XComponent` 的 `.onLoad()` 会通过 `xComponentController.getXComponentSurfaceId()` 获取预览 SurfaceId。
- `CameraSessionController.prepare()`获取CameraManager，配置CameraInput、VideoSession、显示预览输出，以及VideoOutput或第二条YUV PreviewOutput。
- 预览输出流使用 XComponent 的 SurfaceId，负责在录制页展示实时预览。
- Surface 模式将录像流送到 Native 编码器 Surface；Buffer 模式将 YUV 预览流送到 ImageReceiver，再复制到编码输入 Buffer。
- 点击开始录制时，`RecordingSessionController.start()`先启动Native线程。Surface模式随后由`CameraSessionController.start()`启动相机录像流。Buffer模式的两条预览流已在准备阶段启动，Native启动后开始消费YUV帧。
- 点击停止录制时，Surface 模式停止录像流，Buffer 模式停止相机会话。停止调用超过 5 秒时，页面提示正在等待系统响应。Surface 模式等停止调用返回后，若 `frameEnd` 尚未到达，再等待最多 5 秒。停止和清理均无法确认相机已停止供帧时，页面提示重启应用，并保留录制会话。确认停止供帧后，调用 `recorder.stopBeginNative()` 和 `recorder.stopEndNative()`。`RecordingSessionController` 确认当前会话已记录 `native.released` 后关闭输出描述符。相机释放超过 5 秒会单独提示。输出已关闭时可以先展示录制结果，释放确认前继续保留任务租约。确认后，结果页恢复播放入口。

<a id="graphics-output"></a>

#### 图形侧与XComponent送显

本示例的图形侧由 ArkUI `XComponent` 和 Native 侧 `PluginManager` / `PluginRender` / `BufferRenderer` 共同完成。

播放页的 XComponent 由 `libraryname: 'player'` 绑定到 `libplayer.so`。模块加载后，`PlayerNative.cpp` 调用 `NativeXComponentSample::PluginManager::GetInstance()->Export(env, exports)`，在 `PluginManager::Export()` 中：

1. 通过 `napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ, ...)` 获取 ArkUI 传入的 XComponent 对象。
2. 通过 `napi_unwrap()` 得到 `OH_NativeXComponent*`。
3. 通过 `OH_NativeXComponent_GetXComponentId()` 获取组件 id。
4. 将 XComponent 保存到 `PluginManager`，并创建/获取对应的 `PluginRender`。
5. 调用 `PluginRender::RegisterCallback()` 注册 Surface 生命周期回调。

`PluginRender` 关注几个 Native XComponent 回调：

- `OnSurfaceCreatedCB()`：XComponent Surface 创建后触发。将回调中的`void* window`转换为`OHNativeWindow*`，通过 `PluginManager::SetPluginWindow()` 登记为当前窗口，并设置 `OH_SCALING_MODE_SCALE_FIT_V2`。窗口指针只作为框架拥有的非拥有引用保存，PluginManager 不负责释放它。
- `OnSurfaceChangedCB()`：Surface 尺寸或状态变化时触发，本示例记录 offset、width、height，可用于后续适配布局。
- `OnSurfaceDestroyedCB()`：Surface 销毁时触发，通过 `ClearPluginWindow()` 清除当前窗口引用，并通过 `ReleaseRender()` 释放对应的 `PluginRender`。即使回调没有提供 window，也会清理当前引用，避免后续使用悬空 window。
- `DispatchTouchEventCB()`：触摸事件回调，本示例读取触摸工具类型和倾角信息，作为 XComponent 交互能力示例。

播放送显分为 SurfaceMode、BufferMode、Surface模式 OpenGL 和 Surface模式 Vulkan 四条路径。四种模式共用同一套解封装、解码线程、PTS 调度和音画同步逻辑，区别仅在于解码后的图像 Buffer 由谁持有和如何进入 XComponent 对应的 NativeWindow。

<a id="surface-output"></a>

##### SurfaceMode 送显

`Player::CreateVideoDecoder()` 通过 `PluginManager::GetPluginWindow()` 获取 XComponent 窗口并设置 `sampleInfo_.video.window`。`VideoDecoder::Config()` 发现 window 非空后调用 `OH_VideoDecoder_SetSurface()`，实际图像 Buffer 在解码器和 Surface 之间轮转。应用侧输出回调负责依据音画同步结果决定送显或丢帧，再调用 `OH_VideoDecoder_RenderOutputBufferAtTime()`、`OH_VideoDecoder_RenderOutputBuffer()` 或不送显释放 Buffer。

SurfaceMode 避免了应用层像素拷贝，适合常规播放。输出回调不携带实际图像 NativeBuffer，因此应用不能直接 Dump 图像；但在成功送显后，可以尽力读取 XComponent 最近一次 flush 的 Buffer，仅用于正向确认 HDR Vivid 元数据。读取不到时不影响播放，也不会显示水印。

<a id="buffer-output"></a>

##### BufferMode 送显

`Player::CreateVideoDecoder()` 明确将 `sampleInfo_.video.window = nullptr`，不会给解码器配置 Surface。解码完成后应用通过 `OH_AVBuffer_GetAddr()` 取得 YUV/RGBA 数据，`BufferRenderer` 再把图像送到 XComponent 对应的 NativeWindow。BufferMode 与 SurfaceMode 互斥，不能在配置 BufferMode 的同时把 XComponent window 传给解码器。

BufferMode 的手动送显流程如下：

1. `BufferRenderer::Render()` 根据实际解码输出格式，将 `OH_AVPixelFormat` 映射到 `NATIVEBUFFER_PIXEL_FMT_*`。
2. `ConfigureWindow()` 对 XComponent 的 NativeWindow 设置 buffer 几何尺寸、usage、format 和缩放模式。
3. `OH_NativeWindow_NativeWindowRequestBuffer()` 申请一个可写的 `OHNativeWindowBuffer`，同时拿到 fence fd。
4. `OH_NativeBuffer_FromNativeWindowBuffer()` 转成 `OH_NativeBuffer`。
5. 如果有 fence，使用 `OH_NativeBuffer_MapWaitFence()` 等待后 map；否则使用 `OH_NativeBuffer_Map()`。
6. `CopyToWindowBuffer()` 按源 stride、slice height、目标 stride 分平面拷贝 NV12/NV21/YUV420P/RGBA/RGBA1010102 数据。
7. 拷贝完成后 `OH_NativeBuffer_Unmap()`。
8. `HdrMetadataHelper` 从解码输出 `OH_AVBuffer` 获取源 `OH_NativeBuffer`，把色彩空间、`OH_HDR_METADATA_TYPE`、`OH_HDR_STATIC_METADATA` 和 `OH_HDR_DYNAMIC_METADATA` 复制到目标 NativeWindowBuffer。读取源 NativeBuffer 获得的引用会通过 `OH_NativeBuffer_Unreference()` 归还。
9. 使用 `SET_DESIRED_PRESENT_TIMESTAMP` 设置期望显示时间。
10. `OH_NativeWindow_NativeWindowFlushBuffer()` 将 buffer 送回 NativeWindow 显示。
11. 若像素拷贝或 Flush 失败，`NativeWindowBufferGuard` 会调用 `OH_NativeWindow_NativeWindowAbortBuffer()` 归还 buffer；单帧色彩空间或 HDR 元数据写入不被设备支持时只记录一次告警，仍继续显示像素，避免把可选元数据问题扩大为播放失败。

BufferMode 不会同时给解码器配置 Surface。输出帧处理后调用项目封装 `VideoDecoder::FreeOutputBuffer(bufferInfo, false)`，内部再调用系统接口 `OH_VideoDecoder_FreeOutputBuffer(decoder_, bufferInfo.bufferIndex)`；图形显示由 `BufferRenderer` 通过 NativeWindow 接口完成。

下图展示 Surface 输出相关 Buffer 在 codec、应用和图形系统之间的轮转关系。Buffer 一旦归还，应用不能继续读取其地址或保存到下一帧使用。

![Buffer 所有权流转](screenshots/buffer-ownership-flow.png)

<a id="gpu-output"></a>

##### OpenGL 和 Vulkan 送显

两个 GPU 选项共用视频调度、暂停、Seek 和释放入口，但输出边界并不对称。把它们放在同一设置分组，是为了便于比较图形后端，而不是表示两者都从 decoder Buffer 读取像素。

**OpenGL。** 普通 8 bit 内容初始化时，`OpenGLVideoSink` 先创建 `OH_NativeImage`，取得它的 producer `OHNativeWindow` 并配置给视频解码器。解码器把帧提交到这个 Surface 后，`OnFrameAvailable()` 只递增待处理帧数并唤醒送显线程，不在 codec 回调线程操作 EGL。送显线程调用 `OH_NativeImage_UpdateSurfaceImage()` 把最新帧关联到 `GL_TEXTURE_EXTERNAL_OES`，读取 NativeImage 给出的纹理变换矩阵，再按媒体 rotation 计算等比 viewport，最后绘制到 XComponent 的 EGL window surface。NativeImage 返回的矩阵已经包含 codec 输出的裁剪、方向和纹理原点转换，绘制时不会重复旋转纹理，以免横屏内容翻转、竖屏内容再次横置。

OpenGL 这条直连 Surface 路径不能读取解码输出像素，因此普通情况下不能 Dump 解码帧。NativeImage、EGL 上下文或窗口重建失败时，播放器才改用 decoder Buffer 输出：此时 `VideoFrameConverter` 按实际宽高、stride、slice height 和像素格式转换为连续 RGBA，再由 GLES 纹理上传绘制；该回退也失败时会交给 `BufferRenderer`。每一层只在本次任务内建立一次，失败后不会每帧重复创建上下文。HDR Vivid、10 bit 或动态 HDR 元数据内容不进入 RGBA8 纹理转换：OpenGL 保留直连 XComponent Surface，避免色彩信息在应用层被压缩；设置页也会禁用这条链路不支持的 HDR Vivid 转 BT.709 选项。

**Vulkan。** Vulkan 模式首先创建 `OH_ConsumerSurface_Create()` 得到 NativeImage，并把 NativeImage 的 producer `OHNativeWindow` 传给 `OH_VideoDecoder_SetSurface()`；因此 decoder 不再把可读像素 Buffer 交给应用。NativeImage 的帧回调只记录待消费帧，送显线程使用 `OH_NativeImage_AcquireLatestNativeWindowBuffer()` 取最新槽位，等待 acquire fence 后通过 `OH_NativeBuffer_FromNativeWindowBuffer()` 得到 NativeBuffer。

每帧 NativeBuffer 都通过 `vkGetNativeBufferPropertiesOHOS()` 查询外部格式、分配大小和内存类型，使用 `VK_EXTERNAL_MEMORY_HANDLE_TYPE_OHOS_NATIVE_BUFFER_BIT_OHOS`、`VkImportNativeBufferInfoOHOS` 和专用分配把它导入 Vulkan 图像。YUV 外部格式使用设备建议的 `VkSamplerYcbcrConversion`，采样器和描述符布局在一次播放会话内复用。送显链路维护一个最多四项的导入缓存，以 `OH_NativeBuffer_GetSeqNum()` 匹配图形 Buffer，复用 image、memory、image view 和显式持有的 NativeBuffer 引用；只有上一提交的 fence 完成后才会淘汰旧项。随后 Vulkan 在 swapchain render pass 中采样外部图像并呈现，NativeImage 的 Buffer 矩阵（包含 crop/stride 变换）写入 uniform buffer，避免竖屏视频被裁剪或拉伸。

性能诊断面板会分别统计 NativeImage 等待、获取 NativeWindowBuffer 与 fence、外部图像导入或缓存命中、上一帧 GPU 等待、命令录制以及 swapchain 提交/呈现的平均耗时，并显示缓存命中和未命中次数。这些数据反映应用侧送显阶段，不等同于显示合成器的刷新延迟。

Surface、NativeImage、Vulkan 图像和 fence 的释放顺序是固定的：先等待上一提交完成，再销毁缓存中的外部图像并释放对应 NativeBuffer 引用，归还当前 NativeImage 槽位，停止解码器后注销 NativeImage 回调，最后销毁 swapchain、device 和窗口 lease。Surface 建链或外部内存导入失败时，本次 Vulkan 播放结束，不回退到 BufferRenderer。该链路不做 CPU RGBA 转换，适合验证 Vulkan 外部纹理和高分辨率视频，但仍受设备 Vulkan 外部内存、YCbCr 和显示刷新能力影响。

<a id="hdr-vivid-output"></a>

##### HDR Vivid 检测与送显

BufferMode 能访问解码输出 `OH_AVBuffer` 对应的 `OH_NativeBuffer`，因此可以完成逐帧检测和元数据透传：

1. `HdrMetadataHelper::IsHdrVivid()` 读取 `OH_HDR_METADATA_TYPE`。
2. 类型为 `OH_VIDEO_HDR_VIVID` 时继续读取 `OH_HDR_DYNAMIC_METADATA`，动态元数据非空后把本次播放标记为已确认。
3. `HdrMetadataHelper::CopyToNativeBuffer()` 将源 Buffer 的 ColorSpace、HDR 类型、静态元数据和动态元数据复制到目标 NativeWindowBuffer。
4. UI 每秒通过 `getPlaybackInfo()` 获取确认状态，在播放窗口右上角显示浅色半透明 `HDR Vivid` 水印；停止、失败、播放完成或页面退出时清理该状态。

水印状态一旦确认会保持到本次播放结束，避免个别帧暂时不携带动态元数据时频繁闪烁。SurfaceMode 的回调仍不提供实际图像 Buffer；播放器只在送显后尽力读取 XComponent 最近一次 flush 的 Buffer。该检查只会正向确认，读不到就保持未确认，不影响系统图形链路正常播放 HDR Vivid 内容。

容器中的 `OH_MD_KEY_VIDEO_IS_HDR_VIVID` 只能说明封装层声明了 HDR Vivid，不能证明解码后的每一帧仍携带可用的动态元数据。水印需要 `OH_HDR_METADATA_TYPE` 为 `OH_VIDEO_HDR_VIVID`，并且 `OH_HDR_DYNAMIC_METADATA` 非空后才会出现。BufferMode 能在每帧的源 NativeBuffer 上做这个判断；直连 Surface 无法取得 decoder 的图像 Buffer，只会在首帧稳定后及后续低频时机读取最近 flush 的目标 Buffer 尝试确认。确认失败时不把“未确认”写成“非 HDR”，也不会改变解码或送显路径。

<a id="buffer-dump"></a>

##### Buffer Dump

解码帧 Dump 默认关闭，设置页只允许在 Buffer 模式开启；切换模式会清除该选项，即使 OpenGL 内部回退到可读 Buffer 路径，也不会自动启用 Dump。Vulkan 不回退到 Buffer。UI 将 `enableVideoDump` 放入 `PlayOptions`，`Player::DumpOutput()` 还会检查当前路径确实持有可读输出 Buffer，再创建文件并按解码输出格式写入有效图像区域：

- YUV420P 分别写入 Y、U、V 平面；
- NV12/NV21 写入 Y 平面和交错 UV/VU 平面；
- RGBA/RGBA1010102 按每像素 4 字节写入；
- 每行依据解码器返回的 stride 和 slice height 去除无效填充区域。

文件名包含像素格式、宽高和时间戳，默认保存到 `/data/storage/el2/base/haps/entry/files/`。Dump 和送显消费同一个解码输出 Buffer：应用先按需写文件，再执行 BufferMode 拷贝送显，最后通过 `VideoDecoder::FreeOutputBuffer(bufferInfo, false)` 调用系统 Free 接口。关闭 Dump 时不会创建或写入文件。

<a id="demuxer"></a>

#### 解封装

解封装由 `entry/src/main/cpp/capabilities/demuxer.cpp` 实现，主要用于播放链路。UI 侧把 fd、offset、size 传入 Native 后，`Player::Init()` 创建 `Demuxer`：

```cpp
source_ = OH_AVSource_CreateWithFD(info.source.inputFd,
    info.source.inputFileOffset, info.source.inputFileSize);
demuxer_ = OH_AVDemuxer_CreateWithSource(source_);
```

创建成功后，`Demuxer` 会通过 `OH_AVSource_GetSourceFormat()` 获取媒体源整体信息，并读取 track 数量：

```cpp
OH_AVFormat_GetIntValue(sourceFormat.get(), OH_MD_KEY_TRACK_COUNT, &info.source.trackCount);
```

创建阶段还会调用 `OH_AVFormat_DumpInfo()`，立即复制 Source Format 和每条 Track Format 的键值文本。SDK 返回的字符串生命周期绑定原 `OH_AVFormat`，不能直接保存指针；本示例先复制到 `MediaSourceInfo`，再生成只读媒体信息快照。`OH_AVFormat_DumpInfo()` 单次最多返回 1024 字节，面板同时展示常用字段，原始文本只作为补充。

随后遍历每个 track：

- `OH_AVSource_GetTrackFormat(source_, index)` 获取当前 track 的 `OH_AVFormat`。
- `OH_MD_KEY_TRACK_TYPE` 区分视频轨和音频轨。
- 视频轨调用 `ProcessVideoTrack()`，读取 mime、宽高、帧率、码率、旋转角、profile 和 `OH_MD_KEY_VIDEO_IS_HDR_VIVID` 等信息，并保存 `videoTrackId_`。
- 音频轨调用 `ProcessAudioTrack()`，读取采样格式、声道数、声道布局、采样率、码率、mime、AAC ADTS 标记等信息，并保存 `audioTrackId_`。
- 如果 track 中存在 `OH_MD_KEY_CODEC_CONFIG`，会拷贝到 `SampleInfo::audio.codecConfig`，后续配置音频解码器时作为 codec config 传给 `OH_AudioCodec_Configure()`。

播放输入线程每次拿到解码器输入 buffer 后，会调用：

```cpp
OH_AVDemuxer_ReadSampleBuffer(demuxer_, trackId, buffer);
OH_AVBuffer_GetBufferAttr(buffer, &attr);
```

`ReadSample()` 的输出就是压缩音视频帧和对应的 `OH_AVCodecBufferAttr`。应用随后调用 `OH_AVBuffer_SetBufferAttr()` 和 `OH_*Decoder_PushInputBuffer()` 将该帧送入对应解码器。读到 EOS 时，attr flags 会带有 `AVCODEC_BUFFER_FLAGS_EOS`，输入线程据此结束或在循环播放场景下 seek 到起点继续读取。

系统无法从本地文件描述符创建媒体源时，播放器会按内容探测 MPEG-2 Video 和 MPEG-4 Part 2 裸码流。分帧器从码流头读取尺寸和时间信息，建立帧和关键帧索引，供播放、跳转及拖动缩略图取帧使用。两种分帧器均支持参数稳定的 I、P 和 B 帧。MPEG-2 支持帧图像，MPEG-4 Part 2 支持矩形图像。单份码流上限为 512 MiB、100 万帧，设备须具备相应的解码能力。[MPEG-2 分帧](entry/src/main/cpp/capabilities/Mpeg2ElementaryStream.cpp) · [MPEG-4 Part 2 分帧](entry/src/main/cpp/capabilities/Mpeg4ElementaryStream.cpp)

<a id="video-decoding"></a>

#### 视频解码

视频解码由 `VideoDecoder` 封装，创建阶段依据 UI 选择的解码器类型执行不同策略：

- 自动选择按轨道配置中的 AVC 序列参数集识别 High 4:2:2 等扩展档次。软件解码器支持当前配置时优先尝试软件解码。未识别到扩展档次时，先由系统选择解码器，初始化失败后再尝试一次软件解码。
- 硬件解码：通过 `OH_AVCodec_GetCapabilityByCategory(..., HARDWARE)` 查询解码器名称，再调用 `OH_VideoDecoder_CreateByName()`；
- 软件解码：使用 `SOFTWARE` 类别查询并创建软件解码器。

`VideoDecoder::Configure()` 使用解封装结果设置宽高、帧率、输出像素格式、旋转角和视频轨的编解码配置。轨道标注的帧率超出能力查询范围时，播放器记录日志，由解码器实际配置决定结果。送显按样本时间戳调度。Sync 模式额外配置 `OH_MD_KEY_ENABLE_SYNC_MODE`。SurfaceMode 调用 `OH_VideoDecoder_SetSurface()`，BufferMode 保持 window 为空。配置完成后调用 `OH_VideoDecoder_Prepare()`。

视频轨使用 `image/jpeg` 或 `image/mjpeg` 标记时，播放器按 Motion JPEG 创建视频解码器。

播放未压缩的 RAWVIDEO 时，`Demuxer` 从视频轨读取输入像素格式，`VideoDecoder` 将该值传给解码器。输出像素格式由送显链路决定。

SurfaceMode 还支持“停止时保留最后一帧”设置。开启时下发 `OH_MD_KEY_VIDEO_DECODER_BLANK_FRAME_ON_SHUTDOWN=0`，停止或销毁解码器后窗口保留最后显示内容；关闭时下发 `1`，由解码器输出黑帧。该 Key 仅对 SurfaceMode 生效，BufferMode 不配置它。

输入线程通过 Demuxer 读取压缩帧并调用 `OH_VideoDecoder_PushInputBuffer()`。输出路径根据 Codec 模式分为两种：

- ASYNC：注册 `OnNeedInputBuffer()` 和 `OnNewOutputBuffer()`，回调只把 Buffer 放入线程安全队列，工作线程再执行解封装输入、音画同步和送显；
- SYNC：输入和输出线程主动查询 Buffer。收到格式变化通知时，输出线程先更新宽高、跨距、切片高度和像素格式，再处理下一帧。收到格式变化通知时，解码器封装层先读取并记录新的宽高、行跨度和切片高度，再把通知交回输出线程；输出线程更新布局后用同一超时重新取帧。

两种模式在取得输出 Buffer 后都进入 `ProcessVideoWithoutAudio()` 或 `ProcessVideoWithAudio()`，最终由 `PresentAndReleaseVideoBuffer()` 统一完成 Dump、Surface/BufferMode 送显和解码 Buffer 归还，因此功能行为保持一致。

<a id="audio-playback"></a>

#### 音频解码与播放

音频解码由 `AudioDecoder`、`AudioOutputPump` 和 `Player` 的音频线程配合完成。解码器使用所选音轨提供的块对齐值。对于 AMR-NB 时间单位冲突的本地 AVI，解封装器核对轨道头后校正样本时间戳，用于进度更新和音画同步。

```text
Demuxer 读取音频压缩帧
        ↓
AudioDecoder 输入 buffer
        ↓
OH_AudioCodec 解码成 PCM
        ↓
AudioOutputPump 将 PCM 放入 renderQueue
        ↓
OH_AudioRenderer_OnWriteData 从 renderQueue 取数据播放
```

`AudioDecoder::Create()` 使用解封装得到的音频 mime 创建解码器：

```cpp
decoder_ = OH_AudioCodec_CreateByMime(codecMime.c_str(), false);
```

`AudioDecoder::Configure()` 根据 `SampleInfo` 配置输出 PCM 格式：

- `OH_MD_KEY_AUDIO_SAMPLE_FORMAT`：本示例设置为 `SAMPLE_S16LE`。
- `OH_MD_KEY_AUD_CHANNEL_COUNT`：声道数。
- `OH_MD_KEY_AUD_SAMPLE_RATE`：采样率。
- `OH_MD_KEY_CHANNEL_LAYOUT`：声道布局。
- `OH_MD_KEY_ENABLE_SYNC_MODE`：同步模式下设置。
- `OH_MD_KEY_CODEC_CONFIG`：如果解封装拿到了 codec config，则写入该字段，AAC 等格式依赖该信息正确解码。

异步模式下，`AudioDecoder::Config()` 注册 `SampleCallback`：

- `OnNeedInputBuffer()` 将输入 buffer index 和 `OH_AVBuffer*` 放入 `inputBufferQueue`。
- `OnNewOutputBuffer()` 将输出 buffer index 和 `OH_AVBuffer*` 放入 `outputBufferQueue`。

同步模式下，不走 codec 回调，线程直接调用 `AudioDecoder::GetInputBuffer()` / `GetOutputBuffer()` 查询 buffer。

播放侧的 `OH_AudioRenderer` 在 `Player::CreateAudioDecoder()` 中创建：

1. `OH_AudioStreamBuilder_Create(&builder_, AUDIOSTREAM_TYPE_RENDERER)`。
2. 设置采样率、声道数、采样格式、编码类型和 usage。
3. 注册 `SampleCallback::OnRenderWriteData`。
4. `OH_AudioStreamBuilder_GenerateRenderer()` 得到 `audioRenderer_`。

音频输出线程创建一个局部 `AudioOutputPump`。异步模式从 `outputBufferQueue` 取回调送来的 Buffer，同步模式调用 `AudioDecoder::GetOutputBuffer()` 主动查询；两条路径随后复用同一个 Buffer 校验、PCM 入队和错误传播流程。`AudioOutputPump` 不拥有线程、解码器、`CodecUserData` 或 AudioRenderer，也不调用 `StartRelease()`，这些生命周期职责仍由 `Player` 管理。

拿到解码后的 PCM 后，`AudioOutputPump` 持有 `outputMutex` 调用 `PcmQueue::Write()`，归还 Buffer 后由 `Player` 更新已写采样数和音频 PTS。带 PCM 的 EOS 同样经过 Seek 检查和入队。同步模式在解码器归还 EOS Buffer 前完成复制，异步模式由输出线程复制后归还。空 EOS 直接结束输出循环，渲染器继续排空已入队的数据。AudioRenderer 需要数据时，`OnRenderWriteData()` 在同一把锁下批量调用 `PcmQueue::Read()`。

```cpp
index = codecUserData->renderQueue.Read(dest, length);
std::fill(dest + index, dest + length, 0);
```

当队列中的PCM不足一次AudioRenderer请求长度时，剩余区域填充静音，避免把未写入的旧内存当作音频输出。时钟统计只累计回调实际取出的PCM：`audioFramesWritten += index / bytesPerFrame`；补入的静音不计入媒体帧数。队列剩余字节会按采样率、声道数和16bit采样宽度换算为微秒，用于更新当前音频PTS。

音画同步也依赖 AudioRenderer。视频输出线程调用倍速感知的 `OH_AudioRenderer_GetAudioTimestampInfo()` 获取音频实际播放位置，再结合已写入帧数、硬件待播帧数、当前倍速和单调时钟锚点计算 `waitTimeUs`。视频帧过晚时丢帧，过早时 sleep 等待，以音频播放进度作为主时钟。

当解封装结果包含多个音频轨时，`Demuxer` 默认选择第一条音频轨，也支持通过 `PlayOptions.audioTrackIndex` 指定容器轨道索引。媒体信息快照会保存每条音频轨的 MIME、采样率、声道数和码率，播放控制区据此生成可识别的轨道标签。用户确认切换前，播放器通过 `GetAudioTrackInfo()` 读取候选轨道而不改动当前 demuxer 选择集，并创建临时 `AudioDecoder` 执行 `Create + Configure` 预检；不支持的轨道会直接提示失败，当前音轨、AudioRenderer、视频和音频时钟均保持不动。预检成功后才重建音频解码器、`AudioRenderer` 和音频工作线程，视频解码、送显与当前播放位置保持连续，不重新开始视频。新音轨启动后会先丢弃早于当前播放位置的音频帧，待音频时钟追上后再恢复音画同步，避免视频因音频时钟落后而连续丢帧。单音轨文件会给出提示。播放控制区的“静音/取消静音”按钮通过 `OH_AudioRenderer_SetVolume()` 即时设置音量，取消静音时恢复设置页中保存的音量。

切换音轨的难点不在更新一个索引，而在避免失败路径破坏正在播放的声音。候选轨预检期间，旧 decoder、旧 renderer 和当前 Demuxer 选择集都保持有效；只有临时 decoder 已经完成创建和配置，才停止旧音频 worker、切换 audio track、清空旧 PCM 并建立新的 AudioRenderer。新轨从当前播放位置附近重新取样，目标前的数据不会送进 renderer，首段可播放 PCM 建立新音频时钟后视频才继续按音频主时钟调度。这样切到不支持的 MIME、缺少 codec config 或配置失败的轨道时，用户仍可继续使用原音轨和 Seek。

<a id="audio-interruption"></a>

#### 系统音频中断与前后台恢复

播放器通过 `OH_AudioStreamBuilder_SetRendererInterruptCallback()` 接收系统音频焦点变化。收到 `PAUSE` 时，回调只更新中断状态并暂停 `AudioRenderer`，同时唤醒等待条件，让音频输出线程和视频同步线程停在可恢复的位置；这类系统抢占不会被当作 codec 故障，也不会触发异常恢复。收到 `RESUME` 后，播放器恢复 Renderer，清除中断标志，音视频线程从原来的媒体位置继续。`DUCK/UNDUCK` 只临时调整 Renderer 音量，`MUTE/UNMUTE` 只改变音量，不重建解码器或清空时间线；`STOP` 中断则保持停止态，避免系统通知把已结束的任务重新拉起。

应用生命周期回调会把前后台状态通知 Native。关闭“后台播放”时，进入后台会暂停 Renderer、音频输出和视频调度，并在性能诊断中标记“后台暂停”；回到前台后只恢复这次由后台策略产生的暂停。开启“后台播放”时，Native 不因页面进入后台主动停止，系统 PiP 是否接管画面由设备能力和 PiP 设置决定。用户主动暂停、停止或切换媒体产生的状态不会被前后台恢复逻辑覆盖。

诊断快照会记录累计中断次数、最近一次中断 Hint、当前是否仍处于中断以及是否因后台策略暂停。回调和页面生命周期都通过原子状态与条件变量通信，释放时先停止工作线程并标记回调上下文销毁，避免 Renderer 回调访问已经释放的资源。

<a id="subtitle-playback"></a>

#### 外挂 SRT / WebVTT 字幕

字幕为 UI 侧的可选能力，不修改 Native 解码链路。用户点击“字幕”后通过 `DocumentViewPicker` 选择 `.srt` 或 `.vtt` 文件，`SubtitleModel.parseSubtitle()` 按扩展名调用相应解析器，读取时间范围和多行文本；`PlaybackViewModel` 每 250 ms 提供当前播放位置，`PlaybackSubtitleController`负责文件读取和`SubtitleTimeline`游标。顺序播放时游标只向前推进，重叠Cue按开始时间合并显示；向后Seek或向前跳跃超过一秒时，二分定位结束时间前缀上界，保留跨越目标位置的长字幕。字幕设置支持-600000到600000毫秒的整数偏移，正值延后、负值提前，只影响叠加文本。

解析阶段把每个 Cue 转成起止微秒和文本，排序后再用于查找。WebVTT 文件需要以 `WEBVTT` 开头，解析时跳过文件头和 `NOTE`、`STYLE`、`REGION` 块。时间行应位于 Cue 首行，或紧跟在标识行之后。Cue 中的简单标记会转为纯文本，不实现 WebVTT 的区域、定位和 CSS 样式。空块、无法解析的时间行和结束时间不晚于开始时间的项会被忽略。播放页只保存当前命中的文本，不把字幕内容交给解码器或封装器，因此切换字幕、调整字号或修改偏移不会打断音视频工作线程。拖动进度条时使用预览位置查找字幕，松手后自然回到 Native 的实际播放位置，避免缩略图、进度条和字幕各自显示不同的时间点。

字幕读取完成后，应用核对发起选择时的素材和播放代次。字幕正文与文件名一起生效，同一文件重播也会阻止迟到的读取结果。

“内嵌字幕轨”读取当前文件容器内的首条纯文本字幕轨。`extractEmbeddedSubtitle()` 在NAPI工作线程上用独立的源和解封装器打开文件，只接收SRT、WebVTT和tx3g三类MIME；样本本身带有时间行时直接拼接，否则按下一帧的PTS生成结束时间并转为SRT，最后一条默认显示两秒。位图字幕和ASS/SSA不在转换范围内。读取上限为1 MiB和10万个样本，超过即视为失败。结果沿用外挂字幕的解析、偏移、样式和过期检查；文件没有可用字幕轨时提示并保留当前字幕。

“字幕样式”打开独立的滚动设置面板。`SubtitleStyleModel` 保存显示开关、小/中/大字号、白/黄/青文字、透明/半透明黑/深黑背景，以及顶部或底部位置。文字带有固定深色阴影，背景透明时也能保持可读性。样式只影响 ArkUI 覆盖层，不重建解码器，也不改变字幕 Cue 的时间。恢复默认会回到显示、18fp、白字、半透明黑背景和底部位置。字幕文件为空、格式无效或读取失败时分别提示；播放停止或媒体切换时清空字幕文本，拖动时则按预览时间更新。

智能流畅只改变视频解码器的保帧/丢帧分布，不会修改被保留视频帧的 PTS/DTS，也不会产生一个需要同步给 AudioRenderer 的“动态实际倍速”。AudioRenderer、音频主时钟和视频解码器都使用 UI 下发的同一个目标倍速。初始化时视频解码器使用 FULL；切换到 X2/X3 时，不论媒体是否包含音频轨，都下发 ADAPTIVE 和 `OH_MD_KEY_VIDEO_DECODER_SPEED`；恢复 X1 时切回 FULL。

`OH_MD_KEY_VIDEO_DECODER_FRAME_RETENTION_RATIO` 只在 UNIFORM 模式下生效。本示例仅在温控告警时切换到 UNIFORM 并下发固定保留比例，正常 X2/X3 播放不配置该参数。ADAPTIVE 会根据目标倍速、运动信息和系统状态自行决定保留帧，不应额外叠加固定 ratio。

<a id="playback-speed"></a>

#### 倍速播放

播放页提供两种倍速交互：长按 XComponent 时调用 `player.setPlaybackSpeed(2)`，松手调用 `player.setPlaybackSpeed(1)`；倍速菜单可以显式选择 X1、X2 或 X3。NAPI 将倍速传给 `Player::SetSpeed()`，该函数只在 `PLAYING` 状态接受正数倍速。

带音频媒体会调用 `OH_AudioRenderer_SetSpeed()` 改变音频播放速度；随后 `speed` 原子变量保存统一的目标倍速。纯视频没有音频主时钟，`ProcessVideoWithoutAudio()` 使用 `frameInterval / speed` 控制送显间隔；带音频媒体则由音频时钟计算媒体时间差，再除以目标倍速换算为实际等待时间，防止 X2/X3 下仍按 X1 的墙钟时间等待。

倍速修改成功后，如果本次播放支持智能流畅，还会调用 `VideoDecoder::OnUserSpeedChanged()` 同步更新视频解码器保帧策略。UI 的倍速提示和状态栏都显示目标倍速，不把智能流畅内部的保帧决策误当成另一个音频倍速。

<a id="smart-fluency"></a>

#### 智能流畅播放

智能流畅依赖对应 Native SDK 能力和 `AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY` 编译开关。页面根据系统 API 版本调用 `setSmartFluencyEnabled(true)`，播放器完成视频解码器创建后再通过 `isSmartFluencyAvailable()` 返回本次播放是否实际可用。只有可用时，UI 才在 X2/X3 提示中显示“智能流畅”，状态栏同时显示 `SF`。

模式切换由 `VideoDecoder::OnUserSpeedChanged()` 通过 `OH_VideoDecoder_SetParameter()` 实时下发：

| 场景 | 保帧模式 | 下发参数 |
|---|---|---|
| 初始化或 X1 | `OH_FRAME_RETENTION_MODE_FULL` | 全量输出视频帧 |
| X2/X3 | `OH_FRAME_RETENTION_MODE_ADAPTIVE` | 同时设置 `OH_MD_KEY_VIDEO_DECODER_SPEED` 为目标倍速 |
| 温控过热 | `OH_FRAME_RETENTION_MODE_UNIFORM` | 设置固定 `OH_MD_KEY_VIDEO_DECODER_FRAME_RETENTION_RATIO` 降低负载 |
| 温度恢复 | 按当前倍速恢复 FULL 或 ADAPTIVE | 重新调用 `OnUserSpeedChanged()` |

ADAPTIVE 只决定哪些高帧率视频帧值得保留，不修改保留帧的原始 PTS。音频和视频仍使用 UI 下发的同一个 X1/X2/X3 目标倍速，带音频媒体继续以 AudioRenderer 为主时钟，因此智能流畅与音画同步可以同时工作。

<a id="video-transform"></a>

#### 画面变换

播放中的 Flip 按钮提供旋转、水平翻转、垂直翻转及组合变换。UI 把选择项映射为 NativeWindow transform hint，并通过 `player.setTransform()` 调用 `Player::SetTransform()`。Native 先校验播放器处于 `PLAYING`，再取得当前显示 window：SurfaceMode 使用配置给解码器的 window，BufferMode 从 `PluginManager` 读取 XComponent window，最后调用：

```cpp
OH_NativeWindow_NativeWindowHandleOpt(window, SET_TRANSFORM, transformHint);
```

变换作用于显示层，不修改解码后的像素内容、媒体 PTS 或 Dump 文件。连续选择相同 transform 时会直接返回，避免重复下发。

<a id="playback-seek"></a>

#### 播放进度与 Seek

播放窗口顶部显示当前位置、总时长和可拖动 `Slider`。页面每 250 ms 调用一次 `getPlaybackInfo()`，将 Native 返回的 `positionUs` 和 `durationUs` 更新到进度条。拖动期间，Slider 使用独立的预览位置，定时刷新继续更新实际播放状态。

预览控制器单独打开文件描述符。容器文件通过 `AVImageGenerator.fetchFrameByTime()` 取图。播放器识别出 MPEG-2 Video 或 MPEG-4 Part 2 裸码流时，Native 从帧索引里查找离拖动位置最近的同步帧，再用对应的独立 Buffer 模式解码器取图。ArkTS 将返回的 RGBA 像素转成 PixelMap。[预览控制器](entry/src/main/ets/controller/SeekPreviewController.ets) · [Native 取帧](entry/src/main/cpp/sample/player/output/video/SeekPreviewFrame.cpp)

两次预览请求的启动间隔至少为 100 ms。取帧期间只保留最新的拖动位置，供下一次请求使用。请求结束后先释放系统图像生成器，再关闭预览文件。释放失败时保留生成器和文件，丢弃预览图片，并提示重启后再开始媒体任务。若用户已松手或切换文件，控制器释放迟到的图片。

Codec Seek 不在 ArkTS 主线程同步执行。`seekToAsync()` 使用 NAPI async work 在 Native 工作线程中调用原有精确 Seek；`SeekRequestController` 有一个执行中的请求和一个待执行位置。用户继续拖动、点击进度条、快进/快退或触发 A-B 循环时，待执行位置替换为最新目标，已替换的 Promise 返回 `superseded`，不会逐个执行已经过时的目标。停止、切换媒体或页面离开时会使待执行位置失效；已经开始的 Seek 会安全完成时间线切换，再允许释放播放器，避免线程访问已销毁的 codec 或回调上下文。

空闲时收到的Seek请求立即开始执行；执行期间只保留最后一个pending位置。Slider松手、双击快进/快退、上一帧/下一帧和A-B回跳共用同一入口，Native串行切换播放时间线。取消只影响尚未开始的请求；已经开始的Seek会完成Flush、音频链路恢复和状态收尾，再交给Stop或下一条请求处理。切换到新目标前，需要等待旧codec回调、工作线程和输出Buffer离开当前时间线。

播放控制区提供暂停/继续播放、快退 15 秒、快进 15 秒和重播。播放窗口的单击复用暂停/继续入口：只有播放器处于 `PLAYING` 或 `PAUSED` 且不在 Seek、停止过程中时才切换状态，避免拖动进度条或任务收尾时误操作。双击窗口左半区或右半区会复用快退/快进按钮的精准 `seekTo()`，显示简短方向提示，并将目标限制在 `[0, durationUs]`。单击、双击和长按倍速放在同一个互斥手势组中，因此双击不会额外暂停，长按也只改变倍速。暂停时 Native 状态切换为 `PAUSED`，工作线程在不销毁解码器的情况下等待，`AudioRenderer` 同步暂停；继续播放时恢复渲染器并唤醒工作线程。重播保留当前文件选择，重新打开文件并从 0 开始创建播放任务。

`seekTo()` 在 `PLAYING` 或 `PAUSED` 状态接受请求，音频先结束但视频仍在播放时仍可跳转。播放器将目标位置限制在 `[0, durationUs]`，保存播放或暂停状态以及目标倍速，再进入 `SEEKING`。视频 Decoder 通常会保留并 Flush，音频 Decoder 与 AudioRenderer 按当前轨道重建。

1. 暂停 AudioRenderer，停止音视频工作循环，通知条件变量并取消异步 Buffer 队列等待。
2. `join` 原有音视频输入、输出线程，确保没有旧线程继续访问 Decoder Buffer，也不会与新时间线并发读取 Demuxer。
3. 调用 sink 的 `Quiesce()` 等待在途送显完成。若视频 Decoder 和上下文仍可用，则在 codec 锁下清理输入/输出队列并调用 `VideoDecoder::Flush()`；随后让 sink 丢弃 NativeImage/Vulkan 中属于旧时间线的待处理帧。复用已配置的视频 Decoder 和 Surface 可避免每次跳转都重新配置 4K/HDR 解码器。
4. 释放 AudioRenderer、AudioStreamBuilder 和音频 Decoder。只有视频 Decoder/上下文不可复用时，才释放视频侧对象并在后续重新创建。
5. 将目标微秒换算为毫秒并调用 `OH_AVDemuxer_SeekToTime()`。一般使用 `SEEK_MODE_PREVIOUS_SYNC`，从目标之前的同步帧恢复解码，避免从目标之后的关键帧起播。带 90/270 度旋转信息的 10-bit HEVC 前向 Seek 有特殊分支：部分文件的前一个同步索引不能独立解码，因此改用 `SEEK_MODE_NEXT_SYNC`。这能避开缺失参考帧，但定位点可能略晚于用户目标。
6. 按当前轨道重建音频 Decoder 和 AudioRenderer，清空 PCM 队列并重置音画时钟；保留的视频 Decoder 调用 `Start()` 继续使用原配置，只有不能复用时才重新 Create/Configure。随后记录用户请求的目标时间并恢复解码工作线程。
7. 视频 PTS 小于目标时间时，以“不送显”方式归还 Decoder Buffer；BufferMode 不拷贝、不送显也不 Dump 预滚帧。第一个 PTS 大于等于目标的视频帧才进入同步和显示。完全早于目标的音频 Buffer 直接丢弃；若目标位于 S16LE PCM Buffer 中间，则按采样率、声道数和每采样 2 字节换算要跳过的完整采样帧，再调整 `offset`、`size` 和 `pts`。
8. 恢复目标倍速、智能流畅保帧策略和温控状态，再恢复 Seek 前的播放或暂停状态。Seek 接口成功返回表示时间线和工作线程已恢复；它不保证目标帧已经完成送显，首帧等待另行计时。

带音频的视频执行 Seek 后，AudioRenderer 等视频输出线程送显第一个不早于目标时间的帧，再启动并恢复目标倍速。跳到只有音频的片尾时，视频到达 EOS 即可解除等待。暂停时跳转仍保持暂停，恢复后才能继续输出音频。

复用视频 Decoder 时，`Flush()` 用来丢弃旧时间线上的 codec 状态和未消费 Buffer，随后通过 `Start()` 继续使用原有配置；`VideoSink::Quiesce()` 和 `DiscardPendingFrames()` 分别处理在途 GPU 工作和 Surface 队列里已排队的旧帧。音频 Decoder 与 AudioRenderer 会重建，因为 Seek 会重置 PCM 队列和音频时钟，重新创建可以让采样参数、Renderer 时间戳和新轨道位置从同一目标重新开始。SurfaceMode、BufferMode、OpenGL/Vulkan、SYNC/ASYNC 共用这套时间线策略，具体 sink 负责清理自己的待处理图像。

若 Demuxer 定位、Flush、Renderer 重建或解码链路恢复失败，播放器进入 `STOPPING`，继续复用统一的 `ReleaseWorker` 释放路径；UI 会显示跳转失败提示。Seek 成功后不会播放从同步帧到目标位置之间的预滚内容：视频从第一个 PTS 大于等于目标时间的可用帧开始显示，音频最多保留目标所在 PCM Buffer 中从目标采样帧开始的数据。进度条随后继续以解码输出的真实 PTS 或 AudioRenderer 实际消费位置推进。

<a id="playback-queue"></a>

#### 播放队列与断点续播

播放队列面板支持通过文件管理器一次选择多个媒体文件，并提供顺序播放、单曲循环、列表循环和随机播放。选中的 URI 保存在当前会话队列中，当前文件自然播放完成后，完成回调按所选模式计算下一项；随机模式会避开刚结束的项。主动停止和播放失败不会自动跳转，面板同时展示最近播放记录。

最近播放记录使用 `@ohos.data.preferences` 保存 URI、显示名称、最近位置、媒体时长和更新时间，播放过程中按位置变化节流写入。“恢复上次播放位置”默认关闭，可在播放设置的“高级设置”中开启并应用，开关会随配置保存。关闭时打开文件从 0 秒开始；开启后再次打开同一 URI，UI 在解码器进入播放状态后调用一次精准 Seek 恢复位置。接近媒体尾部的记录仍从 0 秒开始，重播按钮也显式从 0 秒开始。关闭开关会保留历史记录，不影响“播放异常后尝试恢复一次”的独立策略。

“播放异常后尝试恢复一次”默认开启。页面只有在本次已经产生音频或视频输出时才保存恢复快照，快照包含位置、目标倍速和暂停状态；Native 以 `error` 完成后，页面只尝试重新打开同一 URI 一次。用户停止、换媒体、离开页面，或媒体在产生输出前就初始化失败时，不会触发恢复。这样可以处理运行中偶发的 codec/renderer 失败，又避免损坏文件或不支持的配置反复打开。

历史记录以 URI 为键，最多保留最近 20 项，位置会限制在本次读取到的有效时长内；距结尾约 3 秒以内的记录被视为已经播放完成，下次从 0 开始。恢复快照与历史记录分开：前者只服务于当前一次运行期失败，并由 `takeRetry()` 消费一次；后者服务于用户下次主动打开文件。把两类状态分开后，用户主动停止、选择了损坏文件或初始化前就失败的任务都不会意外触发自动重播。

<a id="display-mode"></a>

#### 全屏与显示比例

播放控制区提供全屏切换和显示比例选项。全屏时通过主窗口的 `setWindowLayoutFullScreen(true)` 扩展内容区域，并请求横屏方向；退出全屏恢复普通窗口布局和竖屏方向。全屏、普通页面、画中画和 AVSession 都调用同一组播放控制入口，因此切换显示状态不会新建第二个播放器，也不会改变当前 Seek、A-B 循环或倍速请求。

`XComponent` 没有 `objectFit` 属性。Native 端继续按 `OH_SCALING_MODE_SCALE_FIT_V2` 等比送显，外层 `PlayerSurface` 负责适应或铺满：适应时使用窗口尺寸，铺满时根据媒体宽高和 rotation 放大 XComponent，再由居中的 Stack 裁剪超出部分。全屏或窗口变化会重新计算布局，不重建 decoder。旋转、翻转与 HDR 元数据仍由 Native 处理，UI 不再重复变换像素。

<a id="playback-diagnostics"></a>

#### 播放性能诊断

开启“性能诊断”后，播放窗口显示当前状态、位置/总时长、倍速、解码输出 Buffer 数、送显提交数、丢帧数、近似输出帧率、累计丢帧率、音频输出 Buffer 数、智能流畅/HDR Vivid 状态和软件解码回退状态。Buffer、OpenGL 和 Vulkan 模式还会显示送显次数、平均耗时和失败次数。Vulkan Surface 会进一步显示 NativeImage 等待、Buffer/fence 获取、导入/缓存、上一帧 GPU 等待、命令录制和提交阶段。计时范围包围 `VideoSink::Present()`，包括 Buffer 拷贝、OpenGL 绘制，或 Vulkan 外部 NativeBuffer 导入与提交；被丢弃帧只归还 Decoder Buffer，不计入送显耗时。

诊断快照还包含音画同步决策偏差及其均值/最大值、PCM 队列时长、AudioRenderer 设备待播时长、补静音回调次数、同步策略丢帧次数、系统音频中断次数/最近 Hint/当前状态，以及 Seek 处理完成和目标帧提交耗时。偏差在视频线程决定等待或丢帧前采样，正值表示视频 PTS 领先音频主时钟。它反映调度估计，不代表屏幕到扬声器的物理延迟。送显提交数同样只表示应用已向 Surface 或 NativeWindow 提交。`PlaybackDiagnostics` 在 Native 侧加锁聚合短期统计，PCM 水位和欠载次数使用原子变量；`getPlaybackInfo()` 每 250 ms 复制只读快照，不改变调度或送显顺序。开始新任务、停止、失败或新的 Seek 会重置不再适用的统计。

诊断的取数也刻意避开实时关键路径。帧数量、音频水位和欠载次数用原子变量更新；音画同步偏差按固定采样间隔汇总，避免每帧为了面板显示竞争同一把锁。Seek 分别记录“链路恢复完成”和“Seek 后第一个有效输出”：前者包含线程收尾、sink 等待、视频 Flush、Demuxer 定位及音频链路恢复，不代表视频 Decoder 一定重新创建；带视频媒体的后者是第一个不早于目标时间的视频帧提交，纯音频媒体则是第一个可播放音频输出处理完成。面板里的输出帧率是应用侧可观察的输出节奏，送显次数表示提交到 Surface 或 NativeWindow 的次数，二者都不能替代屏幕刷新率，也不能直接推导端到端视听延迟。

<a id="diagnostic-timeline"></a>

##### 操作时间线与耗时分布

设备诊断页的“操作时间线”可以展开、刷新和复制；生成诊断报告时也会包含当前保留的全部事件。每条记录包含序号、相对本次初始化的时间、阶段名、Seek 编号和对应媒体位置。时间线最多保留最近 128 条，播放结束后仍可查看，下一次初始化才清空。普通播放不会每帧追加一条事件，因此长视频不会持续堆积日志。

排查拖动后等待过长时，可以沿着同一个 Seek 编号看 `seek.begin → seek.workers.stopped → seek.codec.flush.ready → seek.demuxer.positioned → seek.await.output → seek.video.first.submit`。`seek.workers.started` 另记工作线程启动结果；线程可能先提交首帧再返回启动结果，所以两者按实际发生顺序展示。连续 Seek 会给新请求分配新编号，尚未等到首帧的旧请求会记为被替代。只有旧输出线程退出、Flush 和解封装定位完成后才开放首帧计时，旧线程的最后一帧不能提前结束新 Seek 的等待。

诊断快照另保留最近 512 次成功视频送显调用，读取快照时计算 P95 和最大耗时。P95 按升序样本的向上取整 95% 位次取值，不在每帧送显时排序。这里统计的是 `PresentVideoBuffer()` 同步调用耗时，包含相关等待和提交，不等于 GPU 执行结束或画面实际显示的时间。它适合判断偶发长等待，不能当作端到端显示延迟。

<a id="ab-frame-control"></a>

#### A-B 循环与单帧控制

在“更多播放选项”中点击“设置 A 点”记录当前播放位置，再点击“设置 B 点”启用循环。播放位置到达 B 点后，UI 调用结构化 `seekTo(A)` 回到 A 点；新的媒体、停止播放或清除操作会重置 A/B 点。B 点必须晚于 A 点，避免产生零长度循环。

“上一帧”和“下一帧”按媒体视频帧率计算单帧时间间隔，播放中会先暂停，再调用 `seekTo()` 定位到相邻帧，并保持暂停状态。暂停时 Seek/单帧操作会临时放行视频解码线程，丢弃目标时间之前的帧并立即送显目标帧，音频渲染器仍保持暂停，因此画面和进度会同步更新，诊断中的输出/送显计数也会变化。单帧操作先按帧率计算目标PTS，再从同步帧解码并过滤目标前的输出，暂停状态下也能显示目标画面。若媒体没有有效帧率，则使用 30 fps 作为安全回退值。

精确 Seek 依赖“从目标之前的同步帧重新解码”这一前提。长 GOP 文件里，用户选择的时间点通常不是可独立解码的 I 帧；解封装器先定位到前一个同步帧，播放器只把它作为恢复起点，目标前的视频帧以不送显方式归还，目标前的 PCM 则丢弃或按完整采样帧裁剪。这样画面不会先短暂显示 Seek 起点，音频也不会从目标之前的一小段开始播放。若文件本身缺少可用同步帧，Seek 只能按 codec 返回的失败结果结束，示例不会伪造一个错误的位置。

<a id="pip-background"></a>

#### 画中画与后台播放

“画中画”按钮使用 `@ohos.PiPWindow` 创建 `VIDEO_PLAY` 类型的系统 PiP 控制器，并复用播放器 XComponent 的 `XComponentController` 作为内容源。PiP 面板支持系统播放/暂停、快进和快退操作，状态变化会同步到 Native 播放器。设备不支持 PiP 或系统创建失败时，页面显示可识别的提示，不影响普通播放。

画中画启动期间收到新的暂停或继续操作时，以最新操作为准。画中画启动完成后同步当前状态。

“后台播放”开关控制 PiP 控制器的 `setAutoStartEnabled()`，同时决定 Native 是否在应用进入后台时暂停。开启后，用户返回桌面时系统可自动将当前视频切换到 PiP，Native 播放线程继续运行；关闭后不再自动进入 PiP，且进入后台会暂停音频、视频和同步调度，回到前台后自动恢复。无论开关状态如何，仍可手动点击“画中画”。

后台策略由`PlayerPictureInPictureController`统一维护，窗口可用且自动启动设置成功后才显示开启。创建或启动期间关闭开关会取消待处理请求；清理未完成时提示失败，不把保留的窗口对象视为可用。停止当前播放会关闭后台策略。页面、PiP与AVSession的暂停和继续均由命令控制器执行，以Native实际状态处理重复命令。

<a id="av-session"></a>

#### 系统媒体控制

开始播放文件后，`PlaybackSessionController` 按当前媒体是否含视频创建 API 26 的 `AVSession`，发布文件名、时长、队列前后项和 15 秒快进/快退间隔，然后激活会话。如果连续播放的队列项从纯音频切换到含视频或反向切换，控制器会先安全销毁旧会话，再按新的媒体类型创建会话。页面每 250 ms 将 Native 返回的状态、位置、时长和倍速同步给会话；控制器不另建时钟，也不保存第二套解码状态。

会话注册 `play`、`pause`、`stop`、`seek`、`fastForward`、`rewind`、`setSpeed`、`playNext` 和 `playPrevious` 回调。每个回调都复用页面已有的播放、暂停、精准 Seek、倍速和队列入口，因此仍然遵守 Seek 请求合并、A-B 边界、暂停状态和统一释放逻辑。系统控制发起队列切换时，页面先停止当前 Native 任务，等待完成回调，再销毁旧会话并启动目标项。主动停止、播放失败、没有下一项的自然结束以及页面退出都会停用并销毁会话。

该功能只使用设备本地媒体信息，不下载网络封面或额外资源。如果系统媒体服务拒绝元数据或状态更新，错误会记录到日志，但不影响本地播放；AVSession 是额外的系统控制入口，不是解码成功的前置条件。

<a id="playback-info"></a>

#### 播放状态与媒体信息

页面每 250 ms 调用一次 `getPlaybackInfo()`，展示播放器状态、目标倍速、当前位置/总时长、当前轨道组合和智能流畅状态。带音频媒体的位置由 AudioRenderer 实际取走的 PCM 更新；纯视频由成功送显的视频 PTS 更新。播放结束、失败或页面退出时停止定时器并清理状态文本、进度条和 HDR Vivid 水印。

点击状态栏右侧“信息”后，UI 调用 `getMediaInfo()` 获取初始化阶段冻结的媒体快照。Native 快照包含文件大小、时长、轨道数、视频编码/宽高/帧率/码率/Profile、音频编码/采样率/声道/码率、解码器模式、Dump 开关、Source Format Dump 和每条 Track Format Dump。`MediaInfoModel` 将常用字段格式化为分区行，同时保留原始 Format 文本，便于查看解封装器返回但 UI 未单独建模的字段。

在“信息 → 压缩样本检查”选择轨道，填写毫秒范围，再点击“读取样本”。“导出 CSV”保存本次结果。每行记录本次读取序号、PTS（微秒）、字节数，以及同步帧、配置数据和 EOS 标记。结果按解封装读取顺序显示，含 B 帧的素材可能出现 PTS 回跳。读到 EOS 时会额外列出结束标记。单次最多返回 100 行，并设有读取次数和扫描时限。检查使用独立文件描述符和系统解封装器，适用范围由系统支持的媒体源决定。 [样本检查实现](entry/src/main/cpp/sample/transcoder/napi/MediaInspectionNative.cpp)

媒体快照和实时播放信息职责分离：大段 Format 文本不会参与周期轮询；实时查询只读取原子状态，不持有 Codec 回调上下文，也不会影响音画同步和送显线程。

`Index.ets` 负责页面编排、文件选择、设置和播放器回调，播放状态集中在 `PlaybackViewModel`。ViewModel 处理 250 ms 状态轮询、进度边界归一化、Seek 预览、HDR Vivid 标记和智能流畅状态；`MediaInfoPanel` 展示分区媒体详情，`PlaybackProgressPanel` 负责状态栏、进度条、拖动回调和缩略图容器。新增播放状态或调整布局时，可在相应组件中处理。

Native 播放时钟和策略也按职责拆分：`PlaybackClock` 保存 AudioRenderer 时间戳、单调时钟锚点、已写入采样数和音频 Buffer PTS；`AvSyncController` 根据当前音视频时间、待播音频帧数和倍速计算等待时长及是否丢帧；`SeekController` 丢弃目标时间之前的视频帧，并在目标落在 PCM Buffer 中间时裁剪采样帧。`Player` 协调这些策略与 Decoder、Renderer 的生命周期，原有 Surface/Buffer、SYNC/ASYNC 和倍速行为不变。

视频输出通过 `VideoSink` 接口隔离送显方式。`SurfaceVideoSink` 只调用 Decoder 的 Surface 输出接口，将 Buffer 归还给解码器；`BufferVideoSink` 调用 `BufferRenderer` 把解码 Buffer 内容拷贝到 NativeWindow Buffer，透传 HDR/色彩元数据后再归还 Decoder Buffer。两者共享上层 PTS 调度、音画同步、Dump 和 HDR Vivid 码流检测逻辑，因此抽象不会改变 SurfaceMode 与 BufferMode 的业务行为。

`VideoPipeline` 和 `AudioPipeline` 封装对应解码链路的输入/输出线程创建、启动回滚、运行状态查询和 join。Pipeline 不持有 Decoder，也不决定 SYNC/ASYNC 算法；具体线程函数仍由 `Player` 提供，回调上下文和 ReleaseWorker 顺序保持不变。

<a id="player-lifecycle"></a>

#### 播放线程与释放生命周期

播放侧为存在的音频轨和视频轨分别创建输入、输出线程。输入线程只负责向解码器送入压缩帧，输出线程负责消费解码结果；`isAudioDone` 和 `isVideoDone` 只表示对应输出线程已完成，不再由输入线程修改，避免输入 EOS 早于输出 EOS 时提前释放资源。

`Player` 使用显式状态机约束生命周期：

```text
IDLE -> INITIALIZING -> READY -> PLAYING <-> PAUSED
                         |        |          |
                         +--------+----------+-> STOPPING -> IDLE
PLAYING/PAUSED <-> SEEKING；Seek失败 -> STOPPING
```

- `Init()` 只接受 `IDLE`，初始化期间进入 `INITIALIZING`，成功后进入 `READY`。
- `Start()` 只接受 `READY`，音视频线程启动完成后进入 `PLAYING`。
- `Stop()` 接受 `READY`、`PLAYING` 或 `PAUSED`；重复 Stop 在 `STOPPING` 状态下按幂等成功处理。
- `pause()` 只接受 `PLAYING`，`resume()` 只接受 `PAUSED`；二者不销毁当前解码资源。
- `seekTo()` 接受 `PLAYING` 或 `PAUSED`，处理期间进入 `SEEKING`；成功后恢复调用前的播放/暂停状态，失败后进入 `STOPPING`。
- 自然结束、主动 Stop 和错误清理都进入同一条 `STOPPING` 释放路径，资源释放完成后回到 `IDLE`。
- `getState()` 向 ArkTS 返回当前 `PlayerState`，非法状态调用会被拒绝，不再只依赖 `isStarted_` 等布尔量推断生命周期。
- `getPlaybackInfo()` 返回状态、目标倍速、媒体总时长、当前位置、音视频轨存在性和智能流畅可用性。带音频媒体的位置由 AudioRenderer 实际消费 PCM 时更新；纯视频由成功送显的视频 PTS 更新。查询读取原子快照，不持有 codec 上下文，也不参与音画同步或帧调度。
- `getMediaInfo()` 返回初始化阶段冻结的只读快照，包括文件大小、总时长、轨道数量、音视频常用参数、当前解码/输出配置、Source Format Dump 和全部 Track Format Dump。快照使用 `Player` 互斥锁保护，不读取 codec 回调上下文；播放器释放后仍保留到本次完成回调，UI 会在完成回调中清理显示。

NAPI 为页面起播提供 `playAsync(options, callback)`，并提供 `stop()`、`pause()`、`resume()`、`seekTo(positionUs)`、`seekToAsync(positionUs)`、`selectAudioTrackAsync(trackIndex)`、`getState()`、`getPlaybackInfo()` 和 `getMediaInfo()`。`play(options, callback)`及旧的九参数`playNative(...)`仍是同步兼容入口。每个环境的`NativePlayerSession`会串行化起播、Seek和切轨；操作期间收到Stop时先记为待处理，当前操作退出后再执行。`stop()`返回只确认请求已受理，完成回调才表示资源释放完毕。

`Player::Start()` 在解码线程启动完成后创建独立的 `ReleaseWorker`。该协调线程等待音频和视频输出均完成；媒体不存在某一轨道时，对应完成标志在启动前直接置为 true。完成条件满足后，协调线程执行以下释放顺序：

1. 将播放状态置为停止，并 `join` 音视频输入、输出线程。
2. 将 `CodecUserData::isDestroyed` 置为 true，使迟到的 codec 和 AudioRenderer 回调立即返回。
3. 释放 AudioRenderer、Demuxer、视频/音频 Decoder、BufferRenderer 和 AudioStreamBuilder。
4. 在 Decoder 已停止回调后清空 Buffer 队列并销毁 `CodecUserData`。
5. 解除 `Player` 内部互斥锁后再通知 ArkTS 播放完成，避免完成回调再次进入播放器时产生锁重入问题。

工作线程不再 `detach`，也不会从音频或视频输出线程内部直接释放播放器，因此不存在输出线程 join 自身的问题。下一次 `Init()` 会先回收已经结束的协调线程，确保上一轮资源完整释放后再创建新任务。音频 `renderQueue` 的写入、消费和水位等待统一由 `outputMutex` 保护，避免使用不同互斥锁读取同一队列造成数据竞争。

主动 Stop 不直接在 NAPI 线程销毁 decoder。`Stop()` 将状态切换为 `STOPPING`、停止工作循环并取消 Buffer 队列等待；各输出线程完成收尾后仍由 `ReleaseWorker` 执行上述释放顺序，避免 Stop 与自然结束并发形成两套资源销毁逻辑。

`PlayerStateMachine` 将 `IDLE -> INITIALIZING -> READY`、`READY -> PLAYING`、`READY/PLAYING/PAUSED -> STOPPING -> IDLE` 以及 `PLAYING/PAUSED <-> SEEKING` 定义为唯一合法迁移。`Player` 不再暴露全局单例，NAPI 模块通过环境实例数据持有一个独立的 `Player`，环境销毁时自动释放；所有 NAPI 操作先取得当前环境对应的播放器，避免跨环境共享媒体资源。转码侧的`NativeHandle`以移动语义独占SDK句柄，调用方显式`Close()`并检查销毁结果，析构函数只作为提前返回时的兜底。`TranscodeJob`把带版本号的唤醒信号共享给codec回调和GPU处理，工作线程在有新任务或状态变化时及时唤醒。

窗口资源的处理也遵守同一条释放边界。XComponent 和 `OHNativeWindow` 属于 ArkUI 框架，播放器只通过带 generation 的借用 lease 使用当前窗口；Surface 销毁时会先撤销这个可借用引用，异步送显线程在本帧结束后自然释放自己的 lease。这样 Surface 重建、停止播放和迟到的图形回调不会继续访问旧窗口，也不会由播放器错误地销毁框架所有的对象。

<a id="camera-recording"></a>

#### 相机采集与录制

录制由 ArkTS 相机能力和 Native 编码封装能力共同完成。默认 Surface 模式有两个 Surface；[Buffer 录制](#recorder-buffer-input)将编码 Surface 替换为 ImageReceiver，并显式复制 YUV：

- 预览 Surface：录制页 `Recorder.ets` 中 XComponent 的 surfaceId，用于显示相机预览。
- 编码 Surface：Native 视频编码器通过 `OH_VideoEncoder_GetSurface()` 返回的 `OHNativeWindow`，再由 `OH_NativeWindow_GetSurfaceId()` 转成 surfaceId，传给 CameraKit 的 `createVideoOutput()`，用于把相机帧送入编码器。

主页面通过录制启动控制器准备输出文件和Native资源。

```text
Index.ets
  -> RecorderLaunchController.launch() 登记待处理会话
     -> RecorderOutputController.open() 创建媒体库视频资源并打开输出文件
        -> recorder.initNative(options) 传入编码参数和输出描述符
        <- 将返回的Surface ID保存到CameraDataModel.outputId
     -> pushUrl() 将CameraDataModel传给录制页
```

录制页进入后，`Recorder.ets`调用`CameraSessionController.prepare()`。

1. `XComponent.onLoad()` 通过 `xComponentController.getXComponentSurfaceId()` 获取预览 surfaceId。
2. `camera.getCameraManager()` 获取 CameraManager。
3. `getSupportedCameras()` 选择相机设备。
4. `getSupportedSceneModes()` 确认支持 `NORMAL_VIDEO`。
5. `previewProfileCameraCheck()`为XComponent选择预览规格。
6. Surface模式通过`encoderProfileCameraCheck()`选择录像规格，并以`data.outputId`调用`createVideoOutput()`。Buffer模式通过`bufferProfileCameraCheck()`选择YUV规格，并以`data.outputId`调用`createPreviewOutput()`连接ImageReceiver。
7. `createPreviewOutput(preview, previewOutputId)`创建面向XComponent的预览流。
8. `createCameraInput()`创建相机输入，通过`open()`打开相机。
9. `createSession(camera.SceneMode.NORMAL_VIDEO)`创建`VideoSession`。
10. `beginConfig()`后加入相机输入、XComponent预览流和编码输入对应的输出流。
11. `commitConfig()`提交配置，核对生效的色彩空间及Buffer模式的帧率范围，再调用`start()`启动预览。

预览XComponent由ArkUI管理。Surface模式下，CameraKit通过Surface ID连接编码输入，Native持有对应的`OHNativeWindow`引用。相机停止供帧后，Native先销毁编码器，再释放窗口引用。Buffer模式下，`RecorderFrameReceiver`持有ImageReceiver，并在视频输入线程退出后释放。进入录制页前检查相机规格，Surface模式可以回落到默认规格或设备支持的第一个规格。录制过程中使用准备阶段选定的分辨率。

用户点击开始录制后，先启动Native，再启动相机录像输出。

```text
RecordingSessionController.start() -> recorder.startNative()
CameraSessionController.start()    -> VideoOutput.start()（Surface模式）
```

`recorder.startNative()`启动编码器及工作线程，开启录音时同时启动音频编码器和采集器。`VideoOutput.start()`让CameraKit开始向编码Surface输出录像帧。Buffer模式的YUV预览流在相机会话启动时已开始供帧，Native启动后从ImageReceiver读取并提交编码输入。

![录制管线](screenshots/recording-pipeline.png)

<a id="recording-stop"></a>

##### 录制停止流程

停止录制时：

1. Surface 模式下，UI 为 CameraKit 的 `frameEnd` 注册一次停止等待，并调用 `encoderVideoOutput.stop()`；Buffer 模式直接停止 CameraSession，不再产生新的 YUV 帧。
2. Surface 模式在录像流停止调用成功后等候 `frameEnd`，最多等待 5 秒。Buffer 模式在相机会话停止后即可继续。停止失败时先尝试清理相机，确认停止供帧后才进入 Native 收尾。
3. 调用 `stopBeginNative()` 关闭动态参数更新入口。开启录音时继续采集，直到 `stopEndNative()` 停止输入并提交音频 EOS。
4. UI 调用并等待 `stopEndNative()`。Surface 视频调用 `NotifyEndOfStream()`，Buffer 模式由输入线程停止供帧，提交空 EOS 后退出。视频 EOS 若带有样本，先写入对应输出再报告结束。Native 在编码输出排空后销毁封装器、编码器和采集器，EOS Buffer 由编码器销毁时回收。
5. `RecordingSessionController` 确认当前会话已记录 `native.released` 后关闭输出描述符，然后释放相机资源。对关闭成功的文件，使用独立的只读描述符校验元数据。
6. 停止按钮、系统返回键和页面隐藏共用同一个收尾任务。点击停止且获得结果时进入结果页，返回操作则退出录制页。

录制页还实现了两个图形/相机相关能力：

- HDR Vivid 场景下，根据能力选择 P010 格式，并尝试设置 `BT2020_HLG_LIMIT` 色彩空间。
- “编码控制”分组可选择关闭或自动视频防抖；自动模式先查询 `VideoSession` 是否支持 `AUTO`，仅在支持时设置，设备不支持不会阻断录制。
- 预览页支持双指缩放，通过 `PinchGesture` 调用 `videoSession.setZoomRatio()` 调节相机 zoom。

<a id="video-preprocessing"></a>

##### 编码前处理

编码前处理对应 API 26 的视频编码预处理器。当前设置页提供降采样、中心裁剪和目标帧率丢帧。降采样目标高度可选 360、480、720、1080，裁剪保留比例可选 50%、75%、90%、100%，默认仍为 720 和 75%。它们作用在编码器收到的相机 Surface 帧上，应用不需要先把每帧拉回 CPU 再处理。预处理器按配置在编码前完成丢帧、降采样或裁剪；降采样与裁剪互斥，丢帧可以和其中一种组合。

接口参数和使用说明见视频编码前处理 API 文档。

```text
CameraKit VideoOutput
        |
        v
OH_VideoEncoder_CreatePrimaryWithPreproc
        |-- dropToFrameRate
        |-- downsampling(width, height)  <互斥>  crop(left, top, right, bottom)
        v
       Encoded output
```

`VideoEncoder::ValidateVideoFeatureConfiguration()` 先校验目标帧率、裁剪矩形和输出尺寸，再用 `OH_AVCapability_IsFeatureSupported()` 查询 `VIDEO_ENCODER_PREPROC_DOWNSAMPLING` 或 `VIDEO_ENCODER_PREPROC_CROP`。通过后，`SetOptionalFormatFeatures()` 才把 `OH_MD_KEY_VIDEO_ENCODER_PREPROC_*` 写入 Configure 格式；关闭前处理时不写这些 Key。编码器直接使用 Native SDK 声明的前处理键。

<a id="preprocess-preview"></a>

###### 前处理可视化

录制设置中的“前处理示意”用深色矩形表示完整源画幅，绿色区域表示主路保留的内容，下方列出输入、主路和副路的目标尺寸与帧率。选择分辨率、裁剪比例或降采样高度后，示意随草稿立即更新。这是配置图，不是相机实时预览，也不会为展示效果额外创建解码器、相机输出或 CPU 图像拷贝。

`RecorderPreprocessModel` 同时负责图示计算、应用设置和录制启动时的副路尺寸计算，避免三处各算一套。缩放保持源比例、不放大，结果宽高取偶数；中心裁剪的左上起点也取偶数。例如 1920×1080 保留 75% 时，裁剪尺寸为 1440×810，起点为 (240, 134)，不会生成 YUV 不接受的 top=135。SDK 的右下坐标包含边界，因此实际传入 right=1679、bottom=943，不能把右下坐标也强制改成偶数。

副路目标高度独立选择，默认 720；副路使用完整相机源画面，不继承主路裁剪。选择比源画面更大的目标高度时，只保留源尺寸，不放大。示意中的数值是目标配置，是否支持还要经过设备能力检查和编码器 Configure，实际输出可在录制统计中核对。

三种配置的边界不一样：

- 原始画面不设置预处理 Key，编码器按相机输入尺寸和帧率工作。
- 降采样同时设置目标宽度和高度，目标尺寸不能大于相机输入尺寸，并且设备能力查询必须通过。
- 裁剪设置 `left/top/right/bottom` 四个坐标。YUV 4:2:0 输入要求左上坐标和裁剪宽高为偶数，设置模型会在生成中心裁剪矩形时自动对齐；Native 侧仍会复核参数，避免非法区域进入编码流程。
- 丢帧目标帧率必须低于相机输入帧率。输入为 30fps 时，设置页会禁用丢帧选项；设置模型也会把无效组合归一为“不丢帧”。

预处理后的尺寸会继续传到 Muxer 的视频轨道描述。比如主路输入是 1920x1080，裁剪区域是 1440x810，那么轨道登记的也是 1440x810；不能只改编码器 Key 而继续把原始尺寸写进容器，否则播放器会按错误的画面尺寸解释码流。

录制设置页根据 `deviceInfo.sdkApiVersion` 对 API 26 能力做前置门控。低于 API 26 时，编码前处理、丢帧和一入二出三项保持可见但置灰，提交设置时也会强制恢复为关闭状态；这样旧系统不会因为误传新 Key 而进入失败的初始化流程。Native 初始化的任一步骤失败都会统一销毁已经创建的编码器、Muxer、采集器和回调上下文，下一次录制不需要重启应用即可重试。

<a id="dual-output"></a>

##### 一入二出

“一入二出”由同一相机输入生成两个独立文件。它适合同时保存高质量归档文件和低分辨率预览文件，用户只需要配置一次相机输入，不需要创建两路 CameraKit 录像输出。主编码器通过 `OH_VideoEncoder_CreatePrimaryWithPreproc()` 创建并取得唯一的 CameraKit 编码 Surface；副编码器通过 `OH_VideoEncoder_CreateSecondaryFromPrimary()` 创建，复用主路帧，不申请第二个相机输入 Surface。每路编码器都有自己的回调上下文、输出线程、视频轨和 `Muxer`。当前设置页让两路共享大部分录制参数，副路主要改变输出尺寸：默认目标高度 720，可改为 360、480 或 1080，按源画幅比例计算且不放大；副路前处理单独配置，不沿用主路裁剪：

接口参数和 Primary/Secondary 关系见视频编码一入二出 API 文档。

```text
CameraKit VideoOutput -> Primary encoder (input Surface)
                         |              \
                         |               +-> Primary Muxer -> primary.mp4/flv
                         +-> Secondary encoder -> Secondary Muxer -> secondary.mp4/flv
Microphone -> one AAC encoder --(same encoded audio buffer)------------^ ^
```

副编码器的 `OH_MD_KEY_WIDTH`/`OH_MD_KEY_HEIGHT` 仍配置共享输入帧的尺寸，较小的输出尺寸写在副路自己的降采样参数中；Muxer 视频轨道则登记降采样后的实际输出尺寸。这样输入契约、编码输出和容器轨道描述不会混为一谈。当前设置页还没有提供副路独立的编码格式、码率或帧率，两路会继承本次录制的公共配置。

音频只编码一次。音频输出线程在归还 AAC Buffer 前，按顺序将同一个 Buffer 写入两个 Muxer；Muxer 不接管 Buffer，写入后仍由音频编码器归还原索引。停止时先停止 CameraKit，再向两路视频编码器发送 EOS，等待两路都消费 EOS 并退出输出线程。所有工作线程 join 后再结束两个 Muxer，之后按 **Secondary → Primary → Audio Encoder → Audio Capturer** 释放 codec 和采集器。主编码器在副编码器销毁前始终存活，避免副路回调访问失效的共享输入。

副路的轨道尺寸取预处理后的有效尺寸，创建视频轨道和设置预处理参数都会检查返回值。副路 EOS 发送失败会进入统一的中止收尾路径，同时取消等待中的队列，避免停止按钮一直等待。

两路的文件名和 fd 也彼此独立。主文件沿用当前录制资源，副文件由媒体库再创建一个资源；只有两路都完成封装后，UI 才关闭两个 fd 并返回录制页。这样主路成功而副路失败时，不会把一个尚未写完索引的文件当成完整录像交给媒体库。

这项能力只支持 API 26 的 Surface 异步编码。Secondary 不能单独创建，也不能调用 `GetSurface()`；创建和释放顺序必须保持 **Primary 创建 → Secondary 创建 → Primary 获取 Surface → 两路启动 → Secondary 先释放 → Primary 后释放**。设置页因此会在旧系统上置灰双路入口，并在提交前再次检查设备和编码器能力。

API 26、相机或编码器能力缺失时，初始化返回不支持当前录制配置，失败前创建的资源会统一释放。两个媒体库 fd 都在 Native 收尾和封装器写完索引后才关闭。

<a id="recorder-live-parameters"></a>

#### 录制中调整码率与请求关键帧

录像开始后，预览底部提供码率和关键帧控制。码率按钮在 10、20、30 Mbit/s 之间切换，点击“调整码率”后才下发；“请求关键帧”单独发送一次 I 帧请求，不同时修改码率。开启一入二出时，可以选择主路或副路，两个编码器的请求互不替代。相机分辨率、输入帧率、裁剪方式和是否开启双路仍属于启动配置，录制中不会自动重建这些资源。

页面调用 `updateParameters(sessionId, primary, bitrate, requestKeyFrame)`，NAPI 先检查类型、整数范围和会话 ID，再把请求交给 Native 工作线程。Recorder 持有会话生命周期锁，确认仍在录制且没有开始 EOS 收尾后，才选择相应编码器调用 `SetParameter()`。停止入口先关闭参数更新窗口，再排空编码器；旧页面尚未执行的请求若遇到新录制的会话 ID，会被拒绝，不会误改下一场录制。

返回成功只代表编码器接受了请求。录制诊断把已接受目标、近 1 秒输出码率和全程平均码率分开显示：调整后先看短时输出的变化，全程平均仍会保留调整前的数据。关键帧以输出 Buffer 的 flags 为准；面板区分“请求已接受”和“请求后检测到关键帧”，后者也可能是周期性关键帧，不证明由本次请求触发。设备不支持动态参数或状态已变化时，控件显示失败，原录制继续；参数请求值与返回码仅在实时诊断中展示。

<a id="recording-session-results"></a>

#### 录制时间线、历史与结束结果

点击停止后，页面先显示“正在收尾”，停止按钮不能重复触发。相机停止输出之后，Native 向主、副视频编码器及音频编码器发送 EOS，等待输出线程处理完普通输出并读到EOS，再释放封装器和编码器；视频EOS Buffer由编码器销毁时回收，音频保留原有Free调用。ArkTS 等到 Native 释放完成后才关闭媒体库文件 fd，最后释放相机并进入结果页。返回键也复用这份收尾任务；页面退到后台时先收尾并保存，避免收尾期间突然切换到结果页。

结果页可以播放主文件、副文件，并显示基本收尾状态及从成品读取的文件信息。“最近录制”的新记录增加“结果”入口。结果页参数只在页面跳转时传递，不持久化为诊断报告。旧历史没有会话 ID 时，保留原来的播放入口。启动失败或录制时间不足一秒也会保留结果记录，但不会把空文件当成可播放成品。

时间线使用相对初始化开始的单调时钟，包含以下阶段：

| 阶段 | 记录的含义 |
|---|---|
| 初始化开始/结束 | 创建和配置资源的过程，结束事件保留返回码 |
| 编码器、相机启动 | 分开记录，便于看出编码就绪之后相机多久才开始送帧 |
| 主路、副路、AAC 最早的输出 | 排除 Codec Config 和 EOS 后，第一次获得媒体数据 |
| 停止请求、相机 frameEnd | 分清用户请求停止、相机停止调用和尾帧事件；等不到尾帧时单独标为超时 |
| 主路、副路、音频 EOS | 视频线程读到EOS并完成记录后确认收到EOS；音频保留原有处理及Buffer归还逻辑，不能仅凭线程退出判断 |
| 排空、封装器释放、Native 释放 | 排空超时仍会继续清理，但会保留 timeout 或 ended_without_eos，不能算完整收尾 |
| 文件关闭、相机释放 | 关闭 fd 失败另记事件，后续清理照常进行 |

时间线最多 128 个阶段，重复阶段只保留第一次；动态参数记录沿用自己的 128 条上限。两者都不按帧追加，不保存图像或音频 Buffer。结束原因区分用户停止、空间保护、启动失败、输出写入失败和 EOS 超时。异常详情仍保留在 failure 与相应阶段里，避免只留一句“已结束”。

时间线和详细指标只用于录制进行时的实时诊断；录制结束后不再生成或保存诊断 JSON/TXT，设备页的会话报告也不再拼入录制数据。最近录制保存文件URI、时间、时长、收尾状态和逐路成品校验结果，不影响已生成的录像及编码码流 Dump。

Native释放Muxer并关闭输出fd后，`RecordingSessionController`为每段主、副路分别调用`RecordingMetadataReader`。提取器使用独立只读fd，读取尺寸、音轨存在性、时长和文件大小；先释放提取器，再关闭fd。`RecordingOutputValidation`比较请求输出尺寸、声音开关、排除暂停后的录制时长及Native最终文件大小。时长允许max(1.5s, 预期时长的10%)偏差，文件大小与最终统计值逐字节比较。

收尾状态与校验结果分别保存：正常收尾不代表参数一致；校验区分一致、有差异和无法校验。缺少必需字段、能力不可用、关闭失败或提取失败会保留错误详情和文件关联，不删除成品，不以请求值填补实际值。检查结果随各段历史保存。若正式历史保存失败，再次打开最近录制时会从待恢复会话中找回已写入的逐路校验结果。旧历史仍可读取。API 26提取有3s超时，较早API使用普通异步接口。容器元数据不证明HDR Vivid码流或整段音画正确。

在录制结果页点击“验收成品”，可逐段抽样解码主路和副路文件。每个文件检查起点、中点和接近片尾的位置，对照目标 PTS 和实际解码的 PTS。点“检查完当前文件后停止”可跳过剩余文件。抽样结果在当前页显示，原有的尺寸、音轨、时长和文件大小校验仍在元数据区域。 [录制成品验收](entry/src/main/ets/controller/RecordingAcceptanceController.ets)

<a id="recording-segments"></a>

#### 按时长或大小分段录制

录制设置可以把每段限制为 60／180／300 秒、256／512／1024 MiB，也可以分别选择“不限”。该功能仅对 MP4 开放。任一已启用的限制达到后触发切段；双路录制按较大的文件检查，并同时切换两路。文件大小每秒检查一次，因此这是切段触发值，不是精确的字节上限。

`RecorderSegmentController` 判断切段条件并汇总结果。录制页先停止相机投喂，再请求 codec EOS、排空音视频输出、结束封装，等待 Native 释放后才关闭 fd。下一段由 `RecorderLaunchController` 与 `RecorderOutputController` 创建相机、codec 和文件。每段都由独立编码会话生成 MP4，不在任意压缩包处切断，也不向上一段追加内容。重新初始化期间会有短暂录制间隔。

点击“保存”时授权创建图库首段。后续自动切段写入应用私有目录，在“最近录制”打开这次录制的结果即可逐段播放。

每段完成后，`RecordingHistoryModel` 立即按录制组 ID 保存文件关联。历史列表显示为同一次录制，结果页列出各段的主路／辅路播放入口；总时长不计段间间隔。后续初始化或空间不足时，已经完成的段继续保留，当前结果提示不完整。手动结束、返回或页面隐藏都会先设置结束标记，并等待在途切换，避免退出后又启动一段。

已经完成的 MP4 可独立打开。进程被杀仍可能损坏正在写入的那一段；这里没有修复残段或无缝分段。录制中动态调整的码率属于当前 Native 会话，下一段使用已应用的录制配置。新录制达到 1,000 段后正常结束。旧记录中的有效分段全部保留，结果页每页显示 20 段。

<a id="recorder-audio-storage"></a>

#### 音频诊断与存储保护

音频诊断中的采集回调只累计字节数和缓存长度，按 S16LE、实际配置的声道数换算样本帧及待编码时长；不会在回调里写报告或操作界面。编码输入 PTS 按已成功提交的样本帧生成，单位为微秒，每次初始化重新从零开始。同步和异步 AAC 输出共用同一段封装、计时、归还逻辑，避免一条路径漏记副容器写入或漏还 Buffer。

| 音频指标 | 使用边界 |
|---|---|
| 已采集样本帧、待编码 PCM 毫秒数 | 样本帧包含同一时刻所有声道，不能直接当成单声道采样值计数 |
| AAC 输出帧数、最近一秒码率、距最近输出时间 | 排除 Codec Config 和 EOS；统计反映应用处理输出的节奏 |
| 音频减主/副视频的首帧与最近 PTS | 视频各路以自己的首帧归零，差值描述相对时间线进度，不是实际音画延迟或口型偏差 |
| AAC 写主/副容器的耗时与失败次数 | 两个容器分别统计 mean/P95/max；写入失败和 Dump 自行关闭分开处理 |

存储摘要会估算“距存储保留线还有多久”。估算至少等三个增长区间、累计 3 秒后才显示，使用最近最多 5 个区间的主文件、副文件及 Dump 合计增长。双路不把同一个卷的空闲空间加两遍；取较小可用空间配合合计增长，属于保守估计。容器缓存、短时码率变化、其余应用写入和存储位置差异都会影响结果，显示值不能保证还能录这么久。空间查询失败、增长暂时为零或样本不足时显示“--”。

录制设置中的“空间不足时安全停止”默认关闭，可随配置和预设保存。开启后，当可用空间低于 256 MiB 与预计 10 秒增长量中的较大值时，只触发一次普通停止流程，继续发送 EOS、排空、释放封装器和关闭文件。它不会直接销毁仍被相机写入的编码器。每秒查询仍有间隔，估算也可能滞后，不能保证任何情况下都不会写满；正式媒体写入失败时走错误收尾，原因通过实时诊断和结束结果展示，不生成录制诊断报告。Dump 自己的限额、低空间和写入失败只关闭 Dump，不自动算成录像文件失败。

空间估算使用系统运行时长计算两次采样的间隔，避免自动对时或手动校时放大估算写入速率。

<a id="recorder-controller-ownership"></a>

#### 录制页面怎样分工

录制预览页只保留 Surface、控件和状态投影，准备、开始、录制中、收尾、结束/失败使用一套阶段枚举，不再靠按钮文字推断录制状态。相机启动是异步操作，准备或启动期间返回也会等待在途操作，再按顺序清理它们创建的资源。

只预览、未尝试开始录制就退出时，应用确认 Native 录制器、相机和输出文件都已释放后，请求系统删除本次预建的图库条目，并跳过零时长的历史记录。用户取消或系统拒绝删除时，条目留在图库中，页面仍处于活动状态时会显示提示。录制启动失败、相机失败或已有部分输出时，应用仍保留失败结果。

录制页在启动 CameraKit 前，将输入 Surface 或 ImageReceiver 的借用登记到当前 Native 会话。编码失败时，Native 停止工作线程并保留相机输入资源。页面确认相机停止供帧后再调用 `stopEndNative()`，由 Native 完成释放。

同一应用存储目录下的历史实例共享状态，读取、修改和保存串行执行。保存最多尝试两次，失败后结果页提示历史尚未保存，待保存变更留在当前进程。返回录制页会重新读取并重试，读取恢复时先合并旧历史再保存。尚未落盘就结束进程，仍可能丢失这些待保存变更。

播放历史初始读取或重新读取失败时，保留已知历史和新进度，暂停写入并返回保存失败。无效JSON以及`{}`、`null`等非数组根节点也按读取失败处理，不会被下一次进度保存覆盖；当前不自动修复损坏原文。间隔5秒后，进度更新或完成标记会自动重读，并发请求共用一次读取；最终flush会立即尝试恢复。尚未读出的记录也保留完成操作，读取到合法数组后合并旧记录、待保存进度及完成标记再落盘。同一文件后续的新播放进度会取代旧完成标记，持续读取失败期间不覆盖旧历史。

普通进度保存每轮最多尝试两次；失败后退避5秒，期间只合并内存中的最新进度，不重复写入或打印保存警告。到期后的进度更新会重新尝试，保存成功后清除退避。明确停止、后台收尾、完成标记和最终flush可立即重试。自然结束不依赖页面缓存时长，始终在独立异步任务中保存完成标记并执行最终flush；缺少时长时先读取Native完成快照，为没有进度记录的短媒体补建已完成记录。存储等待不阻塞界面清理或队列续播。最终保存仍失败时保留待保存快照并记录警告，进程退出前未落盘的变更仍可能丢失。

播放或准备期间选择文档、媒体库文件、历史记录或录制成品时，先停止旧任务，其进度始终绑定实际播放路径；旧任务完成后才切换路径并启动最后一次选择。连续选择会替换待播目标，清空队列、离页或停止可取消尚未启动的续播。普通来源选择仍遵守“恢复上次播放位置”开关，队列切换继续从头播放。停止请求等待Seek结束后会重新核对播放代次，不能误停后续新播放。

录制历史读取成功但JSON损坏或根节点不是数组时，先将原文写入同一Preferences的独立`entries_corrupt_<时间戳>_<序号>`键并flush，确认备份成功后才恢复写入。同一进程、同一存储目录的实例会核对并复用内容仍匹配的备份；原文变化、备份丢失或备份内容变化时新建备份，保留已有备份。备份失败时保留原始数据和内存待保存变更，重新加载时重试。分段录制的后续保存成功会同时落盘共享历史中的待保存变更，因此结果页会清除先前的未保存提示；没有明确保存结果时保留原状态。

播放输入文件等Native释放后才关闭。关闭成功或返回EBADF后才结束待处理会话并释放任务租约；非EBADF错误保留File、租约和待处理会话，阻止后续媒体任务并提示重启应用。同一进程不重试关闭结果不明的描述符；手动切换队列、自然续播和播放错误恢复均停止。

主、副输出fd都要等Native释放后关闭。关闭成功或返回EBADF才清除对应fd；非EBADF关闭错误保留fd、任务租约和待处理会话，提示重启应用。同一进程不重复关闭结果不明的fd，避免误关已经复用的描述符。历史保存结果与文件关闭状态分别展示，不把保存失败当成媒体编码失败。

录制资源释放后，应用先保存补写历史所需的成品信息，再归还录制租约。历史落盘成功后移除待补写登记。若历史保存失败，下次打开录制页时会按会话 ID 重试写入并去重。待补写登记保存元数据校验前的成品位置、时长和完成状态。

成品校验先释放元数据提取器，再关闭文件描述符。提取器释放失败时，应用保留提取器和描述符直至进程退出。文件关闭结果不明时，应用保留文件句柄。两种情况都会提示重启后再开始媒体任务。读取和清理均失败时，校验结果保留原始读取错误。

录音采集器释放失败时，录制诊断保留 SDK 错误码。采集器及停用的回调上下文保留到进程退出，应用提示重启后再执行媒体任务。

录制历史按录制时间保留最近 30 条，补写记录使用同一规则。分段组按首段录制时间排序。

| 文件/组件 | 职责 |
|---|---|
| `CameraSessionController` | 持有 CameraInput、预览输出、编码输出和会话，处理准备、启动、停止、缩放与幂等释放 |
| `RecordingSessionController` | 串起 Native 收尾、fd 关闭、基础结果和历史保存；重复停止共用同一个 Promise |
| `RecorderDiagnosticsController` | 每秒读取只读快照、计算剩余时间、检查空间保护，退出时注销定时器 |
| `RecordingMetadataReader` | 用独立 fd 异步读取成品信息，保证提取器和 fd 在 finally 中释放 |
| `RecorderPage` | 持有最近录制列表和刷新请求，Index 只通知刷新，不再读写录制历史 |
| `RecordingResult` | 展示本场或历史文件的基础结果、读取成品信息并发起播放，不加载持久化诊断快照 |

播放侧仍由现有播放控制器管理。结果页选择播放时，只把用户选择的 URI 交回 Index 的既有播放入口；录制控制器不创建播放器，也不改变 Surface、Buffer、OpenGL、Vulkan 之间的选择。



<a id="recorder-diagnostics"></a>

#### 录制实时诊断

录像开始后，预览顶部每秒刷新一份摘要，显示主路和副路的近 1 秒帧率、视频码率及容器文件大小。点击“展开录制诊断”可以查看下列明细，详细区独立滚动，不改变相机 Surface 的尺寸；停止按钮和动态参数控件仍放在底部。退出录制页后不再展示详细诊断，历史只保留基础结果，不生成诊断报告。

| 观察内容 | 数据来源和读法 |
|---|---|
| 目标、短时、全程码率 | 已接受目标来自 Configure 和成功的 SetParameter；近 1 秒使用视频输出处理时的单调时钟与字节数；全程平均使用成功写入 Muxer 的视频数据与 PTS 跨度。短时相对目标偏差便于比较，不作为编码质量或码率达标判据。 |
| 输出节奏 | 显示近 1 秒帧率、距上一帧时间、最长输出间隔和 PTS 回退次数。预期帧率使用前处理丢帧目标，未配置时使用输入帧率；因此主动从 60 fps 降到 30 fps 不会按 60 fps 判断异常。 |
| 关键帧和动态参数 | 统计关键帧数量、最近关键帧 PTS、相邻关键帧间隔、已接受的请求数、接受/失败次数，以及从最近一次接受请求到观察到关键帧的时间。请求未等到后续关键帧就结束录制时，保留“未检测到”的状态。 |
| 取输出和写入阶段 | 显示取输出等待、Muxer 写入、Dump 写入和应用持有输出 Buffer 的耗时。每项给出样本数、平均值、P95、最大值，不再统计共享队列深度或驻留时间。 |
| 文件和 Dump | 显示容器文件大小、最近采样区间的增长速度、文件所在存储的可用空间，以及 Dump 写入状态、字节数和停止原因。空间查询失败显示未提供，不当作空间已耗尽。 |
| 配置和实际结果 | 请求配置、初始化时编码器返回的尺寸/帧率/码率、输出统计分别展示。返回描述缺少的字段显示未提供；没有解析码流的尺寸和 HDR 元数据时，明确标注未确认。 |

近 1 秒统计反映应用处理编码输出的节奏，包含工作线程调度和下游写入的影响。启动不足 1 秒时按已经过去的时间计算，早期样本会有波动；超过 1 秒没有新输出，短时码率和帧率自然归零。全程平均按视频样本 PTS 计算，与墙钟窗口的口径不同。文件增长还包含音频、容器头和索引，也会受写入缓存影响，不能直接拿它代替视频码率。

输出不足 1 秒或刚调整码率时，不宜只凭一次低帧率判断异常。面板在已积累足够输出后提示帧率偏低，连续超过 1 秒未处理到新帧时提示等待输出；这些提示没有宣称是编码器丢帧。低空间默认只提醒；开启“空间不足时安全停止”后，才按前文的保留空间策略触发正常收尾。Dump 自身仍按原有 128 MiB 保留空间和限额策略收尾，达到大小/时长上限或写入失败只关闭 Dump。

耗时统计的平均值和最大值覆盖本场录制，P95 只计算最近 256 次样本，读取快照时才排序。短时输出窗口最多保留 1024 个时间/字节样本，不保留 Buffer 和像素内存，长时间录制不会持续扩大诊断记录。文件和空间至多每秒采样一次，结束时额外读取文件尾部更新后的大小。

同步和异步模式均由录制工作线程测量取输出等待，只记录成功取得 Buffer 的样本；超时或取消返回空不计入。共享 `CodecBufferQueue` 仅负责入队、出队和取消唤醒，不包含诊断计时。普通输出的“应用持有输出Buffer”从成功取到Buffer起计，到归还完成结束；视频EOS计到结束记录完成，不包含后续Destroy耗时。取输出等待包含等下一帧的正常时间，不等于编码计算耗时；Muxer 时间也可能包含等待并发音频写入。空 EOS 和 Codec Config 不计入短时视频帧率及关键帧统计，阶段耗时仍可包含它们的处理。没有启用 Dump 时，对应的无样本项显示未提供。

`RecorderStreamMetrics` 负责分路短时窗口和关键帧状态，`RecorderOutputStats` 统一累计统计与只读快照，`StageTiming` 保存有界耗时样本。`RecorderLiveDiagnosticsModel` 只格式化数字和提示，不调用编码器，也不改变 EOS、Buffer 归还或 Muxer 收尾顺序。面板标明编码器描述来自初始化查询，避免把启动时返回的码率误当成动态调整后的码率。

#### 录制配置怎样落到两条编码路径

<a id="recorder-options"></a>

录制设置页保留用户选项，Native 侧再把它们翻译成 codec 配置。`RecorderLaunchController` 在启动前将已应用的设置组成 `RecorderOptions` 快照，调用 `recorder.initNative(options)`，不再用几十个位置参数表达一场录制：

| 分组 | 内容 |
|---|---|
| `video` | MIME、codec name、相机源尺寸/帧率、码率、像素格式、HDR、同步模式和 `bufferInput`（`false` 为 Surface，`true` 为 Buffer） |
| `audio` | `enabled`声音开关、采样率、声道数、码率和采集延迟模式 |
| `preprocess` | 前处理方式、降采样宽高、丢帧目标和裁剪坐标 |
| `secondary` | 是否开启副路、副路 fd 和目标尺寸 |
| `dump` | 是否保存码流、主副路路径、大小和时长上限 |
| `output` | 主文件 fd 和容器格式 |

`ParseRecorderOptions()` 在 JS 线程检查分组和字段类型，拒绝缺字段、非有限数、越界整数、非法 fd 和无效限额，再复制进 `SampleInfo` 交给异步初始化任务。后续在 UI 改选项不会改变已经入队的配置。解析层只校验数据契约，设备是否支持尺寸、帧率和前处理组合仍由能力查询及 Configure 决定。

Native 不关闭由 ArkTS 打开的主、副文件 fd。初始化和路由成功后，录制页负责等待 Native 收尾再关闭；未能进入录制页时，启动控制器回收已初始化会话和 fd。结构化参数没有改变这套所有权，也不会把 codec Buffer 指针暴露给页面。

一次录制初始化的大致顺序如下：

```text
录制设置草稿
    ↓ 应用时统一校验
CameraDataModel
    ↓ RecorderLaunchController → recorder.initNative(options)
ParseRecorderOptions（字段校验并复制快照）
    ↓
SampleInfo（源尺寸、前处理参数、输出 fd）
    ↓
VideoEncoder::Configure + Muxer::Config
```

视频宽高和帧率描述的是 CameraKit 送入编码 Surface 的源帧。前处理产生的有效尺寸另行计算：降采样使用 `downsamplingWidth/Height`，裁剪使用 `cropRight - cropLeft + 1` 和 `cropBottom - cropTop + 1`。编码器的 Configure 格式保留源帧宽高，Muxer 的视频轨道则写有效输出宽高，避免编码输入约束和容器显示尺寸混成一组值。

丢帧设置也有明确边界。目标帧率为 0 表示关闭；大于 0 时必须小于相机输入帧率。当前设置页在 30 fps 输入时不提供可用的丢帧目标，切换回 30 fps 会把草稿值恢复为“不丢帧”，因此不会出现“页面显示可选、提交后又被 Native 拒绝”的情况。

#### 一入二出的启动、输出和收尾

双路模式由CameraKit向Primary的一个Surface供帧，再由codec服务从Primary派生Secondary。Recorder 保存两套编码上下文和两套输出线程，但只保存一个相机编码 Surface：

1. 创建主 `Muxer`，添加主音视频轨。
2. 根据主配置创建 Primary；如果开启双路，再从 Primary 创建 Secondary。
3. 为副路复制一份 `SampleInfo`。副路的 Configure 仍使用共享输入尺寸，较小的输出尺寸通过副路降采样 Key 表达。
4. 只从 Primary 调用 `GetSurface()`，把得到的 SurfaceId 交给录制页的 CameraKit `VideoOutput`。
5. 分别 Configure、Prepare、Start 两个编码器和两个 Muxer。
6. 主、副输出线程分别处理自己的 video Buffer、PTS、EOS 和 `FreeOutputBuffer()`。

停止顺序与启动顺序相反，但会先排空数据：

```text
停止 CameraKit VideoOutput
        ↓
Primary / Secondary 视频 EOS
        ↓
音频输入线程结束，AAC EOS
        ↓
等待两个视频线程和音频线程退出
        ↓
Destroy 两个 Muxer
        ↓
释放 Secondary，再释放 Primary
        ↓
释放 AudioEncoder、AudioCapturer 和回调上下文
```

资源释放前先排空输出。输出线程仍可能持有 codec Buffer 时不能销毁编码器；Secondary 还依赖 Primary 的共享输入时也不能提前释放 Primary。当前 `Muxer::Release()` 直接调用 `OH_AVMuxer_Destroy()`，不额外调用`OH_AVMuxer_Stop()`；fd 的关闭仍由录制页负责，Native 不会关闭调用方传入的文件描述符。

#### 双路音频为什么只创建一个编码器

一入二出只复制视频编码路径，音频没有第二个采集器或 AAC 编码器。音频输出线程拿到一个 AAC `OH_AVBuffer` 后，先写入主 Muxer，再写入副 Muxer，两个写入都成功后才按原 `bufferIndex` 归还给 AudioEncoder。`Muxer::WriteSample()` 只读取并写入 Buffer，不接管其所有权，因此两个目标可以在同一线程中顺序消费这一份编码结果。

这个约定决定了三个限制：不能在第一个 Muxer 写完后立即归还 Buffer；任一 Muxer 写入失败都必须进入统一中止流程；两个输出文件的音频时间戳来自同一份 AAC 数据，不在副路重新计算。若后续要支持异步音频分发或设备不允许重复读取同一 Buffer，应先复制数据，再让两个Muxer分别消费各自的副本。

#### 录制初始化失败后的资源释放

初始化阶段任何一步失败都可能只创建了部分资源，例如主 Muxer 已创建、副 Muxer 尚未加轨，或者 Primary 已准备而 Secondary 配置失败。Recorder统一唤醒收尾线程：停止新输入，取消队列等待，等待已经创建的输出线程退出，然后按 `Muxer -> Secondary -> Primary -> AudioEncoder -> AudioCapturer -> CodecUserData` 的拥有关系释放。ArkTS 只有在 Native 收尾完成后才关闭主、副 fd。

真机验证时建议把单路和双路分开记录：检查主、副文件是否都能播放，视频轨宽高是否等于各自有效输出尺寸，两个文件的音频是否从同一时间点开始，停止后是否还能重新创建下一次录制。再分别覆盖 Async/Sync、MP4/FLV、H.264/H.265、30/60 fps、HDR Vivid 和 API 26 以下设备。这样可以区分“编码能力不支持”和“文件收尾或 fd 管理错误”。

##### 录制声音与Buffer像素处理

“录制声音”默认开启。关闭后只检查和请求相机权限，Native不创建音频采集器、AAC编码器和音频工作线程，主、副Muxer都不添加音轨；停止时也不发送或等待音频EOS。此选项对Surface、Buffer、双路和各段独立生效。旧配置没有该字段时仍默认录音。

Buffer模式可开启灰度和AVCODEC水印。`SubmitVideoInputImage()`先按编码器stride/sliceHeight复制NV12，再调用`RecorderFrames::ApplyEffects()`，最后提交输入Buffer。灰度只将有效UV像素置为128；水印在左上角有效Y区域写入5×7点阵及黑色底框。处理前检查容量和偶数尺寸，不改写行尾或补齐行。相机Image和预览Surface保留原图。三个选项追加到29项录制快照；25/26项旧快照仍可读取。

##### 播放与录制计时

纯视频和音频时钟尚未可用时，`VideoFramePacer`以首帧PTS和`steady_clock`建立基准，按PTS间隔及倍速计算送显期限。暂停、恢复、Seek和倍速变化使基准失效；条件变量可被停止唤醒。有音频时间戳时继续以音频时钟同步，等待同样可被控制操作打断。`RecordingClock`用`getUptime(STARTUP)`计算录制经过时间，暂停期间不累计；分段阈值沿用这条时间线。文件名和`recordedAt`继续使用实际日期。

<a id="recorder-buffer-input"></a>

#### 相机 Buffer 输入录制

录制设置的“视频编码输入”提供 Surface 和 Buffer 两种选择。Surface 为默认值，相机帧直接进入编码器输入窗口；Buffer 则演示由应用获取原始图像、填充 `OH_AVBuffer` 并调用 `PushInputBuffer()`。同步／异步是独立选项，决定编码 Buffer 的获取方式。

Buffer输入录制时，页面提供“抓拍”。点击后 `captureFrame()` 在NAPI工作线程登记请求，视频输入线程在提交下一帧前复制编码输入Buffer中的NV12像素，去掉行尾跨距填充后唤醒等待方；等待上限为一秒，暂停、停止或Surface输入直接返回失败。Native在工作线程把它转成不透明RGBA，ArkTS用这份数据创建PixelMap，编码为质量92的JPEG，再由用户选择保存位置。抓拍复制发生在编码输入Buffer归还之前，不改变送入编码器的像素，也不影响录制时间线。

```text
CameraKit VideoSession
    ├─ PreviewOutput → XComponent（页面预览）
    └─ YUV PreviewOutput → Native ImageReceiver
                               ↓ ReadLatestImage
                         视频 Buffer 输入线程
                               ↓ 按行跨度和色度排列复制为 NV12
                         编码器输入 OH_AVBuffer
                               ↓ PushInputBuffer
                         视频编码输出 → 原有 Muxer → MP4 / FLV
麦克风 → 原有 PCM / AAC 链路 ────────────┘
```

| 入口 | 作用 |
|---|---|
| `CameraSessionController.configure()` | Buffer 模式查询 YUV 预览 Profile，检查能否同时添加显示预览和取帧预览；提交相机会话后配置 30fps |
| `Recorder::CreateVideoEncoder()` / `GetCameraInputSurfaceId()` | 不申请编码输入 Surface；创建 `RecorderFrameReceiver`，将接收 SurfaceId 交给相机 |
| `Recorder::VideoEncInputSyncThread()` | 获取最新 Image，主动调用 `VideoEncoder::GetInputBuffer()` 查询编码输入 Buffer，再填充并提交 |
| `Recorder::VideoEncInputAsyncThread()` | 获取最新 Image，从 `inputBufferQueue` 读取 `OnNeedInputBuffer` 回调提供的 Buffer/index，再填充并提交；不调用同步 Query/Get 接口 |
| `Recorder::SubmitVideoInputImage()` | 只处理已取得的 Buffer：检查输入布局、复制像素、计算 PTS 并 Push，不选择同步或异步模式 |
| `RecorderFrameReceiver::Copy()` | 读取实际 NativeBuffer 格式及 plane offset、rowStride、pixelStride，转换 NV12／NV21／平面 YUV420 到编码器要求的 NV12，并校验两侧容量 |
| `Recorder::SendBufferVideoEndOfStream()` | 相机停止后置位`videoInputStopping_`，唤醒并join输入线程；输入线程提交EOS，输出线程继续排空 |
| `VideoEncInputSyncThread()` / `VideoEncInputAsyncThread()`的EOS分支 | 分别通过主动查询或输入回调队列取得Buffer，设置空EOS属性、提交、打印退出日志并break；失败时终止录制 |

`StartVideoInputThread()` 在启动时选择一个输入线程，线程内部不再通过统一的取 Buffer 函数切换模式。同步和异步示例分别标记为 `recorder_video_buffer_input_sync`、`recorder_video_buffer_input_async`；EOS 示例分别标记为 `recorder_video_buffer_eos_sync`、`recorder_video_buffer_eos_async`，可独立提取到开发资料。`videoInputStopping_`只请求Buffer视频输入停止。两条输入循环收到请求后先提交EOS再break，不再等待相机图像，因此暂停中或暂无图像时也能停止。此时`isStarted_`保持为true，让输出线程继续排空；若用它停止输入，输出也会提前结束。故障和释放先清零`isStarted_`，输入线程直接退出，不补发EOS。两条输入路径共用相机图像读取、像素复制和PTS计算，视频输出仍由 `VideoEncOutputSyncThread()` 和 `VideoEncOutputAsyncThread()` 分别获取 Buffer。

编码和解码的同步取Buffer接口采用相同约定：`GetInputBuffer(info, timeoutUs)`和`GetOutputBuffer(info, timeoutUs)`返回`int32_t`错误码，Buffer、索引和属性保存在`CodecBufferInfo`中。`AVCODEC_SAMPLE_ERR_OK`表示成功，`AVCODEC_SAMPLE_ERR_AGAIN`表示暂时无Buffer，由线程检查运行状态后重试；其余错误结束本次录制。输出查询连续遇到格式变化时也返回`AGAIN`，避免递归或在封装内部无限等待。停止期间仍继续读取输出，直到收到各路EOS或收尾超时。

输入布局的读取时机与解码首帧相对应：同步输入线程取得第一个Buffer后调用`InitSyncVideoInputContext()`，异步模式在第一次`OnNeedInputBuffer`回调中读取`OH_VideoEncoder_GetInputDescription()`。两者都读取实际`VIDEO_STRIDE`、`VIDEO_SLICE_HEIGHT`和`PIXEL_FORMAT`，不从分辨率推算跨距。输入布局保存在`CodecUserData`的`inputWidthStride`、`inputHeightStride`和`inputPixelFormat`中，与输出格式字段分开，防止输出格式回调覆盖拷贝参数。后续帧复用这份布局，校验NV12、尺寸和容量后再复制图像。

主路的四个视频输入、输出线程均使用无参成员函数，与播放器解码线程保持一致。一入二出的副路输出放在`recorder/output/video/RecorderSecondaryOutput.cpp`，分别由`SecondaryVideoEncOutputSyncThread()`和`SecondaryVideoEncOutputAsyncThread()`处理自己的编码器和回调队列；主、副路共用封装、Dump和归还Buffer的处理规则，各自记录EOS。`VideoEncoder::Stop()`只调用系统Stop接口；清空缓存使用独立的`Flush()`接口，两者不隐式绑定。

该模式要求 API 23 及以上、8-bit SDR、1280×720 或 1920×1080、30fps。选择 Buffer 时会重置不兼容的草稿选项，并禁用 HDR、平台编码前处理、丢帧目标和一入二出。切回 Surface 后可重新配置这些功能。输入模式会随录制配置持久化，旧配置默认使用 Surface。

相机设备还必须支持两条预览流同时工作。仅有对应分辨率的编码能力，不能证明相机流组合或 YUV 的 CPU 可读性可用。Profile 或组合不支持时会提示失败；实际图像不可读、编码器未报告有效 NV12 输入布局、时间戳回退或输入持续停滞时会终止本次录制，不会自动换成 Surface 或降低分辨率。

Receiver 容量设为 3，接收线程持续读取并只保留最新一张 Image；准备页面尚未开始编码时也消费相机输出，避免 Receiver 满后影响显示预览。编码输入线程取走最新帧，暂时取不到编码输入 Buffer 时释放当前 Image，不把相机帧排成长队。像素复制全在 Native 层完成，不逐帧经 NAPI 传输。每个 Image 在处理结束后释放，映射的 NativeBuffer 在释放 Image 前解除映射；编码输入 Buffer 只通过原索引提交给编码器。

`MapPlanes()` 的半平面 YUV 可能返回两个物理平面，也可能返回 Y/U/V 三个分量；NV21 的 U 偏移比 V 大 1，不能直接将第二个分量视为色度起点。`ResolveYuv420Planes()` 按实际偏移和像素格式确认 U/V 位置。部分设备返回的行、列跨度方向与 SDK 字段说明相反，示例只在像素步长和容量检查均通过时归一化跨度，再逐行复制；无法确认的布局直接报错。

相机时间戳以纳秒提供，Buffer 输入属性使用微秒。视频首帧保留相对 Native 录制启动的时间偏移，后续帧沿用相机时间戳间隔；音频也保留采集启动偏移。Buffer 视频输出不再执行 Surface 路径的纳秒转微秒操作，避免时间戳被重复缩小。这种对齐不等同于硬件采集同步，仍需在真机上检查成品音画关系。

停止时先停整个相机会话，确保两条预览流不再生产图像，再通知视频输入线程提交EOS并退出，随后join输入线程。音频、编码输出、Muxer、文件描述符和分段切换继续走原有录制收尾流程。这里不调用 Surface 输入专用的 `NotifyEndOfStream()`。该路径包含 CPU 像素复制，主要用于演示 Buffer 编码；高分辨率、高帧率录制优先选择 Surface。

<a id="recorder-color"></a>

##### SDR录制色彩配置

`CameraSessionController`在提交相机会话前请求BT.709有限范围，先确认设备支持，提交后再核对实际生效的色彩空间。不支持或结果不符时结束准备流程。`VideoEncoder`对普通SDR明确填写有限范围、BT.709色域、传递函数和矩阵，不依赖编码器默认值；HDR Vivid保留独立的元数据配置。

Buffer采集在映射像素前查询NativeBuffer的色彩空间。查询成功且结果既非未指定、也非BT.709有限范围时，拒绝拷贝；查询失败或结果为未指定时，沿用相机会话已确认的配置。该回退不代表验证了Buffer中的实际像素，也不会执行色彩转换。链路不会静默按BT.601或全范围处理数据。

连续交错NV12满足偏移、行跨距和像素步长条件时，`CopyChroma()`直接逐行复制UV。NV21和分平面布局继续走转换分支。目标仅初始化行尾与底部padding，有效像素只写一次；尺寸和容量检查在改写目标前完成，提交仍使用原编码器索引。这个优化减少CPU内存写入，不代表Buffer录制变成零拷贝。

<a id="recorder-pause"></a>

##### 同一文件内暂停与继续

单路SDR的Buffer录制在预览页提供“暂停录制”和“继续录制”，支持同步、异步编码。Surface直连、HDR和一入二出不提供暂停入口。这里控制的是Buffer时间戳和PCM提交，不能直接套用于相机Surface或两路独立编码输出。

`RecordingSessionController.setPaused()`把会话ID和目标状态交给Native，成功后才更新页面阶段。连续点击共用一个Promise；结束录制会等待正在执行的暂停请求，其完成回调不能把收尾中的页面改回录制状态。请求失败时保留原状态。

Native把暂停切换与音视频输入提交放在同一边界内。暂停期间相机预览继续，采集图像被丢弃；新PCM不进入缓存，避免恢复后补写暂停内容。视频PTS扣除累计暂停时间，音频PTS只按实际提交的样本帧推进。暂停前已提交的数据继续编码和封装，不发送EOS，不重建编码器、封装器或文件。

页面计时、历史时长和按时长分段都排除暂停时间。暂停中也可直接结束：停止相机供帧、由输入线程提交EOS并退出、排空输出，最后关闭文件描述符。原有采集起点偏移仍保留；暂停边界受相机和音频Buffer粒度限制，不承诺硬件级逐采样同步。

<a id="video-encoding"></a>

#### 视频编码

视频编码由 `VideoEncoder` 和 `Recorder` 配合完成。`Recorder::Init()` 根据 UI 选择的 H.264/H.265 mime 创建编码器，`VideoEncoder::Configure()` 再设置宽高、帧率、像素格式、码率模式、码率、关键帧间隔和 Profile。录制设置提供 10/20/30 Mbps、CBR/VBR、100 ms/1 s/2 s 的关键帧间隔选择；码率与码率模式在初始化前通过编码能力查询，关键帧间隔由编码器配置接口校验。HDR Vivid 录制还会配置色彩范围、色彩原色、传输特性和矩阵系数。

默认使用 Surface 输入模式。完成编码器配置后，`OH_VideoEncoder_GetSurface()` 返回输入 `OHNativeWindow`，Native 把对应 SurfaceId 传到 ArkTS；CameraKit 的 `VideoOutput` 以该 SurfaceId 为目标，直接向编码器输入队列生产图像，不需要应用逐帧拷贝相机数据。选择 [Buffer 输入](#recorder-buffer-input)时，不调用 GetSurface，而由应用填充并提交编码器输入 Buffer。

编码启动和输出流程如下：

```text
CameraKit VideoOutput
        ↓ Surface
OH_VideoEncoder 编码 H.264/H.265
        ↓
同步查询或异步 OnNewOutputBuffer
        ↓
以第一个同步帧为基准归一化起始 PTS
        ↓
Muxer::WriteSample(videoTrackId, buffer, attr)
        ↓
OH_VideoEncoder_FreeOutputBuffer
```

ASYNC 模式通过 `SampleCallback` 把编码输出 Buffer 放入队列，`VideoEncOutputAsyncThread()` 消费；SYNC 模式由 `VideoEncOutputSyncThread()` 调用 `OH_VideoEncoder_QueryOutputBuffer()` 和 `OH_VideoEncoder_GetOutputBuffer()` 主动查询。两条路径都从第一个同步帧开始归一化 PTS，写入视频轨后及时归还输出 Buffer。

停止时，CameraKit 先停止继续生产相机帧，随后 Native 调用 `OH_VideoEncoder_NotifyEndOfStream()`。输出线程收到带 `AVCODEC_BUFFER_FLAGS_EOS` 的 Buffer 后通知停止流程，最终等待输出线程退出，再释放编码器 Surface 和 `VideoEncoder`。

开启“保存编码视频码流”后，`Recorder::DumpVideoOutput()` 会在调用 `Muxer::WriteSample()` 前，将编码输出 Buffer 中有效的 `offset/size` 字节写入文件，随后仍按原索引归还编码器。写入前会检查 Buffer 地址、偏移和长度是否落在容量范围内。双路模式下，主、副编码器各写各的文件。若 Dump 文件无法打开或写入失败，只记录错误并关闭对应文件，不会因此停止 Muxer 的正常封装。Dump 是裸视频码流，不是另一份 MP4/FLV，也不包含 AAC。

<a id="audio-encoding"></a>

#### 音频采集与编码

录制时的音频链路如下：

```text
OH_AudioCapturer 采集 PCM
        ↓
AudioCapturerOnReadData 写入 CodecUserData::cache
        ↓
AudioEncoder 输入线程按 audioMaxInputSize 取 PCM
        ↓
OH_AudioCodec 编码 AAC
        ↓
AudioEncoder 输出线程取编码后 buffer
        ↓
Muxer 写入音频 track
```

`RecorderNative::Init()` 会设置音频默认参数：

- mime：`OH_AVCODEC_MIMETYPE_AUDIO_AAC`
- sample format：`SAMPLE_S16LE`
- sample rate：48000
- channel count：2
- bit rate：32000
- channel layout：`CH_LAYOUT_STEREO`
- `audioMaxInputSize`：按 20ms PCM 数据量计算

“音频编码”分组提供 44.1/48 kHz、单/双声道、32/64/128 kbps AAC 码率和普通/低时延采集模式，默认值为 48 kHz、双声道、32 kbps、普通时延。采样率和声道数会在初始化前通过 AAC 编码器能力查询；码率及参数组合由编码器配置结果作最终校验。低时延模式通过 `OH_AudioStreamBuilder_SetLatencyMode()` 配置，设备或系统不支持时由音频流创建结果反馈。

`AudioCapturer::AudioCapturerInit()` 创建音频采集器：

1. `OH_AudioStreamBuilder_Create(&builder_, AUDIOSTREAM_TYPE_CAPTURER)`。
2. 设置采样率、声道数、采样格式、latency mode、encoding type。
3. 注册 `AudioCapturerOnReadData`。
4. `OH_AudioStreamBuilder_GenerateCapturer()` 得到 `audioCapturer_`。

采集回调 `AudioCapturerOnReadData()` 将系统给到的 PCM 数据写入 `CodecUserData::cache`，并通过 `inputCond.notify_all()` 唤醒音频编码输入线程。

音频编码器由 `AudioEncoder` 封装：

- `Create()` 使用 `OH_AudioCodec_CreateByMime(codecMime.c_str(), true)` 创建编码器。
- `Configure()` 设置采样格式、声道数、采样率、码率、声道布局、最大输入大小。
- 异步模式注册 `SampleCallback`；同步模式由线程主动 query buffer。
- 输入线程从 cache 中读取 `audioMaxInputSize` 大小的 PCM，调用 `OH_AVBuffer_SetBufferAttr()` 后 `OH_AudioCodec_PushInputBuffer()`。
- 输出线程拿到编码后的 AAC buffer 后调用 `muxer_->WriteSample(muxer_->GetAudioTrackId(), ...)` 写入封装器。

音频输入、输出同样保留独立的同步和异步入口：

| 模式 | 输入线程 | 输出线程 | EOS 提交 |
|---|---|---|---|
| 同步 | `AudioEncInputSyncThread()` 主动调用 `AudioEncoder::GetInputBuffer()` | `AudioEncOutputSyncThread()` 主动调用 `GetOutputBuffer()` | `GetDrainAudioInput()` 主动查询输入 Buffer |
| 异步 | `AudioEncInputAsyncThread()` 从 `inputBufferQueue` 取回调 Buffer | `AudioEncOutputAsyncThread()` 从 `outputBufferQueue` 取回调 Buffer | `GetDrainAudioInputAsync()` 从输入回调队列取 Buffer |

正常停止时，`SendAudioEndOfStream()` 停收新的 PCM，等待音频输入线程退出。`FinishAudioInput()` 提交缓存中完整的采样帧。若累计采样数不足以凑齐最后一帧 AAC-LC，先补静音至下一个 1,024 采样边界，再提交空 EOS。获取尾部 PCM 和 EOS 对应的 Buffer 共用 5 秒截止时间。输出线程继续排空已编码的 AAC，写入主 Muxer 及已启用的副 Muxer，再按原索引归还普通输出 Buffer。

`AudioEncoder`和`AudioDecoder`的同步取输入、输出接口返回`int32_t`状态码，借用的Buffer和索引保存在`CodecBufferInfo`中。只有查询超时返回`AVCODEC_SAMPLE_ERR_AGAIN`；查询、Get或读取属性失败都返回错误。编码输出EOS返回`OK`并保留flags，由输出线程识别并归还一次。同步音频解码EOS在`AudioDecoder::GetOutputBuffer()`内调用Free、清空`info.buffer`并返回`AVCODEC_SAMPLE_ERR_END`，输出线程正常结束且不重复归还；该分支保留现有写法，不检查Free返回值。异步解码EOS由输出线程归还。`PushInputBuffer(info)`提交输入，普通输出通过`FreeOutputBuffer(info)`按原索引归还。

采集器初始化逐项检查Builder创建、参数配置和Capturer生成。失败时回收已创建的采集资源，并让`Recorder::Init()`回滚会话，不等到启动时才暴露空句柄。音频Configure通过RAII管理临时Format，提前返回也会释放。工作线程创建失败同样进入统一收尾：取消等待、join已启动线程、销毁封装器和codec，最后回收回调上下文。Recorder用`unique_ptr`独占这些上下文，SDK回调只在Destroy完成前借用。

输入停止、输出线程结束和输出EOS分开记录。结束输入后输出线程继续运行；只有读到EOS并完成对应记录，才把该路视为正常排空。超时、线程未收到EOS就结束、封装写入失败或普通Buffer归还失败，都让收尾返回失败，不把文件标为完整。视频线程刚取得输出就收到停止请求时直接退出，Buffer由后续codec Destroy或Seek时的Flush回收。音频保留原有EOS和停止时的Buffer归还逻辑。成功提交的PCM输入与已消费输出，在同、异步模式下分别使用相同的计数位置。

`AudioEncoder::Stop()`先Flush，成功后调用系统Stop；`AudioDecoder::Stop()`只调用系统Stop。两者的Release均按Flush、Stop、Destroy顺序清理，即使前面的清理失败也继续Destroy，并清空句柄以防重复销毁。本次保留这套调用顺序；音频编码器Flush失败时额外记录是否已启动、是否已提交EOS。Muxer释放只调用Destroy并清空句柄，沿用返回成功的约定；文件描述符保持打开，直到Native收尾完成。音频编解码器销毁失败会传回最终收尾结果。

<a id="muxing"></a>

#### 封装

封装由 `entry/src/main/cpp/capabilities/muxer.cpp` 实现，用于录制链路。`Recorder::Init()` 在创建视频编码器后创建 `Muxer`：

```cpp
muxer_ = OH_AVMuxer_Create(fd, static_cast<OH_AVOutputFormat>(outputFormat));
```

`outputFormat` 来自 UI：

- `2`：MP4。
- `14`：FLV。

`Muxer::Config()` 会先后添加音频轨和视频轨：

- 音频轨通过 `OH_AVFormat_CreateAudioFormat(sampleInfo.audio.audioCodecMime.data(), sampleRate, channelCount)` 创建 format，并设置 `AAC_PROFILE_LC`。
- 视频轨通过 `OH_AVFormat_CreateVideoFormat(videoMime, width, height)` 创建 format，并设置帧率、宽高、mime。
- HDR Vivid 场景下，还会设置 `OH_MD_KEY_VIDEO_IS_HDR_VIVID`、range、color primaries、transfer、matrix 等色彩信息。
- 非 FLV 输出时，调用 `OH_AVMuxer_SetRotation(muxer_, 90)` 写入旋转元数据，使竖屏录像在播放时按预期方向显示。

`Muxer::Start()` 必须在所有 track 添加完成后调用。录制过程中，视频编码输出线程和音频编码输出线程分别调用：

```cpp
muxer_->WriteSample(muxer_->GetVideoTrackId(), buffer, attr);
muxer_->WriteSample(muxer_->GetAudioTrackId(), buffer, attr);
```

`WriteSample()` 内部会先调用 `OH_AVBuffer_SetBufferAttr(buffer, &attr)`，再调用 `OH_AVMuxer_WriteSampleBuffer()`。由于音频和视频输出线程可能并发写入，本示例使用 `writeMutex_` 保护 muxer 写入，避免多线程同时操作封装器。

停止录制后，编码器输出 EOS，输出线程排空并退出，`Recorder::Release()` 再调用 `OH_AVMuxer_Destroy()` 完成封装收尾。双路模式要等两个视频输出线程和音频输出线程都结束，再销毁两个 Muxer。最终文件由系统媒体库资源对应的 fd 承载，UI 侧通过 `photoAccessHelper.createAsset()` 创建资源；Native 收尾完成后，UI 才关闭 fd 并释放相机资源。

停止流程不能直接销毁编码器。相机可能刚向编码 Surface 提交最后一帧，音频采集回调也可能还持有未填满一个 encoder 输入 Buffer 的 PCM。页面先停止相机录像输出并等待 frame-end，再让视频编码器和音频链路分别收到 EOS；两个输出线程都消费到 EOS 后，Muxer 才停止并写入容器收尾信息。等待条件使用完成状态谓词，而不是只等待一次通知，因此即使 EOS 在页面开始等待前已经到达，也不会让录制页长期卡住。最后关闭 fd，避免媒体库看到一个尚未完成收尾的容器文件。

#### 附录：直送码流和 Buffer 轮转

前面的播放章节描述的是本示例的文件播放路径：解封装器把容器中的压缩样本直接写入 decoder。下面补充的是绕过解封装器、由应用自行向 decoder 直送 H.264/H.265 码流时需要注意的输入格式和 Buffer 轮转规则；它不是使用本示例播放本地文件的前置步骤。

- 应用启动，Xcomponent加载， 触发OnSurfaceCreatedCB()， 此时能拿到一个surface，同时调用OH_NativeWindow_NativeWindowSetScalingModeV2接口给window配置一个自适应等比例拉伸原图像尺寸的Key，后续无论播放横屏视频还是竖屏视频，都不用更改XComponent的尺寸。
- 点击播放，选择文件后，能拿到文件fd，fileSize，根据拿到的fd和fileSize创建解封装器。
- 根据解封装器从文件中拿到的文件属性，创建对应的解码器，若走解码器的Surface模式，则要把之前拿到的surface也配置给解码器。
- 调用解码器Start，开始buffer轮转。buffer轮转时，由于buffer数量有上限，需要各个模块及时消费收到的buffer，否则会影响整体速度。
- 解码器启动后，Async 模式会在有可用输入 Buffer 时触发输入回调，向应用提供 `OH_AVBuffer` 和对应 index；具体可用数量由 codec 实现和运行状态决定。
- 应用需要把待解码的码流，一帧帧填充到输入回调给到应用的OH_AVBuffer里的buffer地址里，然后调用OH_VideoDecoder_PushInputBuffer，传给解码器。
  ```text
  本示例的文件播放由解封装器填充输入 Buffer。若业务绕过解封装器、直接向 decoder 送 H.264/H.265 码流：
  (1) 需要调用OH_AVBuffer_GetAddr获取OH_AVBuffer内buffer的内存地址，以进行之后的拷贝。
  (2) 可以调用OH_AVBuffer_GetCapacity获取OH_AVBuffer内buffer容量大小，避免拷贝越界。
  (3) 必须调用OH_AVBuffer_SetBufferAttr配置实际拷贝到OH_AVBuffer内buffer的实际size，按照规范，pts，offset，flags最好也配置对。
  (4) 给解码器的输入，要保证以下三点，才能正常解码：
        ①当前仅支持传入annexB格式帧，不支持avcc格式帧。
        ②确保buffer size正确传入。
        ③可解码关键帧前要提供 SPS/PPS 等配置数据。配置数据可与 IDR 帧一起传入，也可先单独传入。
            仅关键帧（IDR/I 帧）：AVCODEC_BUFFER_FLAGS_SYNC_FRAME
            仅配置帧（SPS/PPS）：AVCODEC_BUFFER_FLAGS_CODEC_DATA
            配置帧同时为关键帧：AVCODEC_BUFFER_FLAGS_CODEC_DATA | AVCODEC_BUFFER_FLAGS_SYNC_FRAME
            普通帧（P/B 帧）：AVCODEC_BUFFER_FLAGS_NONE
  ```
- 待传给解码器解码完成后，会触发输出回调给应用。
  - 若是Surface模式，则输出侧实际的buffer只会在框架、解码器、surface侧轮转，回调给应用的OH_AVBuffer只是个壳子，里面会带一些flag，size等信息，以及应用在输入时配置的pts信息，但由于实际的buffer不会随着OH_AVBuffer回调给用户，所以Surface模式下调用OH_AVBuffer_GetAddr拿不到buffer的地址，不能直接拷贝解码后的buffer数据，如果有这个需求，则需把surface配置成NativeImage的window，调用NativeImage的接口获取。
  - 若是Buffer模式，实际的buffer会通过回调给到应用。由于Buffer模式不能给解码器同时配置surface，本示例会通过OH_AVBuffer_GetAddr获取解码后的yuv/rgba图像内容，拷贝到XComponent对应的NativeWindowBuffer，并同步透传色彩空间、HDR类型及静态/动态元数据后调用NativeWindow图形接口送显；同时也可以选择dump到应用的沙箱目录/data/storage/el2/base/haps/entry/files/下，应用可将此文件提取上来检验效果。dump功能默认关闭，可在播放设置中选择是否启用。
    ```text
    Surface里维护着一个surfaceBuffer队列，供生产者、消费者轮换使用，且生产者和消费者往往不在同一个进程。
      - 生产者的逻辑：
          · RequestBuffer：生产者获取一个空闲的、可以往里填数据的buffer，同时获取出这个buffer对应的releaseFence。当fence等到后，生产者可以往这块buffer里生产数据
          · FlushBuffer：生产者生产完后，将该buffer以及该buffer对应的acquireFence送回给surface。
          · CancelBuffer：生产者没有向该buffer里生产数据，仅做归还。
      - 消费者的逻辑：
          · AcquireBuffer: 消费者获取一个已生产好的buffer，同时获取出这个buffer对应的acquireFence。当fence等到后，消费者可以开始读取这块buffer里的内容。
          · ReleaseBuffer：消费者消费完成后将buffer以及该buffer对应的releaseFence归还给surface。
    ```
- 应用收到解码后的OH_AVBuffer后，需要及时释放归还buffer。Surface模式可调用OH_VideoDecoder_RenderOutputBuffer或OH_VideoDecoder_RenderOutputBufferAtTime送显并释放；Buffer模式处理完共享内存数据后调用OH_VideoDecoder_FreeOutputBuffer释放，本示例的Buffer模式送显由NativeWindow图形接口完成。
  ```text
  用RK3568设备播放，由于调用OH_NativeWindow_NativeWindowSetScalingModeV2接口后，实际未生效，最后显示画面可能会有拉伸，应用可以用另一种方法解决：
  在解封装拿到视频的宽高信息后，回调到UI层，UI层根据这个宽高，更改XComponet的尺寸，达到一样的效果，参考如下代码：
    import display from '@ohos.display'
    private display = display.getDefaultDisplaySync()
    @State xcomponentHeight: number | string | Resource = 1
    @State xcomponentWidth: number | string | Resource = 1

    if (data.videoWidth / data.videoHeight > this.display.width / this.display.height) {
      this.xcomponentHeight = (this.display.width * data.videoHeight / data.videoWidth) + 'px';
      this.xcomponentWidth = this.display.width + 'px';
    } else {
      this.xcomponent = this.display.height + 'px';
      this.xcompoentWidth = (this.display.height * data.videoWidth / data.videoHeight) + 'px'
    }
  ```


##### Buffer 轮转

解码过程有两组独立的 Buffer：应用负责填充的**输入 Buffer**，以及解码完成后需要及时处理的**输出 Buffer**。Surface 在解码场景中是图形消费者，在编码场景中才是图形生产者。

输入路径如下：

1. Async 模式下，codec 通过 `OnNeedInputBuffer()` 把空闲输入 Buffer 和 index 通知应用；Sync 模式下，应用通过 `OH_VideoDecoder_QueryInputBuffer()` 查询并取得输入 Buffer。
2. 应用从 Demuxer 读取一个压缩样本，或自行拷贝 Annex-B 码流，设置 `size`、`offset`、`pts` 和 `flags` 后调用 `OH_VideoDecoder_PushInputBuffer()` 提交给 codec。
3. codec 服务将输入交给底层解码实现。应用提交后不再访问该输入 Buffer；待 codec 可以复用它时，下一次输入回调或查询会再次提供空闲 Buffer。

输出路径如下：

1. 底层解码实现将解码完成的图像交回 codec 服务。
2. Async 模式下，codec 通过 `OnNewOutputBuffer()` 通知应用输出 Buffer 已就绪；Sync 模式下，应用通过 `OH_VideoDecoder_QueryOutputBuffer()` 查询输出。输出的 `pts`、`flags` 等属性用于 EOS 判断、Seek 预滚过滤和音画同步。
3. 输出随后按当前送显模式交接。Surface、Buffer 和 NativeImage 消费侧分别有哪些资源、何时可以归还，见[所有权表](#buffer-ownership)；这里的 Query/回调只负责取得输出，不能据此认为画面已显示。

前文 BufferMode 送显章节中的图示说明的是输出 Buffer 与 NativeWindow 目标 Buffer 的边界；它不替代应用向 decoder 提交压缩输入的步骤。回调、查询、Push、Render 和 Free 的接口语义以 VideoDecoder C API 文档为准。

#### 附录：相机预览与编码 Surface

录制主流程已在“相机采集与录制”章节说明。本节说明默认 Surface 输入的对应关系，便于排查相机预览正常而编码文件异常的问题；ImageReceiver 和显式填充编码输入的过程见 [Buffer 录制](#recorder-buffer-input)。

- 点击“设置”(可选)，设置相应的规格后，本示例会先校验当前的相机是否支持输出该规格的流，不支持则更改为默认的1080P的流，若1080P的流仍不支持，则更改为相机能输出配置流的第一个配置。
- 点击录制后，确定保存后，本示例会根据用户设置选择的配置(未选择则默认1080P)，首先创建一个该配置对应的编码器，同时创建好封装器，Surface模式下，编码器OH_VideoEncoder_GetSurface接口，会给应用一个OHNativeWindow **window，来接收编码输入。
- 使用这个window，调用OH_NativeWindow_GetSurfaceId接口，能拿到window对应的surface的surfaceId，此surfaceId用做相机的录像流的输出surfaceId。
- 把surfaceId回调到UI层，UI层拿到surfaceId后，携带主页配置的参数信息和surfaceId，路由跳转到录制页面。
- 录制页面构建时，XComponent构建时，会触发.onLoad()方法，此时能拿到Xcomonent对应的surface的surfaceId，此surfaceId用做相机的预览流的输出surfaceId。
- 有了两个surfaceId，和想要的相机配置，就能开始创建相机，开始录像了。
- 参考上文的buffer轮转，本示例在XComponent.onLoad()触发后，建立了一个相机生产，XComponent消费相机预览流，编码器消费相机录像流的生产消费模型，但此时编码器还未开始消费。
- 待用户在录像页面点击“开始录制”后，本示例才会调用编码器的OH_VideoEncoder_Start()方法，开始录像编码。
- 编码Surface，由surface生产端(本例是相机)直接往surface内flush SurfaceBuffer，surface内收到buffer后，编码器自动开始编码。
- 待编码完成后，会触发输出回调给应用，里面会带有每帧编码后的OH_AVBuffer和其对应的index。
- 此时应用可以调用OH_AVBuffer_GetAddr获取OH_AVBuffer内buffer的内存地址，OH_AVBuffer_GetBufferAttr获取编码后buffer的size等参数信息，本例是直接通过封装器，将其写入文件帧。
  ```text
  若使用RK3568相机录制，相机输出RGBA格式流到编码器Surface，实际flush到Surface里的buffer画面异常，导致最后的录像文件，播放起来的效果不对。
  ```
<a id="av-sync"></a>

### 音画同步

#### 为什么以音频为主时钟

目前手机播放器在输出设备为蓝牙耳机时会出现严重音视频不同步现象，严重影响用户体验。本文旨在指导第三方视频播放应用正确获取并使用音频相关信息来保证音视频同步。

同一段媒体中的音频和视频有各自的解码、输出和缓存过程。播放时，二者需要按相近的 PTS 呈现；蓝牙等音频路由带来的额外延迟，会让这件事更明显。本示例以已经输出的音频为时间基准，再据此安排视频帧。

#### PTS 和 DTS

| Abbreviations缩略语 | Full spelling 英文全名      | Chinese explanation 中文解释 |
|------------------|:------------------------|:-------------------------|
| PTS              | Presentation Time Stamp | 送显时间戳                    |
| DTS              | Decoding Time Stamp     | 解码时间戳                    |

- DTS（解码时间戳）
  指音视频数据在解码器中开始解码的时间戳。它表示解码器应该从输入数据流中读取和解码的特定时间点。DTS用于控制解码器的解码顺序，确保音视频数据按照正确的顺序解码。
- PTS（显示时间戳）
  指音视频数据在播放时应该显示给用户的时间戳。它表示解码后的音视频数据在播放时应该出现在屏幕上或传递给音视频输出设备的时间点。PTS用于控制音视频的播放顺序和时序，以确保音视频在正确的时间点进行显示或播放。

#### 同步策略

音视频数据的最小处理单元称为帧。音频流和视频流都被分割成帧，所有帧都被标记为需要按特定的时间戳显示。音频和视频可以独立下载和解码，但就具有匹配时间戳的音频和视频帧应同时呈现，达到A/V同步的效果。

![音画同步策略](screenshots/av-sync-strategies.png)

理论上，因为音频通路存在时延，匹配音频和视频处理，有三种A/V同步解决方案可用；

（1）连续播放音频帧：使用音频播放位置作为主时间参考，并将视频播放位置与其匹配。

（2）使用系统时间作为参考：将音频和视频播放与系统时间匹配。

（3）使用视频播放作为参考：让音频匹配视频。


| 策略名称        | 优点                                                  | 缺点                                                                       |
|-------------|:----------------------------------------------------|:-------------------------------------------------------------------------|
| 连续播放音频帧（推荐） | ①用户肉眼的敏感度较弱，不易察觉视频微小的调整。<br/>②容易实现，因为视频刷新时间的调整相对容易。 | ①如果视频帧率不稳定或延迟渲染大，可能导致视频卡顿或跳帧。                                            |
| 使用系统时间作为参考  | 可以最大限度地保证音频和视频都不发生跳帧行为。                             | ①需要额外依赖系统时钟，增加系统复杂性和维护成本。<br/>②系统时钟的准确性对同步效果影响较大，如果系统时钟不准确，可能导致同步效果大打折扣。 |
| 使用视频播放作为参考  | 音频可以根据视频帧进行调整，减少音频跳帧的情况。                            | ①音频播放可能会出现等待或加速的情况，相较于视频，会对用户的影响更为严重和明显。<br/>②如果视频帧率不稳定，可能导致音频同步困难。      |

本示例选择“音频为主时钟”。音频一旦出现停顿、重采样或不自然的倍速变化，用户通常比轻微的视频丢帧更容易察觉。播放器因此保持音频连续输出，再根据音频的实际播放位置调整视频的等待、定时送显或丢帧。

#### 目标与验证

本策略用于处理设备渲染延迟、音频输出时延变化和播放链路抖动造成的音画偏差。下表指标用于一倍速播放的主观体验评估，不作为跨设备性能承诺。

音画同步标准

① 为了衡量音画同步的性能，用对应音频和视频帧实际播放时间的差值作为数值指标，数值大于0表示声音提前画面，小于0表示声音落后画面。

② 最大卡顿时长，单帧图像停滞时间超过100ms的，定义为卡顿一次。连续测试5分钟，建议设置为100ms。

③ 平均播放帧率，平均每秒播放帧数，不反映每帧显示时长。

测试基准：一倍速场景

|        | 范围             | 主观体验 |
|--------|:---------------|:-----|
| S标（建议） | [-80ms, 25ms]  | 无法察觉 |
| A标     | [-125ms, 45ms] | 能够察觉 |
| B标     | [-185ms, 90ms] | 能够察觉 |

| 描述   | 应用内播放视频，音画同步指标应满足[-125ms, 45ms]。 |
|------|:---------------------------------|
| 类型   | 规则                               |
| 适用设备 | 手机、折叠屏、平板                        |
| 说明   | 无                                |

#### 选择该策略的原因

**典型场景描述**
应用内播放视频，音画同步指标应满足[-80ms, 25ms].
**场景优化方案**
该解决方案使用：

- 视频同步到音频（主流方案）
- 获取音频渲染进度动态调整视频渲染进度

最终实现音画同步[-80ms,25ms]的效果。


**图2 音画同步示意图**

![音画同步示意图](screenshots/av-sync-diagram.png)

#### 本示例的实现

音频和视频的管道必须同时以相同的时间戳呈现每帧数据。音频播放位置用作主时间参考，而视频管道只输出与最新渲染音频匹配的视频帧。对于所有可能的实现，精确计算最后一次呈现的音频时间戳是至关重要的。OS提供API来查询音频管道各个阶段的音频时间戳和延迟。

音频管道通过 `OH_AudioRenderer_GetAudioTimestampInfo()` 查询最新提交到硬件的媒体采样帧位置和对应单调时钟时间。该接口能够适配倍速变化，例如 X2 播放时 `framePosition` 的增长速度约为 X1 的两倍，因此应用不再自行反推跨倍速区间的硬件位置。

#### 音频时间戳接口

```cpp
/*
 * Query the time at which a particular frame was presented.
 *
 * @param renderer Reference created by OH_AudioStreamBuilder_GenerateRenderer()
 * @param framePosition Pointer to a variable to receive the position
 * @param timestamp Pointer to a variable to receive the timestamp
 * @return Function result code:
 *         {@link AUDIOSTREAM_SUCCESS} If the execution is successful.
 *         {@link AUDIOSTREAM_ERROR_INVALID_PARAM} Invalid renderer or output pointer.
 *         {@link AUDIOSTREAM_ERROR_ILLEGAL_STATE} Execution status exception.
 */
OH_AudioStream_Result OH_AudioRenderer_GetAudioTimestampInfo(OH_AudioRenderer* renderer,
    int64_t* framePosition, int64_t* timestamp);
```

注意事项：

(1)
`OH_AudioRenderer_Start` 到真正写入硬件有一定延迟，因此启动后需要一段时间才能拿到有效值。音频未发声期间，画面先按当前帧间隔播放，时间戳稳定后再切换为音频主时钟。

(2)`OH_AudioRenderer_GetAudioTimestampInfo` 的 `framePosition` 已适配播放倍速，表示媒体时间线上的硬件提交位置。应用累计的 `audioFramesWritten` 同样使用未除以倍速的媒体采样帧单位，两者可以直接相减。

(3)OH_AudioRenderer_Flush接口执行后，framePosition返回值会重新(从0)开始计算。

(4)`OH_AudioRenderer_GetFramesWritten` 接口在 Flush 时不会清空，不应与 `OH_AudioRenderer_GetAudioTimestampInfo` 的位置混合计算。

(5)音频设备切换时 `framePosition` 可能被重置，而 `timestamp` 仍单调递增。切换后的时间戳恢复稳定之前，视频按现有帧间隔继续送显，避免画面卡住。

(6)系统保证设置倍速后，新写入 AudioRenderer 的采样点按新倍速处理。应用侧以当前目标倍速外推 `timestamp` 到当前单调时钟的媒体时间，但不把解码器 ADAPTIVE 的动态保帧比例当作音频倍速。

#### 关键处理步骤

(1)获取音频渲染的位置

```cpp
int64_t framePosition = 0;
int64_t timestamp = 0;
int32_t ret = OH_AudioRenderer_GetAudioTimestampInfo(audioRenderer_, &framePosition, &timestamp);
AVCODEC_SAMPLE_LOGI("VD framePosition: %{public}li, audioTimestamp: %{public}li", framePosition, timestamp);
audioTimeStamp = timestamp;
```

(2)音频启动前暂不做音画同步

- 音频未启动前，timestamp和framePosition返回结果为0，为避免出现卡顿等问题，暂不同步

```cpp
    if (ret != AUDIOSTREAM_SUCCESS || (timestamp == 0) || (framePosition == 0)) {
        if (!PresentAndReleaseVideoBuffer(bufferInfo, true, GetCurrentTime())) {
            return false;
        }
        std::this_thread::sleep_until(lastPushTime + std::chrono::microseconds(sampleInfo_.video.frameInterval));
        lastPushTime = std::chrono::system_clock::now();
        return true;
    }
```

(3)根据视频帧pts和音频渲染位置计算延迟waitTimeUs

- audioPlayedTime音频帧期望渲染时间
- videoPlayedTime视频帧期望送显时间

```cpp
int64_t pendingFrames = std::max(audioFramesWritten - framePosition, int64_t { 0 });
int64_t latency = pendingFrames * 1000 * 1000 / sampleInfo_.audio.audioSampleRate;

nowTimeStamp = GetCurrentTime();
int64_t anchorDiff = (nowTimeStamp - audioTimeStamp) / 1000;

int64_t audioPlayedTime = currentAudioPts - latency + anchorDiff * speed;
int64_t videoPlayedTime = bufferInfo.attr.pts;

int64_t mediaWaitTimeUs = videoPlayedTime - audioPlayedTime;
int64_t waitTimeUs = mediaWaitTimeUs / speed;
```

`videoPlayedTime - audioPlayedTime` 是媒体时间差，而线程 sleep 和 `renderAtTime` 使用的是墙钟时间，因此倍速播放时还需要除以当前目标倍速。例如视频在媒体时间线上领先音频 60ms，X3 时真实只需等待约 20ms。

对于 240fps 等超过 RS 最大消费帧率的视频，X1 使用 FULL；带音频或纯视频进入 X2/X3 时都可切到 ADAPTIVE，并同步下发目标倍速。智能流畅可能使相邻输出帧的 PTS 间隔变大，但保留帧的 PTS/DTS 不变，因此应用必须直接按音频主时钟和当前视频 PTS 计算等待时间，不能再把等待时间截断为一个或两个源视频帧间隔。RS 的实际显示帧数和 ADAPTIVE 的动态保帧结果都不参与音频倍速计算。

(4)根据业务延迟做音画同步策略

- [,-40ms) 视频帧较晚，此帧丢掉
- [-40ms,0ms)视频帧直接送显
- [0ms,)视频帧较早，根据业务需要选择现象追帧

```cpp
if (waitTimeUs < AvSyncController::waitTimeUsThresholdWarning) {
    dropFrame = true;
    AVCODEC_SAMPLE_LOGI("VD buffer is too late");
} else {
    AVCODEC_SAMPLE_LOGE("VD buffer is too early waitTimeUs:%{public}ld", waitTimeUs);
    if (waitTimeUs > AvSyncController::waitTimeUsThreshold) {
        waitTimeUs = AvSyncController::waitTimeUsThreshold;
    }
}
```

(5)进行音画同步
若视频帧需要等待较长时间，先 sleep 到送显时间附近，再最多提前两个 60Hz VSync 周期调用 `renderAtTime`。这样既不会一次压入过多未来帧，也不会破坏 ADAPTIVE 输出帧的真实 PTS 间隔。

```cpp
const int64_t renderLeadUs = std::clamp(waitTimeUs, int64_t { 0 }, AvSyncController::renderAheadUs);
if (waitTimeUs > AvSyncController::renderAheadUs) {
    std::this_thread::sleep_for(std::chrono::microseconds(waitTimeUs - AvSyncController::renderAheadUs));
}
return PresentAndReleaseVideoBuffer(bufferInfo, !dropFrame,
    renderLeadUs * NS_PER_US + GetCurrentTime());
```

### 倍速与智能流畅

#### 时钟换算和保帧策略

![倍速播放模型](screenshots/playback-speed-model.png)

Position 表示媒体时间线中的音频帧，一个音频帧由同一采样时刻的各声道采样点组成。例如双声道 S16 数据每帧为 4 字节，48kHz 音频每秒包含 48000 帧。

应用在 AudioRenderer 写回调中累计实际取出的 PCM 帧数 `audioFramesWritten`，并从最新 PCM PTS 中扣除队列剩余时长，得到已提交数据末端的媒体位置。`OH_AudioRenderer_GetAudioTimestampInfo()` 返回倍速感知的 `framePosition` 和单调时钟锚点，两者计算如下：

```text
pendingFrames = max(audioFramesWritten - framePosition, 0)
latencyUs = pendingFrames * 1000000 / sampleRate
anchorDiffUs = (nowNs - timestampNs) / 1000
audioPlayedTimeUs = currentAudioPts - latencyUs + anchorDiffUs * targetSpeed
```

长按窗口和倍速菜单下发的是明确的目标倍速，当前长按为 X2，菜单可选择 X1/X2/X3。智能流畅中的 ADAPTIVE 只按目标倍速、运动信息和系统状态动态选择保留哪些视频帧，并不改变媒体时间线。带音频和纯视频使用同一套模式切换：初始化和 X1 使用 FULL，进入 X2/X3 时更新 `OH_MD_KEY_VIDEO_DECODER_SPEED` 并启用 ADAPTIVE，恢复 X1 时切回 FULL。带音频视频额外以 AudioRenderer 为主时钟，并把媒体时间差除以目标倍速后再调度送显；UI 通过 Native 查询本次播放是否支持该能力，仅在实际可用时显示“X2/X3（智能流畅）”。固定的 `OH_MD_KEY_VIDEO_DECODER_FRAME_RETENTION_RATIO` 不参与正常倍速播放，只用于 UNIFORM 温控降载。

### 实现细节补充

前面的章节按模块介绍了接口，下面把几个容易混淆的边界放在一起说明。这些细节主要用于阅读代码和定位设备差异，不要求使用者在正常播放时手动干预。

#### 播放初始化与失败清理

文件选择完成后，页面不会把 URI 直接交给解码器。`PlaybackStartupController` 打开文件并取得 fd、offset 和 size，再调用 `playAsync`。`PlayerNapiParser`校验参数，NAPI工作线程依次运行`Player::Init()`和`Player::Start()`：

```text
fd / offset / size
        ↓
OH_AVSource + OH_AVDemuxer
        ↓
Source/Track Format 快照和有效轨道
        ↓
视频/音频 Decoder 与输出策略
        ↓
工作线程、AudioRenderer、诊断快照
        ↓
READY → PLAYING
```

每一步都有对应的回滚点。Source 或 Demuxer 创建失败时不会创建 codec；视频轨不存在时不会启动只有音频的“假视频线程”；音频轨不存在时会把音频完成标记提前置位，纯视频仍可进入 `PLAYING`。只有音频的文件则跳过视频窗口和视频送显，AudioRenderer 直接以音频 PTS 推进进度。两条路径共用停止、Seek、历史记录和 AVSession 的状态更新。

初始化阶段失败与播放中失败需要区别处理。前者没有有效输出，页面只恢复“选择文件”和“播放”入口；后者只有在已经提交过音频或视频输出时才建立一次恢复快照。这样既能处理短暂的 renderer/codec 错误，也不会对损坏文件不断重试。

#### 四种送显模式的实际差别

| 模式 | 解码器得到的目标 | 应用线程做什么 | 可以读取像素吗 | 失败时的处理 |
|---|---|---|---|---|
| Surface | XComponent 的 NativeWindow | 按 PTS 调用 Render 或 Free | 不能直接读取 | 释放当前帧并结束本次任务 |
| Buffer | 无 Surface，输出到 `OH_AVBuffer` | 校验 stride、拷贝到 NativeWindow、Flush | 可以 | 当前帧 Abort，源 Buffer 仍归还 decoder |
| OpenGL | NativeImage producer Surface | 在独立 EGL 线程更新外部纹理并绘制 | 不能从 decoder Buffer 读取 | 建链失败时回退 BufferRenderer |
| Vulkan | NativeImage producer Surface | 取得 NativeBuffer，导入 OHOS 外部内存并提交 Swapchain | 不能从 decoder Buffer 读取 | 建链失败时本次 Vulkan 初始化失败，不回退 BufferRenderer |

Surface 和 Buffer 是两种 decoder 输出契约，不能在同一次 `Configure()` 中混用。OpenGL 和 Vulkan 虽然最终画到 XComponent，但普通 8 bit 视频首先走 decoder → NativeImage Surface；它们不是把每个 decoder 输出 Buffer 逐帧转成 RGBA 的别名路径。只有 NativeImage 或 EGL 初始化失败，OpenGL 才会进入可读 Buffer 的回退层。Vulkan 当前要求完整的 Surface → NativeImage → 外部内存导入链路；如果 Surface、NativeBuffer 或外部图像导入失败，本次 Vulkan 初始化直接失败，不会静默切换到 Buffer 模式。这样日志中的实际送显路径和用户选择保持一致，也避免把已经配置为 Surface 输出的 decoder 当作 Buffer decoder 使用。

OpenGL 使用 NativeImage 返回的变换矩阵，其中已经包含 crop、纹理原点和 codec 方向信息。Vulkan 还要把 NativeImage 的 Buffer 矩阵写入 uniform，配合外部图像的实际 stride 和 crop。两条 GPU 路径都用 rotation 后的有效画面计算 aspect-fit viewport；窗口变大时只改变 viewport，不拉伸视频像素。`OH_SCALING_MODE_SCALE_FIT_V2` 是 NativeWindow 的默认保底设置，不能用 ArkUI `XComponent` 的 `objectFit` 替代。

HDR Vivid、10 bit 和带动态元数据的帧不进入 RGBA8 回退转换。OpenGL 会优先保留直接 Surface；Vulkan 通过外部 NativeBuffer 保留原有格式。设置页因此不会在这两条链路上开放 HDR Vivid 转 BT.709 开关，避免把 4K HDR 的色调映射放进 CPU 拷贝路径。

<a id="video-sink-lifecycle"></a>

#### VideoSink 为什么单独抽出来

`VideoSink` 不接管播放器状态，也不负责决定音画同步。`Player` 仍负责解封装、时钟、丢帧和生命周期；sink 只处理已经做出同步决定的一帧，以及对应的输出资源。新增送显后端时因此不必复制一套解码线程，Seek 和 Stop 也不需要知道 EGL 或 Vulkan 的细节。

每一帧通过 `VideoPresentRequest` 进入 sink。请求借用 decoder、`CodecBufferInfo`、媒体上下文，并携带显示决定和目标送显时间。sink 不保留 codec 输出指针；`Present()` 返回前完成向 Surface 的提交或丢弃，并检查归还结果。GPU 工作可以在之后继续执行，它使用的是 NativeImage 消费侧的图形资源。

```text
Player::PresentAndReleaseVideoBuffer()
    -> Player::PresentVideoBuffer(request)
    -> VideoSink::Present(request)
       ├─ SurfaceVideoSink / GPU 向 producer Surface 提交
       │  -> FreeOutputBuffer(bufferInfo, render, timestamp)
       │     ├─ render:  OH_VideoDecoder_RenderOutputBufferAtTime()
       │     └─ !render: OH_VideoDecoder_FreeOutputBuffer()
       └─ BufferVideoSink
          -> BufferRenderer::Render()
          -> FreeOutputBuffer(bufferInfo, false)
             -> OH_VideoDecoder_FreeOutputBuffer()
```

`FreeOutputBuffer()` 是项目封装，具体行为由所选重载和 `render` 决定。三参数重载在 `render=true` 时调用定时送显接口，不会检查 timestamp 是否大于零再切换接口；两参数重载在 `render=true` 时才调用普通 `OH_VideoDecoder_RenderOutputBuffer()`。Buffer sink 完成 NativeWindow 拷贝后以 `render=false` 归还；OpenGL/Vulkan 则先把帧交给 producer Surface，再消费 NativeImage 图形 Buffer。同步决策留在 Player，后端交接留在 sink。

sink 的生命周期也拆成几步：`PrepareForPlayback()` 在 decoder `Configure()` 前建立输出目标，`BeginPlayback()` 允许新帧进入，`Quiesce()` 等待在途 EGL/Vulkan 工作结束，`DiscardPendingFrames()` 清掉旧时间线的 NativeImage 帧，最后 `Reset()` 才销毁回调、图形资源和窗口 lease。Seek 通常复用已经配置好的 sink：先停止新工作，Flush decoder，清理旧代次帧，再恢复送显。模式切换或窗口失效才完整重建。若把这些动作都放在析构函数里，GPU 仍可能采样 NativeBuffer 时，底层对象就已经被释放。

#### 时间线代次、窗口租约和迟到回调

播放新媒体或 Seek 后，旧时间线上的异步工作不能再影响当前状态。回调上下文和待处理帧会携带创建时的代次；代次不匹配时只归还资源，不更新位置、诊断计数或 UI。清空一个队列并不足够，因为 fence、Surface slot 和 GPU 命令可能已经离开队列、仍在执行。

XComponent 的 `NativeWindow` 也是带代次的借用对象。组件重建、页面离开或窗口变化后，旧 window 不能继续传给 decoder 或 sink。新 lease 准备好后才发布；之前到达的回调只做资源释放。替换 decoder Surface 或 NativeImage producer 时遵循同一顺序：停止生产、等待消费、注销回调，然后销毁旧资源。

#### 失败恢复和诊断边界

初始化失败、首帧等待超时和播放中送显失败是不同阶段，日志应能区分失败阶段、实际 decoder、sink 类型和最后一次成功输出。自动 decoder 仅在创建、能力校验或 Configure 失败时尝试一次软件回退；显式选择硬解时保留失败结果。OpenGL 会记录是否退到 Buffer 输出，Vulkan 建链失败则结束本次 Vulkan 初始化。

诊断中的“输出帧”是 codec 交给应用或 Surface 的帧，“送显帧”是 sample 成功提交的帧；系统合成器实际刷新次数不由本示例统计。GPU sink 耗时包括 acquire/fence、外部图像更新和提交；Buffer sink 耗时包括目标 Buffer 申请、按 stride 拷贝和 Flush。开始新媒体、Seek 或错误恢复时，属于旧时间线的计数和耗时一并重置。

<a id="buffer-ownership"></a>

#### 一帧数据的所有权和释放顺序

解码输入和输出是两组不同的 Buffer 池。输入回调给出空闲 Buffer 和 index，应用填入压缩样本、设置 `size/offset/pts/flags` 后调用 `PushInputBuffer()`。提交成功后，应用不能继续读写这个输入 Buffer，直到下一次回调或查询重新提供它。输出回调给出已完成的 Buffer；应用只能在本次处理窗口内读取属性或像素。

| 资源 | 谁提供、谁使用 | 交还或释放边界 |
|---|---|---|
| codec 输入 `OH_AVBuffer` | codec 池提供，输入 worker 填充 | Push 成功后停止访问，等待下一次回调或 Query 再取得使用权 |
| 播放解码输出 | decoder 借给输出 worker/sink | Surface 交给 Render，丢帧走 Free；Buffer 先完成 Dump 和目标拷贝，再 Free |
| 转码解码输出 | decoder 借给 `TranscodeJob` | Buffer 最多保留一个 pending 帧，编码输入可用并提交后归还；Surface 通过 Render 交给编码器 |
| 编码输出 | encoder 借给录制或转码 worker | muxer 读取样本后归还原 encoder 的 index；muxer 不接管输出 Buffer |
| NativeWindow 目标 Buffer | `RequestBuffer()` 借出，`BufferRenderer` 写像素 | 成功 Flush 转交，失败按当前持有状态 Abort；归还源 decoder Buffer 不替代这一步 |
| NativeImage 消费 Buffer 和 Vulkan 导入项 | NativeImage 借出消费槽位；GPU 后端另管导入资源/缓存引用 | 先完成在途采样，再交回消费槽位；导入缓存有独立引用，淘汰或 Reset 时释放，不能因当前帧提交就销毁 |
| XComponent window / encoder Surface | 前者由 ArkUI 提供，后者由 encoder 提供，播放器/decoder 借用 | 窗口 lease 随代次失效；转码先销毁借用 Surface 的 decoder，再销毁 encoder 和应用取得的窗口引用 |
| 转码输入/输出 fd | ArkTS 打开，Native 复制 | Native Cleanup 关闭副本；ArkTS 最终处理关闭原文件对象，两侧各关闭一次 |

从 `NativeWindowBuffer` 转出的 `OH_NativeBuffer*` 不自动成为应用独占对象。当前帧借用与缓存显式增加的引用要分开处理，不能随手添加 Unreference。Acquire fence 表示生产者写入就绪；GPU 的完成同步表示采样结束，二者不能互相替代。fence fd 的关闭和传递按具体 Acquire/Release 调用处理，不能由 UI 保存并重复关闭。

| 执行位置 | 负责的动作 | 不能跨过的边界 |
|---|---|---|
| ArkTS 页面、控制器 | 草稿、任务租约、文件对象、读取状态快照 | 不保存 Native 像素裸地址，不把取消请求当作已完成 |
| 播放/录制 codec 回调 | 取得 Buffer 描述，交给所属队列 | 回调返回不等于输出已消费；队列描述不拥有 SDK Buffer |
| 播放/录制 worker | 读样本、Push、同步决策、Dump、写封装器和归还 | 使用所属 codec 的 index，不把已归还 Buffer 交给后续异步任务 |
| GPU 送显线程 | NativeImage 获取、fence、图像导入、绘制提交 | Present 提交与 GPU 完成分开；Quiesce 后才能销毁在途资源 |
| 转码 N-API async worker | 在一个 `Run()` 中轮询推进视频和音频管线 | 状态通过带锁快照返回，任务结束前不释放共享文件租约 |

Stop 和 Seek 的阶段顺序见 [VideoSink 生命周期](#video-sink-lifecycle)；转码的正常 EOS、取消和失败收尾见[转码调用链](#transcode-call-flow)。已成功借出的输出只走一次相应 Render/Free 交接；Get/读取属性失败时按当前失败路径结束，该失败路径不额外调用Free。

#### Seek、单帧和拖动为什么共用一套路径

Seek 的难点是时间点通常落在 P 帧或 B 帧上。播放器用 `SEEK_MODE_PREVIOUS_SYNC` 找到目标之前的同步帧，再 Flush 可复用的视频 Decoder，并重建音频链路；随后静默丢掉小于目标 PTS 的视频和音频。这样不会把关键帧预滚画面短暂显示出来，也不会让音频从目标前的采样开始播放。少数旋转的 10-bit HEVC 文件在前向 Seek 时会改用后一个同步帧，绕过无法独立解码的前序索引。

ArkTS 的 `SeekRequestController` 只允许一个执行中的请求，并保留一个最新的待执行目标：

```text
用户拖动: 10s → 20s → 35s → 52s
                              └─ 实际重建只执行 52s
```

Seek控制器空闲时立即执行请求，忙碌时用最新目标替换待执行项。100ms节流用于缩略图预览，不用于延迟Native Seek。正在重建的请求会完成当前操作；Stop或换媒体取消pending请求，等待active请求结束后再进入统一释放流程。双击快进/快退、上一帧、下一帧和A-B回跳也走这个入口，进度、字幕、断点和诊断共用实际播放位置。

暂停状态下的单帧操作不会启动音频。视频线程临时放行一次解码，目标前的帧照常归还，目标帧送显后重新等待；诊断计数因此会增加一次实际输出。媒体没有有效帧率时按 30 fps 计算步长，这只是 UI 操作的回退值，不会修改文件时间戳。

#### HDR Vivid 水印和 BT.709 转换的判定

媒体信息中的 `OH_MD_KEY_VIDEO_IS_HDR_VIVID` 是封装层声明，不能单独证明码流真的携带 HDR Vivid 动态元数据。应用侧水印需要同时满足：

- 实际输出 Buffer 的 `OH_HDR_METADATA_TYPE` 为 `OH_VIDEO_HDR_VIVID`；
- `OH_HDR_DYNAMIC_METADATA` 非空。

BufferMode 可以从 decoder 输出的 NativeBuffer 逐帧确认，并把色彩空间、静态元数据和动态元数据复制到目标 NativeWindow Buffer。SurfaceMode、OpenGL 直连和 Vulkan 外部内存路径没有可读的 decoder Buffer，播放器只能在帧送达后低频检查最近一次 flush 的目标 Buffer；读不到时保持“尚未确认”，不会把封装声明直接变成水印。

`OH_MD_KEY_VIDEO_DECODER_OUTPUT_COLOR_SPACE=OH_COLORSPACE_BT709_LIMIT` 只在 decoder Surface 且设备/codec 接受该配置时使用。OpenGL NativeImage 和 Vulkan 外部内存路径没有统一的 HDR Vivid 转换契约，页面会禁用该选项。配置失败时不应通过反复重建或 CPU RGBA 转换“硬凑”出结果，否则会带来首帧长时间阻塞、绿色帧或色彩失真。

#### 音频轨和无音频媒体

解封装阶段先枚举所有轨道，再分别保存视频轨和音频轨的容器索引。没有视频轨时，播放器不创建视频 decoder、视频 worker 或 XComponent 送显；没有音频轨时，AudioRenderer 和音频 worker 不会阻塞视频 EOS。含多条音轨的文件切换时，候选轨会先用临时 AudioDecoder 执行 `Create + Configure` 预检，旧轨道只有在预检成功后才停止。

切轨成功后，音频从当前播放位置附近重新取样，目标前的 PCM 被丢弃，新的音频时钟稳定后视频继续按照它调度。切到不支持的 MIME、缺少 codec config 或配置失败的轨道时，旧 decoder、renderer、Seek 和视频位置保持不变。这个顺序也是避免“切轨后静音、进度不动、必须先 Seek”的关键。

#### 诊断面板的数字应当怎样读

诊断面板分成三类数据：解码侧计数、送显侧计数和时钟/队列数据。`decodedOutputCount` 表示 codec 交给应用或 Surface 的输出数量；`presentedCount` 表示应用确实提交到 Surface/NativeWindow 的次数；`droppedCount` 包含同步策略主动丢弃的帧。OpenGL/Vulkan 的平均送显耗时包含外部图像更新、fence 等待或 GPU 提交，不等于屏幕刷新周期。

音画同步偏差在视频线程决定等待或丢帧前采样。正值表示视频 PTS 领先音频主时钟，负值表示视频已经落后；PCM 队列时长和 AudioRenderer 设备待播量可以帮助区分“音频还没消耗完”和“视频送显太慢”。Seek 诊断把链路恢复完成和目标帧第一次提交分开记录。前一项覆盖线程收尾、视频 Flush、Demuxer 定位和音频链路重建，不等同于重建视频 Decoder；后一项还包含等到目标视频帧并送显的时间。

页面每 250 ms 读取只读快照，帧线程用原子计数和固定采样间隔更新，面板不会为了显示数据拿住 codec 锁。开始新媒体、停止、失败或新的 Seek 会清掉不再属于当前时间线的计数。排查卡顿时应同时记录输出帧率、丢帧率、送显失败次数、PCM 水位和最近一次 Seek，而不要只看单个 FPS 数字。

#### 录制文件为什么要等 EOS 收尾

停止请求只结束输入，编码器中尚未输出的帧仍需写入文件。相机 frame-end、视频/音频 EOS、封装器收尾和 fd 关闭的顺序集中在[停止录制](#recording-stop)；Muxer 的并发写入见[封装实现](#muxing)，Buffer 交还规则见[所有权表](#buffer-ownership)。

<a id="transcode-call-flow"></a>

### 转码的函数级调用链

`TranscodeModel` 提交本次转码的参数快照并接收界面结果，`TranscodeExecutionController` 负责预检、运行和文件收尾。`TranscoderNative` 把请求交给 NAPI 工作项，由 `TranscodeJob` 推进视频和音频。

#### 从页面到工作线程

```text
TranscodePage / TranscodeModel.start()
  -> TranscodeExecutionController.run(): 取得任务租约、登记会话、打开输入文件
  -> transcoder.inspect(): 读取源信息并预检当前配置
  -> 创建 transcodes/transcoded_<时间戳>.mp4.pending
  -> request(): 生成 TranscodeRequest
  -> transcoder.start()
     -> TranscoderNative.cpp 中的 StartWork()
        -> ReadOptions(): 校验参数并复制 fd
        -> Execute() -> TranscodeJob::Run()
  <- Complete(): 用最终快照完成 Promise
  -> 确认输入和输出均已关闭后，将成功的 .mp4.pending 改名为 .mp4，再保存历史
```

ArkTS 保留自己打开的文件对象。Native 在工作入队前用 `F_DUPFD_CLOEXEC` 复制描述符，后台任务只关闭自己的副本；复制的 fd 仍指向同一个文件，不会复制媒体内容。执行控制器每 250 ms 通过 `getStatus()` 读取快照，最终结果以 `start()` 的 Promise 为准。正常失败或取消会尝试删除 `.mp4.pending`。进程意外退出遗留的文件由[任务恢复与文件清理](#task-recovery)处理。

`Run()` 依次执行 `OpenSource()`、`InspectCodecs()`、`CheckStorage(true)`、`InitializeDemuxer()` 和 `ConfigureCodecs()`。`OpenSource()` 检查输入非空及输入输出不是同一文件，读取轨道、色彩和选中音轨。`InitializeDemuxer()` 选择轨道，按音频模式建立直通 Buffer 或 AAC 管线，并在区间转码时定位到起点前的同步帧。`ConfigureCodecs()` 按预检得到的名字创建实例，仅在异步模式注册回调，配置选定的调度模式，先启动 encoder，再启动 decoder。能力查询通过后，仍逐项检查 Configure、Prepare、Start 的结果。

<a id="transcode-codec-mode"></a>

#### 同步查询与异步回调如何共用流水线

“编解码调度”独立于Buffer/Surface输入模式。`TranscodeRequest.codecMode`为`0`时同步查询，为`1`时使用异步回调，默认同步。视频编解码与AAC转换都使用该设置。处理后画面预览始终创建同步解码器，原码流转封装直接复制压缩样本。NAPI Promise在两种调度模式下都通过Native工作项执行。

`RegisterCodecCallbacks()` 在 Configure 和 Prepare 前向两侧注册 `OH_AVCodecCallback`。异步配置把 `OH_MD_KEY_ENABLE_SYNC_MODE` 设为 `0`，不调用视频 Query/GetInputBuffer/GetOutputBuffer。`onNeedInputBuffer` 和 `onNewOutputBuffer` 只把借用的 Buffer/index 放入解码输入、解码输出、编码输入、编码输出四个独立队列，不读文件、不拷贝像素、不写 muxer，也不在回调里 Push 或 Free。工作线程通过 `AcquireCodecBuffer()` 取队列事件，之后沿用同步模式的像素处理、背压和 EOS 规则。

格式变化标记与输出 Buffer 按到达顺序入队。回调传入的 `OH_AVFormat *` 只在回调期间有效，因此队列不保存该指针。工作线程收到标记后重新获取描述：解码侧使布局缓存失效，编码侧用实际输出描述启动封装。每个队列最多保存 128 个事件，超限时任务失败，避免丢弃仍需归还的输出 Buffer。错误回调只记录最先收到的错误码及解码或编码来源；工作线程每轮检查该错误，即使没有新 Buffer 到达也能退出并清理资源。

没有进展时，异步工作线程最多等待2 ms，以定期检查取消、存储和诊断。音视频回调共用唤醒信号，工作线程在每轮处理前记录事件版本，避免漏掉进入等待前到达的回调。取消会关闭队列并唤醒工作线程。清理在Stop前拒收新事件，回调上下文保留到对应codec完成Destroy。取消或失败时仍借用的Buffer由Stop或Destroy回收。

队列快照保存 `codecMode`，重启恢复后按各任务自己的模式执行；旧记录缺少该字段时恢复为同步。任务报告的配置字符串同时记录 `codecMode=sync/async`，便于区分相同画面链路下的两种调度方式。

#### 为什么先排空输出，再推进输入

完整视频转码每轮按以下顺序推进；任一步失败即退出主循环。

```text
CheckCodecCallbacks() -> CheckStorage(false)
  -> DrainEncoder()        编码输出写入 MP4，再归还编码输出
  -> SubmitDecodedFrame() 将已借出的解码帧交给编码器
  -> DrainDecoder()        最多借出一帧解码输出
  -> FeedDecoder()         读一个压缩视频样本并提交
  -> CopyAudio()           推进直通音轨或 AAC 管线
```

同步视频 Query 使用零超时，异步模式则从回调队列取 Buffer/index。Query 暂不可用或回调队列为空都返回 `AV_ERR_TRY_AGAIN_LATER`，留到下一轮重试，不直接结束任务。先消费编码输出可以减少输出池占满后输入无法继续的问题。`pendingDecoded_` 最多保留一个尚未提交的解码帧，未处理完时 `DrainDecoder()` 不再取新帧。没有进展时，同步模式等待 2 ms 后再查询，异步模式最多等待 100 ms，可由回调提前唤醒。样本处理或 EOS 推进会刷新计时。只收到格式变化通知时，连续 30 秒没有进展仍会报告停滞。任务在每轮循环之间检查是否取消。原码流转封装也采用 30 秒的无进展超时。写入样本或有轨道达到 EOS 时刷新计时。

`DrainEncoder()` 等待 AAC 实际输出描述就绪后，才处理视频编码输出。`StartMuxer()` 使用编码器实际输出描述加视频轨，补齐 MIME、尺寸和帧率，保留编码器产生的 codec config；音轨使用源描述或 AAC 输出描述。源视频的 AVC/HEVC 配置不能直接拿来描述重新编码后的码流。

#### Buffer 模式：一帧在哪里被拷贝

```text
DrainDecoder()
  -> pendingDecoded_ / pendingDecodedIndex_ / pendingDecodedAttr_
SubmitDecodedFrame() -> SubmitBufferFrame()
  -> AcquireCodecBuffer(true, true): 同步 Query/GetInputBuffer 或取 onNeedInputBuffer 队列
  -> ProcessBufferFrame()
     -> ReadLayout(): 读取两侧实际宽高、stride、slice height
     -> TranscodeFrames::Process(): 读取源像素，写入编码输入 Buffer
  -> OH_AVBuffer_SetBufferAttr()
  -> OH_VideoEncoder_PushInputBuffer()
  -> OH_VideoDecoder_FreeOutputBuffer(): 归还源解码帧
```

像素读写在 `TranscodeFrameProcessor.cpp` 的 `TranscodeFrames::Process()` 内。同尺寸路径复制有效像素；尺寸变化时按所选等比适应、中心裁剪或留边方式采样，可叠加灰度处理及最近邻、双线性或面积采样。`ProcessBufferFrame()` 使用源 `offset` 和剩余 capacity，按两侧实际布局检查边界；编码输入的 `size` 按目标布局计算，不能直接使用源帧大小。格式变化会使布局缓存失效，下次处理重新读取描述。

处理器可读 I420、NV12、NV21，目标编码输入统一为 NV12。`RequiredBytes()` 按 stride 和 slice height 验证 YUV420 所需容量；宽高、stride 和 slice height 都要满足偶数对齐。`PlanGeometry()` 把裁剪坐标和有效内容区域按色度采样对齐，留边模式先填黑色亮度和中性色度，灰度模式保留亮度、把色度写成中性值。同尺寸 NV12 可按行复制，I420/NV21 需要重新组织 UV，不能把不同布局当成整块连续内存直接 memcpy。

编码输入暂不可用时，源解码帧继续留在 `pendingDecoded_`，不释放也不额外复制一帧。成功提交编码输入后，应用不再访问该输入 Buffer，随后归还源解码输出。错误路径退出到 `Cleanup()`，不要在调用方继续使用保存的像素地址。

页面用秒编辑区间，请求转换成毫秒，Native 再转成微秒参与 PTS 比较。Buffer 编码输入使用 `max(0, 源PTS - 区间起点)`。起点前和终点后的解码帧不提交编码；仍继续排空 decoder 到真实 EOS，避免压缩样本 PTS 因 B 帧重排而提前截断。帧率上限按 PTS 时间桶丢弃多余帧，保留帧的时间戳不按帧序号重写。

音频在同一工作项的 `CopyAudio()` 中推进，不使用播放器的 AudioRenderer 或音频主时钟。原音轨按压缩样本写 muxer，AAC 模式进入 `TranscodeAudioPipeline`，无音频模式直接视为 audioDone。PCM 拼帧、采样率转换、输出 PTS 与尾部补齐见[音频处理](#transcode-audio)。视频 EOS 到达后仍需等音频完成，不能仅按页面进度达到 99% 就关闭文件。

#### Surface 直连与 Buffer 路径的区别

`ConnectSurface()` 先取得 encoder 输入 Surface，再通过 `OH_VideoDecoder_SetSurface()` 交给 decoder。`SubmitSurfaceFrame()` 对有画面的输出调用 `OH_VideoDecoder_RenderOutputBuffer()`，使画面进入编码器的 Surface；空 EOS 输出直接 Free，然后通过 `OH_VideoEncoder_NotifyEndOfStream()` 通知编码器结束输入。应用没有在这条视频路径上读取和复制像素。

Surface 直连保留原始尺寸，不开放像素缩放、灰度和区间裁切。另一个 OpenGL Surface 模式通过 NativeImage 增加 SDR 处理，不改变 Buffer 编码示例。三种路径最终都继续读取编码输出，写入 MP4 并归还编码输出 index。GPU 的逐帧衔接与时间戳处理见 [OpenGL 处理链路](#transcode-gpu)。

#### EOS、取消和文件完成是不同阶段

`FeedDecoder()` 提交输入 EOS 后，只标记 `decoderInputDone_`。主循环继续排空解码输出和编码输出，直到 `encoderOutputDone_` 与 `audioDone_` 都成立。Buffer 路径遇到带数据的最后一帧时，先按普通帧提交，下一轮再单独提交空 EOS，避免把尾帧与结束标志一起交给编码器后丢失尾帧。

正常完成进入 `FinalizeOutput()`：确认已产生视频样本，Stop 封装器、`fsync` 输出文件，再重新建源检查 MP4。视频 MIME/尺寸、轨道数和有效时长等检查失败会使任务失败；色彩、旋转、音频布局或时长偏差可形成 `validationNotes`，结果标记为 warning。默认检查容器和元数据；启用抽样解码后还会验证开头、中段和结尾附近的输出，仍不检查整段画质。只有 Native 成功返回后，ArkTS 才把 `.mp4.pending` 改名为最终文件；改名失败时保留视频和校验结果，可从历史重试发布。

取消或失败跳过正常完成步骤，进入 `Cleanup()`。清理先销毁音频管线，再停止并销毁 decoder。GPU 模式随后注销帧回调，等待 GL 工作结束，销毁 NativeImage 和 EGL，再释放 encoder。最后释放 encoder Surface 引用、muxer、应用创建的临时 Buffer、demuxer/source，并关闭 Native 的 fd 副本。直连 Surface 模式也先结束 decoder 对 encoder Surface 的使用，再释放 Surface。播放、导出和历史查询只把已有最终文件视为成功结果，待发布文件可在历史中处理。

#### 原码流转封装与前处理预览

`RunRemux()` 直接使用源轨道描述建立 MP4，`CopyVideoSample()` 将 demuxer 读出的压缩样本写入 muxer，音频按直通或不保留处理。它不创建视频 decoder/encoder，但仍会在 demuxer 和应用 Buffer 之间读写压缩字节。当前只处理整段文件，不做区间裁切、缩放、灰度或 AAC 转换；容器不接受源轨道时明确失败。

`RunPreview()` 只创建同步 decoder，在所选范围内读取请求预览时间对应的画面；该时间不可用时，读取之后可用的画面。`CapturePreview()` 从同一个解码 Buffer 分别生成原图和处理图，两者长边均不超过 640，再转换为 RGBA。`TranscodePreviewController` 管理成对 PixelMap 并释放晚到结果。预览最多等待 15 秒，可取消，不创建视频 encoder 或目标 MP4。它用于检查画面构图和基本效果，不能预测 GPU 色彩转换、编码画质、完整任务耗时或全部帧的兼容性。

<a id="task-recovery"></a>

### 会话协调、恢复与转码队列

`MediaTaskCoordinator` 在 ArkTS 线程保存一个活动租约，标识任务种类、ID 和开始时间。`acquire()` 在已有任务时返回空；`running()`、`cancelling()` 和 `release()` 都检查租约 ID。旧任务的迟到完成回调不能释放新任务。这里控制的是页面操作顺序，Native 内部的队列、线程和 GPU 同步仍由各模块处理。

| 任务 | 取得租约的位置 | 释放时点 |
|---|---|---|
| 播放 | `Index.ets` 播放启动入口 | 启动失败回收或播放结束处理完成后 |
| 录制 | `RecorderLaunchController` | 启动失败回收；成功交接后由 `RecordingSessionController` 收尾 |
| 转码 | `MediaFileActivity.beginTranscode()` | Native Promise 结束，文件和报告处理后，由 `endTranscode()` 释放 |
| 清理文件 | `MediaFileActivity.beginCleanup()` | 清理流程的 `finally` 调用 `endCleanup()` |

`MediaFileActivity` 还保留启动计数，挡住“启动已发起、活动状态尚未发布”时的清理操作。页面入口同时检查实际播放器和录制器状态。切换 Tab 本身不能当作任务完成；退出控制器需要按所属流程停止或取消，不能只清掉 UI 的 busy 状态。

转码接受取消后，应用暂停队列，并将租约标记为 cancelling。Native 工作线程检查取消标记并清理资源，ArkTS 随后关闭文件、保存最终记录并释放租约。清理完成前，播放、录制和下一项转码均不能启动。

Native 在提交最终结果前接受取消。清理期间接受取消时，最终状态和阶段均为取消。结果提交后，页面显示“正在保存转码结果”，并停用取消按钮。队列仍可在当前任务结束后暂停。

<a id="transcode-batch"></a>

#### 批量选源、调序与导出

队列可以一次选择多个文件或图库视频，最多加入剩余容量允许的 30 项。每个 URI 独立保存当前配置、质量参数和时间段快照。执行到该项时，再检查源尺寸、音轨和 codec 能力；同一套参数不保证适合所有文件。

上移和下移只交换等待项，运行中和已结束的任务保留位置。排序、移除、重试、重新关联源文件和修改失败后暂停设置，均在队列文件保存成功后生效。保存失败时保留原队列并提示重试。卡片展示编码格式、输入链路、尺寸限制、码率、调度、采样算法、几何方式和时间段。“任务失败后暂停队列”控制失败后的推进；关闭时保留失败项并继续后续任务。取消操作始终暂停队列。“当前任务完成后暂停”会等 Native 任务完成并正常结束 MP4，再停止推进。

`TranscodeQueueRunner` 负责推进、暂停和失败策略。模型等队列恢复完成后才应用编辑。原记录读取失败时，应用保留原记录，可点击“重试恢复队列”再次读取。`TranscodeQueueStore` 将任务列表和失败后停止策略写入同一份版本化的 `transcode_queue.json`。读取旧版数组时会再读 `transcode_queue_policy.json` 补齐策略。恢复后的队列保持暂停，等待用户启动。

单项执行抛出异常时，队列将该项保存为失败，并按设置决定是否暂停。文件关闭结果不明时，队列暂停，需重启应用。

恢复队列时，如果确认某个已完成任务的成品和暂存视频都已缺失，任务标为失败，可以重新转码。临时存储错误会保留原状态。批量导出在打开系统保存或图库创建对话框之前，检查成品是否为非空普通文件，并提示跳过的数量。导出到文件管理时，应用只写入空目标文件。目标已有内容时，请使用新文件名另存。导出报告时，写入或同步失败会尝试将原本为空的目标恢复到零字节，以便重试。回滚失败时显示原错误，并提示目标可能残留部分内容。视频复制失败时，应用内原文件仍可使用，目标文件可能只写入了一部分内容。单项拷贝失败时继续处理下一项，关闭结果不明时暂停批次并提示重启。

#### 恢复的是记录和待执行任务

`MediaSessionStore.begin()` 将任务 ID、类型和开始时间写到 `pending_sessions.json`。设备页列出待确认的中断任务。确认播放或转码中断后可留下中断报告。确认录制中断时只移除任务登记，已完成但等待补写历史的录制由录制页处理。

转码队列由 `TranscodeQueueModel` 保存，每项包含源 URI、标题、基础选项数组、质量参数快照、区间、状态和结果路径。加入队列时保存配置，后续编辑当前页面不改写已排队项。开始下一项时再还原该项配置，依次执行，最多保留 30 项；活动项不能被移除。重试失败、取消或中断项会把状态改回 waiting、进度归零，从头执行。总进度是各项百分比的简单平均，没有按文件时长或大小加权。

队列满时，添加当前文件和两个批量添加入口会禁用，移除一项即可继续添加。批量选择器按打开时的空位限制选择数量，返回后按实际空位加入。保存成功后，队列面板显示已加入的数量，空位不足时也显示未加入的数量。

`restoreQueue()` 校验持久化记录，恢复后的队列保持暂停。编码前应用在队列中预留输出路径，发布 MP4 前将队列项 ID 写入成品报告。重启时，报告和视频都匹配的队列项会恢复为完成或待发布。无法确认成品归属的运行中任务恢复为中断，可从头重试。缺少归属信息的旧成品仍可从转码历史找回。多条旧的完成记录指向同一个视频且无法确认归属时，这些记录恢复为中断。源文件权限失效或文件移动时，需要重新选择并关联源文件。

`MediaRecoveryFiles` 只列出应用 `filesDir/transcodes/` 下符合 `transcoded_<时间戳>.mp4.part` 的普通文件，不跟随符号链接。清理时取得清理租约并再次检查文件。它不修复 MP4 索引，不删除成功的 `.mp4`，也不扫描图库或用户源文件。

已通过校验的视频改名失败时，应用保留 `.mp4.pending` 文件和诊断信息，队列将该项标为“待发布”。在队列、结果区或转码历史中点击“重试发布”，即可发布原成品。若视频已经发布但队列保存失败，页面会提示两个结果。下次加载队列时，应用核对成品报告里的队列项 ID 和已发布视频。报告与队列项匹配时恢复为完成。失败项仍有匹配的报告和暂存视频时，恢复为“待发布”。

视频通过校验后，如果 Native 清理失败，或 ArkTS 无法确认文件已关闭，应用会保留暂存 MP4 并记录清理错误。Native 释放结果不明时，应用还会暂停队列，并阻止新媒体任务直至重启。重启应用后，可在转码历史中点击“重试发布”。应用会重新检查视频元数据再改名。确认暂存视频和已发布视频都不存在时，队列把任务更新为失败，可以重新转码。存储读取出错时，任务仍为“待发布”。

进程退出遗留的暂存视频也可在历史中查看。正式报告和暂存报告均缺失时，重试会先检查视频元数据再改名。报告读取失败或内容损坏时暂停发布并保留暂存视频。报告恢复可读后，刷新历史再操作。自动清理保留暂存视频及其报告，并显示已删除和未能删除的数量。若应用提示需要重启，重启后可在对应历史卡片中手动删除不需要的暂存视频。

删除历史时，应用先删除视频文件，再删除报告。暂存视频删除失败时，保留原报告及对应的发布限制。

<a id="state-files"></a>

#### 配置和任务数据保存在哪里

下表中的 `filesDir` 是应用上下文返回的应用私有目录。该路径不能跨应用或跨设备硬编码复用。

| 存储项 | 内容与使用方 | 写入和读取时点 |
|---|---|---|
| Preferences：`avcodec_configuration_v1` | `ConfigurationStore` 的 `current.snapshot`、`custom.snapshot`，含版本和播放/录制/Dump 数组 | 应用或保存预设时写入，下次初始化时校验恢复；不保存运行 fd |
| `filesDir/media_state/pending_sessions.json` | 最多 30 项未完成任务登记，以及等待写入录制历史的成品信息 | 任务开始时写入。播放和转码收尾后移除。录制页按会话 ID 补写已完成的录制。 |
| `filesDir/media_state/session_reports.json` | 播放、转码的最终报告，最多 30 项 | 收尾保存，设备页查看和导出；录制不写入 |
| `filesDir/media_state/transcode_queue.json` | 版本化转码队列、每项请求快照和失败后停止策略 | 队列操作和执行状态改变时保存，恢复时校验，保持暂停 |
| `filesDir/media_state/capability_snapshot.json` | `CodecCapabilityMatrix` 的版本化设备能力快照 | 用户保存快照时替换，用于前后对比 |
| `filesDir/media_state/baselines.json` | 用户选定的已完成会话基线，面板最多保留 20 项 | 设为基线时保存，查看报告时匹配 |
| `filesDir/transcodes/transcoded_<时间戳>.mp4` 和同名 `.json` | 成功视频与转码历史；失败/取消也可有 JSON，但没有成功视频 | 转码收尾写入，历史面板读取；生成期间视频名以 `.mp4.pending` 结尾 |

`MediaStateFiles` 在同一条 Promise 链中串行写入，读取会等待已入队的写入。每份 JSON 先写入 `.pending` 文件，由 `MediaFileWriter.writeAll()` 处理部分写入和零进展错误，再依次同步、关闭、改名。目录和文件拒绝符号链接。文件名由小写字母、下划线和 `.json` 后缀组成。读取上限为 8 MiB，写入快照限制为 2 Mi 个字符串代码单元。文件缺失时返回调用方提供的默认值。读写错误返回给调用方。关闭结果不明确时，应用重启前会暂停后续写入。

会话结束先保存报告，再移除待处理登记。两份文件分别提交，中途退出可能在磁盘留下两条记录。恢复列表核对已保存报告，隐藏已有完成结果的登记，确认恢复时也保留原报告。能力/报告解析器还会检查版本、字段范围和记录数量。分享报告前通过 `MediaReports.shareable()` 对 URI 和路径做替换，仍应自行检查剩余设备信息和文本。

会话面板按区块提示读取错误，成功加载的区块仍可使用。性能基线读取失败时，刷新成功后方可保存新基线。导出 JSON 和 TXT 时，应用在保存对话框返回后再次核对文件关闭状态，再打开目标文件。

<a id="configuration-mapping"></a>

#### 从界面选项到 Native 配置

播放和录制面板先编辑草稿，点击应用后写入正式模型；转码在生成请求或加入队列时取得选项快照。UI 显示的是请求值，实际输出另从 codec 描述和状态读取。增加选项时可按下面的例子追踪，不要只修改面板文字。

| 选项 | 模型到请求 | Native 生效位置 | 实际结果和限制 |
|---|---|---|---|
| 转码编码格式 | `codecIndex` → `mime`：`video/avc` 或 `video/hevc` | `InspectCodecs()` 选实例，`ConfigureEncoderFormat()` 建 Format | `StartMuxer()` 读取编码输出描述；结果校验再检查文件 MIME |
| 转码尺寸与过滤 | `sizeIndex` → `longEdge`，`resizeMode`，`quality.filter` → `scalingFilter` | 尺寸计算、`TranscodeFrames::Process()` 或 GPU `PlanGeometry()` | Buffer 支持最近邻／双线性／面积；GPU 支持最近邻／双线性；直连保留原尺寸 |
| 帧率上限 | `quality.frameRate` → `frameRateLimit`：0/24/30/60/120 | `DropFrame()` 按 PTS 分桶，`OutputFrameRate()` 限制编码请求帧率 | 0 跟随源，不做插帧；编码设置和实际输出计数分开观察 |
| 码率与关键帧 | `bitrateIndex` → bit/s，`bitrateMode` → VBR/CBR，关键帧选项 → ms | `OH_MD_KEY_BITRATE`、`OH_MD_KEY_VIDEO_ENCODE_BITRATE_MODE`、`OH_MD_KEY_I_FRAME_INTERVAL` | 能力预检和 Configure 都检查；目标码率不保证每个短窗口都相同 |
| AAC 输出布局 | `quality.audioRate/audioChannels/audioBitrate/audioSourceLayout` → Hz、输出声道、码率及六声道源顺序声明 | `TranscodeAudioPipeline::Configure()` 与流式 PCM 转换 | 仅AAC转换使用；采样率0跟随源，声道0在支持时跟随源；六声道输入必须显式声明5.1顺序，输出仍为单/双声道 |
| 选定区间 | 页面秒数字符串 → `startTimeMs/endTimeMs` → Native 微秒 | Seek 到前一同步帧、过滤范围外画面、排空真实 EOS、重排 PTS | Buffer／GPU 支持，原码流转封装处理整段 |

<a id="diagnostic-definitions"></a>

### 时间单位、诊断指标和基线

媒体时间用于定位内容，经过时间用于测量执行。`Date.now()` 的毫秒时间戳用于记录和命名；转码阶段计时使用 `steady_clock`；播放器根据送显调度生成传给 `RenderOutputBufferAtTime()` 的纳秒时间点。文件 PTS 不能直接用作系统送显时刻。

| 字段或指标 | 单位与计算位置 | 阅读时的边界 |
|---|---|---|
| Buffer `pts`、Native 区间和媒体位置 | 微秒；来自样本属性或时间线计算 | UI 区间请求为 ms，进度显示为秒，必须在接口边界换算 |
| `PlaybackTimelineEvent.elapsedUs` / 报告 `elapsedMs` | 会话经过微秒 / 序列化后的毫秒 | 属于当前会话的事件时间，不是文件 PTS |
| `avOffsetUs` | 视频同步决策前的微秒偏差 | 正值视频领先、负值落后；音频时钟不可用时不能当成有效同步结论 |
| `seekRebuildUs` / `seekFirstOutputUs` | Seek 链路恢复 / 第一次有效输出耗时，微秒 | 包含复用 Flush 等流程，不代表每次新建 decoder；未知值不当成 0 |
| Present 调用 P95/max、`VideoSinkDiagnostics` | 微秒；应用提交调用及后端阶段计时 | Present P95/max 来自最近最多 512 次记录；sink 平均值使用其累计计数；二者都不是 GPU 帧完成延迟 |
| 转码阶段 calls/total/average/max | `TranscodeDiagnostics` 每阶段调用次数和毫秒 | total/average/max 覆盖任务内该阶段已记录的调用；P95 仅取最近 256 次样本 |
| decoder-output / encoder-input / encoder-output 等待 | 从 TRY_AGAIN 到通道下次返回非 TRY_AGAIN 结果的毫秒数 | 包括轮询间隔与期间的处理耗时；通道间可能重叠，不能相加作为端到端延迟 |
| 转码 frames、fps、速度、ETA | 有效视频输出计数和媒体/实际经过时间推算 | codec config 不算画面；含初始化影响，预计剩余时间在无有效样本时未知 |
| copiedBytes、编码/音频字节、文件大小 | 累计字节 | copiedBytes 只统计目标有效像素，不含 padding；其余分别是样本负载和容器大小 |

播放面板每 250 ms 读取只读快照，各计数和事件的重置由播放会话、Seek 和对应诊断模块负责。转码按任务重新建立诊断，约 250 ms 发布阶段快照；终态前补一次快照并结束尚未闭合的等待区间。轮询频率只是 UI 刷新频率，不是每帧采样率。对比日志时先核对会话 ID、实际链路和时间单位，再看 FPS 与耗时。

`MediaPerformanceBaseline`只比较已完成且已计算完整SHA256的报告，要求operation、device、api、requested、observed以及素材SHA256和字节数一致，再按指标名称和单位匹配。基线必须大于零，当前值必须非负且有限；变化百分比为`(当前 - 基线) / 基线 × 100%`。配置摘要或实际结果变化后可能不再匹配。更高FPS和更高耗时的含义相反，页面显示差值供分析，不自动判定性能回退。

在设备页展开已完成的播放或转码报告，先点击“计算素材校验值”，再保存基线。新报告也需计算校验值后才能比较。校验在计时结束后分块异步读取整个源文件，期间占用文件任务租约；开始和结束时都检查文件大小及修改时间。文件变化、权限失效或读取失败时保留原报告，权限失效时可重新授权未改动的原文件后重试；文件已变化时需重新运行任务。旧报告继续显示和导出，缺少素材身份时不参与比较。

报告还包含应用版本、构建时间、Git提交号和源码SHA256。构建脚本自动生成这些字段；源码压缩包没有Git记录时提交号记为unknown。源码校验包含本地代码改动，排除生成文件和本机签名配置。提交号及源码校验值用于追溯版本，允许跨版本比较。源URI只保存在本地报告，导出JSON/TXT时移除URI并保留校验值。

<a id="capability-snapshots"></a>

### 设备能力快照怎样比较

设备页把查询到的 codec 转成 `CodecCapabilityMatrix` 快照，包含版本、采集时间、设备、API 和能力行。行键使用 `codecType:mime:codecName`；像素格式、Profile、Level 和采样率等列表排序后再生成文本，避免系统枚举顺序变化造成假差异。比较按键输出新增、移除和字段变化，导入 JSON 也先校验版本、行数、键和字段类型。

未知范围用 `?` 保留，不能当成零或不支持。快照记录的是系统返回的能力声明；单独的最大实例数、分辨率范围和帧率范围不能相乘推导“该尺寸一定能并发这么多路”。具体组合仍由能力组合查询和实际创建、Configure、Start 验证。前后快照可以帮助解释系统更新或设备差异，不代表已经运行过其中所有组合。

### 按功能改代码时的入口

队列变更通过`PlaybackQueueController`的业务操作完成，路径数组只返回副本。切换请求保存队列版本、选择号和目标路径；追加项目保留有效请求，清空或替换队列使旧请求失效。`PlaybackCommandController`负责Seek、期望倍速及暂停互斥，Seek结束时应用当前倍速和温控状态，旧任务结果不再恢复控制项或显示提示。

`PlaybackFlowState`区分`idle`、`preparing`、`active`、`stopping`、`releasing`和`close_pending`。起播只允许在`idle`，播放控制只允许在`active`；Native释放结束前不能启动新任务，关闭结果不明时保留重启提示。页面按钮从这些阶段推导，Native编解码状态仍由Native维护。

播放入口统一调用[PlaybackFlowController](entry/src/main/ets/controller/PlaybackFlowController.ets)。它负责URI准备取消、停止顺序、完成分派、队列续播、单次错误恢复、恢复位置Seek。`PlaybackFlowState`提供页面需要观察的状态，`Index.ets`提供快照并处理界面事件；文件与Native租约仍由`PlaybackStartupController`管理。历史保存由[PlaybackHistoryCoordinator](entry/src/main/ets/controller/PlaybackHistoryCoordinator.ets)统一处理当前起播源、进度限流、完成标记和最终flush，选源控制器只负责选择与读取最近记录。流程通过`PlaybackFlowRuntime`调用URI准备、Native和定时器。新增播放入口或调整停止规则时，主要修改流程控制器及[直接调用它的Host测试](tests/host/PlaybackFlow.test.cjs)；核心测试提供业务输入并检查请求、状态和事件，页面字段与提示资源由独立适配测试覆盖。

本次沿用`entry/controller`存放场景业务控制器，保留编解码接口和Native文件的现有位置，未扩展为全工程目录迁移。页面适配测试只检查界面事件和页面钩子；本次迁移的设备回归单独记录在[ohosTest.md](ohosTest.md#playback-flow-migration)。

播放器的设置、Native 配置和页面反馈是同一条数据链。增加一个选项时，只改设置面板通常不够：还要确认它在哪个时点生效、是否需要进入媒体信息或诊断快照，以及旧设置是否会影响正在运行的 codec。

| 修改目标 | 需要经过的层 | 容易漏掉的边界 |
|---|---|---|
| 调整队列或待播规则 | `PlaybackQueueController` → `PlaybackQueueState.test.cjs`、`PlaybackOrdering.test.cjs` | 不直接改写数组或索引；异步等待后核对请求身份，追加与替换具有不同失效规则。 |
| 调整Seek、倍速或暂停 | `PlaybackCommandController` → `PlaybackCommand.test.cjs`；页面转发输入、映射提示 | 停止、离页和重播使旧Seek结果失效；Seek期间保留最新倍速，完成后按当前温控状态恢复。 |
| 调整历史保存策略 | `PlaybackHistoryCoordinator` → `PlaybackHistoryCoordinator.test.cjs` | 保存始终归属已启动源；旧保存结果不能改变同URI重播的限流位置。普通写入沿用历史模型的失败退避，停止和最终flush可立即重试。 |
| 增加播放入口或调整停止规则 | `PlaybackFlowController` → `PlaybackFlow.test.cjs`；入口转发到`play`、`stop`、`leave`或`switchQueue` | 取消代次、迟到结果校验及续播判断留在流程内；页面响应界面事件，启动控制器在Native完成后关闭输入并释放租约。 |
| 增加转码选项 | `TranscodeModel`/`TranscodeQualityModel` → `TranscodeRequest` 类型 → `TranscoderNative::ReadOptions()` → `TranscodeOptions` → 对应 Native 阶段 | 同步更新队列快照与校验、能力预检、实际结果和预览；处理选项需明确 Buffer/Surface/转封装适用范围，不能只影响 UI。 |
| 增加恢复或报告字段 | Model 快照 → `MediaStateFiles`/报告解析校验 → 队列恢复或设备页展示 | 更新版本/范围校验和分享过滤；中断恢复不复用旧 fd，单文件替换不代表多文件事务。 |
| 增加播放设置 | `PlayerSettingsModel` 校验并生成 `PlayOptions` → `PlayerNapiParser` 解析 → `SampleInfo` 保存 → `Player` 或 decoder 创建时应用 | 区分“立即生效”和“下次播放生效”。像音量可以实时调用 Renderer；Surface、解码器类型和低时延配置需要在创建对象时确定。设置面板使用草稿值，取消时不能改动已保存配置。 |
| 增加媒体详情字段 | `Demuxer` 读取 Source/Track Format → 复制到 `MediaSourceInfo` 或音视频轨结构 → `PlayerNapiSerializer` 转成 JS 对象 → `MediaInfoPanel` 展示 | SDK 的 Format 和 DumpInfo 字符串都是临时对象或临时地址。要复制需要展示的值，不能把 `OH_AVFormat*` 或其内部字符串留到播放后使用。 |
| 增加播放器实时状态 | Native `PlaybackInfo` 或诊断快照 → `PlayerNapiSerializer` → `PlaybackViewModel` → 对应 UI 面板 | 高频查询只返回小型快照。不要把原始 Format、大块 PCM 数据或 codec Buffer 放进每 250 ms 轮询的对象。跨线程计数使用原子量或短时锁，不要让渲染回调等待 UI。 |
| 增加送显后端 | 实现 `VideoSink` → 在 `PrepareForPlayback()` 建立 decoder 输出目标 → 通过 `UsesSurfaceDecoder()` 明确输出契约 → `Present()` 消费本帧 → 挂入 `Player` 的模式选择 | sink 必须说明 decoder 输出是 Surface 还是可读 Buffer。输出线程退出后先 `Quiesce()`，codec Flush 后再清理旧时间线帧；只有 codec 不再使用 producer Surface 后才能完整 `Reset()`。进入sink的普通decoder输出索引必须且只能归还一次；EOS和线程停止时仍持有的Buffer由后续Destroy或Flush回收。 |
| 增加录制参数 | 设置草稿 → `RecorderSettingsModel` 校验 → CameraKit profile / encoder capability 查询 → Native `SampleInfo` → encoder `Configure()` | 前置能力查询只能排除已知不支持的组合，最终结果仍以 codec `Configure()` 为准。相机 profile 和 encoder 输入尺寸必须一致；不能只更新 UI 文案而不更新两侧实际参数。 |
| 增加可重复测试 | 纯数据规则放 Hypium/model 测试；旋转、裁剪等纯几何放 `tests/native`；真实 codec、Surface、相机与系统权限放手工用例 | 纯计算测试不能替代真机验证。设备能力、HDR 色彩链路、系统音频中断和 CameraKit 行为必须在目标设备上检查。 |

#### 新增播放选项时，沿着这条链检查

播放选项由设置页编辑，但 Native 才是运行时行为的最终入口。以新增一个 decoder 参数为例，改动应沿下图逐层传递：

```text
设置面板草稿
    ↓ 点击应用时校验
PlayerSettingsModel.createPlayOptions()
    ↓ 结构化 NAPI 对象
PlayerNapiParser
    ↓ Native 类型和范围校验
SampleInfo::codec / output
    ↓ 在 decoder Configure 或 Start 前应用
实际 codec 行为
    ↓ 需要时更新 MediaInfo 或 PlaybackInfo
ArkTS 状态模型和面板
```

有些值是源文件属性，有些是用户请求，还有些是设备实际采用的结果，三者不要混成一个字段。例如，用户选择“自动解码”是请求值；如果自动创建失败后回退软件解码，媒体详情应记录实际 decoder 类型，同时保留是否发生过回退。HDR Vivid 的容器声明也是媒体信息，不等于输出 Buffer 已确认真实动态元数据。

检查每个选项的生效时机也很重要。窗口、Surface、像素格式和 codec 类型参与 decoder 创建或配置，播放中修改它们意味着重建相关对象；音量、静音和播放倍速则由已有 Renderer/decoder 的运行期接口处理。UI 应在不支持的组合下禁用选项或明确提示，不能让 Native 收到一个必然失败的配置后再把失败解释成媒体文件损坏。

#### 新增 VideoSink 时，先定义 Buffer 交接

`VideoSink` 把音画同步和输出后端分开。一个 sink 的 `Present()` 收到 `VideoPresentRequest`，其中包含 decoder、当前输出 Buffer、媒体配置、运行上下文和本帧是否应该显示。sink 负责显示或丢弃，并保证当前输出索引在本次调用结束前归还；它不能把 `OH_AVBuffer*` 存起来等下一帧。

如果后端使用 producer Surface，初始化必须早于 decoder `Configure()`，因为 decoder 的输出 Surface 在配置阶段确定。`PrepareForPlayback()` 返回非空窗口后，`Player` 会把它交给 decoder；`UsesSurfaceDecoder()` 则告诉上层这条路径不提供普通可读 decoder Buffer。若初始化失败并选择 Buffer 回退，必须先确保 `sampleInfo.video.window` 不再指向上一轮的窗口，再创建 decoder，避免把已经释放的 Surface 地址传入新 codec。

GPU 后端的每帧回调只应通知送显线程“有新帧”，不应在 codec 回调线程里绑定 EGL、等待 fence 或提交 Vulkan 命令。停止和 Seek 的边界也不同：送显线程停止后执行 `Quiesce()`，先完成在途 GPU 工作并归还已取得的图形 Buffer；codec Flush 后清空旧时间线的待消费帧；decoder 不再使用 producer Surface 后，才注销回调并销毁 NativeImage、外部图像、Swapchain 和窗口租约。把这些阶段合并成一个析构函数，容易在旧帧仍被 GPU 采样时释放其底层 Buffer。

新增渲染后端时还要分别验证窗口尺寸、视频宽高比、容器 rotation、纹理原点和 crop。rotation 改变的是显示坐标系；stride/slice height 描述的是 Buffer 存储布局；两者不应使用同一套补偿。推荐先用固定尺寸和 0/90/180/270 度输入验证居中与等比，再用带 padding 的真实 NativeBuffer 检查纹理采样边界，最后在 UI 自动隐藏、全屏和窗口尺寸变化后重复验证。

#### 把诊断字段从 Native 带到界面

诊断字段需要说明统计对象和计时起止点。例如，“输出帧”是 decoder 交出的帧，“送显帧”是应用提交给 Surface/NativeWindow 的帧，“显示帧”则需要系统提供画面实际显示的反馈；本示例不能把前两者叫作屏幕实际刷新次数。

添加计数时，先确定更新点：输出计数放在成功取得输出 Buffer 后；丢帧计数放在同步策略明确决定丢弃时；送显次数只在后端提交成功后增加；耗时范围则从进入 `VideoSink::Present()` 开始，到该次提交或失败返回为止。Seek 预滚输出、EOS Buffer 和未进入 sink 的异常路径应按字段定义分别处理，不能重复记入。

字段需要完整经过 `PlaybackDiagnosticsInfo`、`Player::GetPlaybackInfo()`、NAPI serializer、`PlaybackInfoModel` / `PlaybackViewModel` 和诊断面板。计数应在新媒体、Stop、错误或新 Seek 时按字段语义重置；累计历史中断次数与当前时间线的帧数并不一定采用相同的重置规则。新增面板文字时也要确认中文和英文资源都存在，避免把文案硬编码进 ArkTS。

#### 测试按风险分层

模型测试适合覆盖索引边界、配置解析、播放状态格式化和 Seek 合并，因为输入输出确定，不依赖设备 codec。`VideoPresentationGeometryTest.cpp` 用固定窗口、媒体尺寸和 rotation 检查等比区域及纹理矩阵，可快速发现居中、裁剪和方向计算回归；它不验证 Vulkan 驱动是否能导入设备上的 NativeBuffer。

真机用例要覆盖不同层的交界：默认 Surface 播放常见 SDR；Buffer 模式检查 stride 拷贝与 HDR 元数据；OpenGL/Vulkan 检查 decoder 是否真的配置到 NativeImage producer Surface、画面方向、比例和 Stop/Seek 后资源重建；音频还要验证纯音频、纯视频、音视频文件和多音轨切换；录制则检查停止后文件可被系统播放器重新打开。每次只变更一个关键条件，例如先固定文件和播放模式，再改变 decoder 或同步模式，日志才容易区分根因。

### 从现象定位具体环节

遇到播放问题时，先确认播放器实际采用的模式和轨道，再从 UI → NAPI → Source/Demuxer → codec → sink 的顺序向下看。只凭最终画面或一行错误日志，通常无法区分是初始化失败、输出 Buffer 未归还还是图形 Surface 没有帧。

| 现象 | 先看什么 | 下一步检查 |
|---|---|---|
| 选中文件后没有首帧 | 完成回调的 `reason`、Native 状态、媒体信息中的轨道和实际 decoder 类型 | 先分清 Source/Demuxer 创建失败，还是 decoder `Create/Configure/Start` 失败；再确认 `Start()` 后输入队列是否有压缩样本、输出队列是否有首帧。自动回退只适用于自动 decoder 策略，显式硬解失败时直接报错。 |
| 只有声音或只有画面 | `hasAudioTrack` / `hasVideoTrack`、输出 Buffer 计数、音频欠载和送显计数 | 纯音频没有 video worker 或 XComponent 帧；纯视频没有 AudioRenderer 时由成功送显的 PTS 更新进度。若媒体信息存在轨道但相应计数为零，再看该轨 decoder 的输入和 EOS 是否推进。 |
| 切换音轨后静音或进度停止 | 新音轨的 MIME、codec config、音频输出 Buffer 数、PCM 队列时长、AudioRenderer 时间戳 | 候选轨预检是否成功、旧音频 worker 是否退出、Demuxer 是否切到新轨、当前时间点之前的 PCM 是否被丢弃。若视频计数继续而音频时钟未建立，先查音频链路，不要用 UI 进度条推断 decoder 已经 Seek。 |
| Seek 返回失败或画面迟迟不动 | 请求是否被 `superseded`、Seek 链路恢复耗时、第一个目标帧耗时、目标附近的同步帧 | 区分“请求被新拖动位置合并”“同步帧索引不可用”“Flush/音频链路恢复慢”和“链路恢复成功但目标帧迟到”。长 GOP 媒体必须从同步帧解码预滚；不要直接显示预滚帧或把 UI 位置当成 Native 已完成位置。 |
| OpenGL/Vulkan 画面全黑、绿屏或比例不对 | 日志中的 sink 类型、`UsesSurfaceDecoder()`、NativeImage producer Surface 是否传给 decoder、送显失败/耗时 | 确认不是意外走到 Buffer 回退；检查 NativeBuffer acquire 和 fence、外部图像导入、窗口 extent、crop/stride 矩阵及 rotation。问题在 Stop/切视频后持续时，再看上一轮 sink 是否先 Quiesce、旧 Buffer 是否归还、窗口 lease 是否更新。 |
| HDR Vivid 水印没有出现 | 分开看容器声明、输出 Buffer 的 HDR 类型、动态元数据读取结果和水印状态 | 容器声明仅用于媒体详情；应用水印是对输出元数据的确认。Surface/GPU 路径可能无法直接读到 decoder 输出 Buffer，此时“未确认”不等于系统没有按 HDR 显示。HDR 转 BT.709 的配置结果也不能由水印代替判断。 |
| 录制文件存在但打不开 | 相机frame-end、视频/音频EOS、Muxer Destroy、fd close的先后日志 | 确认视频和音频输出线程都读到EOS、完成join后再Destroy Muxer，容器收尾完成后才关闭fd。视频停了但音频仍采集或编码时，提前销毁Muxer会留下不完整容器。 |

采集日志时同时记录设备型号和系统版本、媒体封装与轨道信息、解码/送显模式、同步模式、是否启用倍速或 HDR 选项，以及问题发生在首播、切轨、Seek 还是 Stop。复现步骤尽量从新启动应用开始，只改一个设置再重试；如果先后切过多个媒体和模式，应把每一步的时间点写清楚，避免把上一条任务残留的帧或诊断计数当成本次结果。

### 常见问题

**基础播放应该改哪些设置？** 不需要改。先使用“自动选择 + Surface 模式直接送显 + 异步模式”，确认 M01 一类的常规文件可以播放。只有排查兼容性、Dump 或 HDR 元数据时才切换到软件解码或 BufferMode。

**选择文件后没有开始播放。** 从文件管理器或图库返回而未选择文件时，页面会提示“未选择媒体文件，请重新选择”。选择文件后仍失败时，先确认该文件不是 0 字节，并尝试在系统播放器中打开；再查看“媒体信息”和日志，确认是建源、解封装、能力检查还是 decoder 配置失败。

**为什么格式表中列出的媒体仍可能不能播放？** 格式表只列出常见能力。实际结果取决于文件的封装、码流、分辨率、帧率、Profile 和设备 codec 能力。选择“自动选择”时，系统 decoder 初始化失败会尝试一次软件解码；手动选择硬件解码时不会静默切换，便于定位设备能力问题。

**为什么 BufferMode、OpenGL 和 Vulkan 比 SurfaceMode 更耗性能？** SurfaceMode 把输出直接交给 XComponent Surface。BufferMode 需要申请目标 Buffer 并拷贝像素；OpenGL 需要通过 EGL 更新并绘制 NativeImage 外部纹理；Vulkan 需要取得 NativeImage Buffer、等待 fence、导入 OHOS 外部内存并在 Swapchain 中采样。这些模式都增加同步或合成工作，适合检查 Buffer 行为或验证图形后端，不作为默认播放路径。性能诊断中的 Buffer/GPU 送显耗时只统计实际送显工作。

**为什么 HDR Vivid 文件没有水印？** 水印只在实际输出 Buffer 同时包含 HDR Vivid 类型和有效动态元数据后显示。BufferMode 直接检查解码输出，SurfaceMode 会尽力检查 XComponent 最近一次 flush 的 Buffer。封装信息声明 HDR Vivid、普通 HDR10，或设备没有输出可读的动态元数据，都不会显示该应用侧水印。

**切换音轨时提示不支持。** 播放器会先用临时 AudioDecoder 对候选轨执行 Create + Configure 预检。预检失败时不会拆除当前音轨、AudioRenderer 或视频解码链路，当前媒体可以继续播放。候选轨的 MIME、采样率、声道数和码率可在“媒体信息”中查看。

**编译时找不到智能流畅或时域层级相关 Key。** 这通常表示本机 Native SDK 版本不包含对应 API。可升级到满足工程要求的 SDK；若需要兼容旧 SDK，可关闭 CMake 中的 `AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY` 或 `AVCODEC_SAMPLE_ENABLE_TEMPORAL_LAYER_ID` 开关。关闭后仅移除可选增强能力，不影响基础播放和录制。

### 环境配置

运行本示例需要系统 API 版本为 `26.1.0` 或更高的标准系统设备。视频解码器资源回收回调从该版本开始提供。工程采用 Stage 模型，`runtimeOS` 为 `OpenHarmony`，编译、目标和兼容 SDK 均配置为 `26.0.0`。确认 DevEco Studio 使用的 SDK 目录内包含回收回调的 Native 接口声明和导出库，再为 `entry` 配置本机调试签名。[构建配置](build-profile.json5) · [系统能力配置](entry/src/main/syscap.json)

[系统能力报错示例](screenshots/syscap-configuration-error.png)

### 相关权限

- `ohos.permission.CAMERA` 用于相机预览和录制。[权限说明](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/AccessToken/permissions-for-all-user.md#ohospermissioncamera)
- `ohos.permission.MICROPHONE` 用于开启录音时采集声音。[权限说明](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/AccessToken/permissions-for-all-user.md#ohospermissionmicrophone)
- `ohos.permission.FILE_ACCESS_PERSIST` 用于保留经文件选择器授予的文档访问权限，以便从历史记录重新打开。[播放文件授权](entry/src/main/ets/controller/PlaybackUriAccessController.ets)
- `ohos.permission.INTERNET` 用于 Native 播放入口通过 `inputUri` 打开网络媒体。首页的文件管理和图库入口使用本地媒体。[播放参数声明](entry/src/main/cpp/types/libplayer/index.d.ts)

### 依赖

系统依赖包括 ArkUI XComponent、CameraKit、AVCodec、AVSource/AVDemuxer、AVMuxer、OHAudio、NativeWindow 和 NativeBuffer。OpenGL 与 Vulkan 使用系统图形接口。[Native 构建配置](entry/src/main/cpp/CMakeLists.txt)

### 约束与限制

1. 使用系统 API 版本为 `26.1.0` 或更高的标准系统设备。工程声明 `default` 和 `tablet`，各功能的可用性取决于设备能力。
2. 使用支持工程所配置的 SDK `26.0.0` 的 DevEco Studio。
3. 硬件编解码、HDR Vivid、智能流畅、相机规格及像素格式以设备实际查询和配置结果为准。

### 下载

如需单独下载本工程，先在现有 Git 工作区之外新建空目录并进入该目录。Windows 使用 Git Bash，Linux 或 macOS 使用可运行 Git 的终端。

```bash
git init
git config core.sparsecheckout true
echo code/DocsSample/Media/AVCodec/AVCodec/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```

下载完成后，在 DevEco Studio 中打开 `code/DocsSample/Media/AVCodec/AVCodec`。

### 自动验证入口

素材回归使用完整播放器的Native库，在arm64真机的离屏窗口运行异步Surface与同步Buffer两种组合，并核对帧数和末帧时间戳。[素材清单与执行命令](tests/README.md#device-media-regression)

使用单调时钟送显时，PTS向前跳过四个标称帧间隔以上会重建时钟锚点，判定阈值限制在10至60秒。低帧率和一般的可变帧率仍按原有帧间隔送显。[送显时钟](entry/src/main/cpp/sample/player/sync/VideoFramePacer.h)

导出视频时，先打开并检查原文件，再写入系统选择器授权的位置。Dump 复制和关闭同时失败时会保留复制错误。无法确认文件已关闭时，需重启应用后再启动媒体任务。

转码历史首页独立于存储统计加载，刷新前按同一份排序清单翻页。统计成功后显示更新时间。确认清理未完成文件后，应用会重新扫描转码目录。

录制诊断单独记录相机收尾失败的位置和错误码。相机释放结果不明时，需重启应用后再启动媒体任务。

文件管理和图库分别授予目标URI的写入权限。SDK的重命名接口用于应用沙箱路径。开始写入后若失败，所选位置可能留下未写完的副本。应用内转码成品仍可再次导出。

在当前示例目录运行下列命令。SDK路径应指向同时包含ets和native的版本目录；Windows上的Native宿主测试通过WSL内的LLVM C++编译器执行。用`CXX`或`--cxx`指定其Linux可执行文件路径。

```powershell
$env:OHOS_SDK_HOME = '<SDK版本目录>'
$env:DEVECO_STUDIO_HOME = '<DevEco Studio安装目录>'
$env:AVCODEC_WSL_DISTRO = '<wsl --list显示的发行版名>'
node scripts/verify.mjs
```

脚本依次运行Host回归及验证入口测试、`tests/native/targets.json`登记的Native测试、CodeLinter和HAP构建。每个命令均有限时，日志保存在`.validation/logs/`，任一步失败都会返回非零退出码。也可用`--only host|native|lint|build`单独执行一个阶段。Node应使用DevEco Studio随附版本，或先把该版本加入PATH。超时参数、依赖、检查范围、存量告警和PR验证要求见[验证说明](tests/README.md)。脚本可接入CI；远端必需检查需要仓库维护者配置。

应用在前台播放视频或实际录制时保持屏幕常亮；暂停、停止、离页和进入后台后恢复系统息屏策略。纯音频播放和空闲页面不主动维持常亮。媒体库查询在成功、失败及结果关闭异常时均尝试释放PhotoAccessHelper；录制初始化失败保留原始错误对象，便于查看阶段、错误码和错误信息。

播放历史更新等待读取初始化完成。每轮保存最多尝试两次，并返回是否落盘；普通进度失败后退避5秒，期间合并最新快照，页面不推进已保存位置。重新加载保留未落盘进度，损坏JSON或非数组根节点阻止写入。停止和最终flush可立即重试，自然完成的最终保存不阻塞界面清理与续播。重新选择媒体、清空队列或离页后，旧选择结果和延迟播放失效；URI授权返回后也会重新核对请求。

URI准备期间停止会取消本次启动，旧准备成功或失败后返回均不会起播，也不会改动新任务的按钮状态。已启动播放仍保留完成回调负责收尾。队列切换保存播放代次、队列和目标路径，等待AVSession停止及Seek空闲后重新核对，再改写路径与索引。停止期间点击不同队列项会替换待播目标，重新点击正在停止的项则在收尾后从头播放；这些操作不重复请求Native停止。追加队列项保留队列身份，不取消正在等待的有效切换；清空、替换队列或改选来源仍可使旧切换失效。Host自动验证与设备回归均已覆盖生产页面方法与来源、队列控制器之间的组合流程。

AVSession任一控制监听注册失败时，启动流程停止并清理该会话，不激活缺少控制操作的媒体面板；下一次启动会重新创建会话。A-B循环重新设置有效端点后忽略旧Seek结果，旧请求失败不会清除新端点；重新设置A点会停止旧轮询，设置有效B点后再启动。

音轨选择框、恢复位置提示和字幕结果均核对发起时的播放代次。字幕取消后不再进入下一步读取或解析；拖动预览取消后，迟到的图像生成器直接释放，不再绑定fd和取帧。AVSession逐项解绑监听，单项失败不跳过剩余监听及STOP状态同步；旧代次排队中的控制回调不能操作新播放，复用会话时同样有效。历史列表返回独立条目，完成标记先参与恢复排序，再保留最近20条。转码队列入队和恢复时复制选项与质量参数。十轮修复及Host覆盖范围见[验证说明](tests/README.md#ten-round-review)。

录制授权和保存请求在页面隐藏或离开时失效，旧授权结果不再弹提示或打开保存面板，重复点击也不会并行启动。会话登记和输出初始化结束后重新检查取消状态，取消的请求不跳转录制页；尚未交接的资源在Native停止后关闭fd并释放租约和会话记录。路由已发出时以其结果决定资源归属：成功后交给录制页，失败则由启动流程清理。

保存面板的系统关闭按钮、返回和手势关闭统一取消尚未交接的录制启动。相机一旦开始停止或释放，就拒绝新的准备请求；录制页结束或隐藏后也忽略迟到的加载和准备结果，避免释放后重新打开相机。

### 验证结果

PiP启动绑定播放代次，重复启动共用同一请求；停止先让旧回调失效，再等待创建或启动结束。清理时逐项解绑监听，系统关闭失败则保留控制器以便重试。PiP控制和单帧跳转统一经过`PlaybackCommandController`，复用Seek互斥与目标暂停状态。起播结果改为`started`、`releasing`、`rejected`和`close_pending`四类并附具体原因，文件与租约仍由原启动尝试负责归还。

早期迁移时的17套Host回归包含生产Flow、Command和Seek控制器的组合测试，以及PiP取消和清理故障。SGT-AL10真机轮询采样重复3轮，9项全部通过；空闲、播放和暂停的完整模型更新均值分别为0.581ms、0.862ms和0.914ms，保留现有250ms刷新周期。采样只覆盖音频与未挂载ArkUI的模型，不包含页面渲染和视频或GPU负载。命令、原始日志和限制见[验证说明](tests/README.md)，系统PiP和页面迁移的设备回归均为Pass，逐项结果见[测试指南](ohosTest.md#playback-flow-migration)。

| 检查项 | 结果 |
|---|---|
| 324条功能、兼容性、稳定性及新增回归用例 | Pass |
| 容器及裸码流播放、拖动缩略图和同步、异步视频 EOS | Pass。[测试记录](ohosTest.md#current-avcodec-regression) |
| 19套Host回归与3组验证入口检查 | Pass |
| 24项Native宿主测试（Debug、Release） | Pass |
| 队列恢复、成品发布、停止诊断及文件关闭真机专项（5项） | Pass |
| ASan、UBSan：各5项Native定向测试 | Pass |
| 播放流程、PiP、资源归属与EOS设备回归 | Pass |
| CodeLinter | Pass：245条存量结果，0条新增；基线未修改 |
| HAP构建与签名 | Pass |
| 默认Hypium设备测试：49条 | Pass |
| 解码器资源回收、播放尾音、WebVTT 和转码队列回归 | Pass。[资源回收](ohosTest.md#decoder-reclaim-regression) · [专项记录](ohosTest.md#storage-audio-subtitle-queue-regression) |
| 音频轮询设备采样：3轮、9项 | Pass |

测试步骤和逐项结果见[测试指南](ohosTest.md)，自动验证范围与运行方法见[验证说明](tests/README.md)。构建仍有存量警告。

## 开发约定

代码、测试、注释和文档编写遵守仓库[CodeCommitChecklist.md](../../../../../CodeCommitChecklist.md)与[测试约定](tests/README.md)，检查函数长度、lambda显式捕获、ArkTS成员访问范围、术语及验证结果。

### 转码快照与Native资源归属

转码在异步预检前保存请求和配置说明，预检、区间校验、大小预估、提交和报告共用该快照。队列和失败后停止策略保存在同一个版本化文件中。恢复时兼容原先分开保存的队列和策略，旧7项或8项设置数组会转换为具名设置。下一次保存队列编辑时写入新格式。

转码执行控制器持有源文件和`.mp4.pending`输出，直到收尾完成。Native转码成功且两个文件均确认关闭后，控制器将临时文件改名为正式成品。关闭结果不明时保留临时文件和待处理会话，供应用重启后恢复。

转码、预检和预览合并同一fd的并发关闭。EBADF视为已关闭；非EBADF关闭错误保留File与任务阻止状态，暂停队列并提示重启应用。界面结束忙碌状态，但不能启动后续媒体任务，转码待处理会话保留。同进程不重复关闭结果不明的fd，避免误关系统已复用的描述符。

转码预览确认源文件关闭后，才发布仍属于当前请求的原图、处理图、时间戳和配置。关闭失败或请求过期时释放临时 PixelMap。处理和关闭同时失败时，保留原处理异常及媒体任务占用状态。

播放和录制的Native诊断通过`cleanupProgress`提供当前阶段、阶段耗时、总耗时、阶段版本和收尾是否仍在进行。耗时以毫秒计，播放完成诊断还会保留最终快照。可用这些字段判断等待发生在线程退出、编解码器释放还是输出收尾阶段。

转码分配编号时避开已有成品、历史、临时文件和持久化队列已预留的输出路径。历史报告关闭结果不明时，应用保留已发布成品和待处理会话，并暂停队列。会话恢复时，已有对应报告的记录不会再显示为待处理。回归结果见[追加五轮检视](tests/README.md#five-round-review)。

录音在采集前按2秒S16LE样本量分配固定PCM环形队列，至少容纳一个最大输入块、最多4MiB；参数无效或所需容量超限时初始化失败。回调不扩容、不前移剩余样本，溢出进入既有错误收尾且保留已排队数据。诊断audio对象增加积压峰值、容量、溢出次数及含锁等待的队列处理耗时，不含后续诊断入账。同步音频EOS和既有Flush/Stop顺序保持原样。

播放音频回调上下文由Player集中持有，renderer释放且工作线程退出后才销毁。Vulkan按帧、交换链与上传图像的有效期分组，支持部分初始化和重复清理；sink仍先等待GPU完成，再释放依赖资源，析构不隐藏等待。NativeBuffer导入缓存沿用原所有权。Host回归、录音缓存基准和设备回归结果分别见[验证说明](tests/README.md#转码与native资源调整)与[测试指南](ohosTest.md#native-resource-regression)。

### 合并回归修复

异步视频输入对同一回调Buffer执行空值检查和提交；按索引归还音频输出复用现有校验与错误处理；Muxer保留本地释放约定；音频输出示例先读取原子计数，再传入日志接口。Native回归直接调用生产实现，结果及设备验证范围见[合并回归验证](tests/README.md#合并回归验证)。

### 异步播放控制与基准收尾

切换音轨与Seek共用操作占用状态。切轨期间暂停、静音入口提示忙碌，倍速只更新期望值；当前操作结束后应用最新倍速，后续Seek继续按原队列执行。停止先使结果失效，再等待已提交操作完成，旧结果不更新下一次播放的控制项。

应用前后台状态跨播放任务保留。生命周期回调提交状态后即可返回，播放线程应用最新状态，起播和 Seek 也会在恢复输出前核对。关闭后台播放时，应用在后台保持暂停，回到前台后恢复因进入后台而暂停的任务。用户主动暂停会保留。轮询基准同时遇到处理失败和清理失败时保留原处理异常，并记录清理结果，Native 完成通知前继续持有输入。验证范围见[检视修复回归](tests/README.md#检视修复回归)。
