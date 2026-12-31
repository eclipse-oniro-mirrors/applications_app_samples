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

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <new>

namespace uicagent {

std::atomic<bool> g_demoCancel {false};

char* CopyCString(const std::string& value);

namespace {

Agent g_agent;

thread_local bool g_inFeatureCallback = false;

constexpr size_t TREE_OPTION_COUNT = 5;

using Request = std::unique_ptr<OH_ArkUI_NativeModule_UIAgentTreeRequest,
    decltype(&OH_ArkUI_NativeModule_UIAgentTreeRequestDestroy)>;

bool QueryNodeApi(ArkUI_NativeNodeAPI_1*& api)
{
    api = nullptr;
    OH_ArkUI_GetModuleInterface(ARKUI_NATIVE_NODE, ArkUI_NativeNodeAPI_1, api);
    return api != nullptr;
}

// [Start ui_change_event_context_cache]
// 本特性复用其单一UI实例的上下文句柄：锚点挂载后反查一次并缓存，
// 供同一UI实例的全部采集、注入与订阅复用；
// 在多实例场景复用该做法前，请先阅读注意事项说明。
ArkUI_ContextHandle CachedContext()
{
    std::lock_guard<std::mutex> lock(State().lock);
    return State().context;
}
// [End ui_change_event_context_cache]

// [Start ndk_image_context]
// 从锚点节点反查本UI实例的ArkUI上下文（纯C路径，不经过NAPI转换）。
ArkUI_ContextHandle GetContextFromAnchor(ArkUI_NodeHandle anchor)
{
    return OH_ArkUI_GetContextByNode(anchor);
}
// [End ndk_image_context]

// [Start ui_tree_create_request]
// 对全量树请求启用遮挡过滤或设置不透明度阈值会返回
// ARKUI_ERROR_CODE_ATTRIBUTE_OR_EVENT_NOT_SUPPORTED，因此两项配置都放在可见树分支内。
ArkUI_ErrorCode ApplyOcclusion(OH_ArkUI_NativeModule_UIAgentTreeRequest* request, bool visible,
    bool occluded, double threshold)
{
    if (!visible) {
        return occluded ? ARKUI_ERROR_CODE_ATTRIBUTE_OR_EVENT_NOT_SUPPORTED : ARKUI_ERROR_CODE_NO_ERROR;
    }
    // 阈值在遮挡过滤关闭时不参与判定，但仍随请求一起下发。
    auto code = OH_ArkUI_NativeModule_UIAgentTreeRequestSetFilterOccludedNodes(request, occluded);
    if (code == ARKUI_ERROR_CODE_NO_ERROR) {
        code = OH_ArkUI_NativeModule_UIAgentTreeRequestSetOcclusionOpacityThreshold(request,
            static_cast<float>(threshold));
    }
    return code;
}

Request CreateTreeRequest(const UICAgent_TreeOptions& options)
{
    Request request(nullptr, OH_ArkUI_NativeModule_UIAgentTreeRequestDestroy);
    const bool flags[TREE_OPTION_COUNT] = {
        options.filterLayout != 0, options.interaction != 0, options.accessibility != 0,
        options.visual != 0, options.functional != 0
    };
    OH_ArkUI_NativeModule_UIAgentTreeRequest* raw = nullptr;
    auto code = OH_ArkUI_NativeModule_UIAgentTreeRequestCreate(options.visibleOnly != 0 ?
        OH_ARKUI_NATIVE_MODULE_UI_AGENT_TREE_VISIBLE : OH_ARKUI_NATIVE_MODULE_UI_AGENT_TREE_FULL, &raw);
    request.reset(raw);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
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
    for (size_t index = 0; index < TREE_OPTION_COUNT; ++index) {
        code = setters[index](request.get(), flags[index]);
        if (code != ARKUI_ERROR_CODE_NO_ERROR) {
            request.reset();
            return request;
        }
    }
    const double threshold = options.occlusionThreshold;
    if (ApplyOcclusion(request.get(), options.visibleOnly != 0, options.filterOccluded != 0,
        threshold) != ARKUI_ERROR_CODE_NO_ERROR) {
        request.reset();
    }
    return request;
}
// [End ui_tree_create_request]

// [Start ui_tree_sync]
// 同步采集：在目标UI实例的UI线程调用，采集完成后立即返回JSON字符串副本。
UICAGENT_ErrorCode CollectTreeSyncInternal(const UICAgent_TreeOptions& options,
    ArkUI_ContextHandle context, std::string& json)
{
    auto request = CreateTreeRequest(options);
    if (!request) {
        return UICAGENT_E_API_FAIL;
    }
    OH_ArkUI_NativeModule_UIJsonWrapper* wrapper = nullptr;
    auto code = OH_ArkUI_NativeModule_UIAgentGetTreeJson(context, request.get(),
        OH_ARKUI_NATIVE_MODULE_UI_JSON_COMPACT, &wrapper);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        return UICAGENT_E_API_FAIL;
    }
    json = CopyWrapperString(wrapper);
    OH_ArkUI_NativeModule_UIJsonWrapperDestroy(wrapper);
    return json.empty() ? UICAGENT_E_API_FAIL : UICAGENT_OK;
}
// [End ui_tree_sync]

struct TreePending {
    UICAgent_TreeCallback callback = nullptr;
    void* userData = nullptr;
    UICAgent_TreeConfig config {};
};

void FillTreeResult(UICAgent_TreeResult* result, const UICAgent_TreeConfig& config, const std::string& json)
{
    JsonValue root;
    UICAgent_TreeStats stats {};
    if (ParseJson(json.data(), json.size(), root)) {
        // 统计由单次结果直接得出：各分区字段是否存在即开关影响的呈现。
        CollectTreeStats(root, stats);
    }
    result->config = config;
    result->stats = stats;
    result->json = CopyCString(json);
}

// [Start ui_tree_complete]
// 异步采集完成回调（UI线程）：读取并拷贝JSON后组装结果结构，
// 经特性回调转发给宿主；结果仅在回调执行期间有效，宿主需要留存时
// 须在回调内自行拷贝，回调返回后由特性释放json副本（与图片回调一致，
// 不向宿主移交所有权、也不要求宿主调用UICAgent_FreeTreeResult）。
void OnTreeComplete(ArkUI_ContextHandle context, uint64_t requestId, ArkUI_ErrorCode code,
    OH_ArkUI_NativeModule_UIJsonWrapper* json, void* userData)
{
    // 异步采集完成：无论结果如何都释放同类请求在途标志（BUSY 保持到回调完成）。
    State().treeBusy.store(false);
    std::unique_ptr<OH_ArkUI_NativeModule_UIJsonWrapper,
        decltype(&OH_ArkUI_NativeModule_UIJsonWrapperDestroy)> owned(json,
            OH_ArkUI_NativeModule_UIJsonWrapperDestroy);
    std::unique_ptr<TreePending> pending(static_cast<TreePending*>(userData));
    if (pending == nullptr || pending->callback == nullptr) {
        return;
    }
    UICAgent_TreeResult result {};
    if (code == ARKUI_ERROR_CODE_NO_ERROR) {
        const std::string jsonText = CopyWrapperString(owned.get());
        if (!jsonText.empty()) {
            FillTreeResult(&result, pending->config, jsonText);
        }
    }
    EnterFeatureCallbackScope();
    pending->callback(&result, pending->userData);
    ExitFeatureCallbackScope();
    std::free(result.json);
    result.json = nullptr;
}
// [End ui_tree_complete]

// [Start ui_page_text_read_and_release]
// 读取页面文本封装的数据并拷贝：封装对象随采集调用创建，
// 数据读取完成后立即销毁，拷贝的字符串归调用方使用。
ArkUI_ErrorCode ReadAndReleasePageText(OH_ArkUI_NativeModule_UIJsonWrapper* pageText, std::string& json)
{
    auto destroy = OH_ArkUI_NativeModule_UIJsonWrapperDestroy;
    std::unique_ptr<OH_ArkUI_NativeModule_UIJsonWrapper, decltype(destroy)> result(pageText, destroy);
    const char* data = OH_ArkUI_NativeModule_UIJsonWrapperGetData(result.get());
    if (data == nullptr) {
        return ARKUI_ERROR_CODE_INTERNAL_ERROR;
    }
    const auto size = OH_ArkUI_NativeModule_UIJsonWrapperGetSize(result.get());
    json.assign(data, size);
    return ARKUI_ERROR_CODE_NO_ERROR;
}
// [End ui_page_text_read_and_release]

// 读取采集到的图片像素尺寸，读不到时保持为0。
void ReadPixelmapSize(OH_PixelmapNative* pixelmap, unsigned& width, unsigned& height)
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

struct ImagePending {
    std::vector<int32_t> nodeIds;
    UICAgent_ImageCallback callback = nullptr;
    void* userData = nullptr;
};

// [Start ndk_image_take_item]
// 每个被受理的请求在UI线程执行一次：按请求顺序取出全部结果项并组装结果结构，
// 经特性回调转交接收方；接收方使用后须调用 UICAgent_FreeImageResult 释放。
void OnImages(ArkUI_ErrorCode overallError, OH_ArkUI_NativeModule_ImageCollection* collection,
    void* userData)
{
    // 图片采集完成：无论结果如何都释放在途标志（BUSY 保持到回调完成）。
    State().imageBusy.store(false);
    std::unique_ptr<ImagePending> pending(static_cast<ImagePending*>(userData));
    if (pending == nullptr) {
        // 已无业务对象接收该结果：仍需销毁集合以释放其中的图片。
        OH_ArkUI_NativeModule_ImageCollectionDestroy(collection);
        return;
    }
    UICAgent_ImageResult result {};
    result.overallError = static_cast<int>(overallError);
    result.count = static_cast<unsigned>(pending->nodeIds.size());
    result.items = static_cast<UICAgent_ImageItem*>(std::calloc(result.count, sizeof(UICAgent_ImageItem)));
    if (result.items == nullptr) {
        result.count = 0;
        OH_ArkUI_NativeModule_ImageCollectionDestroy(collection);
        EnterFeatureCallbackScope();
        pending->callback(&result, pending->userData);
        ExitFeatureCallbackScope();
        return;
    }
    for (size_t index = 0; index < pending->nodeIds.size(); ++index) {
        OH_PixelmapNative* pixelmap = nullptr;
        // 集合为空表示本次请求没有产生任何结果项，无法取出。
        ArkUI_ErrorCode itemError = collection == nullptr ? overallError : ARKUI_ERROR_CODE_NO_ERROR;
        const ArkUI_ErrorCode takeError = collection == nullptr ? overallError :
            OH_ArkUI_NativeModule_ImageCollectionTakeItemByNodeId(collection, pending->nodeIds[index],
                &pixelmap, &itemError);
        result.items[index].nodeId = static_cast<unsigned long long>(pending->nodeIds[index]);
        result.items[index].takeError = static_cast<int>(takeError);
        result.items[index].itemError = static_cast<int>(itemError);
        if (pixelmap != nullptr) {
            // 取出时所有权已转移到此处；交给接收方，由其决定消费或统一释放。
            ReadPixelmapSize(pixelmap, result.items[index].width, result.items[index].height);
            result.items[index].pixelmap = pixelmap;
        }
    }
    OH_ArkUI_NativeModule_ImageCollectionDestroy(collection);
    EnterFeatureCallbackScope();
    pending->callback(&result, pending->userData);
    ExitFeatureCallbackScope();
}
// [End ndk_image_take_item]

} // namespace

