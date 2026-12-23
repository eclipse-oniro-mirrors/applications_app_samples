# AVCodecSample_Recorder_Wiki 测试说明

## 准备

在 DevEco Studio 中配置调试签名，在具备相机和 H.264 编码能力的真机上运行 `entry` 模块。授权相机后，把镜头对向测试图或简单物件。保存到文件管理可打开的位置。

## 预览、录制和保存

确认首页在录制前显示 9∶16 的实时预览。依次选择四种录制模式，每种开始录制后核对原按钮是否变为「结束录制」，并确认预览仍有画面。录制几秒后结束，在系统对话框中选择位置并保存。在文件管理中打开 MP4，检查画面、片尾和时长，再确认只有一条视频轨。

另录制一段 MP4，读取视频轨的显示矩阵，确认封装写入了顺时针 90° 的旋转信息。

| 场景 | 真机结果 |
| --- | --- |
| 竖屏预览与两按钮 | 通过。已核对预览画面、模式选择和开始、结束状态。 |
| 异步模式 · Surface模式 | 通过。单 H.264 视频轨，1280×720，383 帧，15.37 秒，解码到片尾。 |
| 同步模式 · Surface模式 | 通过。单 H.264 视频轨，1280×720，128 帧，5.13 秒，解码到片尾。 |
| 异步模式 · buffer模式 | 通过。单 H.264 视频轨，1280×720，124 帧，4.97 秒，解码到片尾。 |
| 同步模式 · buffer模式 | 通过。单 H.264 视频轨，1280×720，122 帧，4.89 秒，解码到片尾。 |
| 无 720p 时选最低分辨率 | 待验证。需要不支持 720p 的相机，或在宿主测试中构造相应的相机能力清单。 |
| 拒绝权限、取消保存和保存失败后重试 | 待验证。分别检查预览未打开、取消后按钮可再次使用，以及重试保存同一段成品。 |

真机按表中顺序每种录制一次。系统文件选择器保存了四份成品。使用 FFprobe 读取 MP4 轨道、分辨率、帧数和时长，再用 FFmpeg 将每份视频解码到片尾。日志中四次均先记录 `Video encoder reached EOS`，随后记录 `Recording resources released: completed`。[编码输出](entry/src/main/cpp/sample/recorder/output/video/RecorderVideoOutput.cpp) · [录制释放](entry/src/main/cpp/sample/recorder/core/RecorderRelease.cpp)

加入旋转信息后，使用异步模式和 Surface 输入在真机补录 1 次。成品包含一条 1280×720 的 H.264 视频轨，轨道显示矩阵为顺时针 90°。[封装代码](entry/src/main/cpp/capabilities/muxer.cpp)

## 首页冒烟测试

在 DevEco Studio 中连接真机，运行 `entry` 模块的 `ohosTest`。套件 `RecorderHomeTest` 检查首页的 `recordingMode` 和 `recordVideo` 组件。执行方式参见官方《单元测试框架使用指导》的“命令行执行测试脚本”章节。[测试源码](entry/src/ohosTest/ets/test/Ability.test.ets)

| 用例 | 真机结果 |
| --- | --- |
| `AVCodecSample_Recorder_Wiki_HomeControls_001` | Pass。执行 1 次，1 项通过。 |
