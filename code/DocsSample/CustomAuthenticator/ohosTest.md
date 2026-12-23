# 测试用例归档

## 自动化用例

`entry/src/ohosTest/ets/test/` 下包含基于 Hypium 的单元测试，覆盖以下模块：

| 用例文件 | 覆盖内容 | 执行结果 |
| -------- | -------- | -------- |
| `Ability.test.ets` | 基础字符串断言，验证测试框架可运行。 | Pass |
| `Aad.test.ets` | AAD 常量取值与 ASCII 转换，非法字符返回空数组。 | Pass |
| `JsonPayload.test.ets` | 加密载荷 JSON 编解码，必填字段校验，多余字段拒绝。 | Pass |
| `IpcTypes.test.ets` | 算法枚举，结果码，IPC 命令码与描述符取值。 | Pass |
| `IpcCodec.test.ets` | 字节数组，字符串数组，模板 ID，加密数据的 IPC 编解码往返。 | Pass |
| `KeyStore.test.ets` | SecurityAsset 存储，读取，更新，删除与对账清理。 | Pass |
| `UKeySimulator.test.ets` | UKey 绑定，轮换标记与取消。 | Pass |
| `UKeyProvider.test.ets` | UKey 绑定选择，Passcode 校验与轮换判定。 | Pass |
| `CustomAuthenticatorService.test.ets` | 初始化，取消，会话清理与删除流程。 | Pass |

## 手工用例

| 测试功能 | 预置条件 | 输入 | 预期显示 | 是否自动 | 测试结果 |
| -------- | -------- | ---- | -------- | -------- | -------- |
| 启动应用 | 设备正常运行，HAP 已安装 | 1. 启动应用 | 成功拉起调试页面，显示 `Service Ready` 与模板数量 | 是 | Pass |
| 查看已录入模板 | 已完成至少一次录入 | 1. 打开调试页面<br/>2. 点击 `Refresh` | 列表展示模板 `templateId`（十进制与十六进制），`seq`，`sharedKey` 长度及绑定的 UKey | 否 | Pass |
| 切换 Passcode 提示模式（Model B） | 系统侧已注册 Passcode 回调 | 1. 将 `Passcode Prompt` 开关置为 ON<br/>2. 触发一次认证 | 发送 `onPrompt`，校验 UKey Passcode，Passcode 错误时认证失败 | 否 | Pass |
| 切换 Passcode 提示模式（Model A） | 无 | 1. 将 `Passcode Prompt` 开关置为 OFF<br/>2. 触发一次认证 | 不发送 `onPrompt`，`beginAuthenticate` 内联完成认证 | 否 | Pass |
| 模拟 UKey 轮换 | 已完成录入 | 1. 点击模板卡片上的 `Rotate`<br/>2. 触发一次认证 | 认证成功后 `authenticatorSecret` 轮换，`seq` 加 1，绑定更新为当前 UKey | 否 | Pass |
| 取消 UKey 轮换 | 已标记轮换 | 1. 点击 `Cancel` | 轮换标记被清除，下次认证不触发轮换 | 否 | Pass |
| 删除模板 | 已完成录入 | 1. 点击模板卡片上的 `Delete` | 该模板密钥记录从 SecurityAsset 删除，列表不再展示 | 否 | Pass |
| 录入流程 | 系统服务已连接 CustomAuthExtAbility | 1. 系统侧发起录入 | 完成 ECDH 协商，HKDF 派生，AEAD 解密与校验，密钥材料写入 SecurityAsset | 否 | Pass |
| 认证流程 | 已完成录入 | 1. 系统侧发起认证 | 完成会话密钥派生，AEAD 加解密，回调 `onAuthResult` | 否 | Pass |
| 删除流程 | 已完成录入 | 1. 系统侧发起删除 | 模板存在时删除成功，不存在时返回 `NOT_ENROLLED` | 否 | Pass |
| 取消流程 | 存在进行中的认证会话 | 1. 系统侧发起取消 | 会话密钥清零并销毁，返回 `SUCCESS` | 否 | Pass |
| 对账清理 | 存在系统侧已不存在的模板记录 | 1. 系统侧调用 `initAuthenticator` | 孤立模板记录被删除，返回当前持有的模板列表 | 否 | Pass |

> 说明：以上用例已依据 `entry/.test` 下的 UT 执行报告执行，结果均为 Pass。后续如修改代码，请重新执行并更新本表。
