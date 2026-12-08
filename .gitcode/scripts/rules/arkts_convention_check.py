#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
规则 R5: ArkTS 代码规范检查

检查项:
  - 使用 var 声明（应使用 let/const）
  - 使用 any 类型
  - 非测试代码中的 console.log
  - struct 命名不符合 PascalCase
"""
import os
import re
from typing import List, Tuple

VAR_RE = re.compile(r'\bvar\s+\w+')
ANY_TYPE_RE = re.compile(r':\s*any\b')
CONSOLE_LOG_RE = re.compile(r'\bconsole\.log\s*\(')
STRUCT_DECL_RE = re.compile(r'(?:export\s+)?struct\s+(\w+)')

TEST_PATH_MARKERS = ('/test/', '/ohosTest/', '\\test\\', '\\ohosTest\\')


def _is_test_file(filepath: str) -> bool:
    return any(m in filepath for m in TEST_PATH_MARKERS)


def _check_content(filepath: str, content: str) -> List[str]:
    hits: List[str] = []
    is_test = _is_test_file(filepath)

    for i, line in enumerate(content.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith('//') or stripped.startswith('*') or stripped.startswith('/*'):
            continue

        if VAR_RE.search(line):
            hits.append(f"{filepath}:{i}: 使用 var 声明，应使用 let/const")

        if ANY_TYPE_RE.search(line):
            hits.append(f"{filepath}:{i}: 使用 any 类型，ArkTS 不推荐")

        if not is_test and CONSOLE_LOG_RE.search(line):
            hits.append(f"{filepath}:{i}: 非测试代码中使用 console.log")

    for m in STRUCT_DECL_RE.finditer(content):
        name = m.group(1)
        if not name[0].isupper():
            hits.append(f"{filepath}: struct '{name}' 命名不符合 PascalCase")

    return hits


def check(files: List[str]) -> Tuple[bool, List[str]]:
    hits: List[str] = []
    for f in files:
        if not os.path.isfile(f):
            continue
        try:
            with open(f, encoding='utf-8') as fh:
                content = fh.read()
        except Exception:
            continue
        hits.extend(_check_content(f, content))
    return (len(hits) == 0), hits
