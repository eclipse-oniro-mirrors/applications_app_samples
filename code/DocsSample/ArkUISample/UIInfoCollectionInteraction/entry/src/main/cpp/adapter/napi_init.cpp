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

/*
 * 宿主NAPI适配层（不属于特性）：全工程唯一允许使用N-API的位置。
 * 职责仅有两类——ArkTS对象与C句柄的转换（NodeContent→句柄、
 * PixelMap→ArkTS对象），以及特性C回调到ArkTS回调的桥接。
 */

#include "napi/native_api.h"

#include "uic_agent.h"

#include "arkui/native_node_napi.h"
#include "arkui/ui_info_collection.h"
#include "hilog/log.h"
#include "multimedia/image_framework/image/pixelmap_native.h"

#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <new>
#include <string>
#include <vector>

namespace {

constexpr int32_t BRIDGE_ERROR = -1;
// 演示DemoStep契约常量：步骤总数与进度阶段码（0=开始/1=完成/2=失败）。
constexpr int DEMO_STEP_COUNT = 8;
constexpr int DEMO_PHASE_DONE = 1;
constexpr int DEMO_PHASE_FAIL = 2;
// 桥接函数第3实参下标：注入类入口末参（命令JSON/文本/y坐标）与演示入口的进度回调。
constexpr size_t NAPI_THIRD_ARG_INDEX = 2;
constexpr uint32_t NAPI_REFERENCE_INITIAL_COUNT = 1;
constexpr size_t MAX_NODE_ID_COUNT = 20;
// 适配层日志标识：与特性层SAMPLE_LOG_DOMAIN/SAMPLE_LOG_TAG取值一致，此处独立声明
// 以保持适配层不依赖特性内部头文件。
constexpr unsigned int BRIDGE_LOG_DOMAIN = 0xF811;
constexpr char BRIDGE_LOG_TAG[] = "[Sample_UIInfoCollectionInteraction]";

// ---------------------------------------------------------------------------
// 参数读取与对象属性写入
// ---------------------------------------------------------------------------

template <size_t N>
bool Arguments(napi_env env, napi_callback_info info, napi_value (&args)[N])
{
    size_t argc = N;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != N) {
        napi_throw_type_error(env, nullptr, "Expected the documented bridge arguments");
        return false;
    }
    return true;
}

bool ReadBool(napi_env env, napi_value options, const char* name, bool& value)
{
    napi_value item = nullptr;
    napi_valuetype type = napi_undefined;
    if (napi_get_named_property(env, options, name, &item) != napi_ok ||
        napi_typeof(env, item, &type) != napi_ok || type != napi_boolean ||
        napi_get_value_bool(env, item, &value) != napi_ok) {
        napi_throw_type_error(env, nullptr, "Expected a boolean collection option");
        return false;
    }
    return true;
}

bool ReadNumber(napi_env env, napi_value value, double& number)
{
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_number ||
        napi_get_value_double(env, value, &number) != napi_ok) {
        napi_throw_type_error(env, nullptr, "Expected a number argument");
        return false;
    }
    return true;
}

bool ReadString(napi_env env, napi_value value, std::string& out)
{
    size_t length = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok || length == 0) {
        napi_throw_type_error(env, nullptr, "Expected a non-empty string argument");
        return false;
    }
    std::vector<char> buffer(length + 1);
    size_t copied = 0;
    if (napi_get_value_string_utf8(env, value, buffer.data(), buffer.size(), &copied) != napi_ok) {
        napi_throw_error(env, nullptr, "Cannot read the string argument content");
        return false;
    }
    out.assign(buffer.data(), copied);
    return true;
}

bool NumberProperty(napi_env env, napi_value object, const char* name, int32_t value)
{
    napi_value item = nullptr;
    if (napi_create_int32(env, value, &item) != napi_ok) {
        return false;
    }
    return napi_set_named_property(env, object, name, item) == napi_ok;
}

bool DoubleProperty(napi_env env, napi_value object, const char* name, double value)
{
    napi_value item = nullptr;
    if (napi_create_double(env, value, &item) != napi_ok) {
        return false;
    }
    return napi_set_named_property(env, object, name, item) == napi_ok;
}

bool StringProperty(napi_env env, napi_value object, const char* name, const std::string& value)
{
    napi_value item = nullptr;
    if (napi_create_string_utf8(env, value.c_str(), value.size(), &item) != napi_ok) {
        return false;
    }
    return napi_set_named_property(env, object, name, item) == napi_ok;
}

void ThrowAgentError(napi_env env, const char* what, UICAGENT_ErrorCode code)
{
    const std::string message = std::string(what) + " failed: " + std::to_string(code);
    napi_throw_error(env, nullptr, message.c_str());
}

// ---------------------------------------------------------------------------
// Promise 挂起表：异步采集/注入的完成回调经 token 找回 deferred。
// ---------------------------------------------------------------------------

struct PendingJob {
    napi_env env = nullptr;
    napi_deferred deferred = nullptr;
};

std::mutex g_pendingMutex;
std::map<uintptr_t, std::shared_ptr<PendingJob>> g_pendingJobs;
uintptr_t g_nextPendingToken = 0;

uintptr_t AddPending(napi_env env, napi_value& promise)
{
    napi_deferred deferred = nullptr;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) {
        return 0;
    }
    auto job = std::make_shared<PendingJob>();
    job->env = env;
    job->deferred = deferred;
    std::lock_guard<std::mutex> lock(g_pendingMutex);
    const uintptr_t token = ++g_nextPendingToken;
    g_pendingJobs.emplace(token, std::move(job));
    return token;
}

