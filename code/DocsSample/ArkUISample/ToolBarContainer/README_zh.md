# ToolBarContainer示例

## 介绍

本示例展示了ArkUI中[ToolBarContainer组件](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-container-toolbarcontainer.md)的开发示例。通过本示例，开发者可以学习如何使用ToolBarContainer组件创建工具栏、配置工具栏项的优先级与溢出菜单、实现工具栏分组与多工具栏协作、设置避让与沉浸式模式、操作跟手、悬浮固定切换、四周吸附、最小化浮标、滑动隐藏、弹性伸缩与区域配置、样式定制、标题与副标题、溢出菜单样式、系统材质工具栏等典型开发场景。该工程中展示的代码详细描述可查链接[ToolBarContainer](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-container-toolbarcontainer.md)。


## 效果预览

| 悬浮固定切换                                 | 四周吸附                                   |
|----------------------------------------|----------------------------------------|
| ![](screenshots/device/floatingAndPin.gif) | ![](screenshots/device/dockAreas.gif) |

| 自动收起沉浸阅读                              | 四周吸附备忘录编辑                              |
|----------------------------------------|----------------------------------------|
| ![](screenshots/device/autoHideReading.gif) | ![](screenshots/device/memoEditor.gif) |


## 使用说明

1. 在主界面，可以点击对应卡片，选择需要参考的示例。

2. 进入基础用法示例，学习如何创建ToolBarContainer并配置工具栏项。

3. 进入优先级与溢出菜单联动示例，学习如何通过优先级控制工具栏项的显示与溢出菜单。

4. 进入工具栏组示例，学习如何对工具栏项进行分组。

5. 进入多工具栏协作示例，学习如何配置多个工具栏协同工作。

6. 进入避让与沉浸式示例，学习如何通过PADDING和SAFEAREA_PADDING实现避让与沉浸式效果。

7. 进入操作跟手、悬浮固定切换、四周吸附、最小化浮标示例，学习工具栏的交互能力。

8. 进入滑动隐藏示例，学习如何通过ToolBarScrollController控制工具栏的滑动隐藏。

9. 进入弹性伸缩与区域配置示例，学习如何配置工具栏的弹性伸缩与区域参数。

10. 进入样式定制、标题与副标题、溢出菜单样式示例，学习工具栏的样式定制能力。

11. 进入自动收起、四周吸附、宿主自适应示例，学习工具栏的典型应用场景。

12. 进入系统材质工具栏示例，学习如何使用systemMaterialStyle和systemBackgroundMaterial。

## 工程目录
```
entry/src/main/ets/
|---entryability
|   |---EntryAbility.ets                       // 应用入口Ability
|---entrybackupability
|   |---EntryBackupAbility.ets                 // 备份恢复Ability
|---pages
|   |---Index.ets                              // 应用主页面，导航菜单
|   |---BasicUsage.ets                       // 创建ToolBarContainer（基础用法）
|   |---PriorityAndOverflow.ets                       // 优先级与溢出菜单联动
|   |---ItemGroup.ets                       // 工具栏组（分组）
|   |---MultiToolBar.ets                       // 多工具栏协作
|   |---SafeAreaPadding.ets                       // 工具栏避让（PADDING）
|   |---ImmersiveSafeArea.ets                       // SAFEAREA_PADDING沉浸式
|   |---HandednessAdaptation.ets                       // 操作跟手
|   |---FloatingAndPin.ets                       // 悬浮固定切换
|   |---DockSnap.ets                       // 四周吸附
|   |---MinimizeFloat.ets                      // 最小化浮标
|   |---ScrollHide.ets                      // 滑动隐藏（ToolBarScrollController）
|   |---FlexResize.ets                      // 弹性伸缩与区域配置
|   |---StyleCustomization.ets                      // 样式定制
|   |---TitleAndSubtitle.ets                      // 标题与副标题
|   |---OverflowMenuStyle.ets                      // 溢出菜单样式
|   |---AutoHideReading.ets                      // 工具栏自动收起实现沉浸阅读
|   |---MemoEditor.ets                      // 工具栏四周吸附实现备忘录编辑
|   |---AdaptiveCollapse.ets                      // 宿主自适应实现工具栏项自动折叠
|   |---ResizeConfigs.ets                      // 区域弹性伸缩配置（resizeConfigs）
|   |---SystemMaterial.ets                      // 系统材质工具栏（systemMaterialStyle/systemBackgroundMaterial）
entry/src/ohosTest/
|---ets
|   |---test
|   |   |---ToolBarContainer.test.ets          // ToolBarContainer测试代码
|   |   |---Ability.test.ets                   // Ability测试代码
|   |   |---List.test.ets                      // 列表测试代码
```

