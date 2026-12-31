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

#include <cstdio>
#include <cstring>

namespace uicagent {

namespace {

// 重建节点的展示参数（vp）。
constexpr float REBUILD_TEXT_FONT_SIZE = 13.0f;
constexpr float REBUILD_TEXT_WIDTH = 200.0f;
constexpr float REBUILD_IMAGE_SIZE = 72.0f;

bool QueryNodeApi(ArkUI_NativeNodeAPI_1*& api)
{
    api = nullptr;
    OH_ArkUI_GetModuleInterface(ARKUI_NATIVE_NODE, ArkUI_NativeNodeAPI_1, api);
    return api != nullptr;
}

void SetNodeNumber(ArkUI_NativeNodeAPI_1* api, ArkUI_NodeHandle node, ArkUI_NodeAttributeType type,
    float value)
{
    ArkUI_NumberValue number[1] = {};
    number[0].f32 = value;
    ArkUI_AttributeItem item = {number, 1};
    (void)api->setAttribute(node, type, &item);
}

ArkUI_NodeHandle CreateTextNode(ArkUI_NativeNodeAPI_1* api, const std::string& content)
{
    ArkUI_NodeHandle text = api->createNode(ARKUI_NODE_TEXT);
    if (text == nullptr) {
        return nullptr;
    }
    ArkUI_AttributeItem contentItem = {nullptr, 0, content.c_str()};
    (void)api->setAttribute(text, NODE_TEXT_CONTENT, &contentItem);
    SetNodeNumber(api, text, NODE_FONT_SIZE, REBUILD_TEXT_FONT_SIZE);
    SetNodeNumber(api, text, NODE_WIDTH, REBUILD_TEXT_WIDTH);
    // 单行 + 省略号，控制面板高度。
    SetNodeNumber(api, text, NODE_TEXT_MAX_LINES, 1.0f);
    ArkUI_NumberValue overflow[1] = {};
    overflow[0].i32 = 0; // ELLIPSIS
    ArkUI_AttributeItem overflowItem = {overflow, 1};
    (void)api->setAttribute(text, NODE_TEXT_OVERFLOW, &overflowItem);
    return text;
}

ArkUI_NodeHandle CreateImageNode(ArkUI_NativeNodeAPI_1* api, OH_PixelmapNative* pixelmap,
    ArkUI_DrawableDescriptor** descriptorOut)
{
    ArkUI_NodeHandle image = api->createNode(ARKUI_NODE_IMAGE);
    if (image == nullptr) {
        return nullptr;
    }
    ArkUI_DrawableDescriptor* descriptor = OH_ArkUI_DrawableDescriptor_CreateFromPixelMap(pixelmap);
    if (descriptor == nullptr) {
        api->disposeNode(image);
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "rebuild: CreateFromPixelMap failed");
        return nullptr;
    }
    ArkUI_AttributeItem srcItem = {nullptr, 0, nullptr, descriptor};
    (void)api->setAttribute(image, NODE_IMAGE_SRC, &srcItem);
    SetNodeNumber(api, image, NODE_WIDTH, REBUILD_IMAGE_SIZE);
    SetNodeNumber(api, image, NODE_HEIGHT, REBUILD_IMAGE_SIZE);
    *descriptorOut = descriptor;
    return image;
}

} // namespace

void ClearRebuildRegistry()
{
    ArkUI_NodeContentHandle content = nullptr;
    std::vector<ArkUI_NodeHandle> nodes;
    std::vector<ArkUI_DrawableDescriptor*> descriptors;
    std::vector<OH_PixelmapNative*> pixelmaps;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        content = State().rebuildContent;
        nodes.swap(State().rebuildNodes);
        descriptors.swap(State().rebuildDescriptors);
        pixelmaps.swap(State().rebuildPixelmaps);
        State().rebuildContent = nullptr;
    }
    ArkUI_NativeNodeAPI_1* api = nullptr;
    if (!QueryNodeApi(api)) {
        api = nullptr;
    }
    for (ArkUI_NodeHandle node : nodes) {
        if (content != nullptr) {
            (void)OH_ArkUI_NodeContent_RemoveNode(content, node);
        }
        if (api != nullptr) {
            api->disposeNode(node);
        }
    }
    for (ArkUI_DrawableDescriptor* descriptor : descriptors) {
        OH_ArkUI_DrawableDescriptor_Dispose(descriptor);
    }
    for (OH_PixelmapNative* pixelmap : pixelmaps) {
        OH_PixelmapNative_Destroy(&pixelmap);
    }
}

