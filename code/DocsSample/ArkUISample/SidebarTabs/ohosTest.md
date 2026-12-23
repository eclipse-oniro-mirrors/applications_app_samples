| 测试功能 | 预置条件 | 输入 | 预期输出 | 测试结果 |
|---|---|---|---|---|
| 入口页加载 | 设备正常运行 | 启动应用进入入口页 | 入口页标题"Tabs 侧边栏模式"与两个按钮加载成功 | Pass |
| 跳转固定侧边栏页面 | 设备正常运行 | 点击"侧边栏固定样式 (TabBarStyle.SIDEBAR)"按钮 | 进入SidebarTabsPage，TabContent渲染出Page1，sidebarHeader渲染出Header | Pass |
| 跳转自适应侧边栏页面 | 设备正常运行 | 点击"侧边栏自适应样式 (TabBarStyle.SIDEBAR_ADAPTABLE)"按钮 | 进入AdaptiveSidebarTabsPage，TabContent渲染出Page1（sm/md底部页签、lg侧边栏） | Pass |
