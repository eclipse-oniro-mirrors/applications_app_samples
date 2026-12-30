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

#include "napi/native_api.h"

#include "arkui/native_interface.h"
#include "arkui/native_node.h"
#include "arkui/native_node_napi.h"
#include "arkui/ui_event_injection.h"
// [Start ui_change_event_include]
// 本示例页面变化事件特性所需的头文件。
#include "arkui/ui_info_collection.h"
#include "arkui/ui_json_wrapper.h"
#include "hilog/log.h"
#include <cinttypes>
// [End ui_change_event_include]

#include "multimedia/image_framework/image/pixelmap_native.h"

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <new>
#include <string>
#include <utility>
#include <vector>

namespace {

// Maximum command JSON size accepted by this sample (application policy, not a platform limit).
constexpr size_t MAX_COMMAND_BYTES = 64 * 1024;

// Number of boolean collection options applied through a tree request.
constexpr size_t TREE_OPTION_COUNT = 5;

// Argument counts and argument positions of the N-API bridge functions in this file.
constexpr size_t TREE_ARG_COUNT = 2;
constexpr size_t COMMAND_ARG_COUNT = 3;
constexpr size_t CONTEXT_ARG = 0;
constexpr size_t OPTIONS_ARG = 1;
constexpr size_t NODE_ID_ARG = 1;
constexpr size_t COMMAND_ARG = 2;
constexpr int32_t BRIDGE_ERROR = -1;
constexpr size_t ANCHOR_ARG_COUNT = 1;
constexpr size_t ANCHOR_CONTENT_ARG = 0;

// Argument counts and argument positions of the content change event bridge functions.
constexpr size_t CHANGE_ARG_COUNT = 3;
constexpr size_t UNREGISTER_ARG_COUNT = 2;
constexpr size_t CALLBACK_ARG = 2;
constexpr size_t ID_ARG = 1;
constexpr size_t CALLBACK_ARGUMENT_COUNT = 1;
constexpr uint32_t NAPI_REFERENCE_INITIAL_COUNT = 1;
constexpr int32_t EMPTY_MASK = 0;

// Log domain and tag shared with the ArkTS side of this sample. Read logs with
// "hilog -T UiInfoCollection" while exploring the content change event page.
constexpr unsigned int SAMPLE_LOG_DOMAIN = 0xF811;
constexpr char SAMPLE_LOG_TAG[] = "UiInfoCollection";

// Image collection bridge: one request carries 1 to 20 unique node ids.
constexpr size_t IMAGE_ARG_COUNT = 1;
constexpr size_t IMAGE_NODE_IDS_ARG = 0;
constexpr size_t IMAGE_MAX_NODE_COUNT = 20;

// Tree requests are released with the public destroy function of the collection interface.
using Request = std::unique_ptr<OH_ArkUI_NativeModule_UIAgentTreeRequest,
    decltype(&OH_ArkUI_NativeModule_UIAgentTreeRequestDestroy)>;

// Keeps the Node-API environment used by an asynchronous promise alive together with its deferred.
struct PendingOwner {
    napi_env env = nullptr;
};

struct PendingJob {
    std::shared_ptr<PendingOwner> owner;
    napi_deferred deferred = nullptr;
};

std::mutex g_pendingMutex;
std::map<uintptr_t, std::shared_ptr<PendingJob>> g_pendingJobs;
uintptr_t g_nextPendingToken = 0;

// [Start ui_change_event_context_cache]
// 本示例仅缓存一个UI实例的上下文句柄。
// 监听多个UI实例时，应为每个UI实例分别缓存上下文句柄，并在页面退出时清理。
std::mutex g_contextMutex;
ArkUI_ContextHandle g_cachedContext = nullptr;
// [End ui_change_event_context_cache]

bool Arguments(napi_env env, napi_callback_info info, size_t count, napi_value* args)
{
    size_t argc = count;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != count) {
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

// 遮挡判定不透明度阈值：C接口要求为[0.0, 1.0]的浮点数，这里在桥接层先校验。
bool ReadThreshold(napi_env env, napi_value options, const char* name, double& value)
{
    napi_value item = nullptr;
    napi_valuetype type = napi_undefined;
    if (napi_get_named_property(env, options, name, &item) != napi_ok ||
        napi_typeof(env, item, &type) != napi_ok || type != napi_number ||
        napi_get_value_double(env, item, &value) != napi_ok) {
        napi_throw_type_error(env, nullptr, "Expected a numeric collection option");
        return false;
    }
    // NaN不满足下面的任一比较，同样会被拒绝。
    if (!(value >= 0.0 && value <= 1.0)) {
        napi_throw_range_error(env, nullptr, "Occlusion opacity threshold must be in [0.0, 1.0]");
        return false;
    }
    return true;
}

bool ReadNodeId(napi_env env, napi_value value, int32_t& nodeId)
{
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_number ||
        napi_get_value_int32(env, value, &nodeId) != napi_ok) {
        napi_throw_type_error(env, nullptr, "Expected an integer node id");
        return false;
    }
    return true;
}

// [Start ui_change_event_context]
ArkUI_ContextHandle GetContext(napi_env env, napi_value value)
{
    std::lock_guard<std::mutex> lock(g_contextMutex);
    if (g_cachedContext != nullptr) {
        return g_cachedContext;
    }
    ArkUI_ContextHandle context = nullptr;
    if (OH_ArkUI_GetContextFromNapiValue(env, value, &context) != ARKUI_ERROR_CODE_NO_ERROR ||
        context == nullptr) {
        napi_throw_type_error(env, nullptr, "Cannot obtain the ArkUI context of this UI instance");
        return nullptr;
    }
    g_cachedContext = context;
    return context;
}
// [End ui_change_event_context]

napi_value Throw(napi_env env, const char* what, ArkUI_ErrorCode code)
{
    const std::string message = std::string(what) + " failed: " + std::to_string(code);
    napi_throw_error(env, nullptr, message.c_str());
    return nullptr;
}

// [Start ui_json_wrapper_read]
napi_value JsonString(napi_env env, const OH_ArkUI_NativeModule_UIJsonWrapper* json)
{
    const char* data = OH_ArkUI_NativeModule_UIJsonWrapperGetData(json);
    if (data == nullptr) {
        napi_throw_error(env, nullptr, "Cannot read the collected JSON payload");
        return nullptr;
    }
    napi_value result = nullptr;
    if (napi_create_string_utf8(env, data, std::strlen(data), &result) != napi_ok) {
        return nullptr;
    }
    return result;
}
// [End ui_json_wrapper_read]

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

uintptr_t AddPending(napi_env env, napi_value& promise)
{
    napi_deferred deferred = nullptr;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) {
        return 0;
    }
    auto job = std::make_shared<PendingJob>();
    job->owner = std::make_shared<PendingOwner>();
    job->owner->env = env;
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

void Reject(std::shared_ptr<PendingJob>& job, const char* what, int32_t code)
{
    const std::string message = std::string(what) + " failed: " + std::to_string(code);
    napi_value error = nullptr;
    if (napi_create_string_utf8(job->owner->env, message.c_str(), message.size(), &error) == napi_ok) {
        napi_reject_deferred(job->owner->env, job->deferred, error);
    }
}

// Rejected submissions never receive a completion callback, so the promise is rejected here.
void RejectSubmission(uintptr_t token, ArkUI_ErrorCode code)
{
    if (code == ARKUI_ERROR_CODE_NO_ERROR) {
        return;
    }
    auto job = TakePending(token);
    if (job != nullptr) {
        Reject(job, "request submission", code);
    }
}

// [Start ui_tree_create_request]
// 对全量树请求启用遮挡过滤或设置不透明度阈值会返回
// ARKUI_ERROR_CODE_ATTRIBUTE_OR_EVENT_NOT_SUPPORTED，因此两项配置都放在可见树分支内。
bool ApplyOcclusion(napi_env env, OH_ArkUI_NativeModule_UIAgentTreeRequest* request,
    bool visible, bool occluded, double threshold)
{
    if (!visible) {
        if (occluded) {
            napi_throw_error(env, nullptr, "Occlusion filtering requires a visible-tree request");
            return false;
        }
        return true;
    }
    // 阈值在遮挡过滤关闭时不参与判定，但仍随请求一起下发。
    auto code = OH_ArkUI_NativeModule_UIAgentTreeRequestSetFilterOccludedNodes(request, occluded);
    if (code == ARKUI_ERROR_CODE_NO_ERROR) {
        code = OH_ArkUI_NativeModule_UIAgentTreeRequestSetOcclusionOpacityThreshold(request,
            static_cast<float>(threshold));
    }
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        Throw(env, "tree occlusion option", code);
        return false;
    }
    return true;
}

