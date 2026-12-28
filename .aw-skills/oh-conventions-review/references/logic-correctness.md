# 代码逻辑正确性检查规则

> 适用文件：`.c`/`.cpp`/`.cc`/`.cxx`/`.hpp`/`.h`、`.ts`/`.js`/`.ets`/`.d.ts`、`.java`、`.py`、`.cj`
> 检查目标：代码逻辑层面的正确性，包括循环边界、条件逻辑、资源生命周期、API 调用时序/前提、错误处理完整性、API 枚举值合规性。

---

## G.LOG.01 循环边界正确性

**严重度**：major

**检查要点**：循环的终止条件、循环变量更新方向、break/continue 位置须确保循环按预期执行且能正常退出。

**不一致场景**：
- 循环变量递增方向与终止条件矛盾，导致死循环或零次执行
- 循环变量在循环体内被修改，导致跳过或重复迭代
- break 条件位置导致循环提前退出或无法退出
- off-by-one：循环边界比预期多一次或少一次
- 循环变量类型小于上界类型，可能导致整型回绕死循环

### 正确示例

```typescript
// 循环 3 次：item=0,1,2
const MAX_COUNT = 3;
for (let i = 0; i < MAX_COUNT; i++) {
    process(i);
}
```

### 错误示例

```typescript
let item = 0;
// 预期循环3次后退出，但 item 从不递增，导致死循环
while (item < 3) {
    doSomething();
    // 缺少 item++
}
```

---

## G.LOG.02 条件逻辑正确性

**严重度**：major

**检查要点**：比较运算符、布尔逻辑、分支覆盖须符合代码意图，无逻辑反转、遗漏分支或矛盾条件。

**不一致场景**：
- 比较运算符方向错误（`>` 应为 `<`，`>=` 应为 `>`）
- 布尔逻辑反转（`&&` 应为 `||`，`!` 多余或缺失）
- `if/else` 条件与实际意图相反
- `switch` 缺少必要 case 分支
- 条件恒为 true 或恒为 false（死代码或缺失分支）
- 多个 if 条件之间存在逻辑矛盾（互斥条件同时满足）

### 正确示例

```typescript
// 判断分数等级
if (score >= 90) {
    grade = 'A';
} else if (score >= 60) {
    grade = 'B';
} else {
    grade = 'C';
}
```

### 错误示例

```typescript
// 预期：大于等于60才通过
if (score > 60) {   // 不符合：应为 >= 60，60分被遗漏
    pass = true;
}
```

---

## G.LOG.03 事件监听 on/off 配对

**严重度**：major

**检查要点**：事件监听的注册（`on`）与注销（`off`）须成对出现。**适用于文件中所有位置的 `on()` 调用**，不限于组件生命周期方法——普通函数、回调函数、事件处理函数中的 `on()` 注册同样须有对应时机或位置的 `off()` 注销。组件生命周期方法中的注册须在对应的销毁/失活方法中注销。

> **与检查类别 #15「资源管理」的边界**：C/C++ 的 malloc/free、new/delete 配对由 #15 覆盖，G.LOG.03 不重复检查。G.LOG.03 聚焦于事件监听 on/off 配对和组件生命周期配对，这些是现有规则未覆盖的。

**不一致场景**：
- `on()` 注册了事件监听，但 `off()` 遗漏注销（内存泄漏）
- 注册了多个事件监听，但只注销了部分
- `aboutToAppear` 中注册的监听未在 `aboutToDisappear` 中注销
- `onActive` 中注册的监听未在 `onInactive` 中注销
- `emitter.on()` 注册的事件未在合适时机 `emitter.off()` 注销
- **普通函数中调用 `on()` 注册监听，但函数内或文件内无对应 `off()` 注销**（如 `function xxxOnTest() { statusBarManager.on('statusBarIconClick', cb); }` 无 `statusBarManager.off('statusBarIconClick', cb)` 配对）

### 正确示例

