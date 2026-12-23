# ImmersiveLayoutInsets简介

### 介绍

本示例演示在Stage模型下使用AvoidAreaInsets（getAvoidAreaInsets + onAvoidAreaInsetsChange）进行沉浸式布局避让。应用启动后获取主窗口对象，设置窗口进入全屏布局模式，并通过避让区边衬感知系统避让区域，精确计算四方向padding完成布局避让。

### 效果预览

<img src="screenshots/ImmersiveLayoutInsets.png" alt="ImmersiveLayoutInsets" width="300">

### 使用说明

1. 启动应用。
2. 应用在创建主窗口后获取Window对象。
3. 调用setWindowLayoutFullScreen接口设置沉浸式布局。
4. 通过getAvoidAreaInsets获取避让区边衬，onAvoidAreaInsetsChange监听避让区边衬变化。
5. 旋转设备观察避让区边衬数值的变化。

### 工程目录

```
entry/src/main/ets/
|---entryability
|   |---EntryAbility.ets
|---entrybackupability
|---pages
|   |---Index.ets
```

### 具体实现

避让区边衬的获取与监听在EntryAbility中实现，源码参考：[EntryAbility.ets](entry/src/main/ets/entryability/EntryAbility.ets)。

目标页面在Index中实现，源码参考：[Index.ets](entry/src/main/ets/pages/Index.ets)。

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1. 本示例仅支持标准系统上运行。
2. 本示例为Stage模型。
3. sdk: 23
   deveco: 6.1.0 Release

### 下载

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/ArkUIWindowSamples/ImmersiveLayoutInsets > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
