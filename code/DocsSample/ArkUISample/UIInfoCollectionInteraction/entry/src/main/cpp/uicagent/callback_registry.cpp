/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#include "uic_agent_internal.h"

// [Start ui_change_event_include]
// 本特性页面变化事件能力所需的头文件。
#include "arkui/ui_info_collection.h"
#include "arkui/ui_json_wrapper.h"
#include "hilog/log.h"
#include <cinttypes>
// [End ui_change_event_include]

#include <cstdlib>
#include <new>

namespace uicagent {

namespace {

// [Start ui_change_event_listener]
// 参与事件时长统计的事件族：页面、滚动、浮层、Swiper、Tabs；末尾枚举值表示族数量。
enum ContentChangeEventFamilyIndex : int32_t {
    CONTENT_CHANGE_FAMILY_PAGE,
    CONTENT_CHANGE_FAMILY_SCROLL,
    CONTENT_CHANGE_FAMILY_OVERLAY,
    CONTENT_CHANGE_FAMILY_SWIPER,
    CONTENT_CHANGE_FAMILY_TABS,
    CONTENT_CHANGE_FAMILY_COUNT
};

// 订阅的用户数据：订阅生效期间subscriptionId非零，
// 各事件族的起始时间戳记录待配对的开始事件，用于计算事件时长。
struct ContentChangeListener {
    uint64_t subscriptionId = 0;
    // 各事件族的起始时间戳；对应族没有待配对的开始事件时为0。
    uint64_t startTimestamps[CONTENT_CHANGE_FAMILY_COUNT] = {0};
};
// [End ui_change_event_listener]

// 订阅注册期存活的接收对象：回调与订阅状态都挂在它上面，随注销释放。
struct ChangeRecord {
    ContentChangeListener listener;
    UICAgent_ChangeCallback callback = nullptr;
    void* userData = nullptr;
};

// [Start ui_change_event_name]
// 把事件类型枚举格式化为日志可读文本。
const char* ContentChangeEventName(int32_t type)
{
    switch (type) {
        case OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_START:
            return "PAGE_CHANGE_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_END:
            return "PAGE_CHANGE_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_START:
            return "SCROLL_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_END:
            return "SCROLL_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_SHOW:
            return "OVERLAY_SHOW";
        case OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_HIDE:
            return "OVERLAY_HIDE";
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_START:
            return "SWIPER_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_END:
            return "SWIPER_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_CANCEL:
            return "SWIPER_CANCEL";
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_START:
            return "TABS_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_END:
            return "TABS_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_CANCEL:
            return "TABS_CANCEL";
        default:
            return "UNKNOWN";
    }
}
// [End ui_change_event_name]

// [Start ui_change_event_duration]
// 把事件类型映射到其统计族：0=页面，1=滚动，2=浮层，3=Swiper，4=Tabs。
// 开始与结束事件构成一个事件时长统计窗口。
int32_t ContentChangeEventFamily(int32_t type)
{
    if (type <= OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_END) {
        return CONTENT_CHANGE_FAMILY_PAGE;
    }
    if (type <= OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_END) {
        return CONTENT_CHANGE_FAMILY_SCROLL;
    }
    if (type <= OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_HIDE) {
        return CONTENT_CHANGE_FAMILY_OVERLAY;
    }
    if (type <= OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_CANCEL) {
        return CONTENT_CHANGE_FAMILY_SWIPER;
    }
    return CONTENT_CHANGE_FAMILY_TABS;
}

// 在注册的事件回调中对每个上报事件调用：开始事件开启统计窗口，同族结束事件关闭窗口。
// 结束事件关闭已开启的窗口时返回该窗口的时长（纳秒）；取消事件只关闭待配对窗口，
// 不返回时长。
uint64_t MeasureContentChangeDuration(ContentChangeListener* listener, int32_t type, uint64_t timestamp)
{
    uint64_t& startedAt = listener->startTimestamps[ContentChangeEventFamily(type)];
    switch (type) {
        case OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_START:
        case OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_START:
        case OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_SHOW:
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_START:
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_START:
            startedAt = timestamp;
            return 0;
        case OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_END:
        case OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_END:
        case OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_HIDE:
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_END:
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_END:
            if (startedAt != 0 && timestamp >= startedAt) {
                const uint64_t duration = timestamp - startedAt;
                startedAt = 0;
                return duration;
            }
            return 0;
        default:
            startedAt = 0;
            return 0;
    }
}
// [End ui_change_event_duration]

// [Start ui_change_event_callback]
// 读取事件快照，写入hilog并把复制后的记录转交应用层。事件快照、借用的上下文句柄与
// JSON封装只在本次回调内有效：不得销毁该封装，也不得缓存指针供回调返回后使用。
void OnContentChangeEvent(const OH_ArkUI_NativeModule_UIContentChangeEvent* event, void* userData)
{
    auto* record = static_cast<ChangeRecord*>(userData);
    if (record == nullptr || record->callback == nullptr) {
        return;
    }
    OH_ArkUI_NativeModule_UIContentChangeEventType type = OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_START;
    uint64_t timestamp = 0;
    ArkUI_ContextHandle context = nullptr;
    const OH_ArkUI_NativeModule_UIJsonWrapper* json = nullptr;
    if (OH_ArkUI_NativeModule_UIContentChangeEventGetType(event, &type) != ARKUI_ERROR_CODE_NO_ERROR ||
        OH_ArkUI_NativeModule_UIContentChangeEventGetTimestamp(event, &timestamp) != ARKUI_ERROR_CODE_NO_ERROR ||
        OH_ArkUI_NativeModule_UIContentChangeEventGetContext(event, &context) != ARKUI_ERROR_CODE_NO_ERROR) {
        return;
    }
    const auto jsonCode = OH_ArkUI_NativeModule_UIContentChangeEventGetContentChangeEventJson(event, &json);
    if (jsonCode != ARKUI_ERROR_CODE_NO_ERROR) {
        return;
    }
    const uint64_t duration = MeasureContentChangeDuration(&record->listener,
        static_cast<int32_t>(type), timestamp);
    // JSON文本需要在本次回调之后继续使用时，请在此处复制。
    const char* data = json == nullptr ? nullptr : OH_ArkUI_NativeModule_UIJsonWrapperGetData(json);
    const uint32_t size = json == nullptr ? 0 : OH_ArkUI_NativeModule_UIJsonWrapperGetSize(json);
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "event=%{public}s timestampNs=%{public}" PRIu64 " context=%{public}p jsonBytes=%{public}u",
        ContentChangeEventName(static_cast<int32_t>(type)), timestamp, context, size);
    // 把记录副本转交宿主注册的C回调；其中json副本仅宿主回调执行期间有效，
    // 宿主留存须在回调内自行拷贝。
    UICAgent_ChangeEvent forwarded {};
    forwarded.type = static_cast<int>(type);
    forwarded.timestamp = static_cast<long long>(timestamp);
    forwarded.durationNs = static_cast<long long>(duration);
    forwarded.json = data == nullptr ? nullptr : DuplicateCString(data, size);
    forwarded.jsonSize = size;
    EnterFeatureCallbackScope();
    record->callback(&forwarded, record->userData);
    ExitFeatureCallbackScope();
    std::free(forwarded.json);
}
// [End ui_change_event_callback]

} // namespace