```typescript
aboutToAppear(): void {
    display.on('brightnessInfoChange', this.onBrightnessChange);
    display.on('foldStatusChange', this.onFoldStatusChange);
}

aboutToDisappear(): void {
    display.off('brightnessInfoChange', this.onBrightnessChange);
    display.off('foldStatusChange', this.onFoldStatusChange);
}
```

### 错误示例

```typescript
// 错误示例 1：生命周期内 on/off 不配对
aboutToAppear(): void {
    display.on('brightnessInfoChange', () => { ... });
    display.on('foldStatusChange', () => { ... });   // 注册了两个监听
}

aboutToDisappear(): void {
    display.off('brightnessInfoChange');              // 不符合：遗漏 foldStatusChange 注销
}

// 错误示例 2：普通函数中 on() 无对应 off()
function statusBarIconClickOnTest() {
    let onStatusBarIconClick = (eventData: emitter.EventData) => { ... };
    statusBarManager.on('statusBarIconClick', onStatusBarIconClick);
    // 不符合：函数内无 statusBarManager.off('statusBarIconClick', ...) 注销，文件内也无配对 off
}
```

---

## G.LOG.04 API 调用时序与前提条件

**严重度**：major

**检查要点**：API 调用须满足其前置依赖条件。某些 API 或组件属性的存在隐含了前置要求，缺少前置条件会导致功能失效。

**不一致场景**：
- 组件注册了 `onKeyEvent` 但未设置 `.focusable(true)` 或 `.defaultFocus(true)`，导致无法获取焦点、按键事件不触发
- 组件注册了 `onTouch` 但在不可交互的容器中，导致触摸事件不触发
- 调用 `display.off()` 前未先调用 `display.on()` 注册对应监听
- 数据库查询前未建立连接
- 读取文件前未打开文件
- 使用 `emitter.on()` 注册事件后未在合适时机 `emitter.off()` 注销
- 在 `build()` 方法中执行耗时操作或状态修改（应在生命周期方法中处理）

### 正确示例

```typescript
Button('test')
  .focusable(true)
  .defaultFocus(true)
  .onKeyEvent((event?: KeyEvent) => {
    if (event && event.type === KeyType.Down) {
      this.eventType = 'Down';
    }
  })
```

### 错误示例

```typescript
Button('test')
  .onKeyEvent((event?: KeyEvent) => {
    // 不符合：未设置 focusable/defaultFocus，按钮无法获取焦点，onKeyEvent 不会触发
    if (event && event.type === KeyType.Down) {
      this.eventType = 'Down';
    }
  })
```

---

## G.LOG.05 错误处理完整性

**严重度**：major

**检查要点**：函数返回值（尤其是错误码）须被检查，异常须被妥善处理，错误恢复路径须完整。

**不一致场景**：
- 安全函数（`memcpy_s`/`strcpy_s` 等）返回值未检查
- `try/catch` 的 catch 块为空且无注释说明
- 异步操作（`Promise`/`async`）缺少错误处理（无 `.catch()` 或 `try/catch`）
- 函数返回错误码后，调用方继续执行而非处理错误
- 资源分配失败（返回 `null`/`undefined`）后未检查即使用
- `JSON.parse()` 未包裹在 `try/catch` 中

### 正确示例

```typescript
try {
    const data = JSON.parse(jsonStr);
    processData(data);
} catch (err) {
    console.error(`Parse failed: ${err.message}`);
    return;
}
```

### 错误示例

```typescript
const data = JSON.parse(jsonStr);  // 不符合：未捕获可能抛出的异常
processData(data);
```

---

## G.LOG.06 API 枚举值与参数合规性

**严重度**：major

**检查要点**：代码中使用的 API 枚举值、接口名、参数数量、参数类型须与 API 声明（`.d.ts` 文件或 API 文档）一致。

