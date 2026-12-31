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

#include "uic_json.h"

#include <cstdlib>
#include <cstring>
#include <iomanip>
#include <sstream>

namespace uicagent {

namespace {

// UTF-8编码常量（RFC 3629）：码点上限、各长度字节前缀与后续字节掩码/进位。
constexpr unsigned int UTF8_ASCII_MAX = 0x7F;
constexpr unsigned int UTF8_TWO_BYTE_MAX = 0x7FF;
constexpr unsigned int UTF8_THREE_BYTE_MAX = 0xFFFF;
constexpr unsigned int UTF8_CONTINUATION_PREFIX = 0x80;
constexpr unsigned int UTF8_CONTINUATION_MASK = 0x3F;
constexpr unsigned int UTF8_TWO_BYTE_PREFIX = 0xC0;
constexpr unsigned int UTF8_THREE_BYTE_PREFIX = 0xE0;
constexpr unsigned int UTF8_FOUR_BYTE_PREFIX = 0xF0;
constexpr unsigned int UTF8_TWO_BYTE_SHIFT = 6;
constexpr unsigned int UTF8_THREE_BYTE_SHIFT = 12;
constexpr unsigned int UTF8_FOUR_BYTE_SHIFT = 18;
// UTF-16代理对（RFC 2781）：高/低位代理区间、码点基数与偏移进位。
constexpr unsigned int UTF16_HIGH_SURROGATE_MIN = 0xD800;
constexpr unsigned int UTF16_HIGH_SURROGATE_MAX = 0xDBFF;
constexpr unsigned int UTF16_LOW_SURROGATE_MIN = 0xDC00;
constexpr unsigned int SURROGATE_CODE_BASE = 0x10000;
constexpr unsigned int SURROGATE_OFFSET_SHIFT = 10;
// 十六进制转义常量：\uXXXX位数、字母基数与单 nibble 进位/掩码。
constexpr int HEX_ESCAPE_DIGITS = 4;
constexpr unsigned int HEX_LETTER_BASE = 10;
constexpr unsigned int HEX_NIBBLE_SHIFT = 4;
constexpr unsigned int HEX_NIBBLE_MASK = 0xF;
// $rect坐标分量个数（left/top/right/bottom）。
constexpr int RECT_COORDINATE_COUNT = 4;

class JsonParser {
public:
    explicit JsonParser(const char* data, size_t size) : data_(data), size_(size) {}

    bool Parse(JsonValue& out)
    {
        SkipSpace();
        return ParseValue(out) && !failed_;
    }

private:
    const char* data_;
    size_t size_;
    size_t pos_ = 0;
    bool failed_ = false;

    void Fail()
    {
        failed_ = true;
    }

    bool Eof() const
    {
        return pos_ >= size_;
    }

    char Peek() const
    {
        return pos_ < size_ ? data_[pos_] : '\0';
    }

    void Advance()
    {
        if (pos_ < size_) {
            pos_ += 1;
        }
    }

    void SkipSpace()
    {
        while (!Eof() && (Peek() == ' ' || Peek() == '\t' || Peek() == '\n' || Peek() == '\r')) {
            Advance();
        }
    }

    bool Match(char expected)
    {
        SkipSpace();
        if (Peek() != expected) {
            Fail();
            return false;
        }
        Advance();
        return true;
    }

    static void AppendUtf8(std::string& out, unsigned int code)
    {
        if (code <= UTF8_ASCII_MAX) {
            out.push_back(static_cast<char>(code));
        } else if (code <= UTF8_TWO_BYTE_MAX) {
            out.push_back(static_cast<char>(UTF8_TWO_BYTE_PREFIX | (code >> UTF8_TWO_BYTE_SHIFT)));
            AppendUtf8Continuation(out, code);
        } else if (code <= UTF8_THREE_BYTE_MAX) {
            out.push_back(static_cast<char>(UTF8_THREE_BYTE_PREFIX | (code >> UTF8_THREE_BYTE_SHIFT)));
            AppendUtf8Continuation(out, code >> UTF8_TWO_BYTE_SHIFT);
            AppendUtf8Continuation(out, code);
        } else {
            out.push_back(static_cast<char>(UTF8_FOUR_BYTE_PREFIX | (code >> UTF8_FOUR_BYTE_SHIFT)));
            AppendUtf8Continuation(out, code >> UTF8_THREE_BYTE_SHIFT);
            AppendUtf8Continuation(out, code >> UTF8_TWO_BYTE_SHIFT);
            AppendUtf8Continuation(out, code);
        }
    }

