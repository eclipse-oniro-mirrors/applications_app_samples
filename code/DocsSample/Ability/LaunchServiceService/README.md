# LaunchService服务端

### 介绍

本示例展示了LaunchService（启动服务）服务端的开发方法：

1. 演示如何将daemon类型的启动服务可执行程序（demo_daemon、demo_daemon_ipc）集成到应用工程（可执行程序源码与构建方法见LaunchServiceBinary示例工程）。
2. 演示如何在module.json5中通过launchServices标签声明启动服务（DemoDaemon、DemoDaemonIpc）。
3. 演示如何通过executableBinaryPaths标签将可执行文件打包进HAP。

### 效果展示

主界面提供"Register DemoDaemon"、"Unregister DemoDaemon"、"Register DemoDaemonIpc"与"Unregister DemoDaemonIpc"四个按钮，点击后调用launchServiceManager接口完成对应服务的注册与解注册。服务注册并激活后，系统按runAtLoad配置拉起demo_daemon、demo_daemon_ipc进程，运行日志与操作结果可通过hilog观察；客户端（LaunchServiceClient）可连接DemoDaemonIpc进行IPC通信。

### 工程目录

```
entry/
├── libs/
│   ├── arm64-v8a/demo_daemon       // 预置的启动服务可执行文件
│   └── arm64-v8a/demo_daemon_ipc   // 预置的提供IPC服务的可执行文件
└── src/main/
    ├── ets/
    │   ├── entryability/
    │   ├── entrybackupability/
    │   └── pages/
    │       └── Index.ets      // 主界面，提供注册/解注册DemoDaemon与DemoDaemonIpc按钮
    ├── module.json5           // 模块配置，声明executableBinaryPaths与launchServices（DemoDaemon、DemoDaemonIpc）
    └── resources/
```

### 使用说明

1. **集成可执行文件**：将构建好的demo_daemon、demo_daemon_ipc可执行文件（源码与构建方法见LaunchServiceBinary示例工程）放置于`entry/libs/{abi}/`目录。
2. **打包到HAP**：在`module.json5`的`executableBinaryPaths`标签中声明可执行文件路径（`libs/{abi}/demo_daemon`、`libs/{abi}/demo_daemon_ipc`），构建时打包进HAP。
3. **声明启动服务**：在`module.json5`的`launchServices`标签中声明DemoDaemon服务（`binaryPath`指向`demo_daemon`，`runAtLoad`配置模块加载时自启动）与DemoDaemonIpc服务（`binaryPath`指向`demo_daemon_ipc`，`runAtLoad`配置模块加载时自启动，`provideIpcService`配置为true允许应用连接）。
4. **注册/解注册服务**：点击"Register DemoDaemon"按钮调用`launchServiceManager.register`接口注册DemoDaemon服务，点击"Unregister DemoDaemon"按钮调用`launchServiceManager.unregister`接口解注册（解注册时进程一并停止）；点击"Register DemoDaemonIpc"、"Unregister DemoDaemonIpc"按钮对DemoDaemonIpc服务执行同样的操作。
5. 服务被系统拉起后，可通过hilog过滤"DemoDaemon started"、"DemoDaemonIpc started"观察运行日志。

### 具体实现

1. **可执行文件集成**（`entry/libs/{abi}/`）：预置构建好的demo_daemon、demo_daemon_ipc可执行文件，源码与构建方法见LaunchServiceBinary示例工程；demo_daemon_ipc发布IPC服务（提供add运算），供客户端（LaunchServiceClient）连接调用。

### 相关权限

注册与解注册DemoDaemon需申请ohos.permission.REGISTER_DAEMON_SERVICE权限，在module.json5的requestPermissions中声明。

### 依赖

不涉及。

### 约束与限制

1. LaunchService仅支持PC/2in1设备。
2. 服务需完成注册与激活后才会被系统拉起，注册与解注册通过主界面按钮调用launchServiceManager接口完成。
3. 本示例为Stage模型，支持API 26.1.0版本SDK，版本号：26.1.0.27。
4. 本示例需要使用DevEco Studio 26.1.0 Canary1及以上版本才可编译运行。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/Ability/LaunchServiceService/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
