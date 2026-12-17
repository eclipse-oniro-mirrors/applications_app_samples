#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
规则 R2: 格式化与可读性检查

检查项:
  - 行尾多余空格
  - 文件末尾缺少换行符
  - 单行超过 120 字符
  - 连续空行超过 2 行
  - 缩进 tab/space 混用
"""
import os
from typing import List, Tuple

MAX_LINE_LENGTH = 120
MAX_CONSECUTIVE_BLANKS = 2


def _check_file(filepath: str) -> List[str]:
    hits: List[str] = []
    try:
        with open(filepath, encoding='utf-8') as f:
            lines = f.readlines()
    except Exception as e:
        return [f"{filepath}: 无法读取: {e}"]

    if not lines:
        return []

    blank_count = 0
    for i, line in enumerate(lines, 1):
        raw = line.rstrip('\n').rstrip('\r')

        if raw != raw.rstrip():
            hits.append(f"{filepath}:{i}: 行尾存在多余空格")

        if len(raw) > MAX_LINE_LENGTH:
            hits.append(f"{filepath}:{i}: 行长 {len(raw)} 超过 {MAX_LINE_LENGTH} 字符")

        stripped = line.lstrip()
        indent = line[:len(line) - len(stripped)]
        if '\t' in indent and ' ' in indent:
            hits.append(f"{filepath}:{i}: 缩进 tab/space 混用")

        if line.strip() == '':
            blank_count += 1
            if blank_count > MAX_CONSECUTIVE_BLANKS:
                hits.append(f"{filepath}:{i}: 连续空行超过 {MAX_CONSECUTIVE_BLANKS} 行")
        else:
            blank_count = 0

    if not lines[-1].endswith('\n'):
        hits.append(f"{filepath}: 文件末尾缺少换行符")

    return hits


def check(files: List[str]) -> Tuple[bool, List[str]]:
    hits: List[str] = []
    for f in files:
        if os.path.isfile(f):
            hits.extend(_check_file(f))
    return (len(hits) == 0), hits
