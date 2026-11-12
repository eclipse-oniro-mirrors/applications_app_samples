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