void ClearPendingPixelmaps()
{
    std::vector<OH_PixelmapNative*> pixelmaps;
    {
        std::lock_guard<std::mutex> lock(State().lock);
        pixelmaps.swap(State().pendingPixelmaps);
    }
    for (OH_PixelmapNative* pixelmap : pixelmaps) {
        OH_PixelmapNative_Destroy(&pixelmap);
    }
}

void RegisterRebuildImages(UICAgent_ImageResult* result)
{
    if (result == nullptr) {
        return;
    }
    std::lock_guard<std::mutex> lock(State().lock);
    // 清除过期输入（未被重建消费的旧数据）。
    for (auto* old : State().pendingPixelmaps) {
        OH_PixelmapNative_Destroy(&old);
    }
    State().pendingPixelmaps.clear();
    for (unsigned index = 0; index < result->count; ++index) {
        OH_PixelmapNative* pixelmap = static_cast<OH_PixelmapNative*>(result->items[index].pixelmap);
        if (pixelmap == nullptr) {
            continue;
        }
        // 所有权转入待重建队列：置空避免接收方再释放。
        result->items[index].pixelmap = nullptr;
        State().pendingPixelmaps.push_back(pixelmap);
    }
}

// 重建文本展示长度上限（超出截断）。
constexpr size_t REBUILD_TEXT_DISPLAY_LIMIT = 40;

// 文本重建：消费步骤⑥精选的 collectedTexts。
// 仅重建源面板被采集的文本组件（demoInput/demoText1/demoText2），
// 排除动态状态文本（步骤进度/当前操作/预期结果等存在更新状态的组件）。
void RebuildTextNodes(ArkUI_NativeNodeAPI_1* api, ArkUI_NodeHandle root, size_t& textMatched,
    size_t& totalTexts)
{
    static const char* const kRebuildCompids[] = {"demoInput", "demoText1", "demoText2"};
    constexpr size_t kRebuildCompidCount = sizeof(kRebuildCompids) / sizeof(kRebuildCompids[0]);
    {
        std::lock_guard<std::mutex> lock(State().lock);
        totalTexts = State().collectedTexts.size();
    }
    for (unsigned i = 0; i < totalTexts; ++i) {
        Agent::CollectedText item;
        {
            std::lock_guard<std::mutex> lock(State().lock);
            item = State().collectedTexts[i];
        }
        // 白名单过滤：仅重建被采集的源面板文本组件内容。
        bool whitelisted = false;
        for (size_t j = 0; j < kRebuildCompidCount; ++j) {
            if (std::strncmp(item.compid, kRebuildCompids[j], sizeof(item.compid)) == 0) {
                whitelisted = true;
                break;
            }
        }
        if (!whitelisted || item.content[0] == '\0') {
            continue;
        }
        std::string display = "[";
        display += item.compid;
        display += "] ";
        display += item.content;
        if (display.size() > REBUILD_TEXT_DISPLAY_LIMIT) {
            display = display.substr(0, REBUILD_TEXT_DISPLAY_LIMIT) + "…";
        }
        ArkUI_NodeHandle text = CreateTextNode(api, display);
        if (text != nullptr) {
            api->addChild(root, text);
            std::lock_guard<std::mutex> lock(State().lock);
            State().rebuildNodes.push_back(text);
            textMatched += 1;
        }
    }
}

// 图片重建：以输入PixelMap创建相同内容的图片节点。
size_t RebuildImageNodes(ArkUI_NativeNodeAPI_1* api, ArkUI_NodeHandle root,
    const std::vector<OH_PixelmapNative*>& inputPixelmaps)
{
    size_t imageCount = 0;
    for (OH_PixelmapNative* pixelmap : inputPixelmaps) {
        ArkUI_DrawableDescriptor* descriptor = nullptr;
        ArkUI_NodeHandle image = CreateImageNode(api, pixelmap, &descriptor);
        if (image == nullptr) {
            OH_PixelmapNative_Destroy(&pixelmap);
            continue;
        }
        api->addChild(root, image);
        {
            std::lock_guard<std::mutex> lock(State().lock);
            State().rebuildNodes.push_back(image);
            State().rebuildDescriptors.push_back(descriptor);
            State().rebuildPixelmaps.push_back(pixelmap); // 转入输出登记。
        }
        imageCount += 1;
    }
    return imageCount;
}

