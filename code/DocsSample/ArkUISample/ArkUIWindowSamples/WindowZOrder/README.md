# WindowZOrder示例

### 介绍

本示例演示窗口层级相关的两个典型场景：

1. 使用模态子窗实现关键操作确认：通过createSubWindowWithOptions接口创建模态子窗，承载删除确认弹窗。模态子窗弹出后遮蔽父窗口，父窗口不可交互，直至子窗关闭。

2. 实现应用主窗口置顶：通过setWindowTopmost接口将应用主窗口置于其他应用窗口之上，实现不被遮挡的常驻显示（需申请ohos.permission.WINDOW_TOPMOST权限，仅在自由窗口状态下生效）。

### 使用说明

1. 在PC/2in1设备上运行本示例。
2. 点击"Delete"按钮，弹出确认删除操作的模态子窗；在模态子窗中点击"Cancel"或"Delete"按钮关闭子窗，主窗口恢复交互。
3. 点击"Set Topmost"按钮将主窗口置顶，置顶期间打开其他应用窗口，本示例窗口不被遮挡；点击"Cancel Topmost"取消置顶。

### 工程目录

```
entry/src/main/
|---ets
|   |---entryability
|   |   |---EntryAbility.ets           // 入口UIAbility，加载主页面
|   |---pages
|   |   |---Index.ets                  // 主页面：模态子窗创建与主窗口置顶
|   |   |---DeleteConfirm.ets          // 模态子窗承载的确认弹窗页面
|---resources
|---module.json5                        // 声明ohos.permission.WINDOW_TOPMOST权限
```

### 具体实现

- 模态子窗的创建逻辑在Index页面中，源码参考：[Index.ets](https://gitcode.com/openharmony/applications_app_samples/blob/master/code/DocsSample/ArkUISample/ArkUIWindowSamples/WindowZOrder/entry/src/main/ets/pages/Index.ets)
- 主窗口置顶的实现逻辑在Index页面中，源码参考：[Index.ets](https://gitcode.com/openharmony/applications_app_samples/blob/master/code/DocsSample/ArkUISample/ArkUIWindowSamples/WindowZOrder/entry/src/main/ets/pages/Index.ets)
