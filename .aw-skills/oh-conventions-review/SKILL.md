---
name: "oh-conventions-review"
description: "OpenHarmony 工程的代码规范与门禁规则检视，输出结构化报告。"
review: true
publish: summary
---

# OpenHarmony 编码规范代码检视

对工程代码进行多维度规范检视，输出结构化报告。

## 核心原则：宁可漏报也不误报

**所有检视动作（规则比对、六维度扫描、注释一致性检查、逻辑正确性检查）均须严格遵守"宁可漏报也不误报"原则。**

- 仅报告能**明确判定**违规的问题；存在歧义、意图不明确、语义两可的情况一律不报。
- 规则条件无法完全满足时（如声明文件不可获取、上下文不足），跳过该条检查而非臆测。
- 一条发现必须能引用具体规则编号或明确说明"规则库未覆盖"的原因，禁止凭直觉猜测违规。
- 宁可少报一条真实问题，也绝不产出一条误报——误报消耗人工复核成本，损害报告可信度。

## 检视模式

| 模式 | 触发 | 范围 |
|------|------|------|
| git diff 检视 | **默认** | `git diff HEAD` 变更行，行号对应新文件 |
| 全文件检视 | git diff 无结果或当前目录非 git 仓库时降级 | 指定文件/目录全部代码 |

**模式判定流程**（按顺序执行，命中即停）：

1. 先执行 `git rev-parse --is-inside-work-tree` 判断当前目录是否为 git 仓库。
   - **非 git 仓库** → 自动降级为「全文件检视」，报告"检视模式"栏注明「全文件（非 git 仓库）」。
2. 若为 git 仓库，执行 `git diff HEAD --stat`（或 `git diff --cached --stat` + `git diff --stat`）获取变更文件清单。
   - **变更清单为空**（无暂存、无工作区改动、HEAD 无差异）→ 自动降级为「全文件检视」，报告注明「全文件（git diff 无结果）」。
3. 否则进入「git diff 检视」：仅检视 `git diff HEAD` 的变更行（新增/修改），行号对应新文件版本；未改动代码不报告。

> 无论哪种模式，用户显式指定文件/目录时以用户输入为准；用户提及"改动/diff/PR/提交"时强制走 git diff 检视。

## 工作流程

### Step 1：确定检视范围并收集文件

**1.0 先按「检视模式」判定流程确定模式**（git diff 优先，无结果/非 git 仓库降级为全文件）。确定模式后按下述对应方式收集文件：

**git diff 模式**：执行 `git diff HEAD`（含 `--name-only` 取文件清单、`git diff HEAD -- <file>` 取每个文件的变更 hunk）。仅收集变更行所属文件，按 Step 2 扩展名规则匹配规则集；只检视 hunk 内的新增/修改行，未改动行不报告。

**全文件模式（降级或用户显式指定）**：递归遍历指定目录，按扩展名收集源文件，跳过 `.git`/`node_modules`。厂商 SDK（`device/soc/<vendor>/sdk/`）默认跳过；若在 git diff 变更中则检视并标注"厂商代码"。文件超 30 个时分批，每批 ≤30 个，合并报告。

### Step 2：读取规则

**2.1 按扩展名匹配规则文件**

| 扩展名 | 规则集 |
|--------|--------|
| `.c`/`.cpp`/`.cc`/`.cxx`/`.hpp`/`.h` | `gate-rules-cpp.md`, `OpenHarmony-c-coding-style-guide.md`, `OpenHarmony-cpp-coding-style-guide.md`, `OpenHarmony-c-cpp-secure-coding-guide.md`, `OpenHarmony-compile-rule.md`, `OpenHarmony-build-rule.md`, `comment-consistency.md`, `logic-correctness.md` |
| `.ts`/`.js`/`.ets`/`.d.ts` | `gate-rules-ts-family.md` + `ts-js-style.md` + `comment-consistency.md` + `logic-correctness.md` |
| `.java` | `gate-rules-java.md` + `java-secure-coding.md` + `comment-consistency.md` + `logic-correctness.md` |
| `.py` | `gate-rules-python.md` + `comment-consistency.md` + `logic-correctness.md` |
| `.cj` | `gate-rules-cangjie-xts.md` + `comment-consistency.md` + `logic-correctness.md` |
| `.hcs` | `hdf-coding.md` |
| `BUILD.gn`/`.gni`/`config.gni` | `OpenHarmony-compile-rule.md` + `OpenHarmony-build-rule.md` |
| `config.json`/`ohos.build`/`bundle.json` | `json-config.md` |
| `Test.json`/`build-profile.json5` | `gate-rules-cangjie-xts.md` |
| `.sh` | `OpenHarmony-build-rule.md`（变量引号、set -euo pipefail、命令注入） |

不在表中的类型跳过并标注"未覆盖"。

**2.2 全量读取规则内容 + 检查类别索引**

实际读取匹配到的规则文件**完整内容**（非仅列文件名），建立规则索引。规则文件长时可分批，但须覆盖全部规则。

**规则文件中的代码示例（正确示例/错误示例）仅为帮助理解规则意图的参考，不作为具体匹配模式**——检视时须理解每条规则背后的原理，泛化应用到各种代码场景，而非对照示例做逐字模式匹配。同一规则在不同代码上下文中可能有不同的违规表现形式，示例无法穷举所有场景。

同时读取 `references/check-categories.md`——从规则文件提取的 67 个检查类别索引，每类标注规则编号来源和检查要点。此表用于系统化找问题，**表格之外的规则也需关注**，以规则文件实际内容为准。

### Step 3：逐类检查

**3.1a 枚举式预扫描（防止漏检的强制性动作，在逐类比对前完成）**