char* DuplicateCString(const char* data, size_t size)
{
    if (data == nullptr) {
        return nullptr;
    }
    char* copy = static_cast<char*>(std::malloc(size + 1));
    if (copy == nullptr) {
        return nullptr;
    }
    std::copy(data, data + size, copy);
    copy[size] = '\0';
    return copy;
}

char* CopyCString(const std::string& value)
{
    return DuplicateCString(value.data(), value.size());
}

Agent& State()
{
    return g_agent;
}

bool InFeatureCallback()
{
    return g_inFeatureCallback;
}

void EnterFeatureCallbackScope()
{
    g_inFeatureCallback = true;
}

void ExitFeatureCallbackScope()
{
    g_inFeatureCallback = false;
}

bool OnUiThread()
{
    std::thread::id recorded;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        recorded = State().uiThreadId;
    }
    // 尚未记录线程基准时（未 Attach），只放行后续以附加检查兜底的路径。
    return recorded == std::thread::id() || std::this_thread::get_id() == recorded;
}

UICAGENT_ErrorCode EnterApi(const char* name, bool requireAttached, bool requireUiThread)
{
    if (InFeatureCallback()) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "%{public}s rejected: reentrant call from a feature callback", name);
        return UICAGENT_E_REENTRANT;
    }
    if (requireUiThread && !OnUiThread()) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "%{public}s rejected: called off the UI thread of the target instance", name);
        return UICAGENT_E_WRONG_THREAD;
    }
    if (requireAttached) {
        bool attached = false;
        bool everAttached = false;
        {
            std::lock_guard<std::mutex> lock(State().lock);
            attached = State().attached;
            everAttached = State().everAttached;
        }
        if (!attached) {
            return everAttached ? UICAGENT_E_DETACHED : UICAGENT_E_NOT_ATTACHED;
        }
    }
    return UICAGENT_OK;
}

