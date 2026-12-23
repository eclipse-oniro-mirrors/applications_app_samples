# LaunchService可执行程序源码工程

### 介绍

本工程是LaunchService（启动服务）示例配套的DevEco Studio标准工程，存放启动服务可执行程序的源码：

1. demo_daemon：daemon类型启动服务的最简可执行程序，进程启动后打印日志即退出。
2. demo_daemon_ipc：提供IPC服务的启动服务可执行程序，发布IPC服务并对外提供add运算能力。

### 效果展示

不涉及UI界面交互。本工程用于构建demo_daemon与demo_daemon_ipc可执行文件，构建产物位于`build/default/intermediates/cmake/default/obj`目录，供LaunchServiceService应用工程集成。

### 工程目录

```
entry/src/main/
├── cpp/
│   ├── demo_daemon.cpp        // 启动服务最简可执行程序入口，打印日志后退出
│   ├── demo_daemon_ipc.cpp    // 提供IPC服务的可执行程序：发布IPC服务并处理add命令
│   └── CMakeLists.txt         // CMake构建配置，分别编译demo_daemon与demo_daemon_ipc
├── ets/
│   ├── entryability/
│   ├── entrybackupability/
│   └── pages/
│       └── Index.ets          // 主界面
├── module.json5               // 模块配置
└── resources/
```

### 使用说明

1. **构建可执行文件**：使用DevEco Studio打开本工程直接构建，`CMakeLists.txt`通过`add_executable`分别将demo_daemon.cpp、demo_daemon_ipc.cpp编译为可执行文件，构建产物位于默认构建输出目录`build/default/intermediates/cmake/default/obj`（arm64-v8a架构）。
2. **集成到应用工程**：将构建产物拷贝到LaunchServiceService工程`entry/libs/{abi}/`目录，该工程在module.json5中通过executableBinaryPaths与launchServices标签完成声明。

### 具体实现

1. **最简服务进程**（`demo_daemon.cpp`）：`main`函数中打印启动日志后退出。
2. **IPC服务进程**（`demo_daemon_ipc.cpp`）：创建处理add命令的IPC Stub（含参数与接口令牌校验），通过启动服务的C接口注册连接回调并发布服务；主循环保持进程运行，循环退出后销毁IPC Stub。
3. **编译配置**（`CMakeLists.txt`）：demo_daemon链接hilog日志库；demo_daemon_ipc额外链接IPC通信与启动服务相关库。

### 相关权限

不涉及。

### 依赖

构建依赖DevEco Studio（内置C/C++编译工具链）；需配合应用工程（LaunchServiceService）使用。

### 约束与限制

1. 本工程仅用于构建启动服务可执行程序，需配合应用工程（LaunchServiceService）使用。
2. LaunchService仅支持PC/2in1设备。
3. 本示例为Stage模型，支持API 26.1.0版本SDK，版本号：26.1.0.27。
4. 本示例需要使用DevEco Studio 26.1.0 Canary1及以上版本才可编译运行。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/Ability/LaunchServiceBinary/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
