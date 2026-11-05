# 组件导航(Navigation) (推荐)指南文档示例

### 介绍

本示例展示了在一个Stage模型中，开发基于ArkTS UI的Navigation的应用,使用组件导航（Navigation）主要用于实现Navigation页面（NavDestination）间的跳转，支持在不同Navigation页面间传递参数，提供灵活的跳转栈操作，从而更便捷地实现对不同页面的访问和复用，具体可参考[组件导航(Navigation) (推荐)指南文档示例](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/ui/arkts-navigation-navigation.md)。
### 效果预览

| 首页                                 |
|------------------------------------|
| ![](screenshots/device/result.png) |

### 使用说明

1. 在主界面，可以点击对应卡片，选择需要参考的组件示例。

2. 在组件目录选择详细的示例参考。

3. 进入示例界面，查看参考示例。

4. 通过自动测试框架可进行测试及维护。

### 工程目录
```
entry/src/main/ets/
|---entryability
|---pages
|   |---navigation                      // Navigation
|   |   |---animation
|   |   |   |---BasicNavDestination.ats
|   |   |   |---DialogNavDestination.ats
|   |   |   |---NavigationPage.ats
|   |   |   |---PageTwoNavDes.ats
|   |   |---splitmode
|   |   |   |---NewsDetail.ats
|   |   |   |---SplitNavigation.ats
|   |   |---template1
|   |   |   |---image
|   |   |   |---CustomRoutingTable.ats
|   |   |   |---GeometryTransition.ats
|   |   |   |---MenusFour.ats
|   |   |   |---MenusThreeImage.ats
|   |   |   |---MenusThreeResource.ats
|   |   |   |---NavigationExample.ats
|   |   |   |---NavigationExampleOne.ats
|   |   |   |---NavigationExampleTwo.ats
|   |   |   |---PageDisplayModeAuto.ats
|   |   |   |---PageDisplayModeSplit.ats
|   |   |   |---PageDisplayModeStack.ats
|   |   |   |---PageDisplayType.ats
|   |   |   |---PageOnceClose.ats
|   |   |   |---PageOne.ats
|   |   |   |---TitleModeFull.ats
|   |   |   |---TitleModeMini.ats
|   |   |   |---ToolBar.ats
|   |   |---template2
|   |   |   |---Index.ats    
|   |   |   |---PageOne.ats    
|   |   |   |---PageTwo.ats      
|   |   |---template4
|   |   |   |---Common.ats
|   |   |   |---HapPageA.ats
|   |   |   |---Index.ats    
|   |   |   |---PageOne.ats    
|   |   |   |---PageTwo.ats      
|   |   |---template7
|   |   |   |---PageOne.ats    
|   |   |   |---PageTwo.ats      
|   |---observer              // 监听
|   |   |---template1
|   |   |   |---Index.ats
|   |   |---template2
|   |   |   |---Index.ats
|   |   |---template3
|   |   |   |---Index.ats
|---pages
|   |---Index.ats                       // 应用主页面
entry/src/ohosTest/
|---ets
|   |---test
|   |   |---Navigation.test.ets                         // Navigation示例代码测试代码
|   |   |---UiObserver.test.ets                    // 无感监听示例代码测试代码
```

### 具体实现
* Navigation主要用于实现父页面，NavDestination实现子页面；
* Navigation的显示模式、路由操作、子页面管理、跨包跳转以及跳转动效；
* 支持在不同Navigation页面间传递参数，提供灵活的跳转栈操作;

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1.  本示例支持标准系统上运行，支持设备：RK3568；

2. 本示例支持API20版本SDK，版本号：6.0.0.47；

3.  本示例已支持使DevEco Studio 6.0.0 Release (构建版本：6.0.0.858，构建 2025年10月24日)编译运行；

4. 高等级APL特殊签名说明：无；
### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/NavigationSample > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
````