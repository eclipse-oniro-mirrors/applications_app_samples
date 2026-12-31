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

#include <chrono>
#include <condition_variable>
#include <memory>
#include <new>
#include <string>
#include <thread>

namespace uicagent {

namespace {

constexpr unsigned DEFAULT_STEP_TIMEOUT_MS = 5000;
constexpr unsigned DEFAULT_STEP_DELAY_MS = 1200;
// 注入点击的有限重试次数：本版本注入触摸存在间歇性失效，超时后重采集并重注入。
constexpr unsigned MAX_CLICK_RETRIES = 3;

// 步骤进度上报的失败阶段码（0=开始，1=完成）。
constexpr int DEMO_PHASE_FAIL = 2;

// 有界拷贝字符串到定长字符数组：超长截断并保证结尾0。
template <size_t N>
void CopyBounded(const std::string& value, char (&target)[N])
{
    const size_t copied = value.copy(target, N - 1);
    target[copied] = '\0';
}

// 步骤序号（与设计 013 一致）。
constexpr int STEP_COLLECT = 1;      // 采集控件树并定位跳转目标
constexpr int STEP_CLICK = 2;        // 注入点击触发页面跳转
constexpr int STEP_WAIT_CHANGE = 3;  // 等待页面变化事件
constexpr int STEP_RECOGNIZE = 4;    // 重新采集并识别新页面
constexpr int STEP_SET_TEXT = 5;     // 注入 setText 指令
constexpr int STEP_COLLECT_TEXT = 6; // 采集页面文本
constexpr int STEP_COLLECT_IMAGES = 7; // 采集节点图片
constexpr int STEP_REBUILD = 8;      // 原生节点重建并显示

// 每步的当前操作与预期结果文案不随步骤下发：特性只上报步骤码（1~8），
// 本地化叙事文案由宿主在自身资源层按步骤码维护（特性不持有UI文案）。

// 单一待决事件：同一时刻只有一种定时（超时监测或步间延时推进）。
enum ScheduledKind {
    SCHEDULE_NONE = 0,
    SCHEDULE_TIMEOUT,     // 等待类步骤的超时监测。
    SCHEDULE_STEP_ADVANCE // 步间延时到期后推进下一步。
};

// 演示上下文：整个闭环期间存活，停止/完成/失败时释放。
struct DemoContext {
    UICAgent_DemoProgressCallback progress = nullptr;
    void* userData = nullptr;
    std::string clickCompid;
    std::string pageMarkCompid;
    std::string inputCompid;
    std::string inputText;
    std::string imageCompid;
    unsigned stepTimeoutMs = DEFAULT_STEP_TIMEOUT_MS;
    unsigned stepDelayMs = DEFAULT_STEP_DELAY_MS;
    int step = 0;
    unsigned clickRetries = 0;
    uint64_t changeSubscriptionId = 0;
    // 最近一次（新页面）采集树，供后续 compid 查找复用。
    std::string lastTreeJson;

