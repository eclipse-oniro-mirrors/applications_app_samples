# LaunchService客户端

### 介绍

本示例展示了LaunchService（启动服务）客户端的开发方法：

1. 演示如何构造LaunchServiceDescriptor，定位服务端（LaunchServiceService）声明的DemoDaemon服务。
2. 演示如何调用launchServiceManager.start/stop接口，启动与停止DemoDaemon服务。
3. 演示如何调用launchServiceManager.connectService/disconnectService接口连接与断开DemoDaemonIpc服务，并通过rpc通信对象调用服务端提供的add运算。

### 效果展示

主界面提供"Start/Stop DemoDaemon"、"Connect/Disconnect DemoDaemonIpc"与"Call Add"按钮：启动/停止控制服务端声明的DemoDaemon服务；连接DemoDaemonIpc后（服务未运行时自动拉起），点击"Call Add"向服务端发起add运算请求。操作结果与运行日志可通过hilog观察。

### 工程目录

```
entry/src/main/
├── ets/
│   ├── entryability/
│   ├── entrybackupability/
│   └── pages/
│       └── Index.ets          // 主界面，提供启停/连接/断开/调用add按钮
├── module.json5               // 模块配置，声明USE_DAEMON_SERVICE权限
└── resources/
```

### 使用说明

1. **构造服务描述符**：通过LaunchServiceDescriptor指定目标服务：bundleName（com.samples.launchserviceservice）、moduleName（entry）、serviceName（DemoDaemon或DemoDaemonIpc）。
2. **启动服务**：点击"Start DemoDaemon"按钮调用`launchServiceManager.start`接口启动服务端声明的DemoDaemon服务（需目标服务已完成注册并激活）。
3. **停止服务**：点击"Stop DemoDaemon"按钮调用`launchServiceManager.stop`接口停止服务进程。
4. **连接服务**：点击"Connect DemoDaemonIpc"按钮调用`launchServiceManager.connectService`接口Connect DemoDaemonIpc服务（需目标服务已完成注册并激活，服务未运行时将自动拉起），连接成功后保存rpc通信对象。
5. **断开服务**：点击"Disconnect DemoDaemonIpc"按钮调用`launchServiceManager.disconnectService`接口断开连接。
6. **调用add**：连接成功后，点击"Call Add"按钮通过MessageSequence写入接口令牌与两个整数（10、20），调用rpc通信对象的`sendMessageRequest`向服务端发起add运算请求，读取运算结果。
7. 服务运行与通信日志可通过hilog观察。

### 具体实现

1. **接口调用**（`Index.ets`）：调用`launchServiceManager.start`/`stop`接口启停服务；调用`connectService`时传入LaunchServiceConnectCallback，在`onConnect`回调中保存rpc.IRemoteObject通信对象、`onDisconnect`回调中清理连接状态、`onFailed`回调中输出错误码日志。
2. **rpc通信**（`Index.ets`）：通过MessageSequence写入接口令牌（与服务端Stub描述符一致）与运算参数，await调用通信对象的`sendMessageRequest`（命令码1001与服务端约定）发起add请求，校验RequestResult的errCode后从reply读取运算结果，使用后调用`reclaim`释放。

### 相关权限

启动、停止与连接DemoDaemon需申请ohos.permission.USE_DAEMON_SERVICE权限，在module.json5的requestPermissions中声明。

### 依赖

需与服务端应用（LaunchServiceService）配合使用。

### 约束与限制

1. LaunchService仅支持PC/2in1设备。
2. 需与服务端应用（LaunchServiceService）配合使用。
3. 目标服务需已注册并处于激活状态才可启动或连接。
4. 本示例为Stage模型，支持API 26.1.0版本SDK，版本号：26.1.0.27。
5. 本示例需要使用DevEco Studio 26.1.0 Canary1及以上版本才可编译运行。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/Ability/LaunchServiceClient/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
