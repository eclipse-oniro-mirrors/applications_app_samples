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

- UIAbility 接入入口的功能封装在 EntryAbility，源码参考：[EntryAbility.ets](entry/src/main/ets/entryability/EntryAbility.ets)
    - 继承 UIAbility 并重写 onWindowStageCreate，在窗口创建时通过 windowStage.loadContent('pages/Index') 加载接入页面。
- 接入页面展示与返回的功能封装在 Index，源码参考：[Index.ets](entry/src/main/ets/pages/Index.ets)
    - 点击返回按钮时通过 getHostContext 获取 UIAbilityContext，并调用 terminateSelf() 退出接入页面。
- 接入配置在 module.json5 中完成，源码参考：[module.json5](entry/src/main/module.json5)
    - 在 EntryAbility 的 skills 中声明 action.access.privacy.center；
    - 配置 metadata.access.privacy.center 指向 uiability_menu_config.json。
- 菜单展示信息配置在 uiability_menu_config.json 中，源码参考：[uiability_menu_config.json](entry/src/main/resources/rawfile/uiability_menu_config.json)
    - 配置 dstAbilityMode 为 0（UIAbility 模式）、dstAbilityName、dstBundleName、mainTitleResource 和 displayedMode。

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