std::shared_ptr<PendingJob> TakePending(uintptr_t token)
{
    std::lock_guard<std::mutex> lock(g_pendingMutex);
    auto found = g_pendingJobs.find(token);
    if (found == g_pendingJobs.end()) {
        return nullptr;
    }
    auto job = found->second;
    g_pendingJobs.erase(found);
    return job;
}

void RejectPending(std::shared_ptr<PendingJob>& job, const char* what, int32_t code)
{
    const std::string message = std::string(what) + " failed: " + std::to_string(code);
    napi_value error = nullptr;
    if (napi_create_string_utf8(job->env, message.c_str(), message.size(), &error) == napi_ok) {
        napi_reject_deferred(job->env, job->deferred, error);
    }
}

// ---------------------------------------------------------------------------
// 采集选项读取
// ---------------------------------------------------------------------------

bool ReadTreeOptions(napi_env env, napi_value options, UICAgent_TreeOptions& treeOptions)
{
    bool visible = false;
    bool layout = false;
    bool occluded = false;
    double threshold = 1.0;
    bool interaction = false;
    bool accessibility = false;
    bool visual = false;
    bool functional = false;
    if (!ReadBool(env, options, "visibleOnly", visible) ||
        !ReadBool(env, options, "filterLayout", layout) ||
        !ReadBool(env, options, "filterOccluded", occluded) ||
        !ReadBool(env, options, "interaction", interaction) ||
        !ReadBool(env, options, "accessibility", accessibility) ||
        !ReadBool(env, options, "visual", visual) ||
        !ReadBool(env, options, "functional", functional)) {
        return false;
    }
    napi_value item = nullptr;
    napi_valuetype type = napi_undefined;
    if (napi_get_named_property(env, options, "occlusionThreshold", &item) == napi_ok &&
        napi_typeof(env, item, &type) == napi_ok && type == napi_number) {
        (void)napi_get_value_double(env, item, &threshold);
    }
    treeOptions.visibleOnly = visible ? 1 : 0;
    treeOptions.filterLayout = layout ? 1 : 0;
    treeOptions.filterOccluded = occluded ? 1 : 0;
    treeOptions.occlusionThreshold = static_cast<float>(threshold);
    treeOptions.interaction = interaction ? 1 : 0;
    treeOptions.accessibility = accessibility ? 1 : 0;
    treeOptions.visual = visual ? 1 : 0;
    treeOptions.functional = functional ? 1 : 0;
    return true;
}

// ---------------------------------------------------------------------------
// 结果对象组装
// ---------------------------------------------------------------------------

bool BuildTreeConfigObject(napi_env env, napi_value config, const UICAgent_TreeConfig& value)
{
    return NumberProperty(env, config, "treeMode", static_cast<int32_t>(value.treeMode)) &&
        NumberProperty(env, config, "filterLayout", static_cast<int32_t>(value.filterLayout)) &&
        NumberProperty(env, config, "filterOccluded", static_cast<int32_t>(value.filterOccluded)) &&
        DoubleProperty(env, config, "occlusionThreshold", value.occlusionThreshold) &&
        NumberProperty(env, config, "interaction", static_cast<int32_t>(value.interaction)) &&
        NumberProperty(env, config, "accessibility", static_cast<int32_t>(value.accessibility)) &&
        NumberProperty(env, config, "visual", static_cast<int32_t>(value.visual)) &&
        NumberProperty(env, config, "functional", static_cast<int32_t>(value.functional));
}

bool BuildTreeStatsObject(napi_env env, napi_value stats, const UICAgent_TreeStats& value)
{
    return NumberProperty(env, stats, "totalNodes", static_cast<int32_t>(value.totalNodes)) &&
        NumberProperty(env, stats, "withInteraction", static_cast<int32_t>(value.withInteraction)) &&
        NumberProperty(env, stats, "withAccessibility", static_cast<int32_t>(value.withAccessibility)) &&
        NumberProperty(env, stats, "withVisual", static_cast<int32_t>(value.withVisual)) &&
        NumberProperty(env, stats, "withFunctional", static_cast<int32_t>(value.withFunctional));
}

napi_value BuildTreeResult(napi_env env, const UICAgent_TreeResult* result)
{
    napi_value config = nullptr;
    napi_value stats = nullptr;
    napi_value object = nullptr;
    if (napi_create_object(env, &config) != napi_ok || napi_create_object(env, &stats) != napi_ok ||
        napi_create_object(env, &object) != napi_ok) {
        return nullptr;
    }
    if (!BuildTreeConfigObject(env, config, result->config) ||
        !BuildTreeStatsObject(env, stats, result->stats) ||
        !StringProperty(env, object, "json", result->json == nullptr ? "" : result->json) ||
        napi_set_named_property(env, object, "config", config) != napi_ok ||
        napi_set_named_property(env, object, "stats", stats) != napi_ok) {
        return nullptr;
    }
    return object;
}

const char* ChangeEventName(int32_t type)
{
    switch (type) {
        case OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_START: return "PAGE_CHANGE_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_END: return "PAGE_CHANGE_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_START: return "SCROLL_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_SCROLL_END: return "SCROLL_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_SHOW: return "OVERLAY_SHOW";
        case OH_ARKUI_NATIVEMODULE_EVENT_OVERLAY_HIDE: return "OVERLAY_HIDE";
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_START: return "SWIPER_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_END: return "SWIPER_END";
        case OH_ARKUI_NATIVEMODULE_EVENT_SWIPER_CANCEL: return "SWIPER_CANCEL";
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_START: return "TABS_START";
        case OH_ARKUI_NATIVEMODULE_EVENT_TABS_END: return "TABS_END";
        default: return "UNKNOWN";
    }
}