    // UTF-8后续字节：最高两位为前缀标记，低6位承载码点片段。
    static void AppendUtf8Continuation(std::string& out, unsigned int code)
    {
        out.push_back(static_cast<char>(UTF8_CONTINUATION_PREFIX | (code & UTF8_CONTINUATION_MASK)));
    }

    unsigned int ParseHex4()
    {
        unsigned int value = 0;
        for (int index = 0; index < HEX_ESCAPE_DIGITS; index++) {
            const char c = Peek();
            unsigned int digit = 0;
            if (c >= '0' && c <= '9') {
                digit = static_cast<unsigned int>(c - '0');
            } else if (c >= 'a' && c <= 'f') {
                digit = static_cast<unsigned int>(c - 'a') + HEX_LETTER_BASE;
            } else if (c >= 'A' && c <= 'F') {
                digit = static_cast<unsigned int>(c - 'A') + HEX_LETTER_BASE;
            } else {
                Fail();
                return 0;
            }
            value = (value << HEX_NIBBLE_SHIFT) | digit;
            Advance();
        }
        return value;
    }

    bool ParseString(std::string& out)
    {
        if (!Match('"')) {
            return false;
        }
        while (!Eof() && Peek() != '"') {
            char c = Peek();
            Advance();
            if (c != '\\') {
                out.push_back(c);
                continue;
            }
            if (!ParseEscape(out)) {
                return false;
            }
        }
        return Match('"');
    }

    // 解析一个转义序列（已消费起始反斜杠）：常规转义或\uXXXX及其代理对。
    bool ParseEscape(std::string& out)
    {
        if (Eof()) {
            Fail();
            return false;
        }
        const char escape = Peek();
        Advance();
        switch (escape) {
            case '"':
                out.push_back('"');
                return true;
            case '\\':
                out.push_back('\\');
                return true;
            case '/':
                out.push_back('/');
                return true;
            case 'b':
                out.push_back('\b');
                return true;
            case 'f':
                out.push_back('\f');
                return true;
            case 'n':
                out.push_back('\n');
                return true;
            case 'r':
                out.push_back('\r');
                return true;
            case 't':
                out.push_back('\t');
                return true;
            case 'u':
                return ParseUnicodeEscape(out);
            default:
                Fail();
                return false;
        }
    }

    // 解析\uXXXX；高位代理后应跟随\uXXXX低位代理，组合为补充平面码点。
    bool ParseUnicodeEscape(std::string& out)
    {
        const unsigned int code = ParseHex4();
        if (failed_) {
            return false;
        }
        if (code < UTF16_HIGH_SURROGATE_MIN || code > UTF16_HIGH_SURROGATE_MAX ||
            Peek() != '\\' || pos_ + 1 >= size_ || data_[pos_ + 1] != 'u') {
            AppendUtf8(out, code);
            return true;
        }
        Advance();
        Advance();
        const unsigned int low = ParseHex4();
        if (failed_) {
            return false;
        }
        const unsigned int combined = SURROGATE_CODE_BASE +
            ((code - UTF16_HIGH_SURROGATE_MIN) << SURROGATE_OFFSET_SHIFT) +
            (low - UTF16_LOW_SURROGATE_MIN);
        AppendUtf8(out, combined);
        return true;
    }