ArkUI_ContextHandle SnapshotContext()
{
    return CachedContext();
}

ArkUI_ContextHandle SnapshotInjectionContext()
{
    // 注入管线要求"调用时刻在注入调用栈内新鲜转换"的窗口级上下文：
    // 优先取最近一次 SetInjectContext 设置的句柄（宿主在每个注入类桥接
    // 函数内设置）；其次经提供者获取；最后回退锚点反查。
    ArkUI_ContextHandle callContext = nullptr;
    UICAgent_ContextProvider provider = nullptr;
    void* providerUserData = nullptr;
    ArkUI_NodeHandle anchor = nullptr;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        callContext = State().injectCallContext;
        provider = State().provider;
        providerUserData = State().providerUserData;
        anchor = State().anchor;
    }
    if (callContext != nullptr) {
        return callContext;
    }
    if (provider != nullptr) {
        return static_cast<ArkUI_ContextHandle>(provider(providerUserData));
    }
    if (anchor != nullptr) {
        return OH_ArkUI_GetContextByNode(anchor);
    }
    std::lock_guard<std::mutex> lock(State().lock);
    return State().context;
}

extern "C" UICAGENT_ErrorCode UICAgent_SetContextProvider(UICAgent_ContextProvider provider,
    void* userData)
{
    std::lock_guard<std::mutex> lock(State().lock);
    State().provider = provider;
    State().providerUserData = userData;
    return UICAGENT_OK;
}