// ---------------------------------------------------------------------------
// 持久回调桥：事件/进度类回调在注册期内存活，注销时释放。
// ---------------------------------------------------------------------------

struct CallbackRecord {
    napi_env env = nullptr;
    napi_ref callback = nullptr;
};

CallbackRecord* g_changeRecord = nullptr;
CallbackRecord* g_gestureRecord = nullptr;
CallbackRecord* g_demoRecord = nullptr;

CallbackRecord* CreateCallbackRecord(napi_env env, napi_value callback)
{
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, callback, &type) != napi_ok || type != napi_function) {
        napi_throw_type_error(env, nullptr, "Expected a callback function");
        return nullptr;
    }
    auto* record = new (std::nothrow) CallbackRecord();
    if (record == nullptr) {
        return nullptr;
    }
    if (napi_create_reference(env, callback, NAPI_REFERENCE_INITIAL_COUNT, &record->callback) != napi_ok) {
        delete record;
        return nullptr;
    }
    record->env = env;
    return record;
}

void ReleaseCallbackRecord(CallbackRecord*& record)
{
    if (record == nullptr) {
        return;
    }
    napi_delete_reference(record->env, record->callback);
    delete record;
    record = nullptr;
}

// 提取并清除挂起的JS异常：Error对象优先读message属性，其余强制转字符串；
// 文本随日志下发。不清除会使后续所有回调静默失效。
void LogPendingException(napi_env env, const char* what)
{
    napi_value exception = nullptr;
    if (napi_get_and_clear_last_exception(env, &exception) != napi_ok || exception == nullptr) {
        return;
    }
    char message[256] = {0};
    size_t copied = 0;
    napi_value text = nullptr;
    napi_valuetype type = napi_undefined;
    if (napi_get_named_property(env, exception, "message", &text) != napi_ok ||
        napi_typeof(env, text, &type) != napi_ok || type != napi_string) {
        text = napi_coerce_to_string(env, exception, &text) == napi_ok ? text : nullptr;
    }
    if (text != nullptr) {
        (void)napi_get_value_string_utf8(env, text, message, sizeof(message), &copied);
    }
    OH_LOG_Print(LOG_APP, LOG_ERROR, BRIDGE_LOG_DOMAIN, BRIDGE_LOG_TAG,
        "%{public}s raised a js exception: %{public}s", what, message);
}

// 桥接出的 ArkTS 回调统一经此调用：单个参数、忽略返回值。
// 调用失败或回调抛出异常时取出并清除挂起异常（统一兜底，防一次异常
// 使后续回调永久静默失效），异常文本记入日志。
bool InvokeJsCallback(CallbackRecord* record, napi_value argument)
{
    if (record == nullptr) {
        return false;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(record->env, &scope) != napi_ok) {
        return false;
    }
    napi_value callback = nullptr;
    napi_value global = nullptr;
    napi_value ignored = nullptr;
    bool invoked = napi_get_reference_value(record->env, record->callback, &callback) == napi_ok &&
        napi_get_global(record->env, &global) == napi_ok &&
        napi_call_function(record->env, global, callback, 1, &argument, &ignored) == napi_ok;
    bool pending = false;
    (void)napi_is_exception_pending(record->env, &pending);
    if (!invoked || pending) {
        LogPendingException(record->env, "js callback invoke");
    }
    napi_close_handle_scope(record->env, scope);
    return invoked;
}

// ---------------------------------------------------------------------------
// 特性 C 回调 → ArkTS
// ---------------------------------------------------------------------------

void OnTreeForwarded(const UICAgent_TreeResult* result, void* userData)
{
    auto job = TakePending(reinterpret_cast<uintptr_t>(userData));
    if (job == nullptr) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(job->env, &scope) != napi_ok) {
        return;
    }
    if (result == nullptr || result->json == nullptr) {
        RejectPending(job, "tree collection", BRIDGE_ERROR);
    } else {
        napi_value value = BuildTreeResult(job->env, result);
        if (value != nullptr) {
            napi_resolve_deferred(job->env, job->deferred, value);
        } else {
            RejectPending(job, "tree result bridge", BRIDGE_ERROR);
        }
    }
    napi_close_handle_scope(job->env, scope);
}

void OnCommandForwarded(int result, void* userData)
{
    auto job = TakePending(reinterpret_cast<uintptr_t>(userData));
    if (job == nullptr) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(job->env, &scope) != napi_ok) {
        return;
    }
    napi_value object = nullptr;
    if (napi_create_object(job->env, &object) == napi_ok &&
        NumberProperty(job->env, object, "result", result)) {
        napi_resolve_deferred(job->env, job->deferred, object);
    } else {
        RejectPending(job, "command bridge", BRIDGE_ERROR);
    }
    napi_close_handle_scope(job->env, scope);
}

