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

#ifndef UIC_JSON_H
#define UIC_JSON_H

#include "uic_agent.h"

#include "arkui/ui_json_wrapper.h"

#include <string>
#include <vector>

namespace uicagent {

/*
 * 极简 JSON DOM，仅覆盖本特性需要的能力：
 * 解析采集结果（控件树/页面文本）与组装指令 JSON。
 * 它不替代 SDK 协议声明，仅描述特性读取的字段。
 */
struct JsonValue {
    enum Type { NUL, BOOLEAN, NUMBER, STRING, ARRAY, OBJECT };

    Type type = NUL;
    bool boolean = false;
    double number = 0;
    std::string text;
    std::vector<JsonValue> items;              // type == ARRAY
    std::vector<std::pair<std::string, JsonValue>> members; // type == OBJECT

    const JsonValue* Find(const std::string& key) const;
};

bool ParseJson(const char* data, size_t size, JsonValue& out);

// 读取 JsonWrapper 的数据并拷贝为字符串：封装对象为借用对象，
// 仅在创建它的回调内有效，需要留存必须立即拷贝并随后销毁原封装。
std::string CopyWrapperString(const OH_ArkUI_NativeModule_UIJsonWrapper* json);

// 控件树结果的字段模型：仅声明本特性读取的条目。
// [Start ui_tree_types]
struct TreeNodeInfo {
    unsigned long long nodeId = 0; // $ID：框架分配的整数节点ID。
    std::string compid;            // compid：应用通过.id()设置的字符串标识。
    double rect[4] = {0, 0, 0, 0}; // $rect：[left, top], [right, bottom]，相对窗口的px。
    bool hasRect = false;
};
// [End ui_tree_types]

// 解析树 JSON：校验 schemaVersion 后按 compid 深度优先查找节点。
bool ParseTreeEnvelope(const JsonValue& root);
bool ParseTreeEnvelope(const char* data, size_t size, JsonValue& out);
const JsonValue* FindNodeByCompid(const JsonValue& root, const std::string& compid);

// 返回目标组件的整数节点ID；采集到的ID只在本次结果内有效，不是长期引用。
bool RequireNodeId(const JsonValue& root, const std::string& compid, unsigned long long& nodeId);

// 解析 $rect 字符串（格式 "[left, top],[right, bottom]"）为四个数值。
bool ParseRectValue(const std::string& value, double rect[4]);

// 单次结果的轻量统计：各分区字段出现与否直接反映采集开关的影响。
void CollectTreeStats(const JsonValue& root, UICAgent_TreeStats& stats);

// 页面文本结果项。
struct PageTextItem {
    unsigned long long nodeId = 0;
    std::string content;
};
bool ParsePageTextItems(const char* data, size_t size, std::vector<PageTextItem>& items);

// 指令 JSON 组装（协议版本常量 PROTOCOL_VERSION，见 uic_json.cpp）。
std::string BuildClickCommand(float x, float y);
std::string BuildSetTextCommand(const char* text);

// 递归收集树中所有有 compid 的节点 (compid, nodeId)。
// 供步骤④提取源面板组件标识、步骤⑥按 nodeId 匹配页面文本。
void WalkTreeForCompid(const JsonValue* node,
    std::vector<std::pair<std::string, unsigned long long>>& out);

} // namespace uicagent

#endif // UIC_JSON_H
