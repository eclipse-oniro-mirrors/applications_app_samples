#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
规则 R1: 拼写错误、编译失败、IDE 爆红检查（占位）

本规则需要完整的 ArkTS 编译工具链（hvigor SDK + oh_modules 依赖），
当前 CI 环境暂不具备条件，以占位形式返回通过。

后续实现方向:
  - 接入 hvigorw assembleHap 做编译检查（需要完整 SDK 环境）
  - 或接入 ArkTS Linter / DevEco Inspector API
  - 拼写检查需构建领域词典（ArkTS 标识符非英文单词，通用词典误报率极高）
"""
from typing import List, Tuple


def check(files: List[str]) -> Tuple[bool, List[str]]:
    return True, []