// 图片结果：pixelmap 在此处转换为 ArkTS 对象（适配层专属职责），
// 转换后置空避免特性统一释放，随后归还结果结构。
// 转换单个图片结果项为ArkTS对象；pixelmap在此转换为ArkTS对象（适配层专属职责），
// 转换后置空避免特性统一释放。
bool BuildImageItemElement(napi_env env, UICAgent_ImageItem& item, napi_value& element)
{
    if (napi_create_object(env, &element) != napi_ok ||
        !NumberProperty(env, element, "nodeId", static_cast<int32_t>(item.nodeId)) ||
        !NumberProperty(env, element, "takeError", item.takeError) ||
        !NumberProperty(env, element, "itemError", item.itemError)) {
        return false;
    }
    if (item.pixelmap == nullptr) {
        return true;
    }
    napi_value image = nullptr;
    OH_PixelmapNative* pixelmap = static_cast<OH_PixelmapNative*>(item.pixelmap);
    const bool converted = OH_PixelmapNative_ConvertPixelmapNativeToNapi(env, pixelmap, &image) ==
        IMAGE_SUCCESS && napi_set_named_property(env, element, "pixelMap", image) == napi_ok &&
        NumberProperty(env, element, "width", static_cast<int32_t>(item.width)) &&
        NumberProperty(env, element, "height", static_cast<int32_t>(item.height));
    if (converted) {
        // 所有权已转移给ArkTS：置空，交由ArkTS释放。
        item.pixelmap = nullptr;
    }
    return converted;
}

void OnImagesForwarded(UICAgent_ImageResult* result, void* userData)
{
    auto job = TakePending(reinterpret_cast<uintptr_t>(userData));
    if (job == nullptr) {
        if (result != nullptr) {
            UICAgent_FreeImageResult(result);
        }
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(job->env, &scope) != napi_ok) {
        UICAgent_FreeImageResult(result);
        return;
    }
    napi_value object = nullptr;
    napi_value items = nullptr;
    bool built = napi_create_object(job->env, &object) == napi_ok &&
        napi_create_array(job->env, &items) == napi_ok;
    if (built) {
        for (unsigned index = 0; index < result->count && built; ++index) {
            napi_value element = nullptr;
            built = BuildImageItemElement(job->env, result->items[index], element);
            if (built) {
                napi_set_element(job->env, items, index, element);
            }
        }
        built = built && NumberProperty(job->env, object, "submitError", result->submitError) &&
            NumberProperty(job->env, object, "overallError", result->overallError) &&
            napi_set_named_property(job->env, object, "items", items) == napi_ok;
    }
    if (built) {
        napi_resolve_deferred(job->env, job->deferred, object);
    } else {
        RejectPending(job, "image result bridge", BRIDGE_ERROR);
    }
    UICAgent_FreeImageResult(result);
    napi_close_handle_scope(job->env, scope);
}

void OnChangeForwarded(const UICAgent_ChangeEvent* event, void* userData)
{
    auto* record = static_cast<CallbackRecord*>(userData);
    if (record == nullptr || event == nullptr) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(record->env, &scope) != napi_ok) {
        return;
    }
    napi_value object = nullptr;
    if (napi_create_object(record->env, &object) == napi_ok &&
        NumberProperty(record->env, object, "type", event->type) &&
        StringProperty(record->env, object, "typeName", ChangeEventName(event->type)) &&
        DoubleProperty(record->env, object, "durationNs", static_cast<double>(event->durationNs)) &&
        StringProperty(record->env, object, "json", event->json == nullptr ? "" : event->json) &&
        NumberProperty(record->env, object, "jsonSize", static_cast<int32_t>(event->jsonSize))) {
        // 调用失败/回调异常由InvokeJsCallback统一记录并清除挂起异常。
        (void)InvokeJsCallback(record, object);
    } else {
        OH_LOG_Print(LOG_APP, LOG_ERROR, BRIDGE_LOG_DOMAIN, BRIDGE_LOG_TAG,
            "change event bridge skipped: type=%{public}d", event->type);
    }
    napi_close_handle_scope(record->env, scope);
}

void OnGestureForwarded(const char* json, void* userData)
{
    auto* record = static_cast<CallbackRecord*>(userData);
    if (record == nullptr) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(record->env, &scope) != napi_ok) {
        return;
    }
    napi_value value = nullptr;
    if (napi_create_string_utf8(record->env, json, std::strlen(json), &value) == napi_ok) {
        (void)InvokeJsCallback(record, value);
    }
    napi_close_handle_scope(record->env, scope);
}

void OnDemoStepForwarded(const UICAgent_DemoStep* step, void* userData)
{
    auto* record = static_cast<CallbackRecord*>(userData);
    if (record == nullptr || step == nullptr) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(record->env, &scope) != napi_ok) {
        return;
    }
    napi_value object = nullptr;
    if (napi_create_object(record->env, &object) == napi_ok &&
        NumberProperty(record->env, object, "step", step->step) &&
        NumberProperty(record->env, object, "phase", step->phase) &&
        NumberProperty(record->env, object, "result", step->result) &&
        StringProperty(record->env, object, "detail", step->detail)) {
        (void)InvokeJsCallback(record, object);
    }
    napi_close_handle_scope(record->env, scope);
    // 演示到达终态（末步完成或任一步失败）后释放进度回调记录；
    // 与特性侧DemoStep契约对应（phase: 0=开始/1=完成/2=失败，步数1~8）。
    const bool terminal = step->phase == DEMO_PHASE_FAIL ||
        (step->step == DEMO_STEP_COUNT && step->phase == DEMO_PHASE_DONE);
    if (terminal && g_demoRecord == record) {
        ReleaseCallbackRecord(g_demoRecord);
    }
}

// ---------------------------------------------------------------------------
// 导出的桥接函数
// ---------------------------------------------------------------------------