**检查方式**：
1. 从代码的 `import` 语句确定涉及的 API 模块：
   - `import xxx from '@ohos.XXX'` → 直接映射到 `api/@ohos.XXX.d.ts`
   - `import xxx from '@kit.XXX'` → **先获取 Kit 声明文件** `kits/@kit.XXX.d.ts`，从中解析出导出的底层 `@ohos.XXX` 模块名，再映射到 `api/@ohos.XXX.d.ts`。**禁止猜测 Kit 到模块的映射关系**（如不能假设 `@kit.DeskTopExtensionKit` → `@ohos.statusBarManager.d.ts`）。
2. 按「声明文件获取策略」获取 `.d.ts` 声明文件内容（详见下方独立小节）。
3. 交叉验证以下内容：
   - `switch/case` 中的字符串值是否为该枚举类型的合法成员
   - 调用的方法名是否在接口声明中存在
   - 参数数量、类型、顺序是否与声明匹配
   - 传入的事件类型字符串是否为该 API 支持的事件名

**不一致场景**：
- `case 'leftClickType'` 但 API 枚举声明中无此值（可能应为 `'leftClick'` 或别的什么值）
- 调用 `statusBarManager.on('statusBarIconClick', ...)` 但事件名与 API 声明不符
- 传参个数与 API 签名不匹配
- 使用了已废弃的 API 方法名

### 正确示例

```typescript
// 假设 API 声明中 StatusBarIconClickType 枚举值为 'leftClick' 和 'rightClick'
switch (data['iconClickType']) {
    case 'leftClick':
        break;
    case 'rightClick':
        break;
    default:
        break;
}
```

### 错误示例

```typescript
// 不符合：'leftClickType' 不在 API 枚举声明中
switch (data['iconClickType']) {
    case 'leftClickType':
        break;
    default:
        break;
}
```

---

### 声明文件获取策略（G.LOG.06 专用）

> 声明文件仓库：`https://gitcode.com/openharmony/interface_sdk-js`，默认分支 `master`。
> `api/` 目录存放 `@ohos.×××.d.ts` 公开 API 声明；`kits/` 目录存放 `@kit.×××.d.ts` Kit 聚合声明。

获取 `.d.ts` 声明文件时，按以下策略**依序尝试**，命中即停：

**策略 1 — Raw 文件直取（优先，不限流）**：
```
GET https://gitcode.com/openharmony/interface_sdk-js/raw/master/api/<filename>
```
直接返回文件文本内容，不走 API 计数，**优先使用**。示例：获取 display 声明 → `raw/master/api/@ohos.display.d.ts`。

**策略 2 — API v5 Contents（降级）**：
```
GET https://gitcode.com/api/v5/repos/openharmony/interface_sdk-js/contents/api/<filename>?ref=master
```
返回 JSON，`content` 字段为 base64 编码的文件内容。受 API 限流约束（未鉴权约 60 次/小时），仅在策略 1 失败时使用。

**策略 3 — Kit 声明文件解析（`@kit.XXX` 导入时必做）**：
当 import 来源为 `@kit.XXX` 时，**禁止猜测底层模块名**。须先获取 Kit 声明文件：
```
GET https://gitcode.com/openharmony/interface_sdk-js/raw/master/kits/@kit.XXX.d.ts
```
Kit 声明文件中的 `export { xxx } from '@ohos.XXX'` 语句指明了底层模块映射。解析出 `@ohos.XXX` 后，再用策略 1/2 获取对应的 `api/@ohos.XXX.d.ts`。

**HTTP 响应处理规则**：

| 响应 | 含义 | 处理 |
|------|------|------|
| 200 | 文件存在 | 解析内容，继续交叉验证 |
| 404 | 文件不存在于该路径 | **非限流**，是永久性缺失。尝试备用路径（`api/@internal/` 子目录）；若仍 404，该 API 可能是系统/内部 API 未在公开 SDK 声明 → 记录"声明文件不存在于公开 SDK"，该 API 的枚举值验证跳过 |
| 429 | 限流 | **瞬时故障**。等待 3 秒后重试同一 URL，最多重试 2 次；若仍 429，切换到下一策略；所有策略均 429 时，记录"声明文件不可获取（GitCode 限流）"，该 API 的枚举值验证跳过 |