Request CreateRequest(napi_env env, napi_value options)
{
    Request request(nullptr, OH_ArkUI_NativeModule_UIAgentTreeRequestDestroy);
    bool visible = false;
    bool occluded = false;
    double threshold = 1.0;
    std::array<bool, TREE_OPTION_COUNT> flags {};
    const char* names[] = {"filterLayout", "interaction", "accessibility", "visual", "functional"};
    if (!ReadBool(env, options, "visibleOnly", visible) ||
        !ReadBool(env, options, "filterOccluded", occluded) ||
        !ReadThreshold(env, options, "occlusionThreshold", threshold)) {
        return request;
    }
    for (size_t index = 0; index < flags.size(); ++index) {
        if (!ReadBool(env, options, names[index], flags[index])) {
            return request;
        }
    }
    OH_ArkUI_NativeModule_UIAgentTreeRequest* raw = nullptr;
    auto code = OH_ArkUI_NativeModule_UIAgentTreeRequestCreate(visible ?
        OH_ARKUI_NATIVE_MODULE_UI_AGENT_TREE_VISIBLE : OH_ARKUI_NATIVE_MODULE_UI_AGENT_TREE_FULL, &raw);
    request.reset(raw);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        Throw(env, "tree request", code);
        return request;
    }
    using Setter = ArkUI_ErrorCode (*)(OH_ArkUI_NativeModule_UIAgentTreeRequest*, bool);
    const Setter setters[] = {
        OH_ArkUI_NativeModule_UIAgentTreeRequestSetFilterPureLayoutNodes,
        OH_ArkUI_NativeModule_UIAgentTreeRequestSetInteractionInfo,
        OH_ArkUI_NativeModule_UIAgentTreeRequestSetAccessibilityInfo,
        OH_ArkUI_NativeModule_UIAgentTreeRequestSetCollectVisualProperties,
        OH_ArkUI_NativeModule_UIAgentTreeRequestSetCollectFunctionalProperties
    };
    for (size_t index = 0; index < flags.size(); ++index) {
        code = setters[index](request.get(), flags[index]);
        if (code != ARKUI_ERROR_CODE_NO_ERROR) {
            Throw(env, "tree option", code);
            request.reset();
            return request;
        }
    }
    if (!ApplyOcclusion(env, request.get(), visible, occluded, threshold)) {
        request.reset();
    }
    return request;
}
// [End ui_tree_create_request]