// 持久持有的页面 UIContext 引用（对象引用，非回调）。
struct ContextRef {
    napi_env env = nullptr;
    napi_ref ref = nullptr;
};

ContextRef* g_contextRef = nullptr;

void ReleaseContextRef()
{
    if (g_contextRef == nullptr) {
        return;
    }
    napi_delete_reference(g_contextRef->env, g_contextRef->ref);
    delete g_contextRef;
    g_contextRef = nullptr;
}

// 注入上下文提供者：注入提交前经持有的 UIContext 引用新鲜转换窗口级句柄。
// 注入管线要求调用时刻活跃的上下文，缓存句柄对注入不生效。
void* ProvideInjectContext(void* userData)
{
    auto* record = static_cast<ContextRef*>(userData);
    if (record == nullptr || record->env == nullptr || record->ref == nullptr) {
        return nullptr;
    }
    napi_env env = record->env;
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(env, &scope) != napi_ok) {
        return nullptr;
    }
    void* context = nullptr;
    napi_value uiContext = nullptr;
    if (napi_get_reference_value(env, record->ref, &uiContext) == napi_ok && uiContext != nullptr) {
        ArkUI_ContextHandle handle = nullptr;
        if (OH_ArkUI_GetContextFromNapiValue(env, uiContext, &handle) == ARKUI_ERROR_CODE_NO_ERROR) {
            context = handle;
        }
    }
    napi_close_handle_scope(env, scope);
    return context;
}

// 注入调用栈内新鲜转换 UIContext 并设置给特性（经napi_ref缓存对象转换的
// 句柄对注入无效；必须用本次调用传入的对象直接转换）。
bool SetInjectContextFromArg(napi_env env, napi_value arg)
{
    ArkUI_ContextHandle handle = nullptr;
    if (OH_ArkUI_GetContextFromNapiValue(env, arg, &handle) != ARKUI_ERROR_CODE_NO_ERROR ||
        handle == nullptr) {
        napi_throw_type_error(env, nullptr, "Expected the page UIContext");
        return false;
    }
    return UICAgent_SetInjectContext(handle) == UICAGENT_OK;
}

napi_value Attach(napi_env env, napi_callback_info info)
{
    napi_value args[2];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    // 全工程唯一的对象转换点：NodeContent → NodeContent句柄。
    ArkUI_NodeContentHandle content = nullptr;
    if (OH_ArkUI_GetNodeContentFromNapiValue(env, args[0], &content) != ARKUI_ERROR_CODE_NO_ERROR ||
        content == nullptr) {
        napi_throw_type_error(env, nullptr, "Cannot obtain the NodeContent of this page");
        return nullptr;
    }
    // UIContext 以 napi_ref 持久持有，注册为注入上下文提供者（每次注入新鲜转换）。
    napi_valuetype contextType = napi_undefined;
    if (napi_typeof(env, args[1], &contextType) != napi_ok || contextType != napi_object) {
        napi_throw_type_error(env, nullptr, "Expected the page UIContext");
        return nullptr;
    }
    ReleaseContextRef();
    g_contextRef = new (std::nothrow) ContextRef();
    if (g_contextRef == nullptr ||
        napi_create_reference(env, args[1], NAPI_REFERENCE_INITIAL_COUNT, &g_contextRef->ref) != napi_ok) {
        delete g_contextRef;
        g_contextRef = nullptr;
        napi_throw_error(env, nullptr, "Cannot keep the page UIContext");
        return nullptr;
    }
    g_contextRef->env = env;
    (void)UICAgent_SetContextProvider(ProvideInjectContext, g_contextRef);
    napi_value result = nullptr;
    napi_create_int32(env, UICAgent_Attach(content), &result);
    return result;
}

napi_value Detach(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    napi_create_int32(env, UICAgent_Detach(), &result);
    return result;
}

napi_value CollectTreeSync(napi_env env, napi_callback_info info)
{
    napi_value args[1];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    UICAgent_TreeOptions options {};
    if (!ReadTreeOptions(env, args[0], options)) {
        return nullptr;
    }
    UICAgent_TreeResult* treeResult = nullptr;
    const auto code = UICAgent_CollectTreeSync(&options, &treeResult);
    if (code != UICAGENT_OK || treeResult == nullptr) {
        ThrowAgentError(env, "collectTreeSync", code);
        return nullptr;
    }
    napi_value value = BuildTreeResult(env, treeResult);
    UICAgent_FreeTreeResult(treeResult);
    if (value == nullptr) {
        napi_throw_error(env, nullptr, "Cannot build the tree result object");
        return nullptr;
    }
    return value;
}

napi_value CollectTree(napi_env env, napi_callback_info info)
{
    napi_value args[1];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    UICAgent_TreeOptions options {};
    if (!ReadTreeOptions(env, args[0], options)) {
        return nullptr;
    }
    napi_value promise = nullptr;
    const uintptr_t token = AddPending(env, promise);
    if (token == 0) {
        napi_throw_error(env, nullptr, "Cannot create the tree collection promise");
        return nullptr;
    }
    const auto code = UICAgent_CollectTree(&options, OnTreeForwarded,
        reinterpret_cast<void*>(token));
    if (code != UICAGENT_OK) {
        auto job = TakePending(token);
        if (job != nullptr) {
            RejectPending(job, "tree collection submission", code);
        }
    }
    return promise;
}

