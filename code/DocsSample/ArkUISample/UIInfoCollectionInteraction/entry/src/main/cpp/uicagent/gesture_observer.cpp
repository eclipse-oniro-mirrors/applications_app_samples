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
#include "uic_json.h"

#include <cstdlib>
#include <new>

namespace uicagent {

namespace {

// 观察者注册期存活的事件接收对象：注销时释放。
struct GestureRecord {
    UICAgent_GestureCallback callback = nullptr;
    void* userData = nullptr;
};

} // namespace

// [Start interaction_observer]
// 事件回调：json为借用对象，仅在本函数执行期间有效。
static void OnInteractionEvent(const OH_ArkUI_NativeModule_UIJsonWrapper* json, void* userData)
{
    auto* record = static_cast<GestureRecord*>(userData);
    if (record == nullptr || record->callback == nullptr) {
        return;
    }
    const char* data = OH_ArkUI_NativeModule_UIJsonWrapperGetData(json);
    if (data == nullptr || OH_ArkUI_NativeModule_UIJsonWrapperGetSize(json) == 0) {
        return;
    }
    // 需要留存数据时必须拷贝：转发给宿主的副本仅宿主回调执行期间有效，
    // 宿主回调返回后立即释放，宿主留存须在回调内自行拷贝。
    char* copy = DuplicateCString(data, OH_ArkUI_NativeModule_UIJsonWrapperGetSize(json));
    EnterFeatureCallbackScope();
    record->callback(copy == nullptr ? "" : copy, record->userData);
    ExitFeatureCallbackScope();
    std::free(copy);
}

// 通过ArkUI_ContextHandle注册交互事件观察者（须在UI线程调用），
// eventMask按需组合关注的交互事件类型，此处由宿主传入。
extern "C" UICAGENT_ErrorCode UICAgent_RegisterInteractionObserver(unsigned eventMask, UICAgent_GestureCallback cb,
    void* userData)
{
    auto entered = EnterApi("RegisterInteractionObserver", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (cb == nullptr || eventMask == 0) {
        return UICAGENT_E_INVALID_ARG;
    }
    {
        std::lock_guard<std::mutex> lock(State().lock);
        if (State().gestureObserverId != 0) {
            return UICAGENT_E_BUSY; // 已有观察者在册：先注销再注册。
        }
    }
    const auto context = SnapshotContext();
    if (context == nullptr) {
        return UICAGENT_E_NOT_ATTACHED;
    }
    auto* record = new (std::nothrow) GestureRecord();
    if (record == nullptr) {
        return UICAGENT_E_API_FAIL;
    }
    record->callback = cb;
    record->userData = userData;
    uint32_t observerId = 0;
    const auto code = OH_ArkUI_NativeModule_UIInfoCollectionRegisterInteractionObserver(
        context, eventMask, &observerId, OnInteractionEvent, record);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        delete record;
        // 原始ArkUI错误码随日志下发，便于区分调用问题与设备能力问题。
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "register observer failed, arkui code: %{public}d", static_cast<int>(code));
        return UICAGENT_E_API_FAIL;
    }
    {
        std::lock_guard<std::mutex> lock(State().lock);
        State().gestureObserverId = observerId;
        State().gestureRecord = record;
    }
    return UICAGENT_OK;
}

// 注销交互事件观察者（须在UI线程调用）：注销成功后回调不再到达，
// 随后释放注册期存活的接收对象；注销失败时恢复在册状态，供再次注销。
extern "C" UICAGENT_ErrorCode UICAgent_UnregisterInteractionObserver(void)
{
    auto entered = EnterApi("UnregisterInteractionObserver", false, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    uint32_t observerId = 0;
    GestureRecord* record = nullptr;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        observerId = State().gestureObserverId;
        record = static_cast<GestureRecord*>(State().gestureRecord);
        State().gestureObserverId = 0;
        State().gestureRecord = nullptr;
    }
    if (observerId == 0) {
        return UICAGENT_OK; // 幂等。
    }
    const auto code = OH_ArkUI_NativeModule_UIInfoCollectionUnregisterInteractionObserver(observerId);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        // 原始ArkUI错误码随日志下发，便于区分调用问题与设备能力问题。
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "unregister observer failed, arkui code: %{public}d", static_cast<int>(code));
        // 注销未生效：恢复在册状态，保住record避免回调悬挂，供再次注销。
        {
            std::lock_guard<std::mutex> lock(State().lock);
            State().gestureObserverId = observerId;
            State().gestureRecord = record;
        }
        return UICAGENT_E_API_FAIL;
    }
    delete record;
    return UICAGENT_OK;
}
// [End interaction_observer]

} // namespace uicagent