// 登记并挂载重建根节点，随后输出对比统计日志。
UICAGENT_ErrorCode MountRebuildRoot(ArkUI_NodeContentHandle target, ArkUI_NodeHandle root,
    size_t textMatched, size_t totalTexts, size_t imageCount)
{
    {
        std::lock_guard<std::mutex> lock(State().lock);
        State().rebuildNodes.push_back(root);
        State().rebuildContent = target;
    }
    if (OH_ArkUI_NodeContent_AddNode(target, root) != 0) {
        ClearRebuildRegistry();
        OH_LOG_Print(LOG_APP, LOG_ERROR, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
            "rebuild: cannot mount on NodeContent");
        return UICAGENT_E_API_FAIL;
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, SAMPLE_LOG_DOMAIN, SAMPLE_LOG_TAG,
        "rebuild done: texts=%{public}zu/%{public}zu images=%{public}zu", textMatched, totalTexts, imageCount);
    return UICAGENT_OK;
}

// 销毁局部持有的待重建PixelMap（错误路径）：输入已从State队列swap而出，
// ClearPendingPixelmaps清空的是已掏空的State队列，销毁须针对局部vector。
void ReleasePixelmaps(std::vector<OH_PixelmapNative*>& pixelmaps)
{
    for (OH_PixelmapNative* pixelmap : pixelmaps) {
        OH_PixelmapNative_Destroy(&pixelmap);
    }
    pixelmaps.clear();
}

// 取出重建输入：目标内容、页面文本、待重建PixelMap与采集树。
// 现场重新采集最新树：缓存树来自步骤④（setText注入前），compid→nodeId
// 映射可能过期；采集失败时回退缓存（兼容非演示场景）。
ArkUI_NodeContentHandle TakeRebuildInputs(ArkUI_NodeContentHandle target, std::string& pageText,
    std::string& treeJson, std::vector<OH_PixelmapNative*>& inputPixelmaps)
{
    {
        std::lock_guard<std::mutex> lock(State().lock);
        if (target == nullptr) {
            target = State().content; // 未显式指定时重建到当前Attach的内容。
        }
        pageText = State().pageTextJson;
        treeJson = State().lastTreeJson;
        // 取出待重建的PixelMap（步骤⑦输入），从输入队列移除但不销毁。
        inputPixelmaps.swap(State().pendingPixelmaps);
    }
    UICAgent_TreeOptions treeOptions {};
    std::string freshTree;
    if (CollectTreeInternalSync(treeOptions, freshTree) == UICAGENT_OK && !freshTree.empty()) {
        treeJson = freshTree;
    }
    return target;
}

UICAGENT_ErrorCode RebuildInternal(void* nodeContentHandle, size_t* textMatchedOut, size_t* totalTextsOut,
    size_t* imageCountOut)
{
    std::string pageText;
    std::string treeJson;
    std::vector<OH_PixelmapNative*> inputPixelmaps;
    const ArkUI_NodeContentHandle target = TakeRebuildInputs(
        static_cast<ArkUI_NodeContentHandle>(nodeContentHandle), pageText, treeJson, inputPixelmaps);
    if (target == nullptr) {
        ReleasePixelmaps(inputPixelmaps);
        return UICAGENT_E_NOT_ATTACHED;
    }

    // 清理上一次重建输出（节点/描述符/已消费PixelMap）。
    ClearRebuildRegistry();

    ArkUI_NativeNodeAPI_1* api = nullptr;
    if (!QueryNodeApi(api)) {
        ReleasePixelmaps(inputPixelmaps);
        return UICAGENT_E_API_FAIL;
    }
    ArkUI_NodeHandle root = api->createNode(ARKUI_NODE_COLUMN);
    if (root == nullptr) {
        ReleasePixelmaps(inputPixelmaps);
        return UICAGENT_E_API_FAIL;
    }

    size_t textMatched = 0;
    size_t totalTexts = 0;
    RebuildTextNodes(api, root, textMatched, totalTexts);
    const size_t imageCount = RebuildImageNodes(api, root, inputPixelmaps);

    // ---- 摘要：对比统计以出参下发（宿主经步骤日志或资源文案展示），特性不持有UI文案 ----
    const auto mountCode = MountRebuildRoot(target, root, textMatched, totalTexts, imageCount);
    if (mountCode != UICAGENT_OK) {
        return mountCode;
    }
    if (textMatchedOut != nullptr) {
        *textMatchedOut = textMatched;
    }
    if (totalTextsOut != nullptr) {
        *totalTextsOut = totalTexts;
    }
    if (imageCountOut != nullptr) {
        *imageCountOut = imageCount;
    }
    return UICAGENT_OK;
}

} // namespace uicagent

extern "C" UICAGENT_ErrorCode UICAgent_Rebuild(void* nodeContentHandle)
{
    auto entered = uicagent::EnterApi("Rebuild", true, true);
    if (entered != UICAGENT_OK) {
        return entered;
    }
    return uicagent::RebuildInternal(nodeContentHandle, nullptr, nullptr, nullptr);
}