extern "C" UICAGENT_ErrorCode UICAgent_SetInjectContext(void* contextHandle)
{
    std::lock_guard<std::mutex> lock(State().lock);
    State().injectCallContext = static_cast<ArkUI_ContextHandle>(contextHandle);
    return UICAGENT_OK;
}

// ---------------------------------------------------------------------------
// 锚点与上下文：Attach / Detach
// ---------------------------------------------------------------------------

// 替换式重挂的前置清理：取走旧锚点并复位挂载状态，随后从旧宿主移除并销毁。
void DisposePreviousAnchor()
{
    ArkUI_NodeContentHandle oldContent = nullptr;
    ArkUI_NodeHandle oldAnchor = nullptr;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        oldContent = State().content;
        oldAnchor = State().anchor;
        State().attached = false;
        State().content = nullptr;
        State().anchor = nullptr;
        State().context = nullptr;
    }
    if (oldAnchor == nullptr) {
        return;
    }
    if (oldContent != nullptr) {
        (void)OH_ArkUI_NodeContent_RemoveNode(oldContent, oldAnchor);
    }
    ArkUI_NativeNodeAPI_1* api = nullptr;
    if (QueryNodeApi(api)) {
        api->disposeNode(oldAnchor);
    }
}

// 提交新挂载状态：置位挂载/历史标记，并记录UI线程基准。
void CommitAttachedState(ArkUI_NodeContentHandle content, ArkUI_NodeHandle anchor,
    ArkUI_ContextHandle context)
{
    std::lock_guard<std::mutex> lock(State().lock);
    State().attached = true;
    State().everAttached = true;
    State().content = content;
    State().anchor = anchor;
    State().context = context;
    // Attach 契约要求在UI线程调用：以本线程作为该UI实例的线程基准。
    State().uiThreadId = std::this_thread::get_id();
}

