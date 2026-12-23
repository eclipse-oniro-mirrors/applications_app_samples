# ThreadPrivateData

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
 │   │       ├── ThreadPrivateData.test.ets
 │   │       └── List.test.ets
```

### 具体实现

演示线程私有数据管理，源码参考：[thread_local_before.cpp](./entry/src/main/cpp/thread_local_before.cpp)、[thread_local_after.cpp](./entry/src/main/cpp/thread_local_after.cpp)、[thread_local_unique_ptr.cpp](./entry/src/main/cpp/thread_local_unique_ptr.cpp)。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkTS/Musl/ThreadPrivateData/ > .git/info/sparse-checkout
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