// [Start ui_change_event_register]
// 把选中的事件类别组合为eventMask参数。
uint32_t CombineEventMask(const UICAgent_ChangeOptions& options)
{
    return (options.watchPage != 0 ? OH_ARKUI_NATIVEMODULE_EVENT_CATEGORY_PAGE : 0U) |
        (options.watchScroll != 0 ? OH_ARKUI_NATIVEMODULE_EVENT_CATEGORY_SCROLL : 0U) |
        (options.watchOverlay != 0 ? OH_ARKUI_NATIVEMODULE_EVENT_CATEGORY_OVERLAY : 0U);
}

// 把选中的忽略来源组合为ignoreMask参数。
uint32_t CombineIgnoreMask(const UICAgent_ChangeOptions& options)
{
    return (options.ignoreScrollBy != 0 ? OH_ARKUI_NATIVEMODULE_CONTENTCHANGE_IGNORE_SCROLLBY : 0U) |
        (options.ignoreScrollTo != 0 ? OH_ARKUI_NATIVEMODULE_CONTENTCHANGE_IGNORE_SCROLLTO : 0U) |
        (options.ignoreToast != 0 ? OH_ARKUI_NATIVEMODULE_CONTENTCHANGE_IGNORE_TOAST : 0U);
}

// 在目标UI上下文的UI线程上注册监听。eventMask必须至少包含一个类别位，
// 否则注册失败并返回UICAGENT_E_INVALID_ARG（对应ArkUI接口的ARKUI_ERROR_CODE_PARAM_INVALID）。
extern "C" UICAGENT_ErrorCode UICAgent_RegisterContentChange(const UICAgent_ChangeOptions* opts,
    UICAgent_ChangeCallback cb, void* userData)
{
    auto entered = EnterApi("RegisterContentChange", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (opts == nullptr || cb == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    const uint32_t eventMask = CombineEventMask(*opts);
    if (eventMask == 0) {
        return UICAGENT_E_INVALID_ARG;
    }
    // 重复注册：先注销旧订阅再注册新订阅；旧订阅注销失败则放弃本次注册。
    const auto unregistered = UICAgent_UnregisterContentChange();
    if (unregistered != UICAGENT_OK) {
        return unregistered;
    }
    const auto context = SnapshotContext();
    if (context == nullptr) {
        return UICAGENT_E_NOT_ATTACHED;
    }
    auto* record = new (std::nothrow) ChangeRecord();
    if (record == nullptr) {
        return UICAGENT_E_API_FAIL;
    }
    record->callback = cb;
    record->userData = userData;
    const uint32_t ignoreMask = CombineIgnoreMask(*opts);
    const auto code = OH_ArkUI_NativeModule_RegisterUIContentChangeEvent(context, opts->withStart != 0,
        eventMask, ignoreMask, record, OnContentChangeEvent, &record->listener.subscriptionId);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        delete record;
        return UICAGENT_E_API_FAIL;
    }
    {
        std::lock_guard<std::mutex> lock(State().lock);
        State().changeSubscriptionId = record->listener.subscriptionId;
        State().changeOptions = *opts;
        State().changeCallback = cb;
        State().changeUserData = userData;
        State().changeRecord = record;
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "register content change events: id=%{public}" PRIu64 " eventMask=%{public}u "
        "ignoreMask=%{public}u withStart=%{public}d", record->listener.subscriptionId, eventMask,
        ignoreMask, static_cast<int32_t>(opts->withStart != 0));
    return UICAGENT_OK;
}
// [End ui_change_event_register]

// [Start ui_change_event_unregister]
// 在目标UI上下文的UI线程上注销订阅。先复位内部订阅状态再调用注销接口，
// 避免重复注销同一订阅；注销未生效时恢复在册状态，保住record避免回调悬挂。
extern "C" UICAGENT_ErrorCode UICAgent_UnregisterContentChange(void)
{
    auto entered = EnterApi("UnregisterContentChange", false, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    uint64_t subscriptionId = 0;
    ChangeRecord* record = nullptr;
    UICAgent_ChangeCallback callback = nullptr;
    void* userData = nullptr;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        subscriptionId = State().changeSubscriptionId;
        record = static_cast<ChangeRecord*>(State().changeRecord);
        callback = State().changeCallback;
        userData = State().changeUserData;
        State().changeSubscriptionId = 0;
        State().changeCallback = nullptr;
        State().changeUserData = nullptr;
        State().changeRecord = nullptr;
    }
    if (subscriptionId == 0) {
        return UICAGENT_OK; // 幂等。
    }
    auto restore = [subscriptionId, callback, userData, record]() {
        std::lock_guard<std::mutex> lock(State().lock);
        State().changeSubscriptionId = subscriptionId;
        State().changeCallback = callback;
        State().changeUserData = userData;
        State().changeRecord = record;
    };
    const auto context = SnapshotContext();
    if (context == nullptr) {
        // 上下文已不可用：恢复在册状态，供再次注销。
        restore();
        return UICAGENT_E_NOT_ATTACHED;
    }
    ArkUI_ErrorCode result = OH_ArkUI_NativeModule_UnRegisterUIContentChangeEvent(context, subscriptionId);
    if (result != ARKUI_ERROR_CODE_NO_ERROR) {
        // 注销未生效：恢复在册状态，供再次注销。
        restore();
        return UICAGENT_E_API_FAIL;
    }
    delete record; // 注销成功：回调不再到达，释放订阅期存活的登记对象。
    return UICAGENT_OK;
}
// [End ui_change_event_unregister]

} // namespace uicagent
