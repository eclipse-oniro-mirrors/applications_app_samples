#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
规则 R4: 资源未释放检查（配对匹配）

检查项（文件级正则匹配，非控制流分析）:
  - fs.open / fs.openSync 未配对 fs.close / fs.closeSync
  - setTimeout 未配对 clearTimeout
  - setInterval 未配对 clearInterval
  - .on() 事件订阅未配对 .off()

局限性: 仅做文件级配对，无法识别跨函数/回调/条件分支中的释放，
      存在漏报可能。后续可接入 AST 做作用域级分析。
"""
import re
from typing import List, Tuple

PAIRS = [
    {
        'name': '文件句柄',
        'open_patterns': [r'\bfs\.open(?:Sync)?\s*\('],
        'close_patterns': [r'\bfs\.close(?:Sync)?\s*\('],
    },
    {
        'name': 'setTimeout 定时器',
        'open_patterns': [r'\bsetTimeout\s*\('],
        'close_patterns': [r'\bclearTimeout\s*\('],
    },
    {
        'name': 'setInterval 定时器',
        'open_patterns': [r'\bsetInterval\s*\('],
        'close_patterns': [r'\bclearInterval\s*\('],
    },
    {
        'name': '事件订阅(.on/.off)',
        'open_patterns': [r'\.on\s*\('],
        'close_patterns': [r'\.off\s*\('],
    },
]


def _check_content(filepath: str, content: str) -> List[str]:
    hits: List[str] = []
    for pair in PAIRS:
        open_count = sum(len(re.findall(p, content)) for p in pair['open_patterns'])
        close_count = sum(len(re.findall(p, content)) for p in pair['close_patterns'])
        if open_count > 0 and close_count == 0:
            hits.append(
                f"{filepath}: {pair['name']} 疑似未释放"
                f"（open={open_count}, close={close_count}）"
            )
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