// [Start ui_tree_sync]
napi_value CollectTree(napi_env env, napi_callback_info info)
{
    napi_value args[TREE_ARG_COUNT];
    if (!Arguments(env, info, TREE_ARG_COUNT, args)) {
        return nullptr;
    }
    auto request = CreateRequest(env, args[OPTIONS_ARG]);
    if (!request) {
        return nullptr;
    }
    auto context = GetContext(env, args[CONTEXT_ARG]);
    if (!context) {
        return nullptr;
    }
    OH_ArkUI_NativeModule_UIJsonWrapper* json = nullptr;
    auto code = OH_ArkUI_NativeModule_UIAgentGetTreeJson(context, request.get(),
        OH_ARKUI_NATIVE_MODULE_UI_JSON_COMPACT, &json);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        return Throw(env, "tree collection", code);
    }
    auto result = JsonString(env, json);
    OH_ArkUI_NativeModule_UIJsonWrapperDestroy(json);
    return result;
}
// [End ui_tree_sync]

// [Start ui_tree_complete]
void OnTree(ArkUI_ContextHandle context, uint64_t requestId, ArkUI_ErrorCode code,
    OH_ArkUI_NativeModule_UIJsonWrapper* json, void* userData)
{
    std::unique_ptr<OH_ArkUI_NativeModule_UIJsonWrapper,
        decltype(&OH_ArkUI_NativeModule_UIJsonWrapperDestroy)> owned(json, OH_ArkUI_NativeModule_UIJsonWrapperDestroy);
    auto job = TakePending(reinterpret_cast<uintptr_t>(userData));
    if (!job) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(job->owner->env, &scope) != napi_ok) {
        return;
    }
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        Reject(job, "tree completion", code);
    } else {
        auto value = JsonString(job->owner->env, json);
        if (value) {
            napi_resolve_deferred(job->owner->env, job->deferred, value);
        } else {
            Reject(job, "JSON bridge", BRIDGE_ERROR);
        }
    }
    napi_close_handle_scope(job->owner->env, scope);
}
// [End ui_tree_complete]

// [Start ui_tree_async]
napi_value CollectTreeAsync(napi_env env, napi_callback_info info)
{
    napi_value args[TREE_ARG_COUNT];
    if (!Arguments(env, info, TREE_ARG_COUNT, args)) {
        return nullptr;
    }
    auto request = CreateRequest(env, args[OPTIONS_ARG]);
    if (!request) {
        return nullptr;
    }
    auto context = GetContext(env, args[CONTEXT_ARG]);
    if (!context) {
        return nullptr;
    }
    napi_value promise = nullptr;
    auto token = AddPending(env, promise);
    if (token) {
        uint64_t requestId = 0;
        auto code = OH_ArkUI_NativeModule_UIAgentGetTreeJsonAsync(context, request.get(),
            OH_ARKUI_NATIVE_MODULE_UI_JSON_COMPACT, OnTree, reinterpret_cast<void*>(token), &requestId);
        RejectSubmission(token, code);
    }
    return promise;
}
// [End ui_tree_async]

// [Start ui_command_completion]
void OnCommand(OH_ArkUI_NativeModule_UIEventInjection_ResultCode resultCode, void* userData)
{
    auto job = TakePending(reinterpret_cast<uintptr_t>(userData));
    if (!job) {
        return;
    }
    napi_env env = job->owner->env;
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(env, &scope) != napi_ok) {
        return;
    }
    napi_value result = nullptr;
    if (napi_create_object(env, &result) == napi_ok && NumberProperty(env, result, "result", resultCode)) {
        napi_resolve_deferred(env, job->deferred, result);
    } else {
        Reject(job, "command bridge", BRIDGE_ERROR);
    }
    napi_close_handle_scope(env, scope);
}
// [End ui_command_completion]

// [Start ui_command_inject_native]
napi_value InjectCommand(napi_env env, napi_callback_info info)
{
    napi_value args[COMMAND_ARG_COUNT];
    if (!Arguments(env, info, COMMAND_ARG_COUNT, args)) {
        return nullptr;
    }
    int32_t nodeId = 0;
    if (!ReadNodeId(env, args[NODE_ID_ARG], nodeId)) {
        return nullptr;
    }
    size_t length = 0;
    if (napi_get_value_string_utf8(env, args[COMMAND_ARG], nullptr, 0, &length) != napi_ok ||
        length == 0 || length > MAX_COMMAND_BYTES) {
        napi_throw_range_error(env, nullptr, "Sample command must contain 1 to 65536 UTF-8 bytes");
        return nullptr;
    }
    std::vector<char> bytes(length + 1);
    size_t copied = 0;
    if (napi_get_value_string_utf8(env, args[COMMAND_ARG], bytes.data(), bytes.size(), &copied) != napi_ok) {
        return nullptr;
    }
    auto context = GetContext(env, args[CONTEXT_ARG]);
    if (!context) {
        return nullptr;
    }
    OH_ArkUI_NativeModule_UIJsonWrapper* command = nullptr;
    auto code = OH_ArkUI_NativeModule_UIJsonWrapperCreate(bytes.data(), static_cast<uint32_t>(copied), &command);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        return Throw(env, "JSON creation", code);
    }

    napi_value promise = nullptr;
    auto token = AddPending(env, promise);
    if (token) {
        code = OH_ArkUI_NativeModule_UIEventInjectCompositeCommand(context, static_cast<uint32_t>(nodeId), command,
            OnCommand, reinterpret_cast<void*>(token));
        RejectSubmission(token, code);
    }
    OH_ArkUI_NativeModule_UIJsonWrapperDestroy(command);
    return promise;
}
// [End ui_command_inject_native]

