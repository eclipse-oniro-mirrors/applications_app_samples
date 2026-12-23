#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
规则 R3: 重复定义与重复代码检查

检查内容:
1. UI 组件属性方法重复调用 — 同一组件实例上重复调用同名属性方法
   (如 .width() 在同一 Text 组件上调用两次)
2. 重复代码块 — 同一文件内不同位置出现完全相同的代码块 (≥5行)

属性方法重复检测支持:
- 简单链式: Text('x').width('50%').fontSize(6).width('80%')
- 多行链式: Text('x')\\n  .width('50%')\\n  .width('80%')
- 容器组件后置方法: Column() { ... }.width('100%').width('50%')
- 方法内含多行 lambda 体: .onClick(() => { ... }) 后继续 .width()
"""
import re
from typing import List, Tuple

_BLOCK_COMMENT_RE = re.compile(r'/\*.*?\*/', re.DOTALL)
_STRING_RE = re.compile(r"""'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|`(?:\\.|[^`\\])*`""")
_METHOD_CALL_RE = re.compile(r'\.(\w+)\s*\(')
_COMPONENT_RE = re.compile(r'^([A-Z]\w*)\s*\(')

MIN_DUP_BLOCK_LINES = 5


def _mask_content(content: str) -> str:
    """将字符串和注释替换为等长空格，保持字符位置和行号不变。"""
    def _block_replacer(m):
        return re.sub(r'[^\n]', ' ', m.group(0))
    content = _BLOCK_COMMENT_RE.sub(_block_replacer, content)

    def _string_replacer(m):
        return ' ' * len(m.group(0))
    content = _STRING_RE.sub(_string_replacer, content)

    lines = content.split('\n')
    result = []
    for line in lines:
        idx = line.find('//')
        if idx != -1:
            line = line[:idx] + ' ' * (len(line) - idx)
        result.append(line)
    return '\n'.join(result)


def _build_brace_map(masked: str) -> dict:
    """构建 { → } 匹配映射 (open_pos → close_pos)。"""
    brace_map = {}
    stack = []
    for i, ch in enumerate(masked):
        if ch == '{':
            stack.append(i)
        elif ch == '}':
            if stack:
                brace_map[stack.pop()] = i
    return brace_map


def _line_start_positions(masked: str) -> List[int]:
    """计算每行起始字符位置 (0-indexed)。"""
    starts = [0]
    for i, ch in enumerate(masked):
        if ch == '\n':
            starts.append(i + 1)
    return starts


def _pos_to_lineno(pos: int, line_starts: List[int]) -> int:
    """字符位置 → 行号 (1-indexed)。"""
    import bisect
    return bisect.bisect_right(line_starts, pos)


# ===== Check 1: UI 组件属性方法重复调用 =====

def _report_dup_methods(hits: List[str], filepath: str,
                        comp_name: str, comp_lineno: int,
                        methods: List[Tuple[str, int]]):
    """检查方法列表中是否有重复，有则加入 hits。"""
    seen: dict = {}
    for method_name, lineno in methods:
        if method_name in seen:
            hits.append(
                f"{filepath}:{lineno}: 组件 {comp_name}（第{comp_lineno}行）"
                f"重复调用属性方法 '.{method_name}()'"
                f"（首次在第 {seen[method_name]} 行）"
            )
        else:
            seen[method_name] = lineno


