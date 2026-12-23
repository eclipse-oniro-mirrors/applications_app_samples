# WindowZOrder示例

### 介绍

本示例演示窗口层级相关的两个典型场景：

1. 使用模态窗口实现关键操作确认：通过createSubWindowWithOptions接口创建模态窗口，承载删除确认弹窗。模态窗口显示后，父窗口不能响应用户操作，直至该窗口关闭。

2. 实现应用主窗口不被遮挡：通过setWindowTopmost接口，即使打开其它应用，应用主窗口仍然前台显示（需申请ohos.permission.WINDOW_TOPMOST权限，仅在自由窗口状态下生效）。

### 效果预览

| 主窗口 | 模态确认窗口 |
| ---------------------------------------- | ---------------------------------------- |
| ![image](screenshots/screenshot_1.jpg) | ![image](screenshots/screenshot_2.jpg) |

### 使用说明

1. 在PC/2in1设备上运行本示例。
2. 点击“Delete”按钮，弹出确认删除操作的模态窗口；在模态窗口中点击“Cancel”或“Delete”按钮关闭该窗口，主窗口恢复响应。
3. 点击“Set Topmost”按钮后，即使打开其它应用，本示例窗口仍然前台显示、不被遮挡；点击“Cancel Topmost”按钮后，主窗口恢复正常显示。

### 工程目录

```
entry/src/main/
|---ets
|   |---entryability
|   |   |---EntryAbility.ets           // 入口UIAbility，加载主页面
|   |---pages
|   |   |---Index.ets                  // 主页面
|   |   |---DeleteConfirm.ets          // 模态窗口承载的确认弹窗页面
|---resources
|---module.json5                        // 声明ohos.permission.WINDOW_TOPMOST权限
```

### 具体实现

- 模态窗口的创建逻辑在Index页面中，源码参考：[Index.ets](https://gitcode.com/openharmony/applications_app_samples/blob/master/code/DocsSample/ArkUISample/ArkUIWindowSamples/WindowZOrder/entry/src/main/ets/pages/Index.ets)
- 应用主窗口前台显示控制的实现逻辑在Index页面中，源码参考：[Index.ets](https://gitcode.com/openharmony/applications_app_samples/blob/master/code/DocsSample/ArkUISample/ArkUIWindowSamples/WindowZOrder/entry/src/main/ets/pages/Index.ets)

### 相关权限

| 权限名 | 权限级别 | 权限说明 |
| ------ | -------- | -------- |
| ohos.permission.WINDOW_TOPMOST | system_basic | 允许应用主窗口置顶显示，仅在自由窗口状态下生效。 |

### 依赖

不涉及。

### 约束与限制

1. 本示例仅支持标准系统上运行，建议在PC/2in1设备上验证，支持设备：华为平板、2in1。
2. 本示例为Stage模型，支持API Version 26及以上版本SDK。
3. 本示例需要使用DevEco Studio 6.0.0 Release及以上版本才可编译运行。
4. 主窗口置顶功能仅在自由窗口状态下生效，且需申请ohos.permission.WINDOW_TOPMOST权限。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/ArkUIWindowSamples/WindowZOrder > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
