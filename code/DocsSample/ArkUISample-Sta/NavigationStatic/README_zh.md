# ArkUI使用导航组件指南文档示例

### 介绍

本示例通过使用[ArkUI指南文档](https://gitcode.com/openharmony/docs/tree/master/zh-cn/application-dev/ui)中各场景的开发示例，展示在工程中，帮助开发者更好地理解ArkUI提供的组件及组件属性并合理使用。该工程中展示的代码详细描述可查如下链接：

1. [Navigation](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-basic-components-navigation.md)。
2. [NavDestination](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-basic-components-navdestination.md)。
3. [无感监听](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/js-apis-arkui-observer.md)。
4. [SideBarContainer](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-container-sidebarcontainer.md)
5. [NavPathStack派生类](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-custom-component-api.md)
6. [Router](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/js-apis-router.md)
7. [Router切换Navigation](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/ui/arkts-router-to-navigation.md)
8. [页面路由 (@ohos.router)(不推荐)](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/ui/arkts-routing.md)

### 效果预览

| 首页                                 |
|------------------------------------|
| ![](screenshots/device/image1.png) |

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
|   |---navDestination                       // NavDestination 
|   |   |---template1
|   |   |   |---Index.ats
|   |   |---template2
|   |   |   |---Index.ats
|   |   |---template3
|   |   |   |---Index.ats
|   |   |---template4
|   |   |   |---Index.ats
|   |---navigation                      // Navigation
|   |   |---template1
|   |   |   |---Index.ats
|   |   |---template2
|   |   |   |---Index.ats    
|   |   |---template3
|   |   |   |---Index.ats    
|   |   |---template4
|   |   |   |---Index.ats    
|   |   |---template5
|   |   |   |---Index.ats    
|   |   |---template6
|   |   |   |---Index.ats    
|   |   |---template7
|   |   |   |---Index.ats    
|   |   |---template8
|   |   |   |---Index.ats    
|   |   |---template9
|   |   |   |---Index.ats    
|   |   |---template10
|   |   |   |---Index.ats      
|   |   |---template11
|   |   |   |---Index.ats    
|   |   |---template12
|   |   |   |---Index.ats    
|   |   |---template13
|   |   |   |---Index.ats      
|   |---navPathStackExtend                             // NavPathStack派生类
|   |   |---template1
|   |   |   |---Index.ats
|   |---observer              // 无感监听
|   |   |---template1
|   |   |   |---Index.ats
|   |   |---template2
|   |   |   |---Index.ats
|   |   |---template3
|   |   |   |---Index.ats
|   |   |---template4
|   |   |   |---Index.ats
|   |---pageRouter                  // 页面路由
|   |   |---backPage
|   |   |   |---Home.ats
|   |   |---jumpPage
|   |   |   |---Index.ats
|   |   |   |---IndexPara.ats
|   |   |   |---BackHome.ats
|   |   |   |---Login.ats
|   |   |   |---Setting.ats
|   |   |   |---SearchResule.ets
|   |   |---lifeCycle
|   |   |   |---Index.ats   
|   |   |   |---Page.ats 
|   |   |---pageTransition
|   |   |   |---ShowAlert.ats   
|   |   |   |---ShowDialog.ats 
|   |---router                  // Router
|   |   |---template1
|   |   |   |---Index.ats
|   |---routerToNavigation                 // routerToNavigation
|   |   |---lifeCycle
|   |   |   |---Index.ats   
|   |   |---navigation
|   |   |   |---Index.ats
|   |   |---navPathStack
|   |   |   |---Index.ats  
|   |   |---observer
|   |   |   |---Index.ats  
|   |   |---router
|   |   |   |---Index.ats  
|   |---sideBarContainer                 // SideBarContainer
|   |   |---template1
|   |   |   |---Index.ats       
|---pages
|   |---Index.ats                       // 应用主页面
entry/src/ohosTest/
|---ets
|   |---test
|   |   |---NavDestination.test.ets                      // NavDestination示例代码测试代码
|   |   |---Navigation.test.ets                         // Navigation示例代码测试代码
|   |   |---QueryNavDestinationInfo.test.ets                         // NavPathStack派生类示例代码测试代码
|   |   |---Router.test.ets                       // Router示例代码测试代码
|   |   |---RouterToNavigation.test.ets           // Router切换Navigation
|   |   |---SideBarContainer.test.ets                       // SideBarContainer示例代码测试代码
|   |   |---UiObserver.test.ets                    // 无感监听示例代码测试代码
```

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1.本示例仅支持标准系统上运行, 支持设备：RK3568。

2.本示例为Stage模型，支持API18版本SDK，版本号：5.1.0.56，镜像版本号：OpenHarmony_5.1.0.56。

3.本示例需要使用DevEco Studio 6.0.0 Canary1 (Build Version: 6.0.0.270， built on May 9, 2025)及以上版本才可编译运行。

### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/Navigation > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
````