napi_value CollectPageText(napi_env env, napi_callback_info info)
{
    (void)info;
    char* json = nullptr;
    const auto code = UICAgent_CollectPageText(&json);
    if (code != UICAGENT_OK || json == nullptr) {
        ThrowAgentError(env, "collectPageText", code);
        return nullptr;
    }
    napi_value result = nullptr;
    const bool created = napi_create_string_utf8(env, json, std::strlen(json), &result) == napi_ok;
    UICAgent_FreePageText(json);
    if (!created) {
        napi_throw_error(env, nullptr, "Cannot copy the collected page text");
        return nullptr;
    }
    return result;
}

napi_value InjectClick(napi_env env, napi_callback_info info)
{
    napi_value args[3];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    if (!SetInjectContextFromArg(env, args[0])) {
        return nullptr;
    }
    double x = 0;
    double y = 0;
    if (!ReadNumber(env, args[1], x) || !ReadNumber(env, args[NAPI_THIRD_ARG_INDEX], y)) {
        return nullptr;
    }
    napi_value result = nullptr;
    napi_create_int32(env, UICAgent_InjectClick(static_cast<float>(x), static_cast<float>(y)), &result);
    return result;
}

napi_value InjectCommand(napi_env env, napi_callback_info info)
{
    napi_value args[3];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    if (!SetInjectContextFromArg(env, args[0])) {
        return nullptr;
    }
    std::string compid;
    std::string command;
    if (!ReadString(env, args[1], compid) || !ReadString(env, args[NAPI_THIRD_ARG_INDEX], command)) {
        return nullptr;
    }
    napi_value promise = nullptr;
    const uintptr_t token = AddPending(env, promise);
    if (token == 0) {
        napi_throw_error(env, nullptr, "Cannot create the command promise");
        return nullptr;
    }
    const auto code = UICAgent_InjectCommand(compid.c_str(), command.c_str(), OnCommandForwarded,
        reinterpret_cast<void*>(token));
    if (code != UICAGENT_OK) {
        auto job = TakePending(token);
        if (job != nullptr) {
            RejectPending(job, "command submission", code);
        }
    }
    return promise;
}

napi_value InjectSetText(napi_env env, napi_callback_info info)
{
    napi_value args[3];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    if (!SetInjectContextFromArg(env, args[0])) {
        return nullptr;
    }
    std::string compid;
    std::string text;
    if (!ReadString(env, args[1], compid) || !ReadString(env, args[NAPI_THIRD_ARG_INDEX], text)) {
        return nullptr;
    }
    napi_value promise = nullptr;
    const uintptr_t token = AddPending(env, promise);
    if (token == 0) {
        napi_throw_error(env, nullptr, "Cannot create the setText promise");
        return nullptr;
    }
    const auto code = UICAgent_InjectSetText(compid.c_str(), text.c_str(), OnCommandForwarded,
        reinterpret_cast<void*>(token));
    if (code != UICAGENT_OK) {
        auto job = TakePending(token);
        if (job != nullptr) {
            RejectPending(job, "setText submission", code);
        }
    }
    return promise;
}

napi_value CollectImages(napi_env env, napi_callback_info info)
{
    napi_value args[1];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    bool isArray = false;
    uint32_t length = 0;
    if (napi_is_array(env, args[0], &isArray) != napi_ok || !isArray ||
        napi_get_array_length(env, args[0], &length) != napi_ok || length == 0 ||
        length > MAX_NODE_ID_COUNT) {
        napi_throw_range_error(env, nullptr, "Request 1 to 20 unique node ids");
        return nullptr;
    }
    std::vector<unsigned long long> nodeIds;
    nodeIds.reserve(length);
    for (uint32_t index = 0; index < length; ++index) {
        napi_value element = nullptr;
        napi_valuetype type = napi_undefined;
        double nodeId = 0;
        if (napi_get_element(env, args[0], index, &element) != napi_ok ||
            napi_typeof(env, element, &type) != napi_ok || type != napi_number ||
            napi_get_value_double(env, element, &nodeId) != napi_ok) {
            napi_throw_type_error(env, nullptr, "Expected numeric node ids");
            return nullptr;
        }
        nodeIds.push_back(static_cast<unsigned long long>(nodeId));
    }
    napi_value promise = nullptr;
    const uintptr_t token = AddPending(env, promise);
    if (token == 0) {
        napi_throw_error(env, nullptr, "Cannot create the image collection promise");
        return nullptr;
    }
    const auto code = UICAgent_CollectImages(nodeIds.data(), static_cast<unsigned>(nodeIds.size()),
        OnImagesForwarded, reinterpret_cast<void*>(token));
    if (code != UICAGENT_OK) {
        auto job = TakePending(token);
        if (job != nullptr) {
            napi_value rejected = nullptr;
            napi_value items = nullptr;
            if (napi_create_object(env, &rejected) == napi_ok && napi_create_array(env, &items) == napi_ok) {
                NumberProperty(env, rejected, "submitError", code);
                NumberProperty(env, rejected, "overallError", code);
                napi_set_named_property(env, rejected, "items", items);
                napi_resolve_deferred(env, job->deferred, rejected);
            }
        }
    }
    return promise;
}

napi_value Rebuild(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    napi_create_int32(env, UICAgent_Rebuild(nullptr), &result);
    return result;
}