## 具体实现

1. 启动app进入主界面（Index.ets），展示20个示例入口卡片，点击对应卡片跳转到详细的示例页面。

2. 基础用法（BasicUsage）展示了如何创建ToolBarContainer、配置ToolBarConfigs、添加AdvancedToolBarV2Item工具栏项，并设置DockArea和ToolBarState，源码参考[entry/src/main/ets/page/BasicUsage.ets](./entry/src/main/ets/page/BasicUsage.ets)

3. 优先级与溢出菜单联动（PriorityAndOverflow）展示了如何通过ToolBarV2ItemPlacement和displayPriority控制工具栏项的优先级，实现溢出菜单联动，源码参考[entry/src/main/ets/page/PriorityAndOverflow.ets](./entry/src/main/ets/page/PriorityAndOverflow.ets)

4. 工具栏组（ItemGroup）展示了如何通过groupID和ToolBarV2ItemGroupStyle对工具栏项进行分组，源码参考[entry/src/main/ets/page/ItemGroup.ets](./entry/src/main/ets/page/ItemGroup.ets)

5. 多工具栏协作（MultiToolBar）展示了如何在ToolBarContainer中配置多个ToolBarConfigs实现多工具栏协作，源码参考[entry/src/main/ets/page/MultiToolBar.ets](./entry/src/main/ets/page/MultiToolBar.ets)

6. 避让与沉浸式（SafeAreaPadding、ImmersiveSafeArea）展示了如何通过ToolBarSafeAreaMode配置PADDING和SAFEAREA_PADDING避让模式，源码参考[entry/src/main/ets/page/SafeAreaPadding.ets](./entry/src/main/ets/page/SafeAreaPadding.ets)

7. 交互能力（HandednessAdaptation~ScrollHide）展示了操作跟手、悬浮固定切换、四周吸附、最小化浮标、滑动隐藏等交互能力，源码参考[entry/src/main/ets/page/HandednessAdaptation.ets](./entry/src/main/ets/page/HandednessAdaptation.ets)

8. 弹性伸缩与样式定制（FlexResize~OverflowMenuStyle）展示了弹性伸缩与区域配置、样式定制、标题与副标题、溢出菜单样式，源码参考[entry/src/main/ets/page/FlexResize.ets](./entry/src/main/ets/page/FlexResize.ets)

9. 典型应用场景（AutoHideReading~ResizeConfigs）展示了工具栏自动收起、四周吸附、宿主自适应、区域弹性伸缩配置等典型场景，源码参考[entry/src/main/ets/page/AutoHideReading.ets](./entry/src/main/ets/page/AutoHideReading.ets)

10. 系统材质工具栏（SystemMaterial）展示了如何使用systemMaterialStyle和systemBackgroundMaterial实现系统材质工具栏，源码参考[entry/src/main/ets/page/SystemMaterial.ets](./entry/src/main/ets/page/SystemMaterial.ets)

## 相关权限

不涉及。

## 依赖

不涉及。

## 约束与限制

1. 本示例仅支持标准系统上运行，支持设备：RK3568。

2. 本示例支持API26版本SDK，SDK版本号(API Version 26 Release)。

3. 本示例需要使用DevEco Studio 6.0.2 Release (Build Version: 6.0.2.640, built on January 19, 2026)以上版本才可编译运行。

## 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/ToolBarContainer > .git/info/sparse-checkout
git remote add origin https://gitCode.com/openharmony/applications_app_samples.git
git pull origin master
````