    bool ParseNumber(double& out)
    {
        SkipSpace();
        const char* start = data_ + pos_;
        char* end = nullptr;
        out = std::strtod(start, &end);
        if (end == start) {
            Fail();
            return false;
        }
        pos_ += static_cast<size_t>(end - start);
        return true;
    }

    bool ParseValue(JsonValue& out)
    {
        SkipSpace();
        if (Eof()) {
            Fail();
            return false;
        }
        const char c = Peek();
        if (c == '{') {
            out.type = JsonValue::OBJECT;
            return ParseObject(out);
        }
        if (c == '[') {
            out.type = JsonValue::ARRAY;
            return ParseArray(out);
        }
        if (c == '"') {
            out.type = JsonValue::STRING;
            return ParseString(out.text);
        }
        if (c == 't') {
            out.type = JsonValue::BOOLEAN;
            out.boolean = true;
            return Match('t') && Match('r') && Match('u') && Match('e');
        }
        if (c == 'f') {
            out.type = JsonValue::BOOLEAN;
            out.boolean = false;
            return Match('f') && Match('a') && Match('l') && Match('s') && Match('e');
        }
        if (c == 'n') {
            out.type = JsonValue::NUL;
            return Match('n') && Match('u') && Match('l') && Match('l');
        }
        out.type = JsonValue::NUMBER;
        return ParseNumber(out.number);
    }

    // 对象解析：成员以"key":value组成，逗号分隔，花括号闭合。
    bool ParseObject(JsonValue& out)
    {
        Advance();
        SkipSpace();
        if (Peek() == '}') {
            Advance();
            return true;
        }
        while (!failed_) {
            std::string key;
            if (!ParseString(key) || !Match(':')) {
                return false;
            }
            JsonValue value;
            if (!ParseValue(value)) {
                return false;
            }
            out.members.emplace_back(std::move(key), std::move(value));
            SkipSpace();
            if (Peek() == ',') {
                Advance();
                continue;
            }
            return Match('}');
        }
        return false;
    }