    // 定时器：后台线程仅负责计时与投递，推进全部在 UI 线程完成。
    // 同一时刻只承载一种待决事件（超时监测或步间延时推进）。
    std::mutex watchdogMutex;
    std::condition_variable watchdogCv;
    std::chrono::steady_clock::time_point deadline;
    int scheduledKind = SCHEDULE_NONE;
    int nextStep = 0;
    bool watchdogStop = false;
    bool watchdogRunning = false;
    std::thread watchdogThread;
};

DemoContext* g_demo = nullptr;

// 前向声明：状态机推进函数相互引用，全部定义在本文件内。
void FailDemo(DemoContext* demo, UICAGENT_ErrorCode code, const char* detail);
void OnDemoCommandComplete(DemoContext* demo, int resultCode);
void OnDemoImagesComplete(DemoContext* demo, UICAgent_ImageResult* result);
void AdvanceDemoToRecognize(DemoContext* demo);
void OnDemoStepTimeout(DemoContext* demo);
void AdvanceDemoStep(DemoContext* demo, int step);

DemoContext* CurrentDemo()
{
    std::lock_guard<std::mutex> lock(State().lock);
    return g_demo;
}

void Report(DemoContext* demo, int step, int phase, UICAGENT_ErrorCode result, const char* detail)
{
    if (demo == nullptr || demo->progress == nullptr) {
        return;
    }
    UICAgent_DemoStep stepInfo {};
    stepInfo.step = step;
    stepInfo.phase = phase;
    stepInfo.result = result;
    stepInfo.detail = detail;
    EnterFeatureCallbackScope();
    demo->progress(&stepInfo, demo->userData);
    ExitFeatureCallbackScope();
}

void ScheduleTimeout(DemoContext* demo)
{
    std::lock_guard<std::mutex> lock(demo->watchdogMutex);
    demo->deadline = std::chrono::steady_clock::now() +
        std::chrono::milliseconds(demo->stepTimeoutMs);
    demo->scheduledKind = SCHEDULE_TIMEOUT;
    demo->watchdogCv.notify_all();
}

void ScheduleAdvance(DemoContext* demo, int step)
{
    std::lock_guard<std::mutex> lock(demo->watchdogMutex);
    demo->deadline = std::chrono::steady_clock::now() +
        std::chrono::milliseconds(demo->stepDelayMs);
    demo->scheduledKind = SCHEDULE_STEP_ADVANCE;
    demo->nextStep = step;
    demo->watchdogCv.notify_all();
}

// 看门狗投递到UI线程的定时事件（到期处理经PostUITask转交）。
struct PostedEvent {
    DemoContext* demo;
    int kind;
    int nextStep;
};

// 等待到期限或被唤醒；返回true表示线程应退出（watchdogStop）。
// 到期时取出待决事件（kind/nextStep）；被提前唤醒则保持NONE，由循环顶重新等待。
bool WaitForScheduledEvent(DemoContext* demo, int& kind, int& nextStep)
{
    std::unique_lock<std::mutex> lock(demo->watchdogMutex);
    if (demo->watchdogStop) {
        return true;
    }
    if (demo->watchdogCv.wait_until(lock, demo->deadline) != std::cv_status::timeout ||
        std::chrono::steady_clock::now() < demo->deadline) {
        return demo->watchdogStop; // 被重置或唤醒：按新期限继续等待。
    }
    kind = demo->scheduledKind;
    nextStep = demo->nextStep;
    demo->scheduledKind = SCHEDULE_NONE;
    return demo->watchdogStop;
}

// 看门狗定时事件在UI线程的处理：步进推进或等待步骤超时。
void HandleWatchdogEvent(void* data)
{
    std::unique_ptr<PostedEvent> posted(static_cast<PostedEvent*>(data));
    auto* timedOut = posted->demo;
    if (CurrentDemo() != timedOut) {
        return; // 旧演示遗留任务：忽略。
    }
    if (posted->kind == SCHEDULE_STEP_ADVANCE) {
        AdvanceDemoStep(timedOut, posted->nextStep);
        return;
    }
    if (posted->kind == SCHEDULE_TIMEOUT) {
        // 仅在等待类步骤上生效：步骤已正常推进的超时任务视为过期。
        const int waitingSteps[] = {STEP_WAIT_CHANGE, STEP_SET_TEXT, STEP_COLLECT_IMAGES};
        for (int waiting : waitingSteps) {
            if (timedOut->step == waiting) {
                OnDemoStepTimeout(timedOut);
                return;
            }
        }
    }
}

// 投递后等待下一事件调度；返回true表示线程应退出。
// 竞态修复：投递UITask后到进入wait前，若UI线程已调度新事件
// （notify在本线程等待前发出，构成丢失唤醒），此时不进入
// 无限等待，直接回到循环顶按新期限wait_until。
bool WaitAfterPostedEvent(DemoContext* demo)
{
    std::unique_lock<std::mutex> lock(demo->watchdogMutex);
    if (demo->watchdogStop) {
        return true;
    }
    if (demo->scheduledKind == SCHEDULE_NONE) {
        demo->watchdogCv.wait(lock);
    }
    return demo->watchdogStop;
}

void WatchdogLoop(DemoContext* demo)
{
    const auto context = SnapshotContext();
    if (context == nullptr) {
        return;
    }
    // 线程不退出（直到停止）：等待下一个事件被调度（重置期限并唤醒），
    // 停止/清理会置位watchdogStop，从而支持多轮定时。
    bool stopped = false;
    while (!stopped) {
        int kind = SCHEDULE_NONE;
        int nextStep = 0;
        stopped = WaitForScheduledEvent(demo, kind, nextStep);
        if (stopped || kind == SCHEDULE_NONE) {
            continue;
        }
        // 定时到期：经PostUITask把处理投递回UI线程，线程自身不触碰演示状态。
        auto* posted = new (std::nothrow) PostedEvent{demo, kind, nextStep};
        if (posted == nullptr) {
            continue;
        }
        if (OH_ArkUI_PostUITask(context, posted, HandleWatchdogEvent) != ARKUI_ERROR_CODE_NO_ERROR) {
            // 投递失败：销毁事件防止泄漏，本周期事件丢弃（超时/推进由上层重试兜底）。
            delete posted;
        }
        stopped = WaitAfterPostedEvent(demo);
    }
}

void StartWatchdog(DemoContext* demo)
{
    std::lock_guard<std::mutex> lock(demo->watchdogMutex);
    if (demo->watchdogRunning) {
        return;
    }
    demo->watchdogStop = false;
    demo->watchdogRunning = true;
    demo->watchdogThread = std::thread(WatchdogLoop, demo);
}

void StopWatchdog(DemoContext* demo)
{
    {
        std::lock_guard<std::mutex> lock(demo->watchdogMutex);
        demo->watchdogStop = true;
        demo->watchdogCv.notify_all();
    }
    if (demo->watchdogThread.joinable()) {
        demo->watchdogThread.join();
    }
    std::lock_guard<std::mutex> lock(demo->watchdogMutex);
    demo->watchdogRunning = false;
}

void CleanupDemo(DemoContext* demo)
{
    StopWatchdog(demo);
    const uint64_t subscriptionId = demo->changeSubscriptionId;
    if (subscriptionId != 0) {
        const auto context = SnapshotContext();
        if (context != nullptr) {
            (void)OH_ArkUI_NativeModule_UnRegisterUIContentChangeEvent(context, subscriptionId);
        }
    }
    {
        std::lock_guard<std::mutex> lock(State().lock);
        if (g_demo == demo) {
            g_demo = nullptr;
        }
        State().demoRunning.store(false);
    }
    delete demo;
}

// 演示自身的页面变化回调（只关注页面结束事件，作为注入点击后的跳转信号）。
void OnDemoContentChange(const OH_ArkUI_NativeModule_UIContentChangeEvent* event, void* userData)
{
    auto* demo = static_cast<DemoContext*>(userData);
    if (demo == nullptr || CurrentDemo() != demo) {
        return;
    }
    OH_ArkUI_NativeModule_UIContentChangeEventType type = OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_START;
    if (OH_ArkUI_NativeModule_UIContentChangeEventGetType(event, &type) != ARKUI_ERROR_CODE_NO_ERROR) {
        return;
    }
    if (demo->step != STEP_WAIT_CHANGE || type != OH_ARKUI_NATIVEMODULE_EVENT_PAGE_CHANGE_END) {
        return;
    }
    // 步骤3完成：页面变化事件到达，经步间延时推进步骤④⑤。
    Report(demo, STEP_WAIT_CHANGE, 1, UICAGENT_OK, "page change event received");
    ScheduleAdvance(demo, STEP_RECOGNIZE);
}

// 步骤4与5：重新采集识别新页面并注入 setText。
// 与步骤3完成信号同栈连排（无步间延时）：注入与触发它的调用栈绑定。
void AdvanceDemoToRecognize(DemoContext* demo)
{
    // 步骤4：重新采集并识别新页面（替代用户目视确认）。
    demo->step = STEP_RECOGNIZE;
    Report(demo, STEP_RECOGNIZE, 0, UICAGENT_OK, "recollect and recognize the new page");
    UICAgent_TreeOptions options {};
    std::string treeJson;
    if (CollectTreeInternalSync(options, treeJson) != UICAGENT_OK) {
        FailDemo(demo, UICAGENT_E_API_FAIL, "cannot recollect the tree");
        return;
    }
    demo->lastTreeJson = treeJson;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        State().lastTreeJson = treeJson; // 供重建文本精选匹配。
    }
    JsonValue root;
    if (!ParseTreeEnvelope(treeJson.data(), treeJson.size(), root) ||
        FindNodeByCompid(root, demo->pageMarkCompid) == nullptr) {
        FailDemo(demo, UICAGENT_E_INVALID_ARG, "page mark is missing: recognition failed");
        return;
    }
    Report(demo, STEP_RECOGNIZE, 1, UICAGENT_OK, "new page recognized by the page mark");