// Data that must stay valid until the framework reports the accepted image request: the copied node
// ids and the pending promise. The framework hands back one opaque collection per accepted request.
struct ImageRequest {
    napi_env env = nullptr;
    napi_deferred deferred = nullptr;
    std::vector<int32_t> nodeIds;
};

// Reads the unique node ids of one capture request.
bool ReadNodeIds(napi_env env, napi_value value, std::vector<int32_t>& nodeIds)
{
    bool isArray = false;
    uint32_t length = 0;
    if (napi_is_array(env, value, &isArray) != napi_ok || !isArray ||
        napi_get_array_length(env, value, &length) != napi_ok) {
        napi_throw_type_error(env, nullptr, "Expected an array of node ids");
        return false;
    }
    if (length == 0 || length > IMAGE_MAX_NODE_COUNT) {
        napi_throw_range_error(env, nullptr, "Request 1 to 20 unique node ids");
        return false;
    }
    nodeIds.reserve(length);
    for (uint32_t index = 0; index < length; ++index) {
        napi_value element = nullptr;
        napi_valuetype type = napi_undefined;
        int32_t nodeId = 0;
        if (napi_get_element(env, value, index, &element) != napi_ok ||
            napi_typeof(env, element, &type) != napi_ok || type != napi_number ||
            napi_get_value_int32(env, element, &nodeId) != napi_ok) {
            napi_throw_type_error(env, nullptr, "Expected integer node ids");
            return false;
        }
        nodeIds.push_back(nodeId);
    }
    return true;
}

// Reads the pixel size of a collected image. Both outputs stay 0 when it cannot be read.
void ReadPixelmapSize(OH_PixelmapNative* pixelmap, uint32_t& width, uint32_t& height)
{
    width = 0;
    height = 0;
    OH_Pixelmap_ImageInfo* info = nullptr;
    if (OH_PixelmapImageInfo_Create(&info) != IMAGE_SUCCESS || info == nullptr) {
        return;
    }
    if (OH_PixelmapNative_GetImageInfo(pixelmap, info) == IMAGE_SUCCESS) {
        (void)OH_PixelmapImageInfo_GetWidth(info, &width);
        (void)OH_PixelmapImageInfo_GetHeight(info, &height);
    }
    OH_PixelmapImageInfo_Release(info);
}

// Builds the ArkTS view of one collection item. The PixelMap value is converted here, while the
// native handle stays owned by this function and is released by its caller.
napi_value ImageItem(napi_env env, int32_t nodeId, ArkUI_ErrorCode takeError, ArkUI_ErrorCode itemError,
    OH_PixelmapNative* pixelmap)
{
    napi_value item = nullptr;
    if (napi_create_object(env, &item) != napi_ok) {
        return nullptr;
    }
    if (!NumberProperty(env, item, "nodeId", nodeId) ||
        !NumberProperty(env, item, "takeError", static_cast<int32_t>(takeError)) ||
        !NumberProperty(env, item, "itemError", static_cast<int32_t>(itemError))) {
        return nullptr;
    }
    if (pixelmap == nullptr) {
        return item;
    }
    uint32_t width = 0;
    uint32_t height = 0;
    ReadPixelmapSize(pixelmap, width, height);
    if (!NumberProperty(env, item, "width", static_cast<int32_t>(width)) ||
        !NumberProperty(env, item, "height", static_cast<int32_t>(height))) {
        return nullptr;
    }
    napi_value image = nullptr;
    if (OH_PixelmapNative_ConvertPixelmapNativeToNapi(env, pixelmap, &image) != IMAGE_SUCCESS ||
        napi_set_named_property(env, item, "pixelMap", image) != napi_ok) {
        return nullptr;
    }
    return item;
}