    // 数组解析：元素以value组成，逗号分隔，方括号闭合。
    bool ParseArray(JsonValue& out)
    {
        Advance();
        SkipSpace();
        if (Peek() == ']') {
            Advance();
            return true;
        }
        while (!failed_) {
            JsonValue value;
            if (!ParseValue(value)) {
                return false;
            }
            out.items.push_back(std::move(value));
            SkipSpace();
            if (Peek() == ',') {
                Advance();
                continue;
            }
            return Match(']');
        }
        return false;
    }
};

// 业务JSON顶层协议版本：字符串类型，当前有效值为"26.1.0.1"。
constexpr char PROTOCOL_VERSION[] = "26.1.0.1";
// 坐标序列化精度：6位有效数字（与%.6g等价）。
constexpr int COORDINATE_PRECISION = 6;

// 控制字符转义为\u00XX（小写十六进制，与JSON惯例一致）。
void AppendControlEscape(std::string& out, char c)
{
    static const char hexDigits[] = "0123456789abcdef";
    out += "\\u00";
    out.push_back(hexDigits[(static_cast<unsigned char>(c) >> HEX_NIBBLE_SHIFT) & HEX_NIBBLE_MASK]);
    out.push_back(hexDigits[static_cast<unsigned char>(c) & HEX_NIBBLE_MASK]);
}

void EscapeTo(std::string& out, const char* text)
{
    for (const char* p = text; *p != '\0'; ++p) {
        // 无符号比较：有符号char平台上UTF-8续字节为负值会被误判为控制字符。
        const unsigned char c = static_cast<unsigned char>(*p);
        switch (c) {
            case '"':
                out += "\\\"";
                break;
            case '\\':
                out += "\\\\";
                break;
            case '\n':
                out += "\\n";
                break;
            case '\r':
                out += "\\r";
                break;
            case '\t':
                out += "\\t";
                break;
            default:
                if (c < 0x20) {
                    AppendControlEscape(out, c);
                } else {
                    out.push_back(static_cast<char>(c));
                }
                break;
        }
    }
}

} // namespace

const JsonValue* JsonValue::Find(const std::string& key) const
{
    if (type != OBJECT) {
        return nullptr;
    }
    for (const auto& member : members) {
        if (member.first == key) {
            return &member.second;
        }
    }
    return nullptr;
}

// [Start ui_json_wrapper_read]
std::string CopyWrapperString(const OH_ArkUI_NativeModule_UIJsonWrapper* json)
{
    if (json == nullptr) {
        return std::string();
    }
    const char* data = OH_ArkUI_NativeModule_UIJsonWrapperGetData(json);
    if (data == nullptr) {
        return std::string();
    }
    return std::string(data, OH_ArkUI_NativeModule_UIJsonWrapperGetSize(json));
}
// [End ui_json_wrapper_read]

void WalkTreeForCompid(const JsonValue* node,
    std::vector<std::pair<std::string, unsigned long long>>& out)
{
    if (node == nullptr) {
        return;
    }
    const JsonValue* compid = node->Find("compid");
    const JsonValue* nodeId = node->Find("$ID");
    if (compid != nullptr && compid->type == JsonValue::STRING && !compid->text.empty() &&
        nodeId != nullptr && nodeId->type == JsonValue::NUMBER) {
        out.push_back({compid->text, static_cast<unsigned long long>(nodeId->number)});
    }
    const JsonValue* children = node->Find("$children");
    if (children != nullptr && children->type == JsonValue::ARRAY) {
        for (const auto& child : children->items) {
            WalkTreeForCompid(&child, out);
        }
    }
}

bool ParseJson(const char* data, size_t size, JsonValue& out)
{
    if (data == nullptr) {
        return false;
    }
    JsonParser parser(data, size);
    return parser.Parse(out);
}

// [Start ui_tree_protocol_envelope]
// 校验采集结果顶层的 schemaVersion（协议版本为字符串，当前有效值为
// "26.1.0.1"），识别并拒绝不支持的协议版本；第二个重载先解析树 JSON
// 文本（解析委托 ParseJson），再复用协议校验。
bool ParseTreeEnvelope(const JsonValue& root)
{
    const JsonValue* schema = root.Find("schemaVersion");
    return schema != nullptr && schema->type == JsonValue::STRING &&
        schema->text == PROTOCOL_VERSION;
}

bool ParseTreeEnvelope(const char* data, size_t size, JsonValue& out)
{
    return ParseJson(data, size, out) && ParseTreeEnvelope(out);
}
// [End ui_tree_protocol_envelope]

// [Start ui_tree_find_node]
// 按 compid 对整棵树做深度优先查找：自 treeInfo 根沿 $children 遍历，返回命中节点。
const JsonValue* FindNodeByCompid(const JsonValue& root, const std::string& compid)
{
    const JsonValue* info = root.Find("treeInfo");
    if (info == nullptr) {
        return nullptr;
    }
    std::vector<const JsonValue*> pending;
    pending.push_back(info);
    while (!pending.empty()) {
        const JsonValue* node = pending.back();
        pending.pop_back();
        const JsonValue* id = node->Find("compid");
        if (id != nullptr && id->type == JsonValue::STRING && id->text == compid) {
            return node;
        }
        const JsonValue* children = node->Find("$children");
        if (children != nullptr && children->type == JsonValue::ARRAY) {
            for (const auto& child : children->items) {
                pending.push_back(&child);
            }
        }
    }
    return nullptr;
}
// [End ui_tree_find_node]

// [Start ui_command_require_node_id]
// 返回目标组件的整数节点ID；采集到的ID只在本次结果内有效，不是长期引用。
bool RequireNodeId(const JsonValue& root, const std::string& compid, unsigned long long& nodeId)
{
    const JsonValue* node = FindNodeByCompid(root, compid);
    const JsonValue* id = node == nullptr ? nullptr : node->Find("$ID");
    if (id == nullptr || id->type != JsonValue::NUMBER) {
        return false;
    }
    nodeId = static_cast<unsigned long long>(id->number);
    return true;
}
// [End ui_command_require_node_id]

bool ParseRectValue(const std::string& value, double rect[4])
{
    // $rect 的格式为 "[left, top],[right, bottom]"，其中可能含空白与小数；
    // 每个数值前跳过分隔符（方括号、逗号与空白），不对分隔符做严格假设。
    const char* p = value.c_str();
    char* end = nullptr;
    for (int index = 0; index < RECT_COORDINATE_COUNT; index++) {
        while (*p != '\0' && (*p < '0' || *p > '9') && *p != '-' && *p != '+' && *p != '.') {
            ++p;
        }
        rect[index] = std::strtod(p, &end);
        if (end == p) {
            return false;
        }
        p = end;
    }
    return true;
}

void CollectTreeStats(const JsonValue& root, UICAgent_TreeStats& stats)
{
    stats = UICAgent_TreeStats();
    const JsonValue* info = root.Find("treeInfo");
    if (info == nullptr) {
        return;
    }
    std::vector<const JsonValue*> pending;
    pending.push_back(info);
    while (!pending.empty()) {
        const JsonValue* node = pending.back();
        pending.pop_back();
        stats.totalNodes += 1;
        // 各分区字段是否存在直接由采集开关决定，统计即开关影响的呈现。
        if (node->Find("clickable") != nullptr) {
            stats.withInteraction += 1;
        }
        if (node->Find("accessibilityContent") != nullptr) {
            stats.withAccessibility += 1;
        }
        const JsonValue* advanced = node->Find("advanced");
        const JsonValue* visual = advanced == nullptr ? nullptr : advanced->Find("visual");
        if (visual != nullptr && visual->type == JsonValue::OBJECT) {
            stats.withVisual += 1;
        }
        const JsonValue* functional = advanced == nullptr ? nullptr : advanced->Find("functional");
        if (functional != nullptr && functional->type == JsonValue::OBJECT) {
            stats.withFunctional += 1;
        }
        const JsonValue* children = node->Find("$children");
        if (children != nullptr && children->type == JsonValue::ARRAY) {
            for (const auto& child : children->items) {
                pending.push_back(&child);
            }
        }
    }
}

bool ParsePageTextItems(const char* data, size_t size, std::vector<PageTextItem>& items)
{
    JsonValue root;
    if (!ParseJson(data, size, root) || !ParseTreeEnvelope(root)) {
        return false;
    }
    const JsonValue* texts = root.Find("texts");
    if (texts == nullptr || texts->type != JsonValue::ARRAY) {
        return false;
    }
    for (const auto& item : texts->items) {
        const JsonValue* id = item.Find("id");
        const JsonValue* content = item.Find("content");
        if (id == nullptr || id->type != JsonValue::NUMBER || content == nullptr ||
            content->type != JsonValue::STRING) {
            continue;
        }
        PageTextItem entry;
        entry.nodeId = static_cast<unsigned long long>(id->number);
        entry.content = content->text;
        items.push_back(entry);
    }
    return true;
}

std::string BuildClickCommand(float x, float y)
{
    // setprecision(6)默认浮点格式与%.6g等价：6位有效数字并去除尾随零。
    std::ostringstream stream;
    stream << std::setprecision(COORDINATE_PRECISION) <<
        "{\"schemaVersion\":\"" << PROTOCOL_VERSION << "\",\"cmd\":{\"type\":\"click\",\"mode\":\"simulating\","
        "\"action_info\":{\"coordinates\":{\"x1\":" << static_cast<double>(x) <<
        ",\"y1\":" << static_cast<double>(y) << "}}}}";
    return stream.str();
}

std::string BuildSetTextCommand(const char* text)
{
    std::string out = "{\"schemaVersion\":\"" + std::string(PROTOCOL_VERSION) +
        "\",\"cmd\":{\"type\":\"setText\",\"action_info\":{\"value\":\"";
    if (text != nullptr) {
        EscapeTo(out, text);
    }
    out += "\"}}}";
    return out;
}

} // namespace uicagent
