## 拦截Web组件发起的网络请求

### 介绍

1. 本示例通过使用SchemeHandler相关API实现对Web组件发出的请求进行拦截，并为被拦截的请求提供自定义的响应头以及响应体。
2. 本工程主要实现了对以下指南文档中 https://docs.openharmony.cn/pages/v5.0/zh-cn/application-dev/web/web-scheme-handler.md 示例代码片段的工程化，主要目标是实现指南中示例代码需要与sample工程文件同源。

### 效果预览

| 主页 | 断网失败 | 登录失效 | 风控拦截 |
| :---: | :---: | :---: | :---: |
| <img src="./screenshots/error_home.png" width="240;" /> | <img src="./screenshots/error_offline.png" width="240;" /> | <img src="./screenshots/error_auth_expired.png" width="240;" /> | <img src="./screenshots/error_blocked.png" width="240;" /> |

### 使用说明

1. 启动应用后，主页提供 5 个入口按钮：`SchemeHandlerArkts`、`SchemeHandlerNdk`、`CustomizeSchemes`、`SchemeHandlerErrorArkts`、`SchemeHandlerErrorNdk`，分别对应 ArkTS/Native 侧拦截响应、自定义协议注册以及错误码透传场景。
2. 点击对应按钮进入示例页面，各子模块详细效果预览与操作步骤见下方对应小节。

### SchemeHandlerArkts

#### 介绍

1. 本示例通过使用SchemeHandler的ArkTS相关API实现对Web组件发出的请求进行拦截，并为被拦截的请求提供自定义的响应头以及响应体。

#### 效果预览

| 拦截web组件加载                                                |
| ------------------------------------------------------------ |
| <img src="./screenshots/image.png" width="360;" /> |

##### 使用说明

1. 用户访问网页时，组件会拦截用户请求并记录信息，根据特定条件返回自定义的HTML页面。

### SchemeHandlerNdk

#### 主页

1. 本示例通过使用SchemeHandler NDK API实现对Web组件发出的请求进行拦截，并为被拦截的请求提供自定义的响应头以及响应体。

##### 效果预览

|                   主页                   |
|:----------------------:|
| <img src="./screenshots/home.png" width="360;" /> |

##### 使用说明

1. 打开DEMO进入首页，展示html。
2. 点击各链接进入不同属性的拦截结果页面或读取结果页面。

#### 拦截视频资源

##### 介绍

1. 此处模块主要介绍通过Web组件，拦截视频资源请求，读取本地mp4文件。

##### 效果预览

| 拦截视频资源                                                   |
| ------------------------------------------------------------ |
| <img src="./screenshots/mp4.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“拦截视频资源请求，读取本地mp4文件”链接，拦截页面请求并跳转到此页面并展示本地的mp4文件。

#### 忽略csp检查并拦截

##### 介绍

1. 此处模块主要介绍通过Web组件，测试三方协议忽略csp检查，并成功拦截。

##### 效果预览

| 忽略csp检查并拦截                                                 |
| ------------------------------------------------------------ |
| <img src="./screenshots/csp.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“测试三方协议忽略csp检查，并成功拦截”链接，展示被拦截的自定义scheme请求，该scheme需要遵循标准的scheme规则，允许忽略CSP检查。
2. 如果要拦截自定义scheme的请求，需要提前将自定义scheme注册到Web内核。需要在Web组件初始化之前进行注册，Web组件初始化后再注册会失败。

#### 拦截ISOLATED属性

##### 介绍

1. 此处模块主要介绍通过Web组件，测试拦截设置ISOLATED属性的三方协议。

##### 效果预览

| 拦截ISOLATED属性                                                  |
| ------------------------------------------------------------ |
| <img src="./screenshots/ISOLATED.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“测试拦截设置ISOLATED属性的三方协议”链接，展示被拦截的带有ISOLATED属性的自定义scheme请求，该scheme的请求必须从相同scheme加载的网页中发起。
2. 如果要拦截自定义scheme的请求，需要提前将自定义scheme注册到Web内核。需要在Web组件初始化之前进行注册，Web组件初始化后再注册会失败。

#### 拦截LOCAL属性

##### 介绍

1. 此处模块主要介绍通过Web组件，测试拦截设置LOCAL属性的三方协议。

##### 效果预览

| 拦截LOCAL属性                                              |
| ------------------------------------------------------------ |
| <img src="./screenshots/LOCAL.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“测试拦截设置LOCAL属性的三方协议”链接，展示被拦截的带有LOCAL属性的自定义scheme请求，该scheme需要遵循与“file” scheme一样的规则。
2. 如果要拦截自定义scheme的请求，需要提前将自定义scheme注册到Web内核。需要在Web组件初始化之前进行注册，Web组件初始化后再注册会失败。

#### 拦截service worker

##### 介绍