extern "C" UICAGENT_ErrorCode UICAgent_Attach(void* nodeContentHandle)
{
    auto entered = EnterApi("Attach", false, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    ArkUI_NodeContentHandle content = static_cast<ArkUI_NodeContentHandle>(nodeContentHandle);
    if (content == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }

    {
        std::lock_guard<std::mutex> lock(State().lock);
        if (State().attached && State().content == content) {
            return UICAGENT_OK; // 同句柄重复 Attach：幂等。
        }
    }

    // 替换式重挂：先移除并销毁旧锚点，防泄漏、防残留节点。
    DisposePreviousAnchor();
    ClearRebuildRegistry();
    ClearPendingPixelmaps();

    ArkUI_NativeNodeAPI_1* api = nullptr;
    if (!QueryNodeApi(api)) {
        return UICAGENT_E_API_FAIL;
    }
    // [Start ndk_image_anchor]
    // 采集接口需要目标页面的ArkUI上下文，而ArkTS中声明的节点不对外暴露上下文。
    // 页面因此通过NodeContent挂载一个小的native节点，特性再从该节点反查上下文。
    ArkUI_NodeHandle anchor = api->createNode(ARKUI_NODE_COLUMN);
    if (anchor == nullptr || OH_ArkUI_NodeContent_AddNode(content, anchor) != 0) {
        // 节点未能挂载到页面内容中，此处直接释放，而不等待移除时释放。
        if (anchor != nullptr) {
            api->disposeNode(anchor);
        }
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "cannot host the anchor node on the provided NodeContent");
        return UICAGENT_E_API_FAIL;
    }
    // [End ndk_image_anchor]

    // [Start ui_change_event_context]
    ArkUI_ContextHandle context = GetContextFromAnchor(anchor);
    if (context == nullptr) {
        (void)OH_ArkUI_NodeContent_RemoveNode(content, anchor);
        api->disposeNode(anchor);
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "cannot obtain the ArkUI context from the anchor node");
        return UICAGENT_E_API_FAIL;
    }
    // [End ui_change_event_context]

    CommitAttachedState(content, anchor, context);
    // 锚点重挂即页面就绪信号：自动演示等待跳转时由此推进。
    NotifyDemoAttached();
    return UICAGENT_OK;
}

extern "C" UICAGENT_ErrorCode UICAgent_Detach(void)
{
    auto entered = EnterApi("Detach", false, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    // 先收敛在途异步流程：置取消标志并清理演示状态，注销全部订阅。
    g_demoCancel.store(true);
    StopDemoInternal();
    (void)UICAgent_UnregisterContentChange();
    (void)UICAgent_UnregisterInteractionObserver();
    ClearRebuildRegistry();
    ClearPendingPixelmaps();

    ArkUI_NodeContentHandle content = nullptr;
    ArkUI_NodeHandle anchor = nullptr;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        content = State().content;
        anchor = State().anchor;
        State().attached = false;
        State().content = nullptr;
        State().anchor = nullptr;
        State().context = nullptr;
        State().pageTextJson.clear();
        State().lastTreeJson.clear();
        State().collectedTexts.clear();
    }
    if (anchor != nullptr) {
        if (content != nullptr) {
            (void)OH_ArkUI_NodeContent_RemoveNode(content, anchor);
        }
        ArkUI_NativeNodeAPI_1* api = nullptr;
        if (QueryNodeApi(api)) {
            api->disposeNode(anchor);
        }
    }
    g_demoCancel.store(false);
    return UICAGENT_OK;
}

// ---------------------------------------------------------------------------
// 控件树采集
// ---------------------------------------------------------------------------

UICAGENT_ErrorCode CollectTreeInternalSync(const UICAgent_TreeOptions& options, std::string& json)
{
    const auto context = CachedContext();
    if (context == nullptr) {
        return UICAGENT_E_NOT_ATTACHED;
    }
    return CollectTreeSyncInternal(options, context, json);
}

