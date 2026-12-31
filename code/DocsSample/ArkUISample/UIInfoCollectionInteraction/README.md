# UI Info Collection and Interaction (UIInfoCollectionInteraction)

### Introduction

This sample is the companion example project of the ArkUI NDK "UI info collection and interaction injection" capability family. It provides the example code referenced by every development guide under the [UI info collection and interaction injection overview](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/ui/ndk-ui-info-overview.md).

The sample uses [ui_info_collection.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-ui-info-collection-h.md), [ui_json_wrapper.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-ui-json-wrapper-h.md), [ui_event_injection.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-ui-event-injection-h.md) and [native_node_napi.h](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/capi-native-node-napi-h.md) C APIs. It implements UI tree collection (full and visible trees, pure layout filtering, occlusion filtering, interaction, accessibility and advanced property switches, synchronous and asynchronous collection with configuration echo and statistics), UI content change event subscription (event categories, start events and ignored sources, page, scroll, overlay, Swiper and Tabs scenarios with duration measurement), node image collection (batched asynchronous capture by node id with per-item PixelMap consumption), page text collection, global gesture observation (nine interaction event types), injection of seven high-level component commands (setText, addText, deleteText, selectText, copy, swiperSwitch and tabsSwitch), coordinate level click injection, and an end-to-end automatic demo (injected click instead of manual tapping, collected tree instead of visual page recognition, injected setText instead of manual typing, and finally rebuilding the same content with native nodes created through C APIs).

The project follows a pure C/C++ feature boundary: the feature core (uicagent) exposes a C ABI without any N-API dependency, while the ArkTS host talks to it through an adapter that is the only place in the whole project where N-API is used. The feature interfaces stay functionally correct, stable, leak free and hang free under any call order and any thread combination: off-limit calls are safely rejected with unified error codes.

The application bundle name of this sample is `com.samples.uiinfocollectioninteraction`.

Relation to the earlier [UiInfoCollectionAndInjection](../UiInfoCollectionAndInjection/README.md) sample: both are companion samples of the same capability family. This sample is the superset (adding the end-to-end automatic demo, page text collection, global gesture observation and robustness test cases) and is the code reference source of the current development guides; the earlier sample keeps a minimal implementation of the base capabilities for side-by-side reading.

### Preview

|Main page|Tree collection|Command injection|End-to-end auto demo|
|--------------------------------|--------------------------------|--------------------------------|--------------------------------|
|![main](screenshots/main.jpeg)|![tree](screenshots/tree_collection.jpeg)|![command](screenshots/command_injection.jpeg)|![demo](screenshots/auto_demo.jpeg)|

### How to use

1. On the main page, tap "Collect UI Tree" to open the tree collection page;
2. Toggle the collection options, then tap "Collect synchronously" or "Collect asynchronously". The page shows the echoed effective configuration, node statistics and the collected JSON. Change a switch and collect again to compare the difference directly;
3. On the main page, tap "Inject Commands" to open the command injection page;
4. Choose a target component type (Input, Swiper or Tabs), load a preset command JSON, edit it if needed and tap "Submit". The page shows the result code and the target component state;
5. On the main page, tap "Capture Node Images" to capture an Image node, a three-node batch, or a batch containing a removed node (its item reports 106410 and the overall error code is 106414);
6. On the main page, tap "Collect Page Text", switch the sample text first and then collect to see the text item JSON;
7. On the main page, tap "Observe Global Gestures", register, then tap, long press or drag inside the panel to see the reported interaction event JSON;
8. On the main page, tap "Observe Content Change Events", register with the desired categories and ignored sources, then trigger page, scroll, overlay, Swiper or Tabs changes;
9. On the main page, tap "Run End-to-End Auto Demo" and press "Start" once. The sample collects the tree to locate the jump button, injects the click, waits for the page change event, recollects and recognizes the new page, injects setText into the target input, collects the page text and images, and finally rebuilds the same content with native nodes. No further manual operation is needed. Tap "Stop" to abort at any time.

