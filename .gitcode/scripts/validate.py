#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
validate.py — applications_app_samples PR 门禁检查编排器

由 dispatcher（oh-cicd）探测 .gitcode/ci/prcheck.yaml 后执行。
执行时:
  - cwd = samples 仓工作区目录（PR 合入态）
  - argv = ${CHANGED_PATHS} 展开后的变更文件路径（多个参数）
  - 环境变量 CHANGED_PATHS（换行分隔）始终注入，超过 32KB 时写临时文件
    （路径通过 CHANGED_PATHS_FILE 环境变量传入）
  - 环境变量 PRCHECK_DECL_REPO/ID/MODE/SOURCE 注入声明元信息
  - ⚠️ GITCODE_TOKEN 等敏感环境变量被隔离，不透传给本脚本

退出码（与 oh-cicd 框架约定一致）:
  0 = 通过
  1 = 不通过（命中拦截项）
  2 = 跑不起来（输入缺失/依赖不满足）
  3 = 脚本内部错误（未捕获异常兜底）

规则加载:
  自动扫描 rules/ 目录下所有 *_check.py 模块，按文件名排序依次执行。
  每个模块需导出 check(files: List[str]) -> Tuple[bool, List[str]] 接口。
  新增规则只需在 rules/ 下添加 *_check.py 文件，无需修改本文件。
"""
import importlib
import importlib.util
import os
import sys
from typing import List, Tuple

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CODE_EXTENSIONS = {'.ets', '.ts'}


def get_changed_files() -> List[str]:
    """
    获取本次 PR 的变更文件列表

    优先级: argv（${CHANGED_PATHS} 展开） > CHANGED_PATHS 环境变量 > CHANGED_PATHS_FILE 临时文件
    """
    if len(sys.argv) > 1:
        return [f.strip() for f in sys.argv[1:] if f.strip()]

    env_paths = os.environ.get("CHANGED_PATHS", "")
    if env_paths:
        return [f.strip() for f in env_paths.splitlines() if f.strip()]

    file_path = os.environ.get("CHANGED_PATHS_FILE", "")
    if file_path and os.path.isfile(file_path):
        with open(file_path, encoding="utf-8") as fh:
            return [line.strip() for line in fh if line.strip()]

    return []


def filter_code_files(files: List[str]) -> List[str]:
    """过滤出 ArkTS/TS 源码文件"""
    return [f for f in files if os.path.splitext(f)[1] in CODE_EXTENSIONS]


def load_rules() -> List[Tuple[str, object]]:
    """自动发现 rules/ 目录下的 *_check.py 模块（逐文件加载，无需 __init__.py）"""
    rules_dir = os.path.join(SCRIPT_DIR, 'rules')
    if not os.path.isdir(rules_dir):
        return []

    discovered: List[Tuple[str, object]] = []
    for filename in sorted(os.listdir(rules_dir)):
        if not filename.endswith('_check.py'):
            continue
        name = filename[:-3]
        filepath = os.path.join(rules_dir, filename)
        try:
            spec = importlib.util.spec_from_file_location(name, filepath)
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            if hasattr(mod, 'check'):
                discovered.append((name, mod))
        except Exception as e:
            print(f"[samples-gate-config] 规则模块 {name} 加载失败: {e}")

    return discovered


def run_checks(code_files: List[str]) -> Tuple[bool, List[str]]:
    """依次执行所有规则模块，聚合结果"""
    rules_list = load_rules()
    if not rules_list:
        print("[samples-gate-config] 未发现任何规则模块，跳过检查")
        return True, []

    print(f"[samples-gate-config] 加载 {len(rules_list)} 条规则: "
          f"{', '.join(name for name, _ in rules_list)}")

    all_pass = True
    all_hits: List[str] = []

    for name, mod in rules_list:
        try:
            passed, hits = mod.check(code_files)
        except Exception as e:
            print(f"[samples-gate-config] 规则 {name} 异常: {e}")
            all_hits.append(f"[{name}] 内部错误: {e}")
            all_pass = False
            continue

        for h in hits:
            all_hits.append(f"[{name}] {h}")

        status = "通过" if passed else f"未通过（{len(hits)} 项命中）"
        print(f"[samples-gate-config] 规则 {name}: {status}")
        if not passed:
            all_pass = False

    return all_pass, all_hits


def main() -> int:
    try:
        files = get_changed_files()
    except Exception as e:
        print(f"[samples-gate-config] 读取变更文件失败: {e}")
        return 3

    if not files:
        print("[samples-gate-config] 无变更文件，跳过检查")
        return 0

    print(f"[samples-gate-config] 共 {len(files)} 个变更文件待检查")

    code_files = filter_code_files(files)
    if not code_files:
        print("[samples-gate-config] 无代码文件（.ets/.ts），跳过检查")
        return 0

    print(f"[samples-gate-config] 其中 {len(code_files)} 个代码文件需规则检查")

    try:
        passed, hits = run_checks(code_files)
    except Exception as e:
        print(f"[samples-gate-config] 检查过程异常: {e}")
        return 3

    if hits:
        for h in hits:
            print(f"- {h}")

    if passed:
        print(f"[samples-gate-config] 结论: 通过（共检查 {len(code_files)} 个文件）")
        return 0
    else:
        print(f"[samples-gate-config] 结论: 未通过（{len(hits)} 项命中）")
        return 1


if __name__ == "__main__":
    sys.exit(main())
