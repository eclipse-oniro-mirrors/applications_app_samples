#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
规则 R3: 属性赋值重复检查

检查 ArkTS struct 中所有 @ 装饰器修饰的属性是否存在同名重复声明。
"""
import re
from typing import List, Tuple

STRUCT_RE = re.compile(
    r'(?:export\s+)?struct\s+(\w+)\s*\{(.*?)\n\}',
    re.DOTALL,
)

PROP_RE = re.compile(r'(@\w+)\s+(\w+)\s*[:=]')


def _check_content(filepath: str, content: str) -> List[str]:
    hits: List[str] = []
    for m in STRUCT_RE.finditer(content):
        struct_name = m.group(1)
        body = m.group(2)
        seen: dict[str, str] = {}
        for pm in PROP_RE.finditer(body):
            decorator = pm.group(1)
            prop_name = pm.group(2)
            if prop_name in seen:
                hits.append(
                    f"{filepath}: struct {struct_name} 属性 '{prop_name}' 重复声明"
                    f"（{seen[prop_name]} 与 {decorator}）"
                )
            else:
                seen[prop_name] = decorator
    return hits


def check(files: List[str]) -> Tuple[bool, List[str]]:
    hits: List[str] = []
    for f in files:
        try:
            with open(f, encoding='utf-8') as fh:
                content = fh.read()
        except Exception:
            continue
        hits.extend(_check_content(f, content))
    return (len(hits) == 0), hits
