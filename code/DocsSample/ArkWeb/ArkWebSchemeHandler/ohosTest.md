## SchemeHandlerArkts

| 测试功能          | 预置条件     | 输入         | 预期输出         | 是否自动 | 测试结果 |
| ----------------- | ------------ | ------------ | ---------------- | -------- | -------- |
| Web组件的加载Arkts页面html | 设备运转正常 | 应用启动成功 | 加载首Arkts页面html成功 | Yes      | Pass     |

## SchemeHandlerNdk

| 测试功能          | 预置条件     | 输入         | 预期输出         | 是否自动 | 测试结果 |
| ----------------- | ------------ | ------------ | ---------------- | -------- | -------- |
| Web组件的加载Ndk页面html | 设备运转正常 | 应用启动成功 | 加载Ndk页面html成功 | Yes      | Pass     |

## SchemeHandlerErrorArkts

| 测试功能 | 预置条件 | 输入 | 预期输出 | 是否自动 | 测试结果 |
| --- | --- | --- | --- | --- | --- |
| ArkTS断网失败（`didFail` V2） | 设备运转正常 | 进入`SchemeHandlerErrorArkts`，点击“断网失败” | 提示“网络连接失败，请检查网络设置”，网络错误码为`-104` | Yes | Pass |
| ArkTS登录失效（`setCustomErrorCode`） | 设备运转正常 | 点击“登录失效” | 提示“登录态已过期，请重新登录”，自定义错误码为`1001` | Yes | Pass |
| ArkTS风控拦截（`didFail`携带自定义错误码） | 设备运转正常 | 点击“风控拦截” | 提示“访问被风控策略拦截，请稍后重试”，自定义错误码为`1002` | Yes | Pass |

## SchemeHandlerErrorNdk

| 测试功能 | 预置条件 | 输入 | 预期输出 | 是否自动 | 测试结果 |
| --- | --- | --- | --- | --- | --- |
| Native侧断网失败（`DidFailWithErrorV2`） | 设备运转正常 | 进入`SchemeHandlerErrorNdk`，点击“断网失败” | 提示“网络连接失败，请检查网络设置”，网络错误码为`-104` | Yes | Pass |
| Native侧登录失效（`OH_ArkWebResponse_SetErrorInfo`） | 设备运转正常 | 点击“登录失效” | 提示“登录态已过期，请重新登录”，自定义错误码为`1001` | Yes | Pass |
| Native侧风控拦截（`DidFailWithErrorInfo`） | 设备运转正常 | 点击“风控拦截” | 提示“访问被风控策略拦截，请稍后重试”，自定义错误码为`1002` | Yes | Pass |
