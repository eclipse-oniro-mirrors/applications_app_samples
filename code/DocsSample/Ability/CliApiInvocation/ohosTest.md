# CliApiInvocation自动化测试档案

本工程针对示例核心功能（应用通过cliManager接口调用CLI工具）进行验证，覆盖EntryAbility拉起与页面按钮触发流程，共 1 条自动化用例。

## 测试用例

| 测试功能 | 前置条件 | 步骤 | 预期结果 | 是否自动化 | 测试结论 |
|---|---|---|---|---|---|
| 拉起EntryAbility | 设备连接正常，应用已安装 | 通过 abilityDelegator 拉起 com.example.cliapiinvocation 的 EntryAbility | 成功拉起 Ability，当前顶部 Ability 名称为 EntryAbility | 是 | Pass |