    // 步骤④附加：提取源面板可标识文本组件的 compid→nodeId 映射，
    // 步骤⑥按此匹配页面文本，步骤⑧直接消费精选结果。
    {
        std::vector<std::pair<std::string, unsigned long long>> compidNodes;
        const JsonValue* treeInfo = root.Find("treeInfo");
        WalkTreeForCompid(treeInfo, compidNodes);
        std::lock_guard<std::mutex> lock(State().lock);
        State().collectedTexts.clear();
        for (const auto& [cid, nid] : compidNodes) {
            Agent::CollectedText item {};
            CopyBounded(cid, item.compid);
            item.nodeId = nid;
            State().collectedTexts.push_back(item);
        }
    }

    // 步骤5：注入 setText 指令（替代用户输入）。与步骤4同栈连排。
    demo->step = STEP_SET_TEXT;
    Report(demo, STEP_SET_TEXT, 0, UICAGENT_OK, "inject the setText command");
    const std::string command = BuildSetTextCommand(demo->inputText.c_str());
    ScheduleTimeout(demo);
    const auto code = InjectCommandInternal(demo->inputCompid.c_str(), command.c_str(),
        [](OH_ArkUI_NativeModule_UIEventInjection_ResultCode resultCode, void* userData) {
            auto* pending = static_cast<DemoContext*>(userData);
            if (pending == nullptr || CurrentDemo() != pending) {
                return;
            }
            OnDemoCommandComplete(pending, static_cast<int>(resultCode));
        }, demo);
    if (code != UICAGENT_OK) {
        FailDemo(demo, code, "cannot submit the setText command");
    }
}

void OnDemoCommandComplete(DemoContext* demo, int resultCode)
{
    if (demo->step != STEP_SET_TEXT) {
        return;
    }
    if (resultCode != 0) {
        FailDemo(demo, UICAGENT_E_API_FAIL, "setText command failed");
        return;
    }
    Report(demo, STEP_SET_TEXT, 1, UICAGENT_OK, "setText command completed");
    // 步骤5完成后经步间延时推进步骤6（采集类步骤不受调用栈约束）。
    ScheduleAdvance(demo, STEP_COLLECT_TEXT);
}

// 步进序列器：步间延时到期后推进的同步执行步骤。
// 步骤3：等待页面变化（替代用户观察跳转完成）。
void RunStepWaitChange(DemoContext* demo)
{
    demo->step = STEP_WAIT_CHANGE;
    Report(demo, STEP_WAIT_CHANGE, 0, UICAGENT_OK, "wait for the page change event");
    ScheduleTimeout(demo);
}

// 按 nodeId 匹配：将步骤④登记的 compid→nodeId 与页面文本的 texts[].id
// 对应，填入 content 形成精选结果。
void MatchCollectedTextContents(const std::string& pageText)
{
    std::vector<PageTextItem> allTexts;
    if (!ParsePageTextItems(pageText.data(), pageText.size(), allTexts)) {
        return;
    }
    std::lock_guard<std::mutex> lock(State().lock);
    for (auto& item : State().collectedTexts) {
        for (const auto& textItem : allTexts) {
            if (textItem.nodeId != item.nodeId) {
                continue;
            }
            CopyBounded(textItem.content, item.content);
            break;
        }
    }
}

// 步骤6：采集页面文本（替代用户阅读），并按步骤④提取的
// compid→nodeId 匹配精选待重建文本。
void RunStepCollectText(DemoContext* demo)
{
    demo->step = STEP_COLLECT_TEXT;
    Report(demo, STEP_COLLECT_TEXT, 0, UICAGENT_OK, "collect the page text");
    std::string pageText;
    if (CollectPageTextInternal(pageText) != UICAGENT_OK) {
        FailDemo(demo, UICAGENT_E_API_FAIL, "cannot collect the page text");
        return;
    }
    {
        std::lock_guard<std::mutex> lock(State().lock);
        State().pageTextJson = pageText;
    }
    MatchCollectedTextContents(pageText);
    Report(demo, STEP_COLLECT_TEXT, 1, UICAGENT_OK, "page text collected");
    ScheduleAdvance(demo, STEP_COLLECT_IMAGES);
}

// 步骤7：采集目标节点图片。
void RunStepCollectImages(DemoContext* demo)
{
    demo->step = STEP_COLLECT_IMAGES;
    Report(demo, STEP_COLLECT_IMAGES, 0, UICAGENT_OK, "collect the node images");
    JsonValue root;
    unsigned long long imageNodeId = 0;
    if (!ParseTreeEnvelope(demo->lastTreeJson.data(), demo->lastTreeJson.size(), root) ||
        !RequireNodeId(root, demo->imageCompid, imageNodeId)) {
        FailDemo(demo, UICAGENT_E_INVALID_ARG, "image target is missing from the collected tree");
        return;
    }
    ScheduleTimeout(demo);
    const auto code = CollectImagesInternal(&imageNodeId, 1, [](UICAgent_ImageResult* result,
        void* userData) {
        auto* pending = static_cast<DemoContext*>(userData);
        if (pending == nullptr || CurrentDemo() != pending) {
            UICAgent_FreeImageResult(result);
            return;
        }
        OnDemoImagesComplete(pending, result);
    }, demo);
    if (code != UICAGENT_OK) {
        FailDemo(demo, code, "cannot submit the image collection");
    }
}

// 步骤8：以原生节点重建相同内容并显示（替代用户手动复制内容）。
void RunStepRebuild(DemoContext* demo)
{
    demo->step = STEP_REBUILD;
    Report(demo, STEP_REBUILD, 0, UICAGENT_OK, "rebuild the collected content with native nodes");
    size_t textMatched = 0;
    size_t totalTexts = 0;
    size_t imageCount = 0;
    const auto code = RebuildInternal(nullptr, &textMatched, &totalTexts, &imageCount);
    if (code != UICAGENT_OK) {
        FailDemo(demo, code, "cannot rebuild the content");
        return;
    }
    // 对比统计随完成事件下发（英文日志文本，宿主经步骤日志展示）。
    const std::string detail = "rebuilt content displayed: texts " + std::to_string(textMatched) +
        "/" + std::to_string(totalTexts) + " matched, images " + std::to_string(imageCount);
    Report(demo, STEP_REBUILD, 1, UICAGENT_OK, detail.c_str());
    CleanupDemo(demo);
}

// 步进序列器：步间延时到期后推进的同步执行步骤。
void AdvanceDemoStep(DemoContext* demo, int step)
{
    switch (step) {
        case STEP_WAIT_CHANGE:
            RunStepWaitChange(demo);
            return;
        case STEP_RECOGNIZE:
            // 步骤④+⑤：重新采集识别新页面并注入 setText（同栈连排）。
            AdvanceDemoToRecognize(demo);
            return;
        case STEP_COLLECT_TEXT:
            RunStepCollectText(demo);
            return;
        case STEP_COLLECT_IMAGES:
            RunStepCollectImages(demo);
            return;
        case STEP_REBUILD:
            RunStepRebuild(demo);
            return;
        default:
            return;
    }
}

void OnDemoImagesComplete(DemoContext* demo, UICAgent_ImageResult* result)
{
    if (demo->step != STEP_COLLECT_IMAGES) {
        UICAgent_FreeImageResult(result);
        return;
    }
    Report(demo, STEP_COLLECT_IMAGES, 1, result->overallError == 0 ? UICAGENT_OK : UICAGENT_E_API_FAIL,
        "image collection completed");
    if (result->overallError != 0 || result->count == 0 || result->items[0].pixelmap == nullptr) {
        UICAgent_FreeImageResult(result);
        FailDemo(demo, UICAGENT_E_API_FAIL, "no image was collected");
        return;
    }
    // 采集到的图片转入重建登记（取出后置空，随后统一释放结果结构）。
    RegisterRebuildImages(result);
    UICAgent_FreeImageResult(result);
    // 步骤7完成后经步间延时推进步骤8。
    ScheduleAdvance(demo, STEP_REBUILD);
}

// 采集定位并注入点击；失败经 FailDemo 上报。重试场景下跳过失败上报。
bool TryInjectNavigationClick(DemoContext* demo)
{
    UICAgent_TreeOptions options {};
    std::string treeJson;
    if (CollectTreeInternalSync(options, treeJson) != UICAGENT_OK) {
        FailDemo(demo, UICAGENT_E_API_FAIL, "cannot collect the tree");
        return false;
    }
    JsonValue root;
    const JsonValue* target = ParseTreeEnvelope(treeJson.data(), treeJson.size(), root) ?
        FindNodeByCompid(root, demo->clickCompid) : nullptr;
    const JsonValue* rect = target == nullptr ? nullptr : target->Find("$rect");
    double bounds[4] = {0, 0, 0, 0};
    if (rect == nullptr || rect->type != JsonValue::STRING || !ParseRectValue(rect->text, bounds)) {
        FailDemo(demo, UICAGENT_E_INVALID_ARG, "jump target or its bounds are missing");
        return false;
    }
    const float x = static_cast<float>((bounds[0] + bounds[2]) / 2);
    const float y = static_cast<float>((bounds[1] + bounds[3]) / 2);
    // 注入必须在宿主调用栈内同步执行：注入句柄与调用栈绑定，
    // 经PostUITask延迟后的注入即使句柄新鲜也会失效。
    return InjectClickInternal(x, y) == UICAGENT_OK;
}

// 步骤超时处理：等待点击结果超时时先验证再有限重试（注入触摸存在间歇性失效），
// 其余等待步骤直接失败。
void OnDemoStepTimeout(DemoContext* demo)
{
    if (demo->step != STEP_WAIT_CHANGE || demo->clickRetries >= MAX_CLICK_RETRIES) {
        FailDemo(demo, UICAGENT_E_TIMEOUT, "step timed out");
        return;
    }
    // 重采集验证：可能已经跳转但信号迟到。
    UICAgent_TreeOptions options {};
    std::string treeJson;
    if (CollectTreeInternalSync(options, treeJson) == UICAGENT_OK) {
        JsonValue root;
        if (ParseTreeEnvelope(treeJson.data(), treeJson.size(), root) &&
            FindNodeByCompid(root, demo->pageMarkCompid) != nullptr) {
            Report(demo, STEP_WAIT_CHANGE, 1, UICAGENT_OK, "page change event received");
            ScheduleAdvance(demo, STEP_RECOGNIZE);
            return;
        }
    }
    demo->clickRetries += 1;
    Report(demo, STEP_WAIT_CHANGE, 0, UICAGENT_E_TIMEOUT, "retry the click");
    if (!TryInjectNavigationClick(demo)) {
        return; // 失败已上报并清理。
    }
    ScheduleTimeout(demo);
}

void FailDemo(DemoContext* demo, UICAGENT_ErrorCode code, const char* detail)
{
    if (demo == nullptr) {
        return;
    }
    Report(demo, demo->step, DEMO_PHASE_FAIL, code, detail);
    CleanupDemo(demo);
}

} // namespace