// [Start ndk_image_take_item]
// 每个被受理的请求在UI线程执行一次：取出并转换全部结果项，
// 返回前释放集合。
void OnImages(ArkUI_ErrorCode overallError, OH_ArkUI_NativeModule_ImageCollection* collection, void* userData)
{
    auto* request = static_cast<ImageRequest*>(userData);
    if (request == nullptr) {
        // 已无业务对象接收该结果：仍需销毁集合以释放其中的图片。
        OH_ArkUI_NativeModule_ImageCollectionDestroy(collection);
        return;
    }
    napi_env env = request->env;
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(env, &scope) != napi_ok) {
        OH_ArkUI_NativeModule_ImageCollectionDestroy(collection);
        delete request;
        return;
    }
    napi_value result = nullptr;
    napi_value items = nullptr;
    bool built = napi_create_object(env, &result) == napi_ok &&
        napi_create_array(env, &items) == napi_ok;
    if (built) {
        uint32_t count = 0;
        for (int32_t nodeId : request->nodeIds) {
            OH_PixelmapNative* pixelmap = nullptr;
            // 集合为空表示本次请求没有产生任何结果项，无法取出。
            ArkUI_ErrorCode itemError = collection == nullptr ? overallError : ARKUI_ERROR_CODE_NO_ERROR;
            const ArkUI_ErrorCode takeError = collection == nullptr ? overallError :
                OH_ArkUI_NativeModule_ImageCollectionTakeItemByNodeId(collection, nodeId, &pixelmap, &itemError);
            napi_value item = ImageItem(env, nodeId, takeError, itemError, pixelmap);
            if (pixelmap != nullptr) {
                // 取出时所有权已转移到此处，上面的转换已完成。
                OH_PixelmapNative_Destroy(&pixelmap);
            }
            if (item != nullptr) {
                napi_set_element(env, items, count, item);
                count += 1;
            }
        }
        built = NumberProperty(env, result, "submitError", 0) &&
            NumberProperty(env, result, "overallError", static_cast<int32_t>(overallError)) &&
            napi_set_named_property(env, result, "items", items) == napi_ok;
    }
    if (built) {
        napi_resolve_deferred(env, request->deferred, result);
    } else {
        napi_value error = nullptr;
        if (napi_create_string_utf8(env, "image result bridge failed", NAPI_AUTO_LENGTH, &error) == napi_ok) {
            napi_reject_deferred(env, request->deferred, error);
        }
    }
    OH_ArkUI_NativeModule_ImageCollectionDestroy(collection);
    napi_close_handle_scope(env, scope);
    delete request;
}
// [End ndk_image_take_item]

// [Start ndk_image_anchor]
// 采集接口需要目标页面的ArkUI上下文，而ArkTS中声明的节点不对外暴露上下文。
// 页面因此通过NodeContent挂载一个小的native节点，示例再从该节点反查上下文。
ArkUI_NodeHandle g_imageAnchor = nullptr;
ArkUI_NodeContentHandle g_imageContent = nullptr;

bool AttachImageAnchor(napi_env env, ArkUI_NodeContentHandle content)
{
    if (g_imageAnchor != nullptr) {
        return true;
    }
    ArkUI_NativeNodeAPI_1* api = nullptr;
    OH_ArkUI_GetModuleInterface(ARKUI_NATIVE_NODE, ArkUI_NativeNodeAPI_1, api);
    if (api == nullptr) {
        napi_throw_error(env, nullptr, "Cannot obtain the ArkUI node API");
        return false;
    }
    ArkUI_NodeHandle anchor = api->createNode(ARKUI_NODE_COLUMN);
    if (anchor == nullptr || OH_ArkUI_NodeContent_AddNode(content, anchor) != 0) {
        // 节点未能挂载到页面内容中，此处直接释放，而不等待移除时释放。
        if (anchor != nullptr) {
            api->disposeNode(anchor);
        }
        napi_throw_error(env, nullptr, "Cannot host the capture anchor node");
        return false;
    }
    g_imageAnchor = anchor;
    g_imageContent = content;
    return true;
}

// 从页面内容中移除锚点节点并销毁。
void DetachImageAnchor()
{
    if (g_imageAnchor == nullptr) {
        return;
    }
    if (g_imageContent != nullptr) {
        (void)OH_ArkUI_NodeContent_RemoveNode(g_imageContent, g_imageAnchor);
    }
    ArkUI_NativeNodeAPI_1* api = nullptr;
    OH_ArkUI_GetModuleInterface(ARKUI_NATIVE_NODE, ArkUI_NativeNodeAPI_1, api);
    if (api != nullptr) {
        api->disposeNode(g_imageAnchor);
    }
    g_imageAnchor = nullptr;
    g_imageContent = nullptr;
}
// [End ndk_image_anchor]

// [Start ndk_image_context]
ArkUI_ContextHandle GetImageContext(napi_env env)
{
    if (g_imageAnchor == nullptr) {
        napi_throw_error(env, nullptr, "The capture anchor node is not attached");
        return nullptr;
    }
    auto context = OH_ArkUI_GetContextByNode(g_imageAnchor);
    if (context == nullptr) {
        napi_throw_error(env, nullptr, "Cannot get the capture context from the anchor node");
    }
    return context;
}
// [End ndk_image_context]

// [Start ndk_image_collect]
// 页面调用的桥接入口：collectImages(nodeIds)。
// 返回的Promise在请求受理后完成，结果包含受理结果与全部结果项。
napi_value CollectImages(napi_env env, napi_callback_info info)
{
    napi_value args[IMAGE_ARG_COUNT];
    if (!Arguments(env, info, IMAGE_ARG_COUNT, args)) {
        return nullptr;
    }
    auto context = GetImageContext(env);
    if (!context) {
        return nullptr;
    }
    std::vector<int32_t> nodeIds;
    if (!ReadNodeIds(env, args[IMAGE_NODE_IDS_ARG], nodeIds)) {
        return nullptr;
    }
    napi_value promise = nullptr;
    auto* request = new (std::nothrow) ImageRequest();
    if (request == nullptr || napi_create_promise(env, &request->deferred, &promise) != napi_ok) {
        delete request;
        napi_throw_error(env, nullptr, "Cannot create the image collection promise");
        return nullptr;
    }
    request->env = env;
    request->nodeIds = nodeIds;
    // 框架会在本函数返回前复制节点ID，request持有自己的副本，
    // 调用方可以立即释放数组。
    const auto code = OH_ArkUI_NativeModule_GetImagesByNodeIdAsync(context, request->nodeIds.data(),
        static_cast<uint32_t>(request->nodeIds.size()), OnImages, request);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        // 请求被拒绝：不会再收到回调，直接返回受理结果并结束。
        napi_value rejected = nullptr;
        napi_value empty = nullptr;
        if (napi_create_object(env, &rejected) == napi_ok && napi_create_array(env, &empty) == napi_ok) {
            NumberProperty(env, rejected, "submitError", static_cast<int32_t>(code));
            NumberProperty(env, rejected, "overallError", static_cast<int32_t>(code));
            napi_set_named_property(env, rejected, "items", empty);
            napi_resolve_deferred(env, request->deferred, rejected);
        }
        delete request;
    }
    return promise;
}
// [End ndk_image_collect]