1. 此处模块主要介绍通过Web组件，测试拦截service worker触发的请求。

##### 效果预览

| 拦截service worker                                              |
| ------------------------------------------------------------ |
| <img src="./screenshots/service_worker.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“测试拦截service worker触发的请求”链接，展示被拦截的Web组件发出的scheme为“custom”的请求。
2. 如果要拦截自定义scheme的请求，需要提前将自定义scheme注册到Web内核。需要在Web组件初始化之前进行注册，Web组件初始化后再注册会失败。

#### 测试读取blob类型http body stream

##### 介绍

1. 此处模块主要介绍通过Web组件，测试读取blob类型http body stream。

##### 效果预览

| 测试读取blob类型http body stream                                              |
| ------------------------------------------------------------ |
| <img src="./screenshots/blob.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“测试读取blob类型http body stream”链接，跳转至post_data.html，通过"test xhr post"或"test xhr put"按键，创建blob类型的对应请求，并发送至服务端，在设备日志中可查看发送结果。

#### 测试读取chunked类型http body stream

##### 介绍

1. 此处模块主要介绍通过Web组件，测试读取chunked类型http body stream。

##### 效果预览

| 测试读取chunked类型http body stream                                          |
| ------------------------------------------------------------ |
| <img src="./screenshots/chunked.png" width="360;" /> |

##### 使用说明

1. 通过点击主页的“测试读取chunked类型http body stream”链接，跳转至pchunked_post_stream.html，通过"test post chunked http body"按键，创建chunked类型的请求，并以POST方式发送至服务端，在设备日志中可查看发送结果。

### SchemeHandlerErrorArkts

#### 介绍

1. 本示例基于ArkTS侧SchemeHandler接口演示「网络请求拦截与业务错误码透传」场景，涵盖API version 20的`didFail(code, completeIfNoResponse)`与API version 26.0.1的自定义错误码能力。
2. 支持按请求路径模拟三类错误拦截，并在页面顶部实时展示请求地址、网络错误码、业务自定义错误码和友好提示。

#### 效果预览

| 断网失败 | 登录失效 | 风控拦截 |
| :---: | :---: | :---: |
| <img src="./screenshots/error_offline.png" width="240;" /> | <img src="./screenshots/error_auth_expired.png" width="240;" /> | <img src="./screenshots/error_blocked.png" width="240;" /> |

#### 使用说明

1. 点击主页的 `SchemeHandlerErrorArkts` 按钮进入页面。
2. 分别点击页面上方按钮触发不同场景：
   - **断网失败**：拦截 `/offline` 请求，调用 `didFail(WebNetErrorList.ERR_CONNECTION_FAILED, true)` 直接结束请求，无需先构造Response。
   - **登录失效**：拦截 `/auth-expired` 请求，构造Response并调用 `setCustomErrorCode(1001)`，调用 `didReceiveResponse` 后以 `ERR_FAILED` 结束请求。
   - **风控拦截**：拦截 `/blocked` 请求，直接调用 `didFail(WebNetErrorList.ERR_FAILED, true, 1002)` 结束请求并携带自定义错误码。
   - **正常加载**：不拦截 `example_url`，交由Web内核正常加载。
3. 在 `onErrorReceive` 回调中读取 `getErrorCode()` 和 `getCustomErrorCode()` 并更新页面提示。

### SchemeHandlerErrorNdk

#### 介绍

1. 本示例基于Native侧SchemeHandler接口演示与ArkTS侧相同的三类错误拦截与自定义错误码透传场景。
2. 在C++侧根据请求URL路径分发处理，并确保 `ArkWeb_ErrorInfo` 在 `ArkWeb_OnRequestStop` 触发前保持有效且及时释放。

#### 效果预览

Native 侧页面交互与展示效果与 `SchemeHandlerErrorArkts` 一致，分别返回网络错误码 `-104`（自定义错误码 `0`）、`-2`（自定义错误码 `1001`）及 `-2`（自定义错误码 `1002`）。

| 断网失败 | 登录失效 | 风控拦截 |
| :---: | :---: | :---: |
| <img src="./screenshots/error_offline.png" width="240;" /> | <img src="./screenshots/error_auth_expired.png" width="240;" /> | <img src="./screenshots/error_blocked.png" width="240;" /> |

#### 使用说明

1. 点击主页的 `SchemeHandlerErrorNdk` 按钮进入页面。
2. 分别点击页面上方按钮触发不同场景：
   - **断网失败**：拦截 `/offline` 请求，调用 `OH_ArkWebResourceHandler_DidFailWithErrorV2` 直接结束请求。
   - **登录失效**：拦截 `/auth-expired` 请求，通过 `OH_ArkWebResponse_SetErrorInfo` 将携带业务错误码 `1001` 的 `ArkWeb_ErrorInfo` 关联到Response后结束请求。
   - **风控拦截**：拦截 `/blocked` 请求，通过 `OH_ArkWebResourceHandler_DidFailWithErrorInfo` 直接携带业务错误码 `1002` 结束请求。
   - **正常加载**：设置 `*intercept = false`，交由Web内核正常加载。