extern "C" UICAGENT_ErrorCode UICAgent_CollectTreeSync(const UICAgent_TreeOptions* opts, UICAgent_TreeResult** result)
{
    auto entered = EnterApi("CollectTreeSync", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (opts == nullptr || result == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    if (opts->visibleOnly == 0 && opts->filterOccluded != 0) {
        return UICAGENT_E_INVALID_ARG; // 全量树不支持遮挡过滤。
    }
    if (State().treeBusy.exchange(true)) {
        OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "collectTreeSync busy rejected");
        return UICAGENT_E_BUSY; // 同类请求在途：安全拒绝，不排队不等待。
    }
    std::string json;
    const auto code = CollectTreeInternalSync(*opts, json);
    State().treeBusy.store(false);
    if (code != UICAGENT_OK) {
        return code;
    }
    UICAgent_TreeConfig config {};
    config.treeMode = opts->visibleOnly != 0 ? 1 : 0;
    config.filterLayout = opts->filterLayout != 0;
    config.filterOccluded = opts->filterOccluded != 0;
    config.occlusionThreshold = opts->occlusionThreshold;
    config.interaction = opts->interaction != 0;
    config.accessibility = opts->accessibility != 0;
    config.visual = opts->visual != 0;
    config.functional = opts->functional != 0;
    auto* built = new (std::nothrow) UICAgent_TreeResult();
    if (built == nullptr) {
        return UICAGENT_E_API_FAIL;
    }
    FillTreeResult(built, config, json);
    if (built->json == nullptr) {
        delete built;
        return UICAGENT_E_API_FAIL;
    }
    *result = built;
    return UICAGENT_OK;
}

// 受理检查：线程/重入/参数/在途判定与请求构建，失败时已在途标志已复位。
UICAGENT_ErrorCode PrepareTreeRequest(const UICAgent_TreeOptions* opts, Request& request,
    ArkUI_ContextHandle& context)
{
    if (opts->visibleOnly == 0 && opts->filterOccluded != 0) {
        return UICAGENT_E_INVALID_ARG;
    }
    if (State().treeBusy.exchange(true)) {
        OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG, "collectTree async busy rejected");
        return UICAGENT_E_BUSY; // 同类请求在途：安全拒绝，不排队不等待。
    }
    request = CreateTreeRequest(*opts);
    if (!request) {
        State().treeBusy.store(false);
        return UICAGENT_E_API_FAIL;
    }
    context = CachedContext();
    if (context == nullptr) {
        State().treeBusy.store(false);
        return UICAGENT_E_NOT_ATTACHED;
    }
    return UICAGENT_OK;
}

// [Start ui_tree_async]
// 异步采集：受理后立即返回，结果经完成回调在UI线程送达。
// 请求对象在本函数返回后不再使用，可安全销毁。
UICAGENT_ErrorCode SubmitTreeRequest(const UICAgent_TreeOptions* opts, ArkUI_ContextHandle context,
    Request& request, UICAgent_TreeCallback cb, void* userData)
{
    auto* pending = new (std::nothrow) TreePending();
    uint64_t requestId = 0;
    if (pending == nullptr) {
        // 分配失败时复位在途标志，否则一次OOM后同类采集永久BUSY。
        State().treeBusy.store(false);
        return UICAGENT_E_API_FAIL;
    }
    pending->callback = cb;
    pending->userData = userData;
    pending->config.treeMode = opts->visibleOnly != 0 ? 1 : 0;
    pending->config.filterLayout = opts->filterLayout != 0;
    pending->config.filterOccluded = opts->filterOccluded != 0;
    pending->config.occlusionThreshold = opts->occlusionThreshold;
    pending->config.interaction = opts->interaction != 0;
    pending->config.accessibility = opts->accessibility != 0;
    pending->config.visual = opts->visual != 0;
    pending->config.functional = opts->functional != 0;
    const ArkUI_ErrorCode code = OH_ArkUI_NativeModule_UIAgentGetTreeJsonAsync(context, request.get(),
        OH_ARKUI_NATIVE_MODULE_UI_JSON_COMPACT, OnTreeComplete, pending, &requestId);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        // 请求被拒绝：不会再收到回调，直接返回受理失败并释放在途标志。
        delete pending;
        State().treeBusy.store(false);
        return UICAGENT_E_API_FAIL;
    }
    return UICAGENT_OK;
}
// [End ui_tree_async]