// [Start ndk_image_anchor_bridge]
napi_value AttachImageAnchorBridge(napi_env env, napi_callback_info info)
{
    napi_value args[ANCHOR_ARG_COUNT];
    if (!Arguments(env, info, ANCHOR_ARG_COUNT, args)) {
        return nullptr;
    }
    ArkUI_NodeContentHandle content = nullptr;
    if (OH_ArkUI_GetNodeContentFromNapiValue(env, args[ANCHOR_CONTENT_ARG], &content) !=
        ARKUI_ERROR_CODE_NO_ERROR || content == nullptr) {
        napi_throw_error(env, nullptr, "Cannot obtain the NodeContent of this page");
        return nullptr;
    }
    (void)AttachImageAnchor(env, content);
    return nullptr;
}
// [End ndk_image_anchor_bridge]

napi_value DetachImageAnchorBridge(napi_env env, napi_callback_info info)
{
    DetachImageAnchor();
    return nullptr;
}

// [Start ui_change_event_listener]
// 参与事件时长统计的事件类型：页面、滚动、浮层、Swiper、Tabs；末尾枚举值表示类型数量。
enum ContentChangeEventFamilyIndex : int32_t {
    CONTENT_CHANGE_FAMILY_PAGE,
    CONTENT_CHANGE_FAMILY_SCROLL,
    CONTENT_CHANGE_FAMILY_OVERLAY,
    CONTENT_CHANGE_FAMILY_SWIPER,
    CONTENT_CHANGE_FAMILY_TABS,
    CONTENT_CHANGE_FAMILY_COUNT
};

// 本示例的用户数据：订阅生效期间subscriptionId非零，事件计数在每次回调时更新，
// 各事件类型的起始时间戳记录待配对的开始事件，用于计算事件时长。
struct ContentChangeListener {
    uint64_t subscriptionId = 0;
    uint32_t eventCount = 0;
    // 各事件类型的起始时间戳；对应类型没有待配对的开始事件时为0。
    uint64_t startTimestamps[CONTENT_CHANGE_FAMILY_COUNT] = {0};
};
// [End ui_change_event_listener]

// Bridge state of this sample. It embeds the listener and adds the ArkTS callback used to
// display received events on the demo page.
struct ChangeEventBridge {
    ContentChangeListener listener;
    napi_env env = nullptr;
    napi_ref callback = nullptr;
};

// The listener is the first member of the bridge, so a listener address also identifies its
// bridge. All content change calls of this sample run on the UI thread of its UI instance.
ChangeEventBridge g_changeBridge;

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
// 把事件类型映射到其统计类型：0=页面，1=滚动，2=浮层，3=Swiper，4=Tabs。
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

// 在注册的事件回调中对每个上报事件调用：开始事件开启统计窗口，同类型结束事件关闭窗口。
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

// Forwards a copied event record to the ArkTS callback of the demo page. The listener is the
// first member of ChangeEventBridge, so its address identifies the bridge to use.
void ForwardContentChangeEvent(ContentChangeListener* listener, int32_t type, uint64_t timestamp,
    uint64_t duration, const char* data, uint32_t size)
{
    auto* bridge = reinterpret_cast<ChangeEventBridge*>(listener);
    if (bridge->callback == nullptr || data == nullptr) {
        return;
    }
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(bridge->env, &scope) != napi_ok) {
        return;
    }
    napi_value record = nullptr;
    napi_value callback = nullptr;
    napi_value global = nullptr;
    napi_value ignored = nullptr;
    if (napi_create_object(bridge->env, &record) == napi_ok &&
        NumberProperty(bridge->env, record, "type", type) &&
        StringProperty(bridge->env, record, "typeName", ContentChangeEventName(type)) &&
        StringProperty(bridge->env, record, "timestamp", std::to_string(timestamp)) &&
        DoubleProperty(bridge->env, record, "durationNs", static_cast<double>(duration)) &&
        StringProperty(bridge->env, record, "json", std::string(data, size)) &&
        NumberProperty(bridge->env, record, "jsonSize", static_cast<int32_t>(size)) &&
        napi_get_reference_value(bridge->env, bridge->callback, &callback) == napi_ok &&
        napi_get_global(bridge->env, &global) == napi_ok) {
        napi_call_function(bridge->env, global, callback, CALLBACK_ARGUMENT_COUNT, &record, &ignored);
    }
    napi_close_handle_scope(bridge->env, scope);
}

