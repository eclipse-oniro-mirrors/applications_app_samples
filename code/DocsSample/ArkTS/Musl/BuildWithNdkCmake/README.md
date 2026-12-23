# BuildWithNdkCmake

### 介绍

本示例展示了C标准库相关特性的使用方法。

### 效果预览

| 首页 | 执行效果图 |
| ---- | ---- |

### 使用说明

1. 运行Index主界面
2. 页面呈现功能效果，点击对应组件可以执行相关Native接口。

### 工程目录

```
entry/src/
 ├── main
 │   ├── cpp
 │   │   ├── types
 │   │       ├── Index.d.ts
 │   │       ├── oh-package.json5
 │   │       ├── CMakeLists.txt
 │   │       ├── napi_init.cpp
 │   ├── ets
 │   │   ├── entryability
 │   │   ├── entrybackupability
 │   │   ├── pages
 │   │       ├── Index.ets
 │   ├── module.json5
 │   └── resources
 ├── ohosTest
 │   ├── ets
 │   │   └── test
 │   │       ├── Ability.test.ets
 │   │       ├── BuildWithNdkCmake.test.ets
 │   │       └── List.test.ets
```

### 具体实现

演示使用CMake命令行构建NDK工程，源码参考：[hello.cpp](./entry/src/main/cpp/hello.cpp)、[sum.cpp](./entry/src/main/cpp/sum.cpp)、[sum.h](./entry/src/main/cpp/sum.h)。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkTS/Musl/BuildWithNdkCmake/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1.本示例仅支持标准系统上运行, 支持设备：RK3568。

2.本示例为Stage模型，支持API14版本SDK。

3.本示例需要使用DevEco Studio 5.0.1 Release及以上版本才可编译运行。

