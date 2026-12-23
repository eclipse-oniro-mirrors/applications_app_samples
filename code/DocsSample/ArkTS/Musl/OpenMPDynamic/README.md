# OpenMPDynamic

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
 │   │       ├── OpenMPDynamic.test.ets
 │   │       └── List.test.ets
```

### 具体实现

演示OpenMP动态链接并行计算，源码参考：[napi_init.cpp](./entry/src/main/cpp/napi_init.cpp)。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkTS/Musl/OpenMPDynamic/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```

### 相关权限

不涉及。

### 依赖

本示例为演示项目，动态链接OpenMP运行时库。设备需提供系统级OpenMP运行时支持，或将SDK中的OpenMP动态库复制到 `entry/libs/arm64-v8a/` 目录随HAP打包。

### 约束与限制

1.本示例仅支持标准系统上运行, 支持设备：RK3568。

2.本示例为Stage模型，支持API14版本SDK。

3.本示例需要使用DevEco Studio 5.0.1 Release及以上版本才可编译运行。

