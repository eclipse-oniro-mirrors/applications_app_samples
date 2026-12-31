# UI信息采集和交互注入（UIInfoCollectionInteraction）

### 介绍

本示例是ArkUI NDK「UI信息采集和交互注入」能力族的配套示例工程，对应[UI信息采集和交互注入概述](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/ui/ndk-ui-info-overview.md)下全部开发指南的示例代码。

示例使用[ui_info_collection.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-ui-info-collection-h.md)/[ui_json_wrapper.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-ui-json-wrapper-h.md)/[ui_event_injection.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-ui-event-injection-h.md)/[native_node_napi.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-native-node-napi-h.md)等C API，实现了控件树采集（全量树/可见树，纯布局过滤，遮挡过滤，交互/无障碍/高阶属性开关，同步/异步采集与配置回显统计），UI内容变化事件订阅（事件类别/起始事件/忽略来源配置，页面切换/滚动/弹窗/Swiper/Tabs场景触发与周期时长计算），节点图片采集（按节点ID批量异步采集与逐项消费PixelMap），页面文本采集（同步采集与JSON输出），全局手势观察（9类交互事件掩码订阅），七类高阶指令注入（setText/addText/deleteText/selectText/copy/swiperSwitch/tabsSwitch），坐标级点击注入，以及端到端自动演示（注入点击替代用户操作完成页面跳转，采集识别替代目视确认，注入setText替代手动输入，最终以C API原生节点重建相同内容）。

示例工程遵循纯C/C++特性边界设计：特性核心（uicagent）以C ABI形式提供全部能力，不包含任何N-API依赖；ArkTS宿主经适配层（adapter，全工程唯一NAPI使用点）完成对象转换与回调桥接。特性接口保证任意调用顺序/任意线程组合下不出现功能异常/稳定性问题/内存泄漏与卡死（安全拒绝并返回统一错误码）。

本示例的应用包名为 `com.samples.uiinfocollectioninteraction`。

与早期示例[UiInfoCollectionAndInjection](../UiInfoCollectionAndInjection/README_zh.md)的关系：两者同属该能力族的配套示例。本示例为能力超集（新增端到端自动演示、页面文本采集、全局手势观察、健壮性验证用例），并作为当前全部开发指南文档的代码引用来源；早期示例保留基础能力的最小化实现，供对照阅读。

### 效果预览

|主页|控件树采集|指令注入|端到端自动演示|
|--------------------------------|--------------------------------|--------------------------------|--------------------------------|
|![main](screenshots/main.jpeg)|![tree](screenshots/tree_collection.jpeg)|![command](screenshots/command_injection.jpeg)|![demo](screenshots/auto_demo.jpeg)|

### 使用说明

1. 在主界面，点击"采集控件树信息"进入控件树采集页面；
2. 在采集页面，按需勾选采集选项，点击"同步采集"或"异步采集"，页面显示生效配置回显/节点统计与采集JSON，变更开关后再次采集可直接对比差异；
3. 在主界面，点击"注入交互与高阶指令"进入指令注入页面；
4. 在指令注入页面，选择目标组件类型（输入框/Swiper/Tabs），点击指令预设按钮载入JSON，可编辑后点击"提交指令"，页面显示执行结果码与目标组件当前状态；
5. 在主界面，点击"节点图片采集"进入节点图片采集页面，可采集Image节点/三个节点的批次以及含已移除节点的批次（结果项显示106410，整体错误码106414）；
6. 在主界面，点击"采集页面文本"进入页面文本采集页面，先点击"切换示例文本"，待页面显示更新后点击"采集页面文本"，查看文本项JSON；
7. 在主界面，点击"监听全局手势"进入手势观察页面，点击"注册"后在面板内点击/长按或拖动，查看上报的交互事件JSON，点击"注销"停止接收；
8. 在主界面，点击"订阅页面变化事件"进入事件页面，配置事件类别与忽略来源后点击"注册订阅"，触发页面切换/滚动/弹窗/Swiper或Tabs场景查看事件记录与周期时长；
9. 在主界面，点击"端到端自动演示"进入演示入口页，只需点击一次"开始"：示例自动采集控件树定位跳转按钮，注入点击完成页面跳转，等待页面变化事件，重新采集识别新页面，向输入框注入setText，采集页面文本与节点图片，最后用C API原生节点重建相同内容并显示，全程无需其它人工操作；点击"停止"可随时终止。

### 工程目录