// 读取内容变化订阅的全部布尔选项并填充特性选项结构。
bool ReadChangeOptions(napi_env env, napi_value value, UICAgent_ChangeOptions& options)
{
    bool withStart = false;
    bool watchPage = false;
    bool watchScroll = false;
    bool watchOverlay = false;
    bool ignoreScrollBy = false;
    bool ignoreScrollTo = false;
    bool ignoreToast = false;
    if (!ReadBool(env, value, "withStart", withStart) ||
        !ReadBool(env, value, "watchPage", watchPage) ||
        !ReadBool(env, value, "watchScroll", watchScroll) ||
        !ReadBool(env, value, "watchOverlay", watchOverlay) ||
        !ReadBool(env, value, "ignoreScrollBy", ignoreScrollBy) ||
        !ReadBool(env, value, "ignoreScrollTo", ignoreScrollTo) ||
        !ReadBool(env, value, "ignoreToast", ignoreToast)) {
        return false;
    }
    options.withStart = withStart ? 1 : 0;
    options.watchPage = watchPage ? 1 : 0;
    options.watchScroll = watchScroll ? 1 : 0;
    options.watchOverlay = watchOverlay ? 1 : 0;
    options.ignoreScrollBy = ignoreScrollBy ? 1 : 0;
    options.ignoreScrollTo = ignoreScrollTo ? 1 : 0;
    options.ignoreToast = ignoreToast ? 1 : 0;
    return true;
}

napi_value RegisterContentChange(napi_env env, napi_callback_info info)
{
    napi_value args[2];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    UICAgent_ChangeOptions options {};
    if (!ReadChangeOptions(env, args[0], options)) {
        return nullptr;
    }
    // 重复注册：注册成功后才释放旧回调记录——C层在旧订阅注销失败时会恢复旧
    // 订阅的native登记（回调仍可能到达旧记录），提前释放会使转发悬垂。
    CallbackRecord* previousRecord = g_changeRecord;
    g_changeRecord = CreateCallbackRecord(env, args[1]);
    if (g_changeRecord == nullptr) {
        g_changeRecord = previousRecord;
        return nullptr;
    }
    const auto code = UICAgent_RegisterContentChange(&options, OnChangeForwarded, g_changeRecord);
    if (code == UICAGENT_OK) {
        ReleaseCallbackRecord(previousRecord);
    } else {
        // 注册未受理：释放新记录并恢复旧指针，旧订阅（若在册）继续有效。
        ReleaseCallbackRecord(g_changeRecord);
        g_changeRecord = previousRecord;
    }
    napi_value result = nullptr;
    if (napi_create_object(env, &result) == napi_ok) {
        const int32_t eventMask = static_cast<int32_t>(
            (options.watchPage != 0 ? 1 : 0) | (options.watchScroll != 0 ? 2 : 0) |
            (options.watchOverlay != 0 ? 4 : 0));
        const int32_t ignoreMask = static_cast<int32_t>(
            (options.ignoreScrollBy != 0 ? 1 : 0) | (options.ignoreScrollTo != 0 ? 2 : 0) |
            (options.ignoreToast != 0 ? 4 : 0));
        NumberProperty(env, result, "code", code);
        NumberProperty(env, result, "eventMask", eventMask);
        NumberProperty(env, result, "ignoreMask", ignoreMask);
    }
    return result;
}

napi_value UnregisterContentChange(napi_env env, napi_callback_info info)
{
    (void)info;
    const auto code = UICAgent_UnregisterContentChange();
    // 注销成功后回调不再到达：释放回调记录。
    if (code == UICAGENT_OK) {
        ReleaseCallbackRecord(g_changeRecord);
    }
    napi_value result = nullptr;
    napi_create_int32(env, code, &result);
    return result;
}

napi_value RegisterInteractionObserver(napi_env env, napi_callback_info info)
{
    napi_value args[2];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    double mask = 0;
    if (!ReadNumber(env, args[0], mask)) {
        return nullptr;
    }
    // 注册成功后才释放旧回调记录——在册时重复注册会被BUSY拒绝，旧订阅
    // （若在册）的回调仍指向旧记录，提前释放会使转发悬垂。
    CallbackRecord* previousGestureRecord = g_gestureRecord;
    g_gestureRecord = CreateCallbackRecord(env, args[1]);
    if (g_gestureRecord == nullptr) {
        g_gestureRecord = previousGestureRecord;
        return nullptr;
    }
    // mask为0表示关注全部9类交互事件。
    const unsigned eventMask = mask == 0 ? 0x1FF : static_cast<unsigned>(mask);
    const auto code = UICAgent_RegisterInteractionObserver(eventMask, OnGestureForwarded, g_gestureRecord);
    if (code == UICAGENT_OK) {
        ReleaseCallbackRecord(previousGestureRecord);
    } else {
        // 注册未受理：释放新记录并恢复旧指针，在册观察者继续有效。
        ReleaseCallbackRecord(g_gestureRecord);
        g_gestureRecord = previousGestureRecord;
    }
    napi_value result = nullptr;
    napi_create_int32(env, code, &result);
    return result;
}

napi_value UnregisterInteractionObserver(napi_env env, napi_callback_info info)
{
    (void)info;
    const auto code = UICAgent_UnregisterInteractionObserver();
    if (code == UICAGENT_OK) {
        ReleaseCallbackRecord(g_gestureRecord);
    }
    napi_value result = nullptr;
    napi_create_int32(env, code, &result);
    return result;
}

