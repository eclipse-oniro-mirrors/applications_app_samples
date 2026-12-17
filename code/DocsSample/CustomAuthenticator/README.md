# CustomAuthenticator

## 介绍

此示例演示了自定义认证（CustomAuth）执行端（CustomAuthenticator）的参考实现。CustomAuthenticator 以 `AppServiceExtensionAbility` 形态运行在三方应用沙箱中，由 CustomAuth 系统服务按需拉起，完成密钥协商、用户认证、Passcode 校验与认证秘密（authenticatorSecret）轮换等核心安全操作。

示例包含以下能力：

- 与系统侧完成 ECDH P-256 共享密钥协商，并通过 HKDF-SHA256 派生会话密钥。
- 使用 AES-256-GCM 对录入与认证载荷进行加解密，按消息类型绑定 AAD。
- 使用 RSA-4096-OAEP 接收并解密用户 Passcode，交由 UKey 校验。
- 使用 SecurityAsset（`@kit.AssetStoreKit`）安全存储每条模板的密钥材料。
- authenticatorSecret 轮换（UKey 更换场景）与 `authenticatorSecretSeq` 单调递增。
- 提供调试页面，用于查看已录入模板、切换认证模式与模拟 UKey 轮换。

## 效果预览

本示例为系统服务调用的参考实现，主要通过 Event Log 与调试页面观察运行结果，未提供额外截图。

## 使用说明

1. 使用 DevEco Studio 打开本工程并完成签名配置。
2. 编译并安装 HAP，启动应用进入调试页面。
3. 在调试页面可查看已录入的模板，切换 Passcode 提示模式（Model A / Model B），模拟 UKey 轮换或删除模板。
4. 实际的录入与认证流程由 CustomAuth 系统服务通过 IPC 调度 `CustomAuthExtAbility` 触发。

## 工程目录

```
CustomAuthenticator/
├── AppScope/app.json5
├── entry/
│   ├── src/main/
│   │   ├── ets/
│   │   │   ├── entryability/           // 主 Ability（调试 UI）
│   │   │   ├── extensionability/       // ServiceExtension（CustomAuthExtAbility.ets）
│   │   │   ├── ipc/                    // IPC 层（Stub / Proxy / Codec / Types / IpcCode）
│   │   │   ├── service/                // 核心业务逻辑与 AEAD AAD 常量
│   │   │   ├── crypto/                 // 密码学引擎（ECDH / RSA / AES / HKDF）
│   │   │   ├── store/                  // SecurityAsset 存储封装
│   │   │   ├── codec/                  // 加密载荷 JSON 编解码
│   │   │   ├── ukey/                   // UKey 驱动（参考实现，非协议要求）
│   │   │   └── pages/                  // 调试页面
│   │   └── module.json5
│   └── build-profile.json5
└── build-profile.json5
```

## 具体实现

- `CustomAuthStub.ets`：接收系统服务请求，解析接口描述符与命令码，分发到 `CustomAuthenticatorService`。
- `AuthCallbackProxy.ets`：向系统服务回调 `onEnrollResult`，`onPrompt`，`onAuthResult`。
- `CustomAuthenticatorService.ets`：录入，认证，Passcode 校验，轮换，删除，取消等核心流程。
- `CryptoEngine.ets`：ECDH P-256，RSA-4096-OAEP，AES-256-GCM，HKDF-SHA256 与安全随机数封装。
- `KeyStore.ets`：以 `templateId` 为索引，将 `sharedKey ‖ authenticatorSecret ‖ seq` 写入 SecurityAsset。
- `JsonPayload.ets`：加密载荷 JSON 编解码与字段严格校验。

## 相关权限

本示例在 `module.json5` 中定义了系统权限 `ohos.permission.ACCESS_CUSTOM_AUTHENTICATOR`，用于限制可连接 `CustomAuthExtAbility` 的调用方。

该权限为 `system_core` 级别，需要配置高权限签名（APL）。相关权限级别可通过[权限定义列表](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/AccessToken/permissions-for-all.md)查看，特殊权限配置方法可参考 OpenHarmony 特殊权限签名指导。实际部署时请勿将签名材料提交到代码仓。

## 依赖

本示例依赖系统 SDK 内置 Kit，无需在 `oh-package.json5` 中额外声明第三方依赖：

- `@kit.CryptoArchitectureKit`
- `@kit.AssetStoreKit`
- `@kit.AbilityKit`
- `@kit.IPCKit`
- `@kit.PerformanceAnalysisKit`
- `@kit.ArkTS`
- `@kit.ArkUI`

## 约束与限制

1. 本示例仅支持标准系统上运行，设备类型为 `default`。
2. 本示例为 Stage 模型，运行环境为 OpenHarmony（`runtimeOS: OpenHarmony`）。
3. OpenHarmony SDK 版本：`compileSdkVersion`，`compatibleSdkVersion`，`targetSdkVersion` 均为 API 26，需使用支持 API 26 的 DevEco Studio 编译运行。
4. 系统在连接 CustomAuthenticator 前会校验其 `appIdentifier`，实际部署时需在应用发布平台创建应用并获取 `appIdentifier`。
5. 示例中的 `UKeySimulator` 仅用于演示 UKey 硬件交互语义，生产环境需替换为真实 UKey 硬件后端。

## 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/CustomAuthenticator > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
