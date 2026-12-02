# 后台加载任务

### 介绍

本示例使用[@ohos.backgroundLoader](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-backgroundtasks-kit/js-apis-backgroundTaskManager.md) 接口，实现了注册后台加载任务、注销后台加载任务、完成后台加载任务、查询后台加载任务信息的功能。

### 效果预览

|首页                             |
|---------------------------------------|
|![image](screenshots/device/index.png)|

使用说明

1. 进入应用首页；
2. 点击"Register Task"按钮，在弹出的对话框中输入abilityName和taskId，点击OK注册后台加载任务；
3. 点击"Get Task Info"按钮，在弹出的对话框中输入taskId，点击OK查询后台加载任务信息；
4. 点击"Unregister Task"按钮，在弹出的对话框中输入abilityName和taskId，点击OK注销后台加载任务；
5. "ON_START Count"表示后台加载任务服务侧发送ON_START回调的次数；
6. "ON_STOP Count"表示后台加载任务服务侧发送ON_STOP回调的次数；
7. 开启"Skip finishTask"开关按钮，应用在触发后台加载任务执行ON_START回调时，会跳过执行finishTask，依此模拟执行超时情况；

### 工程目录
```
entry/src/main/ets/
|---Application
|   |---MyAbilityStage.ts                // AbilityStage，模块加载时初始化
|---feature
|   |---BackgroundLoaderFeature.ets       // 业务逻辑层，封装BackgroundLoaderModel与callee回调函数
|---model
|   |---MyMessageAble.ets                // 自定义Parcelable对象与常量
|---entryability
|   |---EntryAbility.ets                 // 入口Ability，注册ON_START/ON_STOP回调
|---entrybackupability
|   |---EntryBackupAbility.ets           // 备份恢复扩展Ability
|---pages
|   |---Index.ets                        // 首页，提供注册/查询/完成/注销任务按钮
|---util
|   |---Logger.ts                        // 日志工具类，封装hilog
```

### 具体实现

* 该示例使用[registerTask](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-backgroundtasks-kit/js-apis-backgroundTaskManager.md#backgroundloaderregistertask12)方法注册后台加载任务，使用[unregisterTask](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-backgroundtasks-kit/js-apis-backgroundTaskManager.md#backgroundloaderunregistertask12)方法注销后台加载任务。
* 该示例使用[finishTask](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-backgroundtasks-kit/js-apis-backgroundTaskManager.md#backgroundloaderfinishtask12)方法完成后台加载任务，使用[getTaskInfo](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-backgroundtasks-kit/js-apis-backgroundTaskManager.md#backgroundloadergettaskinfo12)方法查询后台加载任务信息。
* 该示例通过[callee.on](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-ability-kit/js-apis-app-ability-uiAbility.md#uiabilitycallee)监听backgroundLoader.ON_START和backgroundLoader.ON_STOP事件，在任务启动和停止时执行相应回调。
* 源码链接：[EntryAbility.ets](entry/src/main/ets/entryability/EntryAbility.ets)，[BackgroundLoaderFeature.ets](entry/src/main/ets/feature/BackgroundLoaderFeature.ets)，[Index.ets](entry/src/main/ets/pages/Index.ets)。
* 接口参考：[@ohos.backgroundTaskManager](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-backgroundtasks-kit/js-apis-backgroundTaskManager.md)。

### 相关权限

[ohos.permission.KEEP_BACKGROUND_RUNNING](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/AccessToken/permissions-for-all.md#ohospermissionkeep_background_running)

### 依赖

不涉及。

### 约束与限制

1.本示例仅支持标准系统上运行,支持设备：RK3568；

2.本示例工程目标 SDK 为 26.1.0，IDE 需支持该 SDK 的构建工具链；

### 下载

如需单独下载本工程，执行如下命令：
```
git init
git config core.sparsecheckout true
echo code/DocsSample/BackGroundTasksKit/BackgroundLoader/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master

```