// [Start ui_change_event_callback]
// 读取事件快照，写入hilog并把复制后的记录转交应用层。事件快照、借用的上下文句柄与
// JSON封装只在本次回调内有效：不得销毁该封装，也不得缓存指针供回调返回后使用。
void OnContentChangeEvent(const OH_ArkUI_NativeModule_UIContentChangeEvent* event, void* userData)
{
    auto* listener = static_cast<ContentChangeListener*>(userData);
    if (listener == nullptr) {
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
    ++listener->eventCount;
    const uint64_t duration = MeasureContentChangeDuration(listener, type, timestamp);
    // JSON文本需要在本次回调之后继续使用时，请在此处复制。
    const char* data = json == nullptr ? nullptr : OH_ArkUI_NativeModule_UIJsonWrapperGetData(json);
    const uint32_t size = json == nullptr ? 0 : OH_ArkUI_NativeModule_UIJsonWrapperGetSize(json);
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "event=%{public}s timestampNs=%{public}" PRIu64 " context=%{public}p jsonBytes=%{public}u "
        "json=%{public}s", ContentChangeEventName(type), timestamp, context, size,
        data == nullptr ? "" : data);
    // 把复制后的记录转交应用层；本示例转发给示例页面的ArkTS回调。
    ForwardContentChangeEvent(listener, type, timestamp, duration, data, size);
}
// [End ui_change_event_callback]

// [Start ui_change_event_register]
struct ContentChangeRegistration {
    // 是否接收开始事件和取消事件，单独传给withStart参数。
    bool withStart = false;
    // 选择要监听的事件类别，组合为eventMask。
    bool watchPage = false;
    bool watchScroll = false;
    bool watchOverlay = false;
    // 选择要忽略的事件来源，组合为ignoreMask。
    bool ignoreScrollBy = false;
    bool ignoreScrollTo = false;
    bool ignoreToast = false;
};

// 把选中的事件类别组合为eventMask参数。
uint32_t CombineEventMask(const ContentChangeRegistration& options)
{
    return (options.watchPage ? OH_ARKUI_NATIVEMODULE_EVENT_CATEGORY_PAGE : 0U) |
        (options.watchScroll ? OH_ARKUI_NATIVEMODULE_EVENT_CATEGORY_SCROLL : 0U) |
        (options.watchOverlay ? OH_ARKUI_NATIVEMODULE_EVENT_CATEGORY_OVERLAY : 0U);
}

// 把选中的忽略来源组合为ignoreMask参数。
uint32_t CombineIgnoreMask(const ContentChangeRegistration& options)
{
    return (options.ignoreScrollBy ? OH_ARKUI_NATIVEMODULE_CONTENTCHANGE_IGNORE_SCROLLBY : 0U) |
        (options.ignoreScrollTo ? OH_ARKUI_NATIVEMODULE_CONTENTCHANGE_IGNORE_SCROLLTO : 0U) |
        (options.ignoreToast ? OH_ARKUI_NATIVEMODULE_CONTENTCHANGE_IGNORE_TOAST : 0U);
}

// 在目标UI上下文的UI线程上注册监听。eventMask必须至少包含一个类别位，
// 否则注册失败并返回ARKUI_ERROR_CODE_PARAM_INVALID。
ArkUI_ErrorCode StartContentChangeListening(ArkUI_ContextHandle context,
    ContentChangeListener* listener, const ContentChangeRegistration& options)
{
    if (context == nullptr || listener == nullptr) {
        return ARKUI_ERROR_CODE_PARAM_INVALID;
    }
    const uint32_t eventMask = CombineEventMask(options);
    const uint32_t ignoreMask = CombineIgnoreMask(options);
    if (eventMask == 0) {
        return ARKUI_ERROR_CODE_PARAM_INVALID;
    }
    return OH_ArkUI_NativeModule_RegisterUIContentChangeEvent(context, options.withStart, eventMask,
        ignoreMask, listener, OnContentChangeEvent, &listener->subscriptionId);
}
// [End ui_change_event_register]

// [Start ui_change_event_unregister]
// 在目标UI上下文的UI线程上注销订阅。调用成功后，后续事件不再触发已移除的订阅；
// 释放用户数据前请先将订阅ID复位。
ArkUI_ErrorCode StopContentChangeListening(ArkUI_ContextHandle context, ContentChangeListener* listener)
{
    if (context == nullptr || listener == nullptr || listener->subscriptionId == 0) {
        return ARKUI_ERROR_CODE_PARAM_INVALID;
    }
    ArkUI_ErrorCode result = OH_ArkUI_NativeModule_UnRegisterUIContentChangeEvent(context,
        listener->subscriptionId);
    if (result == ARKUI_ERROR_CODE_NO_ERROR) {
        listener->subscriptionId = 0;
    }
    return result;
}
// [End ui_change_event_unregister]

napi_value ContentChangeRegistrationResult(napi_env env, ArkUI_ErrorCode code, uint64_t id,
    int32_t eventMask, int32_t ignoreMask)
{
    napi_value result = nullptr;
    if (napi_create_object(env, &result) == napi_ok) {
        NumberProperty(env, result, "code", code);
        DoubleProperty(env, result, "id", static_cast<double>(id));
        NumberProperty(env, result, "eventMask", eventMask);
        NumberProperty(env, result, "ignoreMask", ignoreMask);
    }
    return result;
}

