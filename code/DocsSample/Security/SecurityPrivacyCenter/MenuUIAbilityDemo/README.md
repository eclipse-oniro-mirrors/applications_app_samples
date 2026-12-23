# 安全隐私UIAbility接入

### 介绍

安全隐私提供接入框架能力，允许UIAbility接入安全隐私，并在安全隐私中心展示一个入口。

本示例主要展示了UIAbility接入安全隐私的使用场景。该工程中展示的代码详细描述可查如下链接中介绍。

- [安全隐私框架接入开发指导](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/SecurityPrivacyCenter/auto-menu-guidelines.md)

### 效果预览

| 安全隐私首页入口效果图                                       | 接入页面展示效果图                                           |
| ------------------------------------------------------------ | ------------------------------------------------------------ |
| <img src="./screenshots/spc_ui_access.png" style="zoom: 50%;" /> | <img src="./screenshots/spc_ui_page.png" style="zoom: 50%;" /> |

### 使用说明

1. 运行本sample应用，并安装到开发板。
2. 设置-隐私页面呈现上述执行结果图效果，点击`UIAbility access Demo`按钮可以跳转到接入方页面，点击接入方页面上的`click to back`按钮可以返回隐私和安全页面。
3. 运行测试用例`UiAbilityAccess.test.ets`文件对页面代码进行测试可以全部通过。

### 工程目录

```
+---entry
|   |   
|   \---src
|       +---main
|       |   +---ets
|       |   |   +---entryability
|       |   |   |   |---EntryAbility.ets   // 接入方入口EntryAbility
|       |   |   |---pages
|       |   |       |---Index.ets  // 接入方接入页面
|       |   |           
|       |   \---resources         
|       |       |---rawfile
|       |           |---uiability_menu_config.json  // 接入方接入配置
|       +---ohosTest
|       |   |---ets
|       |       |---test
|       |           |---Ability.test.ets
|       |           |---List.test.ets
|       |           |---UiAbilityAccess.test.ets  // 自动化测试代码
```

### 具体实现

* 本示例通过UIAbility接入安全隐私中心，关键配置与实现如下：
  * 接入配置：在[uiability_menu_config.json](./entry/src/main/resources/rawfile/uiability_menu_config.json)中配置入口标题和展示模式以及目标Ability信息，其中`dstAbilityMode`为0表示目标为UIAbility，`dstAbilityName`指定为EntryAbility；
  * 注册接入能力：在[module.json5](./entry/src/main/module.json5)中为`EntryAbility`的skills添加`action.access.privacy.center`动作，并通过`metadata.access.privacy.center`元数据关联`uiability_menu_config.json`；
  * 实现接入页面：在[EntryAbility.ets](./entry/src/main/ets/entryability/EntryAbility.ets)的`onWindowStageCreate`中加载接入页面[Index.ets](./entry/src/main/ets/pages/Index.ets)；
  * 返回安全隐私中心：在[Index.ets](./entry/src/main/ets/pages/Index.ets)中点击返回按钮后调用`terminateSelf()`，关闭当前UIAbility并返回安全隐私中心。

### 相关权限

[ohos.permission.ACCESS_SECURITY_PRIVACY_CENTER](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/security/AccessToken/permissions-for-system-apps.md#ohospermissionaccess_security_privacy_center)

### 依赖

不涉及。

### 约束与限制

1.本示例仅支持标准系统上运行, 支持设备：RK3568。

2.本示例为Stage模型，可在API26及其以上版本的SDK上运行。

### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/Security/SecurityPrivacyCenter/MenuUIAbilityDemo > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
````