extern "C" UICAGENT_ErrorCode UICAgent_CollectTree(const UICAgent_TreeOptions* opts, UICAgent_TreeCallback cb,
    void* userData)
{
    auto entered = EnterApi("CollectTree", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (opts == nullptr || cb == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    Request request(nullptr, OH_ArkUI_NativeModule_UIAgentTreeRequestDestroy);
    ArkUI_ContextHandle context = nullptr;
    const auto prepared = PrepareTreeRequest(opts, request, context);
    if (prepared != UICAGENT_OK) {
        return prepared;
    }
    return SubmitTreeRequest(opts, context, request, cb, userData);
}

extern "C" void UICAgent_FreeTreeResult(UICAgent_TreeResult* result)
{
    if (result == nullptr) {
        return;
    }
    std::free(result->json);
    result->json = nullptr;
    delete result;
}

// ---------------------------------------------------------------------------
// 页面文本采集
// ---------------------------------------------------------------------------

UICAGENT_ErrorCode CollectPageTextInternal(std::string& json)
{
    const auto context = CachedContext();
    if (context == nullptr) {
        return UICAGENT_E_NOT_ATTACHED;
    }
    // [Start ui_agent_get_page_text]
    // 页面文本为同步采集接口：在目标UI实例的UI线程调用，
    // 结果以JSON形式返回每个文本项的内容、节点ID与位置。
    OH_ArkUI_NativeModule_UIJsonWrapper* pageText = nullptr;
    ArkUI_ErrorCode code = OH_ArkUI_NativeModule_UIAgentGetPageText(context, &pageText);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        return UICAGENT_E_API_FAIL;
    }
    // [End ui_agent_get_page_text]
    return ReadAndReleasePageText(pageText, json) == ARKUI_ERROR_CODE_NO_ERROR ? UICAGENT_OK :
        UICAGENT_E_API_FAIL;
}

// [Start ui_page_text_collect_in_ui]
// 公共入口：线程与重入检查后同步采集，结果为堆副本，
// 由调用方经 UICAgent_FreePageText 释放；同时刷新重建用的文本缓存。
extern "C" UICAGENT_ErrorCode UICAgent_CollectPageText(char** json)
{
    auto entered = EnterApi("CollectPageText", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (json == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    std::string text;
    const auto code = CollectPageTextInternal(text);
    if (code != UICAGENT_OK) {
        return code;
    }
    {
        std::lock_guard<std::mutex> lock(State().lock);
        State().pageTextJson = text;
    }
    *json = CopyCString(text);
    return *json == nullptr ? UICAGENT_E_API_FAIL : UICAGENT_OK;
}
// [End ui_page_text_collect_in_ui]

extern "C" void UICAgent_FreePageText(char* json)
{
    std::free(json);
}

// ---------------------------------------------------------------------------
// 节点图片采集
// ---------------------------------------------------------------------------

// [Start ndk_image_collect]
// 按节点ID批量异步采集图片：可从任意线程提交，回调在目标UI实例的UI线程执行。
// 受理结果经返回码同步给出；结果项经回调送达，接收方负责释放。
UICAGENT_ErrorCode CollectImagesInternal(const unsigned long long* nodeIds, unsigned count,
    UICAgent_ImageCallback cb, void* userData)
{
    if (nodeIds == nullptr || count == 0 || cb == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    if (State().imageBusy.exchange(true)) {
        return UICAGENT_E_BUSY; // 同类请求在途：安全拒绝，不排队不等待。
    }
    const auto context = CachedContext();
    if (context == nullptr) {
        State().imageBusy.store(false);
        return UICAGENT_E_NOT_ATTACHED;
    }
    auto* pending = new (std::nothrow) ImagePending();
    if (pending == nullptr) {
        State().imageBusy.store(false);
        return UICAGENT_E_API_FAIL;
    }
    pending->callback = cb;
    pending->userData = userData;
    pending->nodeIds.reserve(count);
    for (unsigned index = 0; index < count; ++index) {
        pending->nodeIds.push_back(static_cast<int32_t>(nodeIds[index]));
    }
    // 框架会在本函数返回前复制节点ID，pending持有自己的副本。
    const auto code = OH_ArkUI_NativeModule_GetImagesByNodeIdAsync(context, pending->nodeIds.data(),
        static_cast<uint32_t>(pending->nodeIds.size()), OnImages, pending);
    if (code != ARKUI_ERROR_CODE_NO_ERROR) {
        delete pending;
        State().imageBusy.store(false);
        return UICAGENT_E_API_FAIL;
    }
    return UICAGENT_OK;
}
// [End ndk_image_collect]

extern "C" UICAGENT_ErrorCode UICAgent_CollectImages(const unsigned long long* nodeIds, unsigned count,
    UICAgent_ImageCallback cb, void* userData)
{
    auto entered = EnterApi("CollectImages", true, false);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    return CollectImagesInternal(nodeIds, count, cb, userData);
}

extern "C" void UICAgent_FreeImageResult(UICAgent_ImageResult* result)
{
    if (result == nullptr) {
        return;
    }
    for (unsigned index = 0; index < result->count; ++index) {
        OH_PixelmapNative* pixelmap = static_cast<OH_PixelmapNative*>(result->items[index].pixelmap);
        if (pixelmap != nullptr) {
            OH_PixelmapNative_Destroy(&pixelmap);
            result->items[index].pixelmap = nullptr;
        }
    }
    std::free(result->items);
    result->items = nullptr;
    result->count = 0;
}

} // namespace uicagent