void NotifyDemoAttached()
{
    DemoContext* demo = CurrentDemo();
    // 修复：点击注入后（demo已创建且 step≤③）页面挂载即推进识别。
    // 原仅匹配 step==③ 因步间延时错过——页面在①/②阶段即挂载，
    // 需等5000ms超时兜底（表现为步骤⑤前长等待）。
    if (demo == nullptr || demo->step > STEP_WAIT_CHANGE) {
        return;
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG, "demo advances on attach");
    // 步骤③完成，步骤④⑤经步间延时推进（ AdvanceDemoStep 的 STEP_RECOGNIZE 分支），
    // 不再直接调用 AdvanceDemoToRecognize 以保证步骤③→④的可观察延时。
    Report(demo, STEP_WAIT_CHANGE, 1, UICAGENT_OK, "page change event received");
    ScheduleAdvance(demo, STEP_RECOGNIZE);
}

void StopDemoInternal()
{
    DemoContext* demo = CurrentDemo();
    if (demo == nullptr) {
        return;
    }
    Report(demo, demo->step, DEMO_PHASE_FAIL, UICAGENT_OK, "demo stopped");
    CleanupDemo(demo);
}

extern "C" UICAGENT_ErrorCode UICAgent_RunAutoDemo(const UICAgent_AutoDemoOptions* opts,
    UICAgent_DemoProgressCallback cb, void* userData)
{
    auto entered = EnterApi("RunAutoDemo", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (opts == nullptr || cb == nullptr || opts->clickTargetCompid == nullptr ||
        opts->pageMarkCompid == nullptr || opts->inputCompid == nullptr || opts->inputText == nullptr ||
        opts->imageCompid == nullptr) {
        return UICAGENT_E_INVALID_ARG;
    }
    if (State().demoRunning.exchange(true)) {
        return UICAGENT_E_BUSY;
    }
    auto* demo = new (std::nothrow) DemoContext();
    if (demo == nullptr) {
        State().demoRunning.store(false);
        return UICAGENT_E_API_FAIL;
    }
    demo->progress = cb;
    demo->userData = userData;
    demo->clickCompid = opts->clickTargetCompid;
    demo->pageMarkCompid = opts->pageMarkCompid;
    demo->inputCompid = opts->inputCompid;
    demo->inputText = opts->inputText;
    demo->imageCompid = opts->imageCompid;
    demo->stepTimeoutMs = opts->stepTimeoutMs == 0 ? DEFAULT_STEP_TIMEOUT_MS : opts->stepTimeoutMs;
    demo->stepDelayMs = opts->stepDelayMs == 0 ? DEFAULT_STEP_DELAY_MS : opts->stepDelayMs;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        g_demo = demo;
    }

    const auto context = SnapshotContext();
    if (context == nullptr) {
        FailDemo(demo, UICAGENT_E_NOT_ATTACHED, "context is not ready");
        return UICAGENT_E_NOT_ATTACHED;
    }

    // 步骤1与2：采集定位并注入点击（先执行后上报——进度日志的渲染会改变页面
    // 布局、移动点击目标，因此点击必须发生在任何进度上报之前，坐标才准确）。
    // 两步同栈连排（无步间延时）：注入与宿主调用栈绑定。
    demo->step = STEP_COLLECT;
    if (!TryInjectNavigationClick(demo)) {
        return UICAGENT_OK; // 失败已经通过进度回调上报。
    }
    Report(demo, STEP_COLLECT, 0, UICAGENT_OK, "collect the tree and locate the jump target");
    Report(demo, STEP_COLLECT, 1, UICAGENT_OK, "jump target located");
    Report(demo, STEP_CLICK, 0, UICAGENT_OK, "inject the click");
    Report(demo, STEP_CLICK, 1, UICAGENT_OK, "click injected");

    // 之后的所有步骤推进均经定时器线程投递：步骤3等待由步间延时引入。
    StartWatchdog(demo);
    ScheduleAdvance(demo, STEP_WAIT_CHANGE);
    return UICAGENT_OK;
}

extern "C" UICAGENT_ErrorCode UICAgent_StopAutoDemo(void)
{
    auto entered = EnterApi("StopAutoDemo", false, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    if (!State().demoRunning.load()) {
        return UICAGENT_OK; // 幂等。
    }
    StopDemoInternal();
    return UICAGENT_OK;
}

} // namespace uicagent