3. 在ArkTS侧 `onErrorReceive` 回调中查看透传的网络错误码、自定义错误码及页面提示。

### 工程目录

```
├── entry
│   └── src
│       ├── main
│       │   ├── cpp                                 // C++代码区
│       │   │   ├── CMakeLists.txt                  // CMAKE配置文件
│       │   │   ├── hello.cpp                       // Native业务代码实现
│       │   │   ├── rawfile_request.cpp             // RawfileRequest实现
│       │   │   ├── rawfile_request.h               // RawfileRequest类
│       │   │   ├── scheme_handler_error.cpp        // 错误码与DidFailWithErrorV2场景实现
│       │   │   ├── scheme_handler_error.h          // 错误码场景接口声明
│       │   │   └── types
│       │   │       └── libentry                    // C++接口导出
│       │   │           ├── Index.d.ts
│       │   │           └── oh-package.json5
│       │   ├── ets                                 // ArkTS代码区
│       │   │   ├── entryability
│       │   │   │   └── EntryAbility.ets            // 入口类
│       │   │   ├── entrybackupability
│       │   │   │   └── EntryBackupAbility.ets      // 备份恢复框架
│       │   │   └── pages
│       │   │       ├── CustomizeSchemes.ets        // 自定义scheme注册示例
│       │   │       ├── Index.ets                   // 主页
│       │   │       ├── SchemeHandlerArkts.ets      // ArkTS拦截响应示例
│       │   │       ├── SchemeHandlerErrorArkts.ets // ArkTS错误码场景示例
│       │   │       ├── SchemeHandlerErrorNdk.ets   // Native侧错误码场景页面
│       │   │       └── SchemeHandlerNdk.ets        // Native侧拦截响应示例
│       │   └── resources                           // 应用资源文件
│       └── ohosTest
│           └── ets
│               └── test
│                   └── Ability.test.ets            // 自动化测试用例
```

### 具体实现

* 本示例通过使用SchemeHandler相关API实现对Web组件发出的请求进行拦截，并为被拦截的请求提供自定义的响应头以及响应体。
    * 为Web组件设置SchemeHandler：通过SchemeHandler拦截Web组件或者ServiceWorker发出的HTTP(s)或者自定义协议的请求。Ndk源码参考[hello.cpp](./entry/src/main/cpp/hello.cpp)，ArkTS源码参考[SchemeHandlerArkts.ets](./entry/src/main/ets/pages/SchemeHandlerArkts.ets)
    * 获取被拦截请求的信息：在请求开始的回调中，应用可以获取请求的基本信息。Ndk源码参考[rawfile_request.cpp](./entry/src/main/cpp/rawfile_request.cpp)，ArkTS源码参考[SchemeHandlerArkts.ets](./entry/src/main/ets/pages/SchemeHandlerArkts.ets)
    * 拦截Web内核的请求，并为被拦截的请求提供自定义的响应体：网络拦截支持在worker线程以流方式为被拦截的请求提供自定义的响应体。Ndk源码参考[rawfile_request.cpp](./entry/src/main/cpp/rawfile_request.cpp)，ArkTS源码参考[SchemeHandlerArkts.ets](./entry/src/main/ets/pages/SchemeHandlerArkts.ets)
    * 为被拦截的请求返回网络错误与业务自定义错误码：通过 `didFail` / `OH_ArkWebResourceHandler_DidFailWithErrorV2` 在无Response时直接结束请求，通过 `setCustomErrorCode` / `ArkWeb_ErrorInfo` 在 `onErrorReceive` 事件中透传业务自定义错误码。Native侧源码参考[scheme_handler_error.cpp](./entry/src/main/cpp/scheme_handler_error.cpp)，ArkTS源码参考[SchemeHandlerErrorArkts.ets](./entry/src/main/ets/pages/SchemeHandlerErrorArkts.ets)和[SchemeHandlerErrorNdk.ets](./entry/src/main/ets/pages/SchemeHandlerErrorNdk.ets)

### 相关权限

[ohos.permission.INTERNET](https://docs.openharmony.cn/pages/v5.0/zh-cn/application-dev/security/AccessToken/permissions-for-all.md#ohospermissioninternet)

### 依赖

不涉及。

### 约束与限制

1. 本示例仅支持标准系统上运行，支持设备：RK3568。
2. 本示例支持API 26.0.1版本SDK。
3. 本示例需要使用支持API 26.0.1及以上版本的DevEco Studio编译运行。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkWeb/ArkWebSchemeHandler > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```