def _check_dup_attributes(filepath: str, content: str,
                          masked: str, brace_map: dict,
                          line_starts: List[int]) -> List[str]:
    """
    检查 ArkTS UI 组件上是否存在重复的属性方法调用。

    算法:
    1. 用 brace_map 精确匹配每个 { 的闭合 }
    2. 组件声明带 { 时，记录闭合行号，闭合后该组件变为活跃接收后置方法
    3. .method() 续行追加到当前活跃组件
    4. .method() 行含 { 且匹配 } 在后续行 → 进入 lambda 跳过模式直到闭合行
    """
    hits: List[str] = []
    masked_lines = masked.split('\n')
    orig_lines = content.split('\n')
    n = len(masked_lines)

    block_stack: List[Tuple[str, int, int, list]] = []
    current = None  # (comp_name, comp_lineno, [(method_name, lineno)])
    lambda_close_line = None  # 当前 lambda 闭合行号

    for i in range(n):
        lineno = i + 1
        masked_line = masked_lines[i]
        orig_line = orig_lines[i] if i < len(orig_lines) else ''
        masked_stripped = masked_line.strip()

        # --- lambda 跳过模式 ---
        if lambda_close_line is not None:
            if lineno >= lambda_close_line:
                lambda_close_line = None
                # 闭合行: 提取 } 之后的方法调用
                if current:
                    last_brace = orig_line.rfind('}')
                    if last_brace >= 0:
                        after = orig_line[last_brace + 1:]
                        for m in _METHOD_CALL_RE.findall(after):
                            current[2].append((m, lineno))
                continue
            else:
                continue

        # --- 闭合大括号行 ---
        if masked_stripped.startswith('}'):
            closed_component = False
            while block_stack and block_stack[-1][2] == lineno:
                if current:
                    _report_dup_methods(hits, filepath, current[0], current[1], current[2])
                    current = None
                comp_name, comp_ln, _, pre_methods = block_stack.pop()
                current = (comp_name, comp_ln, list(pre_methods))
                closed_component = True

            if closed_component:
                # 提取 } 之后同行的方法调用
                last_brace = orig_line.rfind('}')
                if last_brace >= 0 and current:
                    after = orig_line[last_brace + 1:]
                    for m in _METHOD_CALL_RE.findall(after):
                        current[2].append((m, lineno))
            else:
                # 非组件块闭合（如 if/for 的 }）→ 结束当前方法组
                if current:
                    _report_dup_methods(hits, filepath, current[0], current[1], current[2])
                    current = None
            continue

        if not masked_stripped:
            if current:
                _report_dup_methods(hits, filepath, current[0], current[1], current[2])
                current = None
            continue

        # --- 方法调用续行 ---
        if masked_stripped.startswith('.'):
            if current:
                for m in _METHOD_CALL_RE.findall(orig_line):
                    current[2].append((m, lineno))
                # 检查是否开启多行 lambda
                line_pos = line_starts[i]
                for j, ch in enumerate(masked_line):
                    if ch == '{':
                        brace_pos = line_pos + j
                        if brace_pos in brace_map:
                            close_pos = brace_map[brace_pos]
                            close_ln = _pos_to_lineno(close_pos, line_starts)
                            if close_ln > lineno:
                                lambda_close_line = close_ln
                                break
            continue

        # --- 组件声明 ---
        comp_match = _COMPONENT_RE.match(masked_stripped)
        if comp_match:
            if current:
                _report_dup_methods(hits, filepath, current[0], current[1], current[2])
                current = None

            comp_name = comp_match.group(1)
            same_line_methods = _METHOD_CALL_RE.findall(orig_line)
            method_list = [(m, lineno) for m in same_line_methods]

            close_lineno = None
            line_pos = line_starts[i]
            for j, ch in enumerate(masked_line):
                if ch == '{':
                    brace_pos = line_pos + j
                    if brace_pos in brace_map:
                        close_pos = brace_map[brace_pos]
                        close_lineno = _pos_to_lineno(close_pos, line_starts)
                        break

            if close_lineno is not None:
                block_stack.append((comp_name, lineno, close_lineno, method_list))
                current = None
            else:
                current = (comp_name, lineno, method_list)
            continue

        # --- 其他代码 ---
        if current:
            _report_dup_methods(hits, filepath, current[0], current[1], current[2])
            current = None

    if current:
        _report_dup_methods(hits, filepath, current[0], current[1], current[2])

    return hits


# ===== Check 2: 重复代码块 =====

_FUNC_NAME_RE = re.compile(r'(?:(?:function|@Builder|@Extend)\s+)?(\w+)\s*\(')


def _is_function_decl(prefix: str) -> bool:
    """判断前缀是否为函数/方法声明（而非 UI 组件）。"""
    if re.search(r'\bfunction\b', prefix):
        return True
    if re.search(r'@(?:Builder|Extend)\b', prefix):
        return True
    m = _FUNC_NAME_RE.search(prefix)
    if m and m.group(1) and m.group(1)[0].islower():
        return True
    return False


def _get_func_name(prefix: str):
    """从函数声明前缀中提取函数名。"""
    m = _FUNC_NAME_RE.search(prefix)
    return m.group(1) if m else None


def _extract_code_blocks(content: str, masked: str,
                         brace_map: dict, line_starts: List[int]):
    """
    提取所有匹配的大括号代码块。

    返回: [(起始行, 结束行, 块体文本, 声明前缀), ...]
    """
    blocks = []
    for open_pos, close_pos in brace_map.items():
        start_lineno = _pos_to_lineno(open_pos, line_starts)
        end_lineno = _pos_to_lineno(close_pos, line_starts)
        body = content[open_pos + 1:close_pos]
        line_start = line_starts[start_lineno - 1]
        prefix = content[line_start:open_pos].strip()
        blocks.append((start_lineno, end_lineno, body, prefix))
    return blocks


def _normalize_block(text: str) -> str:
    """归一化代码块文本（去除空白行、去除行首尾空白）。"""
    lines = text.split('\n')
    normalized = []
    for line in lines:
        s = line.strip()
        if s:
            normalized.append(s)
    return '\n'.join(normalized)


def _only_name_differs(prefix1: str, prefix2: str) -> bool:
    """判断两个函数声明前缀是否仅函数名不同。"""
    name1 = _get_func_name(prefix1)
    name2 = _get_func_name(prefix2)
    if not name1 or not name2 or name1 == name2:
        return False
    norm1 = prefix1.replace(name1, '\x00')
    norm2 = prefix2.replace(name2, '\x00')
    return norm1 == norm2


def _check_dup_code_blocks(filepath: str, content: str,
                           masked: str, brace_map: dict,
                           line_starts: List[int]) -> List[str]:
    """
    检查同一文件内是否存在完全相同的代码块 (≥MIN_DUP_BLOCK_LINES行)。

    例外: 两个函数/方法声明体完全相同、且仅函数名不同 → 不报（视为合理的同名包装）。
    """
    hits: List[str] = []
    blocks = _extract_code_blocks(content, masked, brace_map, line_starts)

    seen: dict = {}

    for start_ln, end_ln, body, prefix in blocks:
        normalized = _normalize_block(body)
        if not normalized:
            continue
        line_count = normalized.count('\n') + 1
        if line_count < MIN_DUP_BLOCK_LINES:
            continue

        if normalized in seen:
            prev_prefix, first_start, first_end = seen[normalized]
            # 例外: 双方均为函数声明且仅函数名不同 → 跳过
            if (_is_function_decl(prefix) and _is_function_decl(prev_prefix)
                    and _only_name_differs(prefix, prev_prefix)):
                continue
            hits.append(
                f"{filepath}:{end_ln}: 重复代码块（第 {start_ln}-{end_ln} 行与"
                f"第 {first_start}-{first_end} 行完全相同，共 {line_count} 行）"
            )
        else:
            seen[normalized] = (prefix, start_ln, end_ln)

    return hits


# ===== 主检查入口 =====

def check(files: List[str]) -> Tuple[bool, List[str]]:
    hits: List[str] = []
    for f in files:
        try:
            with open(f, encoding='utf-8') as fh:
                content = fh.read()
        except Exception:
            continue

        masked = _mask_content(content)
        brace_map = _build_brace_map(masked)
        line_starts = _line_start_positions(masked)

        hits.extend(_check_dup_attributes(f, content, masked, brace_map, line_starts))
        hits.extend(_check_dup_code_blocks(f, content, masked, brace_map, line_starts))

    return (len(hits) == 0), hits