### Project structure

```
entry/src/main/
|---cpp
|   |---uicagent                              // Feature core (pure C/C++, no N-API dependency)
|   |   |---include/uic_agent.h               // The only public C ABI (error codes, handles, C callbacks, result release)
|   |   |---collector.cpp                     // Tree, page text and image collection plus the anchor context
|   |   |---injector.cpp                      // Click injection and composite command injection
|   |   |---gesture_observer.cpp              // Global gesture observation
|   |   |---rebuilder.cpp                     // Native node rebuild and mounting
|   |   |---auto_demo.cpp                     // Automatic demo state machine with a step timeout watchdog
|   |   |---uic_json.cpp                      // JsonWrapper reading and C++ parsing (compid→$ID, statistics, command JSON)
|   |   |---callback_registry.cpp             // Content change subscription, event pairing and dispatch
|   |---CMakeLists.txt                    // uicagent static library (no ace_napi) + adapter libentry.so
|   |---adapter                               // Host N-API adapter (not part of the feature; the only N-API usage)
|   |   |---napi_init.cpp                     // napi_module registration, NodeContent and PixelMap conversion, callback bridging
|   |   |---types/libentry/Index.d.ts         // Host side type contracts
|---ets
|   |---entryability/EntryAbility.ets         // Application entry
|   |---pages
|       |---Index.ets                         // Home navigation
|       |---TreePage.ets                      // Tree collection page (configuration echo and statistics)
|       |---CommandPage.ets                   // Command injection page
|       |---ImagePage.ets                     // Node image capture page
|       |---TextPage.ets                      // Page text collection page
|       |---GesturePage.ets                   // Global gesture observation page
|       |---ChangeEventPage.ets               // Content change event page
|       |---ChangeSubPage.ets                 // Secondary page of the event page
|       |---DemoStartPage.ets                 // Automatic demo entry page
|       |---DemoStagePage.ets                 // Automatic demo stage page (rebuild output)
|   |---workers
|       |---RobustWorker.ts                  // Non-UI-thread probe for the robustness cases (thread safety)
|---resources
    |---rawfile/ndk_image_source.png          // Source image larger than the displayed size
|---ohosTest
    |---ets/test
        |---Index.test.ets                    // Tree, command and content change UI test cases
        |---Image.test.ets                    // Node image capture UI test cases
        |---Text.test.ets                     // Page text and gesture observation UI test cases
        |---Demo.test.ets                     // End-to-end auto demo and stability cases
        |---Robust.test.ets                   // Robustness cases (not attached / detached / reentrant / non-UI thread / timeout / pressure)
        |---Ability.test.ets                  // Basic cases
        |---List.test.ets                     // Suite entry
```

### Implementation highlights

