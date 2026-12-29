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

#ifndef UIC_AGENT_INTERNAL_H
#define UIC_AGENT_INTERNAL_H

#include "uic_agent.h"

#include "arkui/drawable_descriptor.h"
#include "arkui/native_interface.h"
#include "arkui/native_node.h"
#include "arkui/native_node_napi.h"
#include "arkui/ui_info_collection.h"
#include "arkui/ui_json_wrapper.h"
#include "arkui/ui_event_injection.h"
#include "hilog/log.h"
#include "multimedia/image_framework/image/pixelmap_native.h"

#include <atomic>
#include <condition_variable>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace uicagent {

constexpr unsigned int SAMPLE_LOG_DOMAIN = 0xF811;
constexpr char SAMPLE_LOG_TAG[] = "[Sample_UIInfoCollectionInteraction]";

/*
 * 特性共享状态。仅一把互斥锁、微秒级临界区；
 * 持锁不调用用户回调，持锁不调用 ArkUI C API（见健壮性设计 010.2）。
 */
struct Agent {
    std::mutex lock;

    // 锚点与上下文：Attach 替换式重挂，当前 NodeContent 同时是重建挂载目标。
    bool attached = false;
    // 历史挂载标记：Detach 清空锚点与上下文后仍保留，用于区分
    // "尚未 Attach"（E_NOT_ATTACHED）与"已 Attach 后 Detach"（E_DETACHED）。
    bool everAttached = false;
    ArkUI_NodeContentHandle content = nullptr;
    ArkUI_NodeHandle anchor = nullptr;
    ArkUI_ContextHandle context = nullptr;       // 锚点反查：用于采集与事件订阅。
    UICAgent_ContextProvider provider = nullptr; // 注入上下文提供者（宿主注册）。
    void* providerUserData = nullptr;
    ArkUI_ContextHandle injectCallContext = nullptr; // 最近一次注入调用栈内设置的句柄。
    std::thread::id uiThreadId = std::thread::id();

    // 同类请求在途标志：重入安全拒绝（E_BUSY），不排队不等待。
    std::atomic<bool> treeBusy {false};
    std::atomic<bool> imageBusy {false};

    // 页面变化事件订阅（changeRecord 指向 ChangeRecord，随注销释放）。
    uint64_t changeSubscriptionId = 0;
    UICAgent_ChangeOptions changeOptions {};
    UICAgent_ChangeCallback changeCallback = nullptr;
    void* changeUserData = nullptr;
    void* changeRecord = nullptr;
    // 各事件类型待配对的开始时间戳，用于计算周期时长。
    uint64_t changeStartTimestamps[5] = {0, 0, 0, 0, 0};

    // 全局手势观察者（record 指向 GestureRecord，随注销释放）。
    uint32_t gestureObserverId = 0;
    void* gestureRecord = nullptr;

    // 自动演示运行标志。
    std::atomic<bool> demoRunning {false};

    // 最近一次页面文本 JSON（重建来源之一）。
    std::string pageTextJson;
    // 最近一次采集树 JSON（重建文本精选的 compid 匹配源）。
    std::string lastTreeJson;
    // 文本精选：步骤④提取 compid→nodeId，步骤⑥按 nodeId 匹配页面文本，步骤⑧直接重建。
    // 每项：{compid, nodeId, content}，来自源面板可标识文本组件。
    struct CollectedText {
        char compid[64];
        unsigned long long nodeId;
        char content[128];
    };
    std::vector<CollectedText> collectedTexts;

    // 重建登记（输出）：节点、描述符与已消费的PixelMap，随清理释放。
    ArkUI_NodeContentHandle rebuildContent = nullptr;
    std::vector<ArkUI_NodeHandle> rebuildNodes;
    std::vector<ArkUI_DrawableDescriptor*> rebuildDescriptors;
    std::vector<OH_PixelmapNative*> rebuildPixelmaps;
    // 待重建PixelMap（输入）：来自图片采集，重建消费后转入输出登记。
    std::vector<OH_PixelmapNative*> pendingPixelmaps;
};

Agent& State();

// 线程亲和检查：与 Attach 记录的 UI 线程一致才放行。
bool OnUiThread();

// 重入防护：特性回调分发期间置位，公共入口检测到则返回 E_REENTRANT。
bool InFeatureCallback();
void EnterFeatureCallbackScope();
void ExitFeatureCallbackScope();

// 公共入口统一封装：线程检查 + 重入检查 + 锚点可用性检查。
UICAGENT_ErrorCode EnterApi(const char* name, bool requireAttached, bool requireUiThread);

// 锁内快照当前上下文（出锁后使用；页面/窗口销毁导致失效由底层拒绝）。
ArkUI_ContextHandle SnapshotContext();

// 注入专用上下文（宿主递交；未递交时回退锚点上下文）。
ArkUI_ContextHandle SnapshotInjectionContext();

// 自动演示专用的内部采集与重建入口（不经公共检查，供回调内推进状态机）。
// 重建的对比统计经出参下发（统计由宿主以日志/资源文案展示，特性不持有UI文案）。
UICAGENT_ErrorCode CollectImagesInternal(const unsigned long long* nodeIds, unsigned count,
    UICAgent_ImageCallback cb, void* userData);
UICAGENT_ErrorCode RebuildInternal(void* nodeContentHandle, size_t* textMatched, size_t* totalTexts,
    size_t* imageCount);

// 堆上复制 C 字符串（含结尾0），失败返回nullptr；由调用方 std::free。
char* DuplicateCString(const char* data, size_t size);

// 内部同步采集（自动演示使用，直接填充结果，不占用公共回调契约）。
UICAGENT_ErrorCode CollectTreeInternalSync(const UICAgent_TreeOptions& opts, std::string& json);
UICAGENT_ErrorCode CollectPageTextInternal(std::string& json);

// 内部注入（自动演示使用）。
UICAGENT_ErrorCode InjectClickInternal(float x, float y);
UICAGENT_ErrorCode InjectCommandInternal(const char* compid, const char* commandJson,
    OH_ArkUI_NativeModule_UIEventInjectionCallback onComplete, void* userData);

// 重建登记维护（rebuilder 使用）。
void ClearRebuildRegistry();

// 把图片采集结果中的 pixelmap 转入重建登记（取出后置空，接收方无需再释放）。
void RegisterRebuildImages(UICAgent_ImageResult* result);

// 清理待重建PixelMap（Detach/过期数据）。
void ClearPendingPixelmaps();

// 自动演示内部停止（Detach 复用；不经过公共入口检查）。
void StopDemoInternal();

// Attach 通知：舞台页挂载即视为注入点击触发的跳转完成（本版本Agent注入的
// 导航不产生内容变化事件，Attach 是可靠的事件驱动信号）。
void NotifyDemoAttached();

// 原子取消标志：StopAutoDemo / Detach 置位，在途回调收敛后清理。
extern std::atomic<bool> g_demoCancel;

} // namespace uicagent

#endif // UIC_AGENT_INTERNAL_H