**缓存**：同一次检视中，已成功获取的 `.d.ts` 文件内容须缓存复用，避免对同一文件重复请求。

**不可获取时的透明报告**：当某 API 的声明文件经所有策略尝试后仍不可获取（404 或 429），**不得静默跳过**——须在检视报告末尾的"G.LOG.06 验证状态"段中列出：`{API模块名, 失败原因, 已尝试策略数}`，使跳过可审计。

---

### 判定原则

1. **以代码意图为准**：通过函数名、变量名、注释、上下文推断代码意图，判断逻辑是否与意图一致
2. **宁可漏报不误报**：仅报告能明确判定逻辑错误的情况；意图不明确的不报
3. **上下文关联**：同一组件/函数内多处逻辑关联理解，避免断章取义
4. **G.LOG.06 依赖声明文件**：按上方「声明文件获取策略」依序尝试 Raw 文件直取 → API v5 → Kit 声明文件解析；404（文件不存在）与 429（限流）须区分处理；所有策略均失败时，该 API 的枚举值验证跳过，但须在报告中透明列出失败原因，不臆测、不静默跳过

### 检查流程

1. **G.LOG.01 循环**：找 for/while/do-while → 检查终止条件、变量更新、break 位置
2. **G.LOG.02 条件**：找 if/else/switch/三元运算 → 检查比较运算符、布尔逻辑、分支覆盖
3. **G.LOG.03 事件监听**：枚举文件中**所有** `.on()` 调用（含生命周期方法和普通函数）→ 逐一检查是否有同事件名 `.off()` 配对 → 普通函数中的 `on()` 也要检查，不得仅查 aboutToAppear/aboutToDisappear
4. **G.LOG.04 时序**：找 onKeyEvent/onTouch 等有前置条件的 API → 检查前提是否满足
5. **G.LOG.05 错误处理**：找异步操作/JSON.parse/资源分配 → 检查异常是否被捕获、返回值是否被检查
6. **G.LOG.06 API 合规**：找 import 语句 → 按「声明文件获取策略」获取 .d.ts → 交叉验证枚举值/方法名/参数

### 与其余检查类别的去重规则

G.LOG 规则与现有检查类别存在部分重叠，按以下规则去重，**同一问题只报一次**：

| G.LOG 规则 | 重叠的现有类别 | 去重规则 |
|-----------|--------------|---------|
| G.LOG.01 循环边界 | #5 循环安全（C/C++ 专用） | C/C++ 文件中循环变量类型/上界一致性问题由 #5 报告；off-by-one、break 位置由 G.LOG.01 报告。TS/JS/ETS 等无 #5 覆盖，全部由 G.LOG.01 报告 |
| G.LOG.03 事件监听 | #15 资源管理（C/C++ 专用） | C/C++ 的 malloc/free、new/delete 配对由 #15 报告；on/off 事件监听配对、aboutToAppear/aboutToDisappear 配对由 G.LOG.03 报告 |
| G.LOG.05 错误处理 | #1 安全函数使用（C/C++）、#18 异常处理（C/C++） | C/C++ 的安全函数返回值检查由 #1 报告、空 catch 由 #18 报告；异步操作缺 catch、JSON.parse 无 try/catch 由 G.LOG.05 报告。TS/JS/ETS 等无 #1/#18 覆盖，全部由 G.LOG.05 报告 |

### 与其余检查类别的关系

- G.LOG.01-05 是**纯逻辑层面**检查，不依赖外部 API 声明文件
- G.LOG.06 是 **API 合规层面**检查，通过 GitCode 在线仓库 `openharmony/interface_sdk-js` 按需读取 `.d.ts` 声明文件（获取策略见上方「声明文件获取策略」小节）；声明文件不可获取时（404 或限流），该 API 的枚举值验证跳过，但须在报告中透明列出失败原因
- G.LOG 与 G.CMT（注释一致性）互补：G.CMT 检查"注释与代码是否一致"，G.LOG 检查"代码本身逻辑是否正确"
