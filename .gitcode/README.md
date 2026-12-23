# applications_app_samples PR 门禁检查

本目录是 samples 仓的**仓内声明式 PR 门禁检查**配置，基于 [oh-cicd](https://gitcode.com/OpenHarmonyAI/oh-cicd) 的 dispatcher 机制运行。

当 PR 提交到本仓时，oh-cicd 的 dispatcher 会自动探测 `.gitcode/ci/` 下的声明文件，执行声明的检查脚本，对 PR 中的 ArkTS/TS 示例代码进行质量检查。

## 目录结构

```
.gitcode/
├── README.md                              本文件
├── CODEOWNERS                             .gitcode/ 变更的强制审批人（安全闸）
├── ci/
│   └── prcheck.yaml                       门禁声明（检查项 / 触发范围 / 执行命令）
└── scripts/
    ├── validate.py                        编排器（加载规则、过滤文件、聚合结果）
    └── rules/                             规则目录（每个文件一条独立规则）
        ├── compile_check.py               R1: 拼写/编译/IDE 爆红检查（占位）
        └── dup_prop_check.py              R3: 属性赋值重复检查
```

## 工作流程

```
PR 提交
  │
  ▼
oh-cicd entry.py 启动
  │
  ├─ 中央检查（敏感词/账号信息等，对所有仓生效）
  │
  └─ dispatcher 探测本仓 .gitcode/ci/prcheck.yaml
       │
       ├─ 校验声明 schema（version/checks/id/paths/command/timeout/mode）
       ├─ 校验命令安全（解释器白名单、脚本路径限定 .gitcode/ 下、元字符拒绝）
       ├─ paths 匹配（["**"] 匹配所有变更文件 → 每个 PR 都触发）
       │
       ▼
  执行: python3 .gitcode/scripts/validate.py ${CHANGED_PATHS}
       │
       ├─ 获取变更文件列表（argv > 环境变量 > 临时文件，三路降级）
       ├─ 过滤出代码文件（.ets / .ts）
       │
       ▼
   逐条执行 rules/ 下的 *_check.py
        │
        ├─ compile_check.py        → 占位，返回通过
        ├─ dup_prop_check.py       → 组件属性方法重复 + 重复代码块
        │
       ▼
  聚合结果 → 退出码
       0 = 全部通过
       1 = 存在不通过（mode=warn 时仅告警不拦截）
       3 = 内部错误
```

## 检查规则

### R1: compile_check.py — 拼写/编译/IDE 爆红（占位）

| 状态 | 说明 |
|------|------|
| 占位 | 需要完整 ArkTS 编译工具链（hvigor SDK + oh_modules），当前 CI 环境不具备 |

后续实现方向：接入 `hvigorw assembleHap` 编译检查、ArkTS Linter、领域词典拼写检查。

### R3: dup_prop_check.py — 属性方法重复 + 重复代码块

#### 1. UI 组件属性方法重复调用

检查同一组件实例上是否重复调用同名属性方法（如 `.width()` 调用两次）。

```typescript
// 命中：Text 组件上 .width() 调用了两次
Text('test')
  .width('50%')
  .fontSize(6)
  .width('80%')
```

支持的代码模式：
- 简单链式：`Text('x').width('50%').width('80%')`
- 多行链式：方法调用分行写
- 容器组件后置方法：`Column() { ... }.width('100%').width('50%')`
- 方法内含多行 lambda 体：`.onClick(() => { ... })` 后继续 `.width()` 不误报

#### 2. 重复代码块

检查同一文件内不同位置是否存在完全相同的代码块（≥5 行）。

```typescript
// 命中：两个函数体完全相同
function foo() {
  let x = 1;
  let y = 2;
  let z = 3;
  let w = 4;
  return x + y + z + w;
}
function bar() {
  let x = 1;
  let y = 2;
  let z = 3;
  let w = 4;
  return x + y + z + w;
}
```

> 代码块提取采用花括号精确匹配（基于位置掩码），归一化后比较（去除空白行和行首尾空白）。小于 5 行的块不检查。
> **例外**: 两个函数/方法声明体完全相同、且仅函数名不同 → 不报（视为合理的同名包装）。非函数代码块（如 if/组件块）重复仍会报。

## 声明配置（prcheck.yaml）

```yaml
version: 1
checks:
  - id: samples-gate-config              # 检查标识，同仓唯一
    paths: ["**"]                       # 触发范围（** 匹配所有文件）
    command: python3 .gitcode/scripts/validate.py ${CHANGED_PATHS}
    timeout: 120                        # 超时秒数
    mode: warn                          # warn=仅告警 / strict=计入门禁拦截
```

### mode 灰度切换

| mode | exit 1 | exit 0/2/3 |
|------|--------|------------|
| `warn` | ⚠️ 告警，不拦截 | 正常映射 |
| `strict` | ❌ 不通过，门禁拦截 | 正常映射 |

当前为 `warn` 灰度观察阶段，确认无误报后改为 `strict` 正式生效。

## 新增规则

1. 在 `scripts/rules/` 下新建 `xxx_check.py`（文件名必须以 `_check.py` 结尾）
2. 导出 `check` 函数，签名为：

```python
from typing import List, Tuple

def check(files: List[str]) -> Tuple[bool, List[str]]:
    """
    :param files: 变更的代码文件路径列表（相对仓根，已过滤为 .ets/.ts）
    :return: (是否通过, 命中明细列表)
        通过 → (True, []) 或 (True, [提示信息])
        不通过 → (False, ["文件:行号: 问题描述", ...])
    """
    hits = []
    # 检查逻辑...
    return (len(hits) == 0), hits
```

3. 无需修改 `validate.py`，编排器会自动发现并执行新规则

## 本地测试

```bash
# 检查单个文件
python3 .gitcode/scripts/validate.py path/to/file.ets

# 检查多个文件
python3 .gitcode/scripts/validate.py file1.ets file2.ts

# 输出示例
# [samples-gate-config] 共 2 个变更文件待检查
# [samples-gate-config] 其中 2 个代码文件需规则检查
# [samples-gate-config] 加载 2 条规则: compile_check, dup_prop_check
# [samples-gate-config] 规则 compile_check: 通过
# - [dup_prop_check] file.ets:42: struct Foo 属性 'count' 重复声明（@State 与 @State）
# [samples-gate-config] 结论: 未通过（1 项命中）
```

命中行以 `- ` 开头，dispatcher 会自动提取前 2 条作为 PR 评论摘要展示给开发者。

## 安全模型

| 层面 | 机制 |
|------|------|
| 声明变更保护 | `.gitcode/CODEOWNERS` 声明强制审批人，防止恶意修改声明绕过门禁 |
| 命令执行限制 | dispatcher 白名单校验：解释器限 `python3`/`python`/`bash`/`sh`，脚本路径限定 `.gitcode/` 下，禁止使用全路径和 `..` 逃逸 |
| 敏感信息隔离 | `GITCODE_TOKEN` 及 `*_TOKEN/_SECRET/_PASSWORD/_KEY/_CREDENTIAL` 后缀环境变量不透传给检查脚本 |
| 输出安全 | 脚本输出捕获后透出 CI 日志，违规明细提取前 2 条展示到 PR 评论 |

## 退出码约定

与 oh-cicd 框架一致：

| 退出码 | 含义 | mode=warn | mode=strict |
|--------|------|-----------|-------------|
| 0 | 通过 | ✅ | ✅ |
| 1 | 不通过 | ⚠️ 仅告警 | ❌ 拦截 |
| 2 | 跑不起来 | 🚫 门禁不完整 | 🚫 门禁不完整 |
| 3 | 内部错误 | 🚫 门禁不完整 | 🚫 门禁不完整 |

## 前置条件

本仓 CI 门禁需已接入 [oh-cicd](https://gitcode.com/OpenHarmonyAI/oh-cicd) 的 `entry.py`，dispatcher 才会探测并执行 `.gitcode/ci/` 下的声明。未接入时本目录为休眠状态，不影响仓库正常使用。
