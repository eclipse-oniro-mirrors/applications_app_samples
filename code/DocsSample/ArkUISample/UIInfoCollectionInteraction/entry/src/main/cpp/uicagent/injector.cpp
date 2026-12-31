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

#include <new>
#include <string>

namespace uicagent {

namespace {

// 命令 JSON 大小上限（示例策略，非平台约束）。
constexpr size_t MAX_COMMAND_BYTES = 64 * 1024;

struct CommandPending {
    UICAgent_CommandCallback callback = nullptr;
    void* userData = nullptr;
};

// [Start ui_command_completion]
// 指令注入完成回调：每个已受理请求在UI线程恰好回调一次，
// result为执行结果码，非零表示失败。
void OnCommandComplete(OH_ArkUI_NativeModule_UIEventInjection_ResultCode resultCode, void* userData)
{
    std::unique_ptr<CommandPending> pending(static_cast<CommandPending*>(userData));
    if (pending == nullptr || pending->callback == nullptr) {
        return;
    }
    EnterFeatureCallbackScope();
    pending->callback(static_cast<int>(resultCode), pending->userData);
    ExitFeatureCallbackScope();
}
// [End ui_command_completion]

} // namespace

// [Start inject_click]
// 定义完成回调，命令执行完成后回调一次，result为执行结果。
static void OnInjectionResult(OH_ArkUI_NativeModule_UIEventInjection_ResultCode result, void* userData)
{
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG, "injection result: %{public}d",
        static_cast<int>(result));
}

// 通过ArkUI_ContextHandle在指定坐标（相对窗口的物理像素）注入一次点击手势命令。
UICAGENT_ErrorCode InjectClickInternal(float x, float y)
{
    // 构造命令JSON并创建命令对象。
    const std::string json = BuildClickCommand(x, y);
    OH_ArkUI_NativeModule_UIJsonWrapper* command = nullptr;
    ArkUI_ErrorCode ret = OH_ArkUI_NativeModule_UIJsonWrapperCreate(
        json.c_str(), static_cast<uint32_t>(json.length()), &command);
    if (ret != ARKUI_ERROR_CODE_NO_ERROR || command == nullptr) {
        return UICAGENT_E_API_FAIL; // JSON不合法或内存分配失败。
    }

    // 注入命令。
    const auto context = SnapshotInjectionContext();
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "injectClick ctx=%{public}p", context);
    if (context == nullptr) {
        OH_ArkUI_NativeModule_UIJsonWrapperDestroy(command);
        return UICAGENT_E_NOT_ATTACHED;
    }
    ret = OH_ArkUI_NativeModule_UIEventInjectRelaxedInteraction(context, command, OnInjectionResult, nullptr);

    // JSON在接口返回前已被复制，返回后可立即销毁命令对象。
    OH_ArkUI_NativeModule_UIJsonWrapperDestroy(command);
    if (ret != ARKUI_ERROR_CODE_NO_ERROR) {
        return UICAGENT_E_API_FAIL; // 请求被拒绝，不会触发回调。
    }
    return UICAGENT_OK;
}
// [End inject_click]

extern "C" UICAGENT_ErrorCode UICAgent_InjectClick(float x, float y)
{
    auto entered = EnterApi("InjectClick", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    return InjectClickInternal(x, y);
}

UICAGENT_ErrorCode InjectCommandInternal(const char* compid, const char* commandJson,
    OH_ArkUI_NativeModule_UIEventInjectionCallback onComplete, void* userData)
{
    if (compid == nullptr || commandJson == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    const size_t length = std::strlen(commandJson);
    if (length == 0 || length > MAX_COMMAND_BYTES) {
        return UICAGENT_E_INVALID_ARG;
    }
    const auto context = SnapshotInjectionContext();
    if (context == nullptr) {
        return UICAGENT_E_NOT_ATTACHED;
    }
    // 注入前重新采集全量树，把目标 compid 映射为节点ID：
    // 采集到的ID只在本次结果内有效，不是长期引用。
    UICAgent_TreeOptions options {};
    std::string treeJson;
    const auto treeCode = CollectTreeInternalSync(options, treeJson);
    if (treeCode != UICAGENT_OK) {
        return treeCode;
    }
    JsonValue root;
    unsigned long long nodeId = 0;
    if (!ParseTreeEnvelope(treeJson.data(), treeJson.size(), root) ||
        !RequireNodeId(root, compid, nodeId)) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "target compid %{public}s is missing from the collected tree", compid);
        return UICAGENT_E_INVALID_ARG;
    }
    // [Start ui_command_inject_native]
    // 构造命令JSON对象并向目标节点提交复合指令：命令经UIJsonWrapper封装，
    // 由UIEventInjectCompositeCommand按节点ID下发，完成经回调通知。
    OH_ArkUI_NativeModule_UIJsonWrapper* command = nullptr;
    ArkUI_ErrorCode code = OH_ArkUI_NativeModule_UIJsonWrapperCreate(commandJson,
        static_cast<uint32_t>(length), &command);
    if (code != ARKUI_ERROR_CODE_NO_ERROR || command == nullptr) {
        return UICAGENT_E_API_FAIL;
    }
    code = OH_ArkUI_NativeModule_UIEventInjectCompositeCommand(context, static_cast<uint32_t>(nodeId),
        command, onComplete, userData);
    // JSON在接口返回前已被复制，返回后可立即销毁命令对象。
    OH_ArkUI_NativeModule_UIJsonWrapperDestroy(command);
    return code == ARKUI_ERROR_CODE_NO_ERROR ? UICAGENT_OK : UICAGENT_E_API_FAIL;
    // [End ui_command_inject_native]
}

extern "C" UICAGENT_ErrorCode UICAgent_InjectCommand(const char* compid, const char* commandJson,
    UICAgent_CommandCallback cb, void* userData)
{
    auto entered = EnterApi("InjectCommand", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (cb == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    auto* pending = new (std::nothrow) CommandPending();
    if (pending == nullptr) {
        return UICAGENT_E_API_FAIL;
    }
    pending->callback = cb;
    pending->userData = userData;
    const auto code = InjectCommandInternal(compid, commandJson, OnCommandComplete, pending);
    if (code != UICAGENT_OK) {
        delete pending;
    }
    return code;
}

extern "C" UICAGENT_ErrorCode UICAgent_InjectSetText(const char* compid, const char* text,
    UICAgent_CommandCallback cb, void* userData)
{
    auto entered = EnterApi("InjectSetText", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (compid == nullptr || text == nullptr || cb == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    const std::string json = BuildSetTextCommand(text);
    return UICAgent_InjectCommand(compid, json.c_str(), cb, userData);
}

} // namespace uicagent
