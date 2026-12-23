# 安全隐私ExtensionAbility接入

### 介绍

安全隐私提供接入框架能力，允许UIExtensionAbility接入安全隐私，并在安全隐私中心展示一个入口。

本示例主要展示了UIExtensionAbility接入安全隐私的使用场景。该工程中展示的代码详细描述可查如下链接中介绍。

- [安全隐私框架接入开发指导](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/SecurityPrivacyCenter/auto-menu-guidelines.md)

### 效果预览

| 安全隐私首页入口效果图                                       | 接入页面展示效果图                                           |
| ------------------------------------------------------------ | ------------------------------------------------------------ |
| <img src="./screenshots/spc_uec_access_item.png" style="zoom: 50%;" /> | <img src="./screenshots/spc_uec_page.png" style="zoom: 50%;" /> |

### 使用说明

1. 运行本sample应用，并安装到开发板。
2. 设置-隐私页面呈现上述执行结果图效果，点击`UEC access demo`按钮可以跳转到接入方页面，点击接入方页面上的`click to back`按钮可以返回隐私和安全页面。
3. 运行测试用例`UiExtensionAbilityAccess.test.ets`文件对页面代码进行测试可以全部通过。

### 工程目录

```
+---entry
|   |   
|   \---src
|       +---main
|       |   +---ets
|       |   |   +---entryuiextensionability   
|       |   |   |   |---EntryUIExtensionAbility.ets  // 接入方入口uiextensionability 
|       |   |   \---pages
|       |   |       |---UECPage.ets   // 接入方接入页面
|       |   |           
|       |   \---resources
|       |       |           
|       |       \---rawfile
|       |           |---security_privacy.json  // 接入方接入配置
|       |       
|       +---ohosTest
|       |   |---module.json5
|       |   |   
|       |   \---ets
|       |       \---test
|       |           |---Ability.test.ets
|       |           |---List.test.ets
|       |           |---UiExtensionAbilityAccess.test.ets  // 自动化测试代码
```

### 具体实现

* 本示例通过UIExtensionAbility接入安全隐私中心，关键配置与实现如下：
  * 接入配置：在[security_privacy.json](./entry/src/main/resources/rawfile/security_privacy.json)中配置入口标题和展示模式以及目标Ability信息，其中`dstAbilityMode`为1表示目标为UIExtensionAbility，`dstAbilityName`指定为EntryUIExtensionAbility；
  * 注册接入能力：在[module.json5](./entry/src/main/module.json5)中声明`EntryUIExtensionAbility`，类型配置为`sys/commonUI`，通过`metadata.access.privacy.center`元数据关联`security_privacy.json`，并在skills中声明`action.access.privacy.center`动作；
  * 实现接入入口：在[EntryUIExtensionAbility.ets](./entry/src/main/ets/entryuiextensionability/EntryUIExtensionAbility.ets)的`onSessionCreate`中创建LocalStorage保存会话对象，并加载接入页面[UECPage.ets](./entry/src/main/ets/pages/UECPage.ets)；
  * 返回安全隐私中心：在[UECPage.ets](./entry/src/main/ets/pages/UECPage.ets)中点击返回按钮后，通过`UIExtensionContentSession.sendData`发送`{"action": "exit"}`，关闭当前接入页面并返回安全隐私中心。

### 相关权限

[ohos.permission.ACCESS_SECURITY_PRIVACY_CENTER](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/AccessToken/permissions-for-system-apps.md#ohospermissionaccess_security_privacy_center)

### 依赖

不涉及。

### 约束与限制

1.本示例仅支持标准系统上运行, 支持设备：RK3568。

2.本示例为Stage模型，可在API26及其以上版本的SDK上运行。

3.本示例需要完成full SDK 替换以后才能正常编译。

### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/Security/SecurityPrivacyCenter/MenuUECDemo > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
````

