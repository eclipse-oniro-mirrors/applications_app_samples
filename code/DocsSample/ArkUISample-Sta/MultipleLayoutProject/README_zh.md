# ArkUI多种布局组件指南文档示例

### 介绍

本示例通过使用[ArkUI指南文档](https://gitcode.com/openharmony/docs/tree/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/ui)中各场景的开发示例，展示在工程中，帮助开发者更好地理解ArkUI提供的组件及组件属性并合理使用。该工程中展示的代码详细描述可查如下链接：

1. [相对布局](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/ui/arkts-layout-development-relative-layout.md)。
2. [层叠布局](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/ui/arkts-layout-development-stack-layout.md)。
3. [线性布局](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/ui/arkts-layout-development-linear.md)。
4. [弹性布局](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/ui/arkts-layout-development-flex-layout.md)。
5. [栅格布局](https://gitcode.com/openharmony/docs/blob/OpenHarmony_feature_sta_20260331/zh-cn/application-dev/ui/arkts-layout-development-grid-layout.md)。

### 1. [相对布局 (RelativeContainer)]
### 效果预览

| 列表                                 |  示例 
|------------------------------------|--------------------------------------|
| ![](screenshots/device/image1.png) | ![](screenshots/device/image2.png)   |

### 2. [层叠布局 (Stack)]
### 效果预览

| 列表                                    | 示例               
|---------------------------------------|------------------------------------|
| ![](screenshots/device/image1.png) | ![](screenshots/device/image3.png) |

### 3. [线性布局 (Row/Column)]
### 效果预览

| 列表                                 |  示例              
|------------------------------------|------------------------------------|
| ![](screenshots/device/image4.png) | ![](screenshots/device/image5.png) |

### 4. [弹性布局 (Flex)]
### 效果预览

| 列表                                 | 示例              
|------------------------------------|------------------------------------|
| ![](screenshots/device/image6.png) | ![](screenshots/device/image7.png) |

### 5. [栅格布局 (GridRow/GridCol)]
### 效果预览

| 列表                                 | 示例                 
|------------------------------------|------------------------------------|
| ![](screenshots/device/image8.png) | ![](screenshots/device/image9.png) |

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
|   |---relativecontainerlayout                  //相对布局 (RelativeContainer
|   |       |---RelativeContainerParentComponentId.ats   //RelativeContainer父组件为锚点布局
|   |       |---RelativeContainerSiblingComponentId.ats  //以兄弟元素为锚点布局
|   |       |---RelativeContainerChildComponentId.ats    //子组件锚点可以任意选择布局
|   |       |---RelativeContainerChildComponentOffset.ats   //子组件位置偏移布局
|   |       |---RelativeContainerDifferentComponentId.ats   //多种组件的对齐布局
|   |       |---RelativeContainerComponentSize.ats          //组件尺寸布局
|   |       |---RelativeContainerMultipleComponentsChainMode.ats  //多个组件形成链布局
|   |       |---RelativeContainerComponentGuideLine.ats   //使用辅助线辅助定位子组件布局
|   |       |---RelativeContainerComponentBarrier.ats  //多个组件的屏障布局
|   |---stacklayout                             //层叠布局 (Stack)
|   |       |---StackLayoutExample.ats  //Stack组件为容器组件布局
|   |       |---StackLayoutAlignContent.ats  //对齐方式布局
|   |       |---StackLayoutNozIndex.ats  //无Z序控制布局
|   |       |---StackLayoutzIndex.ats    //Z序控制布局
|   |       |---StackLayoutSceneExample.ats  //使用层叠布局快速搭建页面
|   |---linearlayout                             //线性布局 (Row/Column)
|   |       |---ColumnLayoutExample.ats //Column容器内排列方向上的间距布局
|   |       |---RowLayoutExample.ats    //Row容器内排列方向上的间距布局
|   |       |---ColumnLayoutJustifyContentStart.ats    //元素在垂直方向首端对齐布局
|   |       |---ColumnLayoutJustifyContentCenter.ats    //元素在垂直方向中心对齐布局
|   |       |---ColumnLayoutJustifyContentEnd.ats    //元素在垂直方向尾部对齐布局
|   |       |---ColumnLayoutJustifyContentSpaceBetween.ats    //垂直方向均匀分配元素布局
|   |       |---ColumnLayoutJustifyContentSpaceAround.ats    //垂直方向均匀分配元素布局
|   |       |---ColumnLayoutJustifyContentSpaceEvenly.ats    //垂直方向均匀分配元素布局
|   |       |---RowLayoutJustifyContentStart.ats    //元素在水平方向首端对齐布局
|   |       |---RowLayoutJustifyContentCenter.ats    //元素在水平方向中心对齐布局
|   |       |---RowLayoutJustifyContentEnd.ats    //元素在水平方向尾部对齐布局
|   |       |---RowLayoutJustifyContentSpaceBetween.ats    //水平方向均匀分配元素布局
|   |       |---RowLayoutJustifyContentSpaceAround.ats    //水平方向均匀分配元素布局
|   |       |---RowLayoutJustifyContentSpaceEvenly.ats    //水平方向均匀分配元素布局
|   |       |---RowLayoutHorizontalAlignStart.ats    //子元素在水平方向左对齐布局
|   |       |---RowLayoutHorizontalAlignCenter.ats    //子元素在水平方向居中对齐布局
|   |       |---RowLayoutHorizontalAlignEnd.ats    //子元素在水平方向右对齐布局
|   |       |---RowLayoutVerticalAlignTop.ats    //子元素在垂直方向顶部对齐布局
|   |       |---RowLayoutVerticalAlignCenter.ats    //子元素在垂直方向居中对齐布局
|   |       |---RowLayoutVerticalAlignBottom.ats    //子元素在垂直方向底部对齐布局
|   |       |---BlankExample.ats    //自适应拉伸布局
|   |       |---LayoutWeightExample.ats    //自适应缩放布局
|   |       |---WidthExample.ats    //自适应缩放布局
|   |       |---ScrollVerticalExample.ats    //自适应延伸布局
|   |       |---ScrollHorizontalExample.ats    //自适应延伸布局
|   |---flexlayout                             //弹性布局 (Flex)
|   |       |---FlexDirectionRow.ats    //主轴为水平方向布局
|   |       |---FlexDirectionRowReverse.ats    //主轴为水平方向布局
|   |       |---FlexDirectionColumn.ats    //主轴为垂直方向布局
|   |       |---FlexDirectionColumnReverse.ats    //主轴为垂直方向布局
|   |       |---FlexWrapNoWrap.ats    //不换行布局
|   |       |---FlexWrapWrap.ats    //换行布局
|   |       |---FlexWrapWrapReverse.ats    //换行布局
|   |       |---FlexAlignStart.ats    //子元素在主轴方向起始端对齐布局
|   |       |---FlexAlignCenter.ats    //子元素在主轴方向居中对齐布局
|   |       |---FlexAlignEnd.ats    //子元素在主轴方向终点端对齐布局
|   |       |---FlexAlignSpaceBetween.ats    //Flex主轴方向均匀分配弹性元素布局
|   |       |---FlexAlignSpaceAround.ats    //Flex主轴方向均匀分配弹性元素布局
|   |       |---FlexAlignSpaceEvenly.ats    //Flex主轴方向元素等间距布局布局
|   |       |---FlexItemAlignAuto.ats    //使用Flex容器中默认配置布局
|   |       |---FlexItemAlignStart.ats    //交叉轴方向首部对齐布局
|   |       |---FlexItemAlignCenter.ats    //交叉轴方向居中对齐布局
|   |       |---FlexItemAlignEnd.ats    //交叉轴方向底部对齐布局
|   |       |---FlexItemAlignStretch.ats    //交叉轴方向拉伸填充布局
|   |       |---FlexItemAlignBaseline.ats    //交叉轴方向文本基线对齐布局
|   |       |---FlexAlignSelf.ats    //子元素设置交叉轴对齐布局
|   |       |---FlexAlignCenterFlexAlignStart.ats    //子元素各行与交叉轴起点对齐布局
|   |       |---FlexAlignCenterFlexAlignCenter.ats    //子元素各行在交叉轴方向居中对齐布局
|   |       |---FlexAlignCenterFlexAlignEnd.ats    //子元素各行与交叉轴终点对齐布局
|   |       |---FlexAlignCenterFlexAlignSpaceBetween.ats    //子元素各行与交叉轴两端对齐布局
|   |       |---FlexAlignCenterFlexAlignSpaceAround.ats    //子元素各行间距相等布局
|   |       |---FlexAlignCenterFlexAlignSpaceEvenly.ats    //子元素各行间距布局
|   |       |---FlexBasis.ats    //设置子元素在父容器主轴方向上的基准尺寸布局
|   |       |---FlexGrow.ats    //设置父容器的剩余空间分配给此属性所在组件的比例布局
|   |       |---FlexShrink.ats    //当父容器空间不足时，子元素的压缩比例布局
|   |       |---FlexExample.ats    //使用弹性布局示例
|   |---gridlayout                             //栅格布局 (GridRow/GridCol)
|   |       |---GridLayoutReference.ats    //栅格容器断点布局
|   |       |---GridLayoutColumns.ats    //布局的总列数布局
|   |       |---GridLayoutColumnsToFour.ats    //columns类型为number时布局
|   |       |---GridLayoutColumnsToEight.ats    //columns类型为number时布局
|   |       |---GridLayoutColumnOption.ats    //columns类型为GridRowColumnOption时布局
|   |       |---GridLayoutDirectionRow.ats    //子组件默认从左往右排列布局
|   |       |---GridLayoutDirectionRowReverse.ats    //子组件从右往左排列布局
|   |       |---GridLayoutGutterToNumber.ats    //gutter类型为number时布局
|   |       |---GridLayoutGutterOption.ats    //gutter类型为GutterOption时布局
|   |       |---GridColSpan.ats    //设置span布局
|   |       |---GridColOffset.ats    //设置offset布局
|   |       |---GridColOrder.ats    //设置order布局
|   |       |---GridColSpanToNumber.ats    //span类型为number时布局
|   |       |---GridColSpanToOption.ats    //span类型为GridColColumnOption时布局
|   |       |---GridColOffsetToNumber.ats    //offset类型为number时布局
|   |       |---GridColOffsetToOption.ats    //offset类型为GridColColumnOption时布局
|   |       |---GridColOrderToNumber.ats    //order类型为number时布局
|   |       |---GridColOrderToOption.ats    //order类型为GridColColumnOption时布局
|   |       |---GridRowExample.ats    //栅格组件的嵌套使用
|---pages
|   |---Index.ets                       // 应用主页面
entry/src/ohosTest/
|---ets
|   |---RelativeContainerLayout.test.ets           // 相对布局示例代码测试代码
|   |---StackLayout.test.ets                       // 层叠布局示例代码测试代码
|   |---LinearLayout.test.ets                      // 线性布局示例代码测试代码
|   |---FlexLayout.test.ets                        // 弹性布局示例代码测试代码
|   |---GridLayout.test.ets                        // 栅格布局示例代码测试代码
```

### 具体实现

1. 启动app进入主界面，选择相对布局列表、层叠布局列表、线性布局列表、弹性布局列表或者栅格布局列表，然后点击选择详细的示例参考

2. 相对布局详细示例参考有设置参考边界、设置锚点、设置相对于锚点的对齐位置、子组件位置偏移、多种组件的对齐布局、组件尺寸、多个组件形成链等示例，源码参考示例场景[https://gitcode.com/openharmony/applications_app_samples/blob/OpenHarmony_feature_sta_20260331/code/DocsSample/ArkUISample/MultipleLayoutProject/entry/src/main/ets/pages/relativecontainerlayout/RelativeContainerParentComponentId.ets]

3. 层叠布局详细示例参考有Z序控制、页面层叠、位置定位能力，其使用场景有广告、卡片层叠效果等示例，源码参考示例场景[https://gitcode.com/openharmony/applications_app_samples/blob/OpenHarmony_feature_sta_20260331/code/DocsSample/ArkUISample/MultipleLayoutProject/entry/src/main/ets/pages/stacklayout/StackLayoutSceneExample.ets]

4. 线性布局详细示例参考有布局子元素在排列方向上的间距、布局子元素在主轴上的排列方式、布局子元素在交叉轴上的对齐方式、自适应拉伸、自适应缩放、自适应延伸等示例，源码参考示例场景[https://gitcode.com/openharmony/applications_app_samples/blob/master/code/DocsSample/ArkUISample/MultipleLayoutProject/entry/src/main/ets/pages/linearlayout/ColumnLayoutExample.ets]

5. 弹性布局详细示例参考有布局方向、布局换行、主轴对齐方式、交叉轴对齐方、自适应拉伸等示例，源码参考示例场景[https://gitcode.com/openharmony/applications_app_samples/blob/OpenHarmony_feature_sta_20260331/code/DocsSample/ArkUISample/MultipleLayoutProject/entry/src/main/ets/pages/flexlayout/FlexExample.ets ]

6. 栅格布局详细示例参考有栅格容器断点、布局的总列数、排列方向、子组件间距、子组件GridCol、栅格组件的嵌套使用等示例，源码参考示例场景[https://gitcode.com/openharmony/applications_app_samples/blob/OpenHarmony_feature_sta_20260331/code/DocsSample/ArkUISample/MultipleLayoutProject/entry/src/main/ets/pages/gridlayout/GridRowExample.ets]

### 相关权限

不涉及。

### 依赖

不涉及。

### 约束与限制

1.本示例仅支持标准系统上运行, 支持设备：RK3568。

2.本示例为Stage模型，支持API20版本SDK，版本号：6.0.0.47，镜像版本号：OpenHarmony_6.0.0.47。

3.本示例需要使用DevEco Studio 6.0.0 Release (Build Version: 6.0.0.858， built on September 24, 2025)及以上版本才可编译运行。

### 下载

如需单独下载本工程，执行如下命令：

````
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample-Sta/MultipleLayoutProject > .git/info/sparse-checkout
git remote add origin https://gitCode.com/openharmony/applications_app_samples.git
git pull origin OpenHarmony_feature_sta_20260331
````