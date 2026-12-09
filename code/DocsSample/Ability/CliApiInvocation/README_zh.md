# 应用内通过接口调用CLI

### 简介

本示例展示[面向Agent的CLI命令概述](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/agent-capabilities/cli-for-agent-overview.md)相关接口的使用方法。

通过cliManager的queryToolSummaries与execCmd接口，在应用内直接查询设备CLI工具并调用ohos-aa工具的start命令启动目标应用，全程无需编写Native代码。

### 效果展示

![查询设备工具](screenshots/query_tools_result.png)

![启动目标应用](screenshots/start_ability_result.png)

### 约束

- 本示例仅支持PC/2in1设备。
- execCmd自API 26.0.1起为公开接口，queryToolSummaries自API 26.1.0起为公开接口。
- 调用前需在module.json5中申请ohos.permission.EXEC_PUBLIC_CLI_TOOL与ohos.permission.QUERY_PUBLIC_CLI_TOOL权限。

### 源码说明

1. 点击"查询设备工具 (ohos-aa)"按钮调用queryToolSummaries查询当前设备的CLI工具列表，结果显示在页面下方的结果区。
2. 点击"启动目标应用 (ohos-aa)"按钮调用execCmd执行ohos-aa start命令启动目标应用，执行过程中的事件回调与会话结果（sessionId、status、exitCode、outputText等）同样显示在结果区。

### 工程目录
```
entry/src/
├── main
│   ├── ets
│   │   ├── entryability
│   │   │   └── EntryAbility.ets                // 应用的Ability，加载主页面
│   │   ├── entrybackupability
│   │   │   └── EntryBackupAbility.ets          // 备份恢复能力
│   │   └── pages
│   │       └── Index.ets                       // 主页面，提供工具查询与启动应用按钮
│   ├── module.json5                            // 模块配置文件，声明EXEC_PUBLIC_CLI_TOOL与QUERY_PUBLIC_CLI_TOOL权限
│   ├── syscap.json                             // 系统能力配置
│   └── resources                               // 资源文件
└── ohosTest
    └── ets
        └── test
            └── Ability.test.ets                // 自动化测试源码
```

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/Ability/CliApiInvocation > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
