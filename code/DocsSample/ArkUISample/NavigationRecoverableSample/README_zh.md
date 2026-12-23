# Navigation路由栈恢复(recoverable)指南文档示例

### 介绍

本示例展示了在Stage模型中，开发基于ArkTS UI的Navigation路由栈恢复功能的应用。为Navigation及其NavDestination子页面配置recoverable后，当应用退到后台因系统资源不足等原因被系统终止，再次被唤醒至前台时，系统会自动创建该Navigation，并将路由栈恢复至退出时的状态（包括栈内的各个NavDestination页面以及入栈时传递的路由参数），具体可参考[Navigation内存优化指南文档示例](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/ui/arkts-navigation-memory-optimization.md)。

相关接口说明可参考：

1. [Navigation.recoverable](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-basic-components-navigation.md#recoverable14)。
2. [NavDestination.recoverable](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-basic-components-navdestination.md#recoverable14)。
3. [UIAbility备份恢复](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/application-models/ability-recover-guideline.md)。

### 效果预览

| 首页                                 |
|------------------------------------|
| ![](screenshots/result.jpg) |

### 使用说明

1. 在主界面（MainPage），点击push PageOne、push PageTwo、push PageThree按钮，将对应的NavDestination页面入栈，页面中会展示入栈时传递的路由参数。

2. 在PageOne、PageTwo页面中，可以继续点击按钮向下跳转，构建多级路由栈。

3. 应用上滑回退到后台，开启命令行窗口，输入"hdc shell"，回车后输入"pidof com.samples.navigationrecoverablesample"，查询pid值。

4. 输入"aa force-stop com.samples.navigationrecoverablesample -p pid值 -r RESOURCE_CONTROL"进行回车，模拟系统资源不足导致的应用退出。

5. 点击应用图标重新进入，页面自动恢复至退出时的路由栈，栈顶页面及其路由参数与退出前保持一致。

### 工程目录
```
entry/src/main/
|---ets
|   |---entryability
|   |   |---EntryAbility.ets                 // 应用入口Ability，onCreate中开启备份恢复能力
|   |---entrybackupability
|   |   |---EntryBackupAbility.ets           // 备份恢复扩展Ability
|   |---pages
|   |   |---Index.ets                        // 应用主页面，Navigation与NavDestination路由栈恢复示例
|---module.json5                             // 模块配置，注册备份恢复扩展Ability
|---resources/base/profile
|   |---backup_config.json                   // 备份恢复配置，allowToBackupRestore设置为true
|   |---main_pages.json                      // 页面配置
entry/src/ohosTest/
|---ets/test
|   |---Ability.test.ets                     // 示例功能测试代码
|   |---List.test.ets                        // 测试用例列表
```

### 具体实现
* 开启UIAbility的备份恢复能力，这是Navigation路由栈可恢复的前提，在[EntryAbility.ets](entry/src/main/ets/entryability/EntryAbility.ets)的onCreate中调用this.context.setRestoreEnabled(true)；
* 配置备份恢复扩展能力，在[module.json5](entry/src/main/module.json5)中注册type为backup的EntryBackupAbility，并通过metadata关联[backup_config.json](entry/src/main/resources/base/profile/backup_config.json)，其中allowToBackupRestore配置为true；
* 设置Navigation可恢复，Navigation需要通过id设置唯一标识（本示例为mainNavigation，recoverable生效的前提），并调用recoverable(true)，源码参考：[Index.ets](entry/src/main/ets/pages/Index.ets)；
* 设置NavDestination可恢复，各子页面调用recoverable(true)，未配置为可恢复的NavDestination页面不会被恢复；
* 路由参数的恢复，入栈时通过pushPathByName(name, param)传递参数，页面在onReady回调中通过NavDestinationContext的pathInfo.param读取并展示；
* 恢复过程中不可序列化的信息会被丢弃，包括页面参数中的函数、回调、Map/Set、Date、Proxy、类实例等字段，以及通过pushPathByName等入栈接口的onPop参数传入的回调，处理方法可参考[处理无法序列化的字段](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/application-models/app-restore-adaptation.md)。

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1.  本示例支持标准系统上运行，支持设备：RK3568；

2. 本示例支持API20版本SDK，版本号：6.0.0.47；

3. 本示例已支持使DevEco Studio 6.0.1 Release (构建版本：26.0.1.450，构建 2026年11月25日)编译运行；

4. 高等级APL特殊签名说明：无；
### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/NavigationRecoverableSample > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
````