bool ReadContentChangeRegistration(napi_env env, const napi_value* args, ContentChangeRegistration& registration)
{
    napi_valuetype callbackType = napi_undefined;
    if (!ReadBool(env, args[OPTIONS_ARG], "withStart", registration.withStart) ||
        !ReadBool(env, args[OPTIONS_ARG], "watchPage", registration.watchPage) ||
        !ReadBool(env, args[OPTIONS_ARG], "watchScroll", registration.watchScroll) ||
        !ReadBool(env, args[OPTIONS_ARG], "watchOverlay", registration.watchOverlay) ||
        !ReadBool(env, args[OPTIONS_ARG], "ignoreScrollBy", registration.ignoreScrollBy) ||
        !ReadBool(env, args[OPTIONS_ARG], "ignoreScrollTo", registration.ignoreScrollTo) ||
        !ReadBool(env, args[OPTIONS_ARG], "ignoreToast", registration.ignoreToast) ||
        napi_typeof(env, args[CALLBACK_ARG], &callbackType) != napi_ok || callbackType != napi_function) {
        return false;
    }
    return true;
}

// N-API bridge of the demo page: converts the ArkTS registration options and forwards events.
napi_value RegisterContentChange(napi_env env, napi_callback_info info)
{
    napi_value args[CHANGE_ARG_COUNT];
    if (!Arguments(env, info, CHANGE_ARG_COUNT, args)) {
        return nullptr;
    }
    ContentChangeRegistration registration;
    if (!ReadContentChangeRegistration(env, args, registration)) {
        return nullptr;
    }
    auto context = GetContext(env, args[CONTEXT_ARG]);
    if (!context) {
        return nullptr;
    }
    // Re-registering first removes the previous subscription of this sample. If removal fails, the
    // subscription is still active: its callback keeps working and its id stays stored, so the
    // failure is reported instead of replacing state that the page can no longer unregister.
    if (g_changeBridge.listener.subscriptionId != 0) {
        const auto previousId = g_changeBridge.listener.subscriptionId;
        const auto previous = StopContentChangeListening(context, &g_changeBridge.listener);
        OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "previous subscription removed: id=%{public}" PRIu64 " code=%{public}d", previousId, previous);
        if (previous != ARKUI_ERROR_CODE_NO_ERROR) {
            return ContentChangeRegistrationResult(env, previous, previousId, EMPTY_MASK, EMPTY_MASK);
        }
        napi_delete_reference(env, g_changeBridge.callback);
        g_changeBridge = ChangeEventBridge();
    }
    napi_ref callback = nullptr;
    if (napi_create_reference(env, args[CALLBACK_ARG], NAPI_REFERENCE_INITIAL_COUNT, &callback) != napi_ok) {
        napi_throw_error(env, nullptr, "Cannot keep the content change event callback");
        return nullptr;
    }
    g_changeBridge.env = env;
    g_changeBridge.callback = callback;
    const auto code = StartContentChangeListening(context, &g_changeBridge.listener, registration);
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "register content change events: code=%{public}d id=%{public}" PRIu64 " eventMask=%{public}u "
        "ignoreMask=%{public}u withStart=%{public}d", code, g_changeBridge.listener.subscriptionId,
        CombineEventMask(registration), CombineIgnoreMask(registration), static_cast<int32_t>(registration.withStart));
    napi_value result = ContentChangeRegistrationResult(env, code, g_changeBridge.listener.subscriptionId,
        static_cast<int32_t>(CombineEventMask(registration)), static_cast<int32_t>(CombineIgnoreMask(registration)));
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        napi_delete_reference(env, callback);
        g_changeBridge = ChangeEventBridge();
    }
    return result;
}

napi_value UnregisterContentChange(napi_env env, napi_callback_info info)
{
    napi_value args[UNREGISTER_ARG_COUNT];
    if (!Arguments(env, info, UNREGISTER_ARG_COUNT, args)) {
        return nullptr;
    }
    auto context = GetContext(env, args[CONTEXT_ARG]);
    if (!context) {
        return nullptr;
    }
    double rawId = 0;
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, args[ID_ARG], &type) != napi_ok || type != napi_number ||
        napi_get_value_double(env, args[ID_ARG], &rawId) != napi_ok) {
        napi_throw_type_error(env, nullptr, "Expected the subscription id");
        return nullptr;
    }
    const auto id = static_cast<uint64_t>(rawId);
    if (g_changeBridge.listener.subscriptionId != id) {
        OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "unknown subscription id: %{public}" PRIu64, id);
        napi_value mismatch = nullptr;
        napi_create_int32(env, ARKUI_ERROR_CODE_PARAM_INVALID, &mismatch);
        return mismatch;
    }
    const auto code = StopContentChangeListening(context, &g_changeBridge.listener);
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "unregister content change events: id=%{public}" PRIu64 " code=%{public}d", id, code);
    if (code == ARKUI_ERROR_CODE_NO_ERROR) {
        napi_delete_reference(env, g_changeBridge.callback);
        g_changeBridge = ChangeEventBridge();
    }
    napi_value result = nullptr;
    napi_create_int32(env, code, &result);
    return result;
}

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"attachImageAnchor", nullptr, AttachImageAnchorBridge, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectImages", nullptr, CollectImages, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectTree", nullptr, CollectTree, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"collectTreeAsync", nullptr, CollectTreeAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"detachImageAnchor", nullptr, DetachImageAnchorBridge, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"injectCommand", nullptr, InjectCommand, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"registerContentChange", nullptr, RegisterContentChange, nullptr, nullptr, nullptr, napi_default,
            nullptr},
        {"unregisterContentChange", nullptr, UnregisterContentChange, nullptr, nullptr, nullptr, napi_default,
            nullptr},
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
