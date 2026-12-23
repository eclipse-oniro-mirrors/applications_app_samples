# Tabs侧边栏模式示例

### 介绍

本示例展示 ArkUI `Tabs` 组件的侧边栏（Sidebar）页签样式，覆盖两种形态：

- 固定侧边栏样式：`TabBarStyle.SIDEBAR`，配合 `sidebarHeader` / `sidebarFooter` / `sidebarBottomBar` / `sidebarSearchable` 自定义侧边栏的头部、底部、底边栏与搜索框。
- 自适应侧边栏样式：`TabBarStyle.SIDEBAR_ADAPTABLE`，配合 `sidebarTitleBar` 与 `barDisplayModeBreakpoint`，在小屏（sm/md）下使用底部页签、在大屏（lg）下自动切换为侧边栏，并通过 `onBarDisplayModeChange` 监听模式切换。

入口页提供两个按钮，分别跳转到上述两个页面，方便对比两种样式效果。

相关接口参考：[Tabs 组件](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-container-tabs.md)。

### 效果预览

| 固定侧边栏样式 (TabBarStyle.SIDEBAR)  | 自适应侧边栏样式 (TabBarStyle.SIDEBAR_ADAPTABLE) |
| ----------------------------------- | --------------------------------------------- |
| ![](screenshots/device/sidebar_tabs.png) | ![](screenshots/device/adaptive_sidebar_tabs.png) |

### 使用说明

1. 启动应用进入入口页，页面展示顶部标题条与两个按钮。
2. 点击"侧边栏固定样式 (TabBarStyle.SIDEBAR)"按钮，进入固定侧边栏页面，可在侧边栏头部、底部、底边栏查看自定义内容，并使用搜索框过滤页签。
3. 返回入口页，点击"侧边栏自适应样式 (TabBarStyle.SIDEBAR_ADAPTABLE)"按钮，进入自适应侧边栏页面；在小屏设备下呈底部页签，在大屏或折叠屏宽屏下自动切换为侧边栏布局。
4. 可通过自动测试框架对入口跳转与页面加载进行测试与维护。

### 工程目录

```
entry/src/main/ets/
|---entryability
|---entrybackupability
|---pages
|   |---Index.ets                      // 应用主页面，提供两个按钮跳转到两种侧边栏样式页面
|   |---SidebarTabsPage.ets            // 固定侧边栏样式页面（TabBarStyle.SIDEBAR）
|   |---AdaptiveSidebarTabsPage.ets    // 自适应侧边栏样式页面（TabBarStyle.SIDEBAR_ADAPTABLE + 断点切换）
entry/src/ohosTest/
|---ets
|   |---test
|       |---Index.test.ets             // UI 自动化测试用例
|       |---Ability.test.ets           // 单元测试用例
|       |---List.test.ets              // 测试套件入口
```

## 具体实现

### 入口页跳转

`Index.ets` 作为入口页面，顶部为标题条，下方居中放置两个按钮，通过 `this.getUIContext().getRouter().pushUrl` 跳转到对应的特性页面：

- 按钮1 → `pages/SidebarTabsPage`
- 按钮2 → `pages/AdaptiveSidebarTabsPage`

两个按钮均带 `.id()`，便于 UI 自动化测试按 id 定位。源码参考：[Index.ets](entry/src/main/ets/pages/Index.ets)。

### 固定侧边栏样式（SidebarTabsPage）

使用 `Tabs().barStyle(TabBarStyle.SIDEBAR)` 将页签设置为固定侧边栏样式，并通过以下属性自定义侧边栏区域：

- `sidebarHeader`：通过 `ComponentContent` + `wrapBuilder` 注入头部内容（"Header"）。
- `sidebarFooter`：注入底部内容（"Footer"）。
- `sidebarBottomBar`：注入底边栏内容（"BottomBar"）。
- `sidebarSearchable({ placeholder: '搜索页签' })`：开启页签搜索能力。
- `showSidebarControlButton(true)`：显示侧边栏展开/收起控制按钮。

源码参考：[SidebarTabsPage.ets](entry/src/main/ets/pages/SidebarTabsPage.ets)。

### 自适应侧边栏样式（AdaptiveSidebarTabsPage）

使用 `Tabs().barStyle(TabBarStyle.SIDEBAR_ADAPTABLE)` 将页签设置为自适应侧边栏样式，并根据窗口断点在底部页签与侧边栏之间自动切换：

- `sidebarTitleBar({ icon, text })`：配置侧边栏标题栏（图标 + 文本）。
- `sidebarHeader` / `sidebarFooter` / `sidebarBottomBar` / `sidebarSearchable`：同固定样式。
- `barDisplayModeBreakpoint({ sm: BOTTOM_TABBAR, md: BOTTOM_TABBAR, lg: SIDEBAR })`：定义各断点下的页签展示形态——sm/md 走底部页签，lg 走侧边栏。
- `onBarDisplayModeChange`：监听展示模式切换并打印日志。

源码参考：[AdaptiveSidebarTabsPage.ets](entry/src/main/ets/pages/AdaptiveSidebarTabsPage.ets)。

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1. 本示例仅支持在标准系统上运行，支持设备：default（手机）、tablet（平板或折叠屏大屏）。
2. 本示例为 Stage 模型，compileSdkVersion 26.1.0，compatibleSdkVersion 26.0.0，runtimeOS：OpenHarmony。
3. 本示例需要使用支持 compileSdkVersion 26.1.0 的 DevEco Studio 版本才可编译运行。

### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/SidebarTabs > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
````