// 读取自动演示选项：5个compid/文本字符串与2个时长数值，缺一不可。
// 字符串经出参交由调用方持有：特性选项仅保存其指针视图，须在提交期间存活。
bool ReadDemoOptions(napi_env env, napi_value value, std::string& clickTarget, std::string& pageMark,
    std::string& inputCompid, std::string& inputText, std::string& imageCompid, double& timeout,
    double& delay)
{
    napi_value item = nullptr;
    napi_valuetype type = napi_undefined;
    const char* names[] = {"clickTargetCompid", "pageMarkCompid", "inputCompid", "inputText", "imageCompid"};
    std::string* targets[] = {&clickTarget, &pageMark, &inputCompid, &inputText, &imageCompid};
    const size_t optionCount = sizeof(names) / sizeof(names[0]);
    for (size_t index = 0; index < optionCount; ++index) {
        if (napi_get_named_property(env, value, names[index], &item) != napi_ok ||
            napi_typeof(env, item, &type) != napi_ok || type != napi_string ||
            !ReadString(env, item, *targets[index])) {
            return false;
        }
    }
    double number = 0;
    if (napi_get_named_property(env, value, "stepTimeoutMs", &item) == napi_ok &&
        napi_typeof(env, item, &type) == napi_ok && type == napi_number &&
        napi_get_value_double(env, item, &number) == napi_ok) {
        timeout = number;
    }
    if (napi_get_named_property(env, value, "stepDelayMs", &item) == napi_ok &&
        napi_typeof(env, item, &type) == napi_ok && type == napi_number &&
        napi_get_value_double(env, item, &number) == napi_ok) {
        delay = number;
    }
    return true;
}

napi_value RunAutoDemo(napi_env env, napi_callback_info info)
{
    napi_value args[3];
    if (!Arguments(env, info, args)) {
        return nullptr;
    }
    std::string clickTarget;
    std::string pageMark;
    std::string inputCompid;
    std::string inputText;
    std::string imageCompid;
    double timeout = 0;
    double delay = 0;
    if (!ReadDemoOptions(env, args[1], clickTarget, pageMark, inputCompid, inputText, imageCompid,
        timeout, delay)) {
        return nullptr;
    }
    // 注册成功后才释放旧回调记录——在途演示被E_BUSY拒绝时仍持有旧记录
    // （DemoContext::userData指向它），提前释放会使进度回调悬垂。
    CallbackRecord* previousDemoRecord = g_demoRecord;
    g_demoRecord = CreateCallbackRecord(env, args[NAPI_THIRD_ARG_INDEX]);
    if (g_demoRecord == nullptr) {
        g_demoRecord = previousDemoRecord;
        return nullptr;
    }
    // 句柄转换紧邻特性调用：napi操作（如创建引用）可能使先前转换的句柄失效。
    if (!SetInjectContextFromArg(env, args[0])) {
        ReleaseCallbackRecord(g_demoRecord);
        g_demoRecord = previousDemoRecord;
        return nullptr;
    }
    UICAgent_AutoDemoOptions options {};
    options.stepTimeoutMs = static_cast<unsigned>(timeout);
    options.stepDelayMs = static_cast<unsigned>(delay);
    options.clickTargetCompid = clickTarget.c_str();
    options.pageMarkCompid = pageMark.c_str();
    options.inputCompid = inputCompid.c_str();
    options.inputText = inputText.c_str();
    options.imageCompid = imageCompid.c_str();
    const auto code = UICAgent_RunAutoDemo(&options, OnDemoStepForwarded, g_demoRecord);
    if (code == UICAGENT_OK) {
        ReleaseCallbackRecord(previousDemoRecord);
    } else {
        // 受理失败（如在途演示E_BUSY）：旧演示可能仍在运行并持有旧记录，
        // 释放新记录并恢复旧指针。
        ReleaseCallbackRecord(g_demoRecord);
        g_demoRecord = previousDemoRecord;
    }
    napi_value result = nullptr;
    napi_create_int32(env, code, &result);
    return result;
}

napi_value StopAutoDemo(napi_env env, napi_callback_info info)
{
    (void)info;
    const auto code = UICAgent_StopAutoDemo();
    // 停止被拒绝（如回调内重入E_REENTRANT）时演示仍在运行并持有记录，
    // 仅停止成功才释放，与相邻注销桥一致。
    if (code == UICAGENT_OK) {
        ReleaseCallbackRecord(g_demoRecord);
    }
    napi_value result = nullptr;
    napi_create_int32(env, code, &result);
    return result;
}

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"attach", nullptr, Attach, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectImages", nullptr, CollectImages, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectPageText", nullptr, CollectPageText, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectTree", nullptr, CollectTree, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectTreeSync", nullptr, CollectTreeSync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"detach", nullptr, Detach, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"injectClick", nullptr, InjectClick, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"injectCommand", nullptr, InjectCommand, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"injectSetText", nullptr, InjectSetText, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rebuild", nullptr, Rebuild, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"registerContentChange", nullptr, RegisterContentChange, nullptr, nullptr, nullptr, napi_default,
            nullptr},
        {"registerInteractionObserver", nullptr, RegisterInteractionObserver, nullptr, nullptr, nullptr,
            napi_default, nullptr},
        {"runAutoDemo", nullptr, RunAutoDemo, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stopAutoDemo", nullptr, StopAutoDemo, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"unregisterContentChange", nullptr, UnregisterContentChange, nullptr, nullptr, nullptr, napi_default,
            nullptr},
        {"unregisterInteractionObserver", nullptr, UnregisterInteractionObserver, nullptr, nullptr, nullptr,
            napi_default, nullptr},
    };
    if (napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc) != napi_ok) {
        return nullptr;
    }
    return exports;
}

} // namespace

static napi_module g_uiInfoModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "entry",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterUiInfoModule(void)
{
    napi_module_register(&g_uiInfoModule);
}
