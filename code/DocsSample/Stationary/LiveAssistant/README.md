# LiveAssistant服务

### 介绍

1. onScreen（屏上感知）模块提供对屏上内容的感知能力。直播类应用可通过本模块向系统声明和更新直播页面的信息（包括应用信息、会话信息、直播状态等），系统基于声明的信息发布对应的直播状态广播，供屏上感知业务使用。

详细的接口介绍请参考[onScreen接口](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/reference/apis-multimodalawareness-kit/js-apis-awareness-onScreen.md)。

2. 实现对以下指南文件中 [屏上感知开发指导](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/device/stationary/multimodalawareness-onscreen-guidelines.md) 示例代码片段的工程化。保证指南中示例代码与sample工程文件同源。

### 效果预览

运行工程后，应用展示直播信息上报示例界面，包含直播应用名称（appName）、会话ID（sessionId）输入框，以及"声明直播信息（declarePageInfo）"、"开播（Start）"、"暂停（Pause）"、"停播（Stop）"按钮。点击"声明直播信息（declarePageInfo）"按钮后，界面展示系统返回的页面信息唯一标识key；点击"开播（Start）"、"暂停（Pause）"或"停播（Stop）"按钮后，界面展示对应直播状态的更新结果。

### 使用说明

1. 在主界面，设置直播应用名称（appName）和会话ID（sessionId）；
2. 点击"声明直播信息（declarePageInfo）"按钮声明当前直播页面的信息，保存系统返回的页面信息唯一标识key；
3. 点击"开播"、"暂停"或"停播"按钮，使用key更新直播状态。

### 工程目录

```
entry/src/
 ├── main
 │   ├── ets
 │   │   ├── entryability
 │   │   ├── entrybackupability
 │   │   └── pages
 │   │       └── Index.ets                   // onScreen调用
 │   ├── module.json5
 │   └── resources
 └── ohosTest
     └── ets
         └── test
             └── Ability.test.ets            // 自动化测试代码
```

### 具体实现

本样例展示了onScreen模块declarePageInfo和updatePageInfo接口的使用样例，包含声明直播页面信息、更新直播状态（开始、暂停、停止）。相关代码已封装在Index.ets中，源码参考：[Index.ets](./entry/src/main/ets/pages/Index.ets)

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1. 本示例仅支持标准系统上运行，支持设备：Phone、Tablet；
2. 本示例为Stage模型，支持API26版本SDK，SDK版本号（API Version 26.0.0）；
3. 本示例需要使用DevEco Studio 版本号（6.0.0 Release）版本才可编译运行；
4. 该接口在Phone、Tablet中可正常调用，在其余设备类型中返回801错误码。

### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/Stationary/LiveAssistant > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin OpenHarmony_feature_sta_20260331
````
