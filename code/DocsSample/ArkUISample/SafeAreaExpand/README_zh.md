# Safe Area Expand（安全区域延伸）

[English](README.md)

## 介绍

本工程演示 ArkUI 默认避让下如何将背景、布局或滚动内容延伸到指定的避让区域，同时保留前景控件的可操作性。系统避让和组件级避让的示例使用 ArkUI 的安全区域属性。横竖屏与默认策略示例使用 [@kit.ArkUI](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkts-apis-uicontext-uicontext.md) 下的窗口和 UIContext 能力。

## 效果预览

| 首页 | 聊天裁剪 | 动态操作区 |
| --- | --- | --- |
| <img src="screenshots/overview.jpeg" width="200" alt="首页"> | <img src="screenshots/scroll_clipping.jpeg" width="200" alt="聊天裁剪"> | <img src="screenshots/dynamic_inset.jpeg" width="200" alt="动态操作区"> |

## 使用说明

| 构建目标 | 使用方式 |
| --- | --- |
| default | 安装并从桌面启动应用。首页可打开纯色和图片背景、视频延伸、系统避让、邻接、Navigation、底部 Tabs、自定义页签、滚动、分栏和旋转。横屏可观察分栏布局随窗口变化的效果。 |
| system | 用系统 SDK 编译并用系统应用签名。安装后启动应用，展开和收起底部操作区，观察 Scroll 底边随区域高度变化。 |

`default`产品的`Strategy`页面由独立的`StrategyAbility`启动。比较默认裁剪策略时，分别按以下设置冷启动两次。

1. 参照[强制停止进程](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/tools/aa-tool.md#强制停止进程命令force-stop)，停止包名为`com.samples.safeareaexpand`的应用。每次启动前都重复此步。
2. 参照[启动Ability](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/tools/aa-tool.md#启动命令start)，将`-b`设为`com.samples.safeareaexpand`，`-a`设为`StrategyAbility`。
3. 第一次启动时传入`--ps strategy off`，第二次传入`--ps strategy on`。滚动列表，观察顶部预留区域的裁剪效果。

## 工程目录和实现

- [entry/src/main/ets/pages](entry/src/main/ets/pages) 提供公开场景入口。[scenes](entry/src/main/ets/scenes) 保存同源页面及 Strategy 示例。
- [inset/src/main/ets/scenes](inset/src/main/ets/scenes) 包含系统接口 `safeAreaInset` 的动态边缘操作区示例。[系统接口参考](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-expand-safe-area-sys.md)
- 两个模块的 `ohosTest` 各自提供基础UI自动化用例。操作步骤和结果见 [ohosTest 记录](ohosTest.md)。
- `coast.svg` 和 `trail_map.svg` 是本工程的原创矢量图。`coast.mp4` 是原创静音动画，使用 [生成源码](media_source/generate_coast_video.py) 和 Pillow、imageio-ffmpeg 可重新导出。

## 约束与依赖

- 使用 Stage 模型和动态 ArkTS。公开、系统目标均使用 API 26.1.0 配套的 OpenHarmony SDK。系统目标需支持 `safeAreaInset` 系统声明，并使用目标设备允许的系统应用签名。
- 使用支持上述 SDK 的 DevEco Studio。示例可用于标准系统，设备和镜像的实际验证信息见 [ohosTest 记录](ohosTest.md)。
- 两个目标使用独立包名，分别为 `com.samples.safeareaexpand` 和 `com.samples.safeareaexpand.system`。功能页面无需申请额外的运行时权限。测试依赖 `@ohos/hypium`，图片和视频均随本工程提供。

## 下载

```sh
git clone --no-checkout https://gitcode.com/openharmony/applications_app_samples.git
cd applications_app_samples
git sparse-checkout set code/DocsSample/ArkUISample/SafeAreaExpand
git checkout master
git lfs pull --include="code/DocsSample/ArkUISample/SafeAreaExpand/**"
```