* The feature core is built as an independent static library that does not link libace_napi.z.so and only exposes the C ABI of `uic_agent.h`: handles are passed as opaque pointers, callbacks are C function pointers, and result memory is returned by the caller through `UICAgent_FreeTreeResult` and friends. Tree request creation, option setters, synchronous and asynchronous collection and the result assembly (configuration echo and statistics) live in [collector.cpp](entry/src/main/cpp/uicagent/collector.cpp) and [uic_json.cpp](entry/src/main/cpp/uicagent/uic_json.cpp);
* Page text collection calls `OH_ArkUI_NativeModule_UIAgentGetPageText`; the global gesture observer calls `OH_ArkUI_NativeModule_UIInfoCollectionRegisterInteractionObserver` and forwards a copied JSON payload to the host;
* Content change events are managed in [callback_registry.cpp](entry/src/main/cpp/uicagent/callback_registry.cpp) through `OH_ArkUI_NativeModule_RegisterUIContentChangeEvent` and `OH_ArkUI_NativeModule_UnRegisterUIContentChangeEvent`; start and end events are paired per family to compute the duration of each change;
* Node images are requested with `OH_ArkUI_NativeModule_GetImagesByNodeIdAsync` and consumed item by item with `OH_ArkUI_NativeModule_ImageCollectionTakeItemByNodeId`. The adapter converts the collected PixelMap for ArkTS, while the automatic demo path creates image nodes directly with `OH_ArkUI_DrawableDescriptor_CreateFromPixelMap`;
* Command injection lives in [injector.cpp](entry/src/main/cpp/uicagent/injector.cpp) and combines `OH_ArkUI_NativeModule_UIJsonWrapperCreate` with `OH_ArkUI_NativeModule_UIEventInjectCompositeCommand`; the tree is collected before each injection to resolve the target compid to a node id. Click injection uses `OH_ArkUI_NativeModule_UIEventInjectRelaxedInteraction`;
* The context of the target UI instance is obtained from an anchor node hosted by the page's NodeContent through `OH_ArkUI_GetContextByNode`, a pure C path that never goes through N-API conversion;
* The automatic demo in [auto_demo.cpp](entry/src/main/cpp/uicagent/auto_demo.cpp) is an event driven state machine: locate (center of the collected `$rect`) → inject click → wait for the page change event → recollect and recognize the page by compid → inject setText → collect text and images → mount rebuilt nodes with `OH_ArkUI_NodeContent_AddNode`. Step timeouts are enforced by a watchdog that posts back to the UI thread with `OH_ArkUI_PostUITask`, so the demo never polls and never hangs;
* Robustness under any call order and any thread: state gating, thread affinity checks (`UICAGENT_E_WRONG_THREAD`), CAS based reentry rejection (`UICAGENT_E_BUSY`), callback reentry rejection (`UICAGENT_E_REENTRANT`), RAII resource management and a single short critical section lock discipline;
* Real-device platform behavior adaptations (OpenHarmony 7.1.0.31): the protocol version `schemaVersion` is a string (currently "26.1.0.1"); click injection uses the simulating mode; the injection context handle is freshly converted inside the adapter bridge call stack (it is bound to the call stack); agent-injected navigation emits no content change events, so the demo uses the stage page attach as the navigation-complete signal with timeout retries;
* The adapter [adapter/napi_init.cpp](entry/src/main/cpp/adapter/napi_init.cpp) is the only N-API consumer: it converts NodeContent with `OH_ArkUI_GetNodeContentFromNapiValue`, converts PixelMap with `OH_PixelmapNative_ConvertPixelmapNativeToNapi` and bridges C callbacks to ArkTS callbacks held by napi_ref.

### Permissions

None.

### Dependencies

None.

### Constraints

1. This sample runs only on standard systems and supports phones;
2. Building requires an SDK of version 26.1.0 or later that ships the public headers ui_info_collection.h, ui_json_wrapper.h and ui_event_injection.h;
3. The node image collection feature relies on `OH_ArkUI_NativeModule_GetImagesByNodeIdAsync` and related symbols provided since 26.1.0; the running device must match the SDK;
4. DevEco Studio 26.0.0.851 or later is required;
5. Tree collection and command injection must be called on the UI thread of the target UI instance (off-thread calls are safely rejected by the feature). Node image collection can be submitted from any thread and its callback runs on the UI thread of the target instance. A new capture request is rejected while the previous callback of the same UI instance has not returned;
6. The collected PixelMap is released by the receiver: the adapter destroys the native object right after converting it for ArkTS, while the automatic demo registers it in the rebuild registry that is released together with the rebuilt nodes;
7. Occlusion filtering applies to visible tree requests only: enabling it on a full tree request returns 106102 (ATTRIBUTE_OR_EVENT_NOT_SUPPORTED) and an out of range opacity threshold returns 106405 (PARAM_OUT_OF_RANGE). A lower threshold removes more nodes and costs more computation;
8. Occlusion detection requires the covered node to clip its drawing to its bounds (the sample uses clip(true)) and the covering layer to have an opaque background (a white Column in the sample);
9. The end-to-end auto demo has been verified on a real device (injected click -> page recognition -> setText -> collection -> rebuild).

### Download

To download this project alone, run:

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/UIInfoCollectionInteraction/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