```
entry/src/main/
|---cpp
|   |---uicagent                              // 特性核心（纯C/C++，无NAPI依赖）
|   |   |---include/uic_agent.h               // C ABI对外唯一接口（错误码/句柄与C回调/结果释放）
|   |   |---collector.cpp                     // 控件树/页面文本/图片采集与锚点上下文管理
|   |   |---injector.cpp                      // 点击注入与setText等复合指令注入
|   |   |---gesture_observer.cpp              // 全局手势观察注册与注销
|   |   |---rebuilder.cpp                     // 原生节点重建与挂载
|   |   |---auto_demo.cpp                     // 自动演示闭环状态机（含步骤超时看门狗）
|   |   |---uic_json.cpp                      // JsonWrapper读取与C++解析（compid→$ID/统计/指令JSON组装）
|   |   |---callback_registry.cpp             // 内容变化事件订阅/事件配对与回调分发
|   |---CMakeLists.txt                        // uicagent静态库（不链ace_napi）+ adapter生成libentry.so
|   |---adapter                               // 宿主NAPI适配（不属于特性，全工程唯一NAPI使用点）
|   |   |---napi_init.cpp                     // napi_module注册；NodeContent/PixelMap对象转换；C回调→ArkTS桥接
|   |   |---types/libentry/Index.d.ts         // 宿主侧类型契约
|---ets
|   |---entryability/EntryAbility.ets         // 应用入口
|   |---pages
|       |---Index.ets                         // 首页导航
|       |---TreePage.ets                      // 控件树采集页面（配置回显与统计展示）
|       |---CommandPage.ets                   // 指令注入页面
|       |---ImagePage.ets                     // 节点图片采集页面
|       |---TextPage.ets                      // 页面文本采集页面
|       |---GesturePage.ets                   // 全局手势观察页面
|       |---ChangeEventPage.ets               // 内容变化事件页面
|       |---ChangeSubPage.ets                 // 事件页面配套的次级页面
|       |---DemoStartPage.ets                 // 自动演示入口页（一键启动）
|       |---DemoStagePage.ets                 // 自动演示舞台页（注入跳转目标与重建输出）
|   |---workers
|       |---RobustWorker.ts                  // 健壮性用例的非UI线程探针（线程安全验证）
|---resources
    |---rawfile/ndk_image_source.png          // 被采集的源图，尺寸大于页面显示尺寸
|---ohosTest
    |---ets/test
        |---Index.test.ets                    // 控件树/指令注入与内容变化事件的UI自动化用例
        |---Image.test.ets                    // 节点图片采集的UI自动化用例
        |---Text.test.ets                     // 页面文本与手势观察的UI自动化用例
        |---Demo.test.ets                     // 端到端自动演示与稳定性用例
        |---Robust.test.ets                   // 健壮性用例（未Attach/Detach/重入/非UI线程/超时/压力）
        |---Ability.test.ets                  // 基础用例
        |---List.test.ets                     // 用例套件入口
```

### 具体实现