逐类比对前，先对每个源文件做以下 4 项枚举式预扫描，形成清单后在逐类检查中逐条核销：

**预扫描 A — 枚举文件中所有 `on()` / `off()` 调用**：扫描文件中**所有位置**的 `.on(` 和 `.off(` 调用（含生命周期方法、普通函数、回调函数、箭头函数内），形成 `{行号, 事件名, 所在函数/方法}` 清单。逐条检查每个 `on()` 是否有同事件名的 `off()` 配对——**不限于 aboutToAppear/aboutToDisappear**；普通函数中的 `on()` 若无对应 `off()`，同样判定 G.LOG.03 违规。G.LOG.03 第一条场景「`on()` 注册了事件监听，但 `off()` 遗漏注销（内存泄漏）」适用于文件中任意位置的 `on()` 调用。

**预扫描 B — 枚举文件中所有注释**：扫描文件中**所有注释**（`//`、`/* */`、`/** */`），不限于函数头注释、步骤注释、条件分支注释——**必须覆盖代码块内的行内注释**（循环体内、回调/事件处理函数内、onClick/onKeyEvent 等链式调用回调内的注释）。对每条注释按 G.CMT.01-G.CMT.06 逐条比对注释描述与对应代码的实际执行逻辑。遇到描述循环行为、执行次数、退出条件的注释时，**必须模拟循环执行轨迹**（初始值→条件判断→break/continue 位置→变量更新方向→实际迭代次数），将模拟结果与注释描述比对；注释描述的次数或行为与实际不一致时报告 G.CMT.06。

**预扫描 C — 枚举所有变量/函数/导入声明**：扫描文件中所有 `let`/`const`/`var`/`function`/`import` 声明，逐条检查是否在文件内被引用。未被引用的声明标记为疑似未使用，结合 G.OTH.03（不用的代码段直接删除）或冗余代码规则判定。**函数声明须逐个核验调用点**：对每个 `function` 声明，在文件内搜索其调用点（函数名后跟 `(`）；未 `export` 的顶层函数若文件内无任何调用点，判定为死代码，须报告 G.OTH.03；`export` 的函数可能被外部引用，仅标注"疑似未使用"不强制报告。

**预扫描 D — 枚举格式一致性（所有源文件）**：扫描所有变更行的缩进一致性（G.FMT.07）：同一作用域内的同级语句缩进量须一致——若某行缩进量与同作用域相邻行不同，报告。连续空行超过 2 个报告 G.FMT.14。`.ts`/`.js`/`.ets`/`.d.ts` 额外检查：每句末尾分号（G.FMT.13）、链式调用换行每项独占一行（G.FMT.15）。

**3.1b 按检查类别逐类比对（核心动作）**

完成预扫描后，按 `check-categories.md` 的类别逐类检查：定位代码结构（如"循环安全"→找 for/while；"安全函数"→找 `_s` 调用；"API 调用时序与前提"→找 onKeyEvent/onTouch 等需前置条件的 API 并验证前提是否满足；"循环边界正确性"→找 for/while 并验证终止条件与变量更新方向）→ 套用该类检查要点，并**以预扫描 A/B/C/D 清单为基准逐条核销**。这是找问题的主路径，确保不因直觉盲区遗漏整类规则。

**3.2 六维度补充扫描**

用自身判断从 6 维度扫描规则未显式覆盖的问题，并为每条发现标注所属维度：

| 维度 | 关注点 |
|------|--------|
| 线程安全 | 竞态、死锁、共享变量无同步、线程不安全函数 |
| 安全性 | 硬编码密码、注入、内存安全、敏感信息泄露、日志打印 PII |
| 功能正确性 | 边界条件、错误处理、null 检查、类型转换、返回值检查 |
| 性能 | O(n²) 算法、内存泄漏、资源未释放 |
| 可维护性 | 函数过长、耦合、重复代码、命名不规范、**未使用的变量/函数/导入声明（死代码）** |
| 业务逻辑 | 上下文逻辑矛盾、状态机错误 |

**3.3 每条发现：规则引用 + 深度分析**

- **规则引用**：引用规则完整编号（如 `R042 / G.STD.17-CPP`）和 CWE（如有）；规则文件无覆盖时才写"AI 判断（规则库未覆盖：原因）"
- **深度分析**：根因（为何产生）+ 影响（最严重后果 + 调用链）+ 修复原理（为何这样修），每项至少一句

### Step 4：按 schema 输出 findings

每条发现标注 6 维度之一 + 4 级严重度，门禁规则优先于社区规范。按 `schema.json` 定义的结构输出 findings 数组，无需生成 Markdown 报告。

## 4 级严重度

| 级别 | schema severity 值 | 处置 |
|------|-------------------|------|
| 致命 | `blocker` | 必须修复，否则不允许合入 |
| 严重 | `major` | 必须修复 |
| 一般 | `minor` | 建议修复 |
| 提示 | `nit` | 可选，不阻断 |

优先级：blocker > major > minor > nit；同级内 安全 > 功能正确性 > 线程安全 > 性能 > 可维护性 > 业务逻辑。

## 输出格式

按 `schema.json` 定义的结构输出，每条 finding 包含以下字段：

| 字段 | 类型 | 说明 |
|------|------|------|
| `severity` | string | 严重度枚举：`blocker` / `major` / `minor` / `nit` |
| `file_path` | string | 相对于仓库根目录的文件路径 |
| `line_number` | number | 变更后新文件中的行号 |
| `title` | string | 问题一句话摘要 |
| `message` | string | 具体问题描述，含实测值与违规事实 |
| `suggestion` | string | 修复建议，含代码示例 |
| `rationale` | string | 规则编号（如 G.FMT.02）+ CWE 编号 + 判定理由 |