* 特性核心以纯C/C++实现并编译为独立静态库（不链接libace_napi.z.so），对外仅暴露`uic_agent.h`的C ABI：句柄以不透明指针传递，回调一律为C函数指针，结果内存由调用方经`UICAgent_FreeTreeResult`等函数归还。控件树采集的请求创建，选项设置，同步/异步采集与结果组装（配置回显/统计）封装在[collector.cpp](entry/src/main/cpp/uicagent/collector.cpp)与[uic_json.cpp](entry/src/main/cpp/uicagent/uic_json.cpp)，调用`OH_ArkUI_NativeModule_UIAgentTreeRequestCreate`等公开接口，采集结果经C++解析出compid→$ID映射与分区统计；
* 页面文本采集调用`OH_ArkUI_NativeModule_UIAgentGetPageText`，结果JSON同样在特性内解析；全局手势观察调用`OH_ArkUI_NativeModule_UIInfoCollectionRegisterInteractionObserver`，回调JSON为借用对象，特性内拷贝后转发；
* 内容变化事件的注册与注销封装在[callback_registry.cpp](entry/src/main/cpp/uicagent/callback_registry.cpp)，调用`OH_ArkUI_NativeModule_RegisterUIContentChangeEvent`与`OH_ArkUI_NativeModule_UnRegisterUIContentChangeEvent`，掩码由公开枚举按位或组合；事件回调经四个访问器读取类型/时间戳/上下文与JSON，按事件类型配对开始与结束事件计算周期时长；
* 节点图片采集经`OH_ArkUI_NativeModule_GetImagesByNodeIdAsync`提交异步请求，回调中按节点ID逐项调用`OH_ArkUI_NativeModule_ImageCollectionTakeItemByNodeId`取出PixelMap；PixelMap在适配层转换为ArkTS对象供页面展示，自动演示路径则在特性内直接经`OH_ArkUI_DrawableDescriptor_CreateFromPixelMap`创建图片节点；
* 指令注入封装在[injector.cpp](entry/src/main/cpp/uicagent/injector.cpp)，调用`OH_ArkUI_NativeModule_UIJsonWrapperCreate`与`OH_ArkUI_NativeModule_UIEventInjectCompositeCommand`提交复合指令，注入前采集树完成compid→节点ID解析；点击注入调用`OH_ArkUI_NativeModule_UIEventInjectRelaxedInteraction`按坐标提交；
* 锚点上下文：采集接口需要目标页面的ArkUI上下文，页面通过NodeContent挂载一个空native节点，特性调用`OH_ArkUI_GetContextByNode`从该节点反查上下文（纯C路径，不经过NAPI转换）；
* 自动演示闭环封装在[auto_demo.cpp](entry/src/main/cpp/uicagent/auto_demo.cpp)：采集定位（`$rect`边界中心坐标）→注入点击→等待页面变化事件→重新采集识别页面（compid存在性断言）→注入setText→采集文本与图片→`OH_ArkUI_NodeContent_AddNode`挂载重建节点。状态机事件驱动（推进只发生在底层回调与超时任务内，经`OH_ArkUI_PostUITask`投递），每步设超时（默认5000ms）防卡死；
* 任意操作序列健壮性：特性以状态门禁/线程亲和检查（非UI线程调用受限接口返回`UICAGENT_E_WRONG_THREAD`）/同类请求CAS重入拒绝（`UICAGENT_E_BUSY`）/回调重入拒绝（`UICAGENT_E_REENTRANT`）/RAII资源管理与单一短临界区锁纪律，保证任意顺序/任意线程组合下不崩溃/不泄漏/不卡死；
* 真机实测平台行为适配（OpenHarmony 7.1.0.31）：协议版本`schemaVersion`为字符串（当前值`"26.1.0.1"`）；点击注入使用`simulating`模式；注入上下文句柄由适配层在注入类桥接函数调用栈内新鲜转换（与调用栈绑定）；Agent注入触发的导航不产生内容变化事件，演示以舞台页挂载（Attach）作为跳转完成信号并辅以超时重试；
* 宿主适配层[adapter/napi_init.cpp](entry/src/main/cpp/adapter/napi_init.cpp)是全工程唯一NAPI使用点：`OH_ArkUI_GetNodeContentFromNapiValue`转换NodeContent/`OH_PixelmapNative_ConvertPixelmapNativeToNapi`转换PixelMap/C回调经napi_ref桥接为ArkTS回调。

### 相关权限

无。

### 依赖

无。

### 约束与限制

1. 本示例仅支持标准系统上运行，支持设备：手机；
2. 本示例需要使用包含ui_info_collection.h/ui_json_wrapper.h/ui_event_injection.h公开头文件的26.1.0或后续匹配版本SDK才可编译运行；
3. 本示例的节点图片采集功能使用从26.1.0版本起提供的`OH_ArkUI_NativeModule_GetImagesByNodeIdAsync`等接口，需使用声明并导出这些符号的SDK与libace_ndk.z.so，运行设备的实现需与SDK匹配；
4. 本示例需要使用DevEco Studio 26.0.0.851及以上版本编译运行；
5. 控件树采集与指令注入必须在目标UI实例的UI线程调用（非UI线程调用会被特性安全拒绝），节点图片采集可以从任意线程提交，结果回调在目标UI实例的UI线程执行；同一UI实例上一次采图请求的回调未返回前，再次提交会被拒绝；
6. 节点图片采集返回的PixelMap由调用方释放：适配层转换给ArkTS后即释放native对象；自动演示路径将其登记到重建注册表，随重建节点清理统一释放；
7. 遮挡过滤只对可见树请求有效：对全量树请求启用遮挡过滤会返回106102（ATTRIBUTE_OR_EVENT_NOT_SUPPORTED），遮挡判定不透明度阈值超出[0.0, 1.0]会返回106405（PARAM_OUT_OF_RANGE），阈值默认1.0；只有最终不透明度不低于阈值的节点才作为遮挡物参与判定，因此阈值越低被剔除的节点越多，且开启遮挡过滤会带来额外的计算开销；
8. 遮挡判定的前提：被覆盖的节点需要把自身绘制裁剪到边界内（示例对其使用clip(true)），遮挡层使用带不透明背景色的普通节点（示例为白色Column），否则该节点不会被判定为完全遮挡；
9. 端到端自动演示已真机验证通过（注入点击→页面识别→注入setText→采集→重建全链路）。

### 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/UIInfoCollectionInteraction/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
