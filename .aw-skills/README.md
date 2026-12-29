# .aw-skills

本目录存放 ai-review 机器人使用的技能（Skill）。在 GitCode PR 中评论 `start ai-review` 后，机器人会加载本目录下的技能对 PR 变更代码进行检查，并将检查结果输出为结构化 findings。

## 技能列表

| 技能 | 检查内容 | 支持文件类型 | 输出格式 |
|------|---------|------------|---------|
| `oh-conventions-review` | OpenHarmony 编码规范与门禁规则检视（命名、格式、类型、声明、安全、排版等） | `.ets`/`.ts`/`.js`/`.c`/`.cpp`/`.h`/`.java`/`.py`/`.sh`/`.hcs`/`BUILD.gn` 等 | `schema.json` |

## 目录结构

```
.aw-skills/
├── README.md                          # 本文件
├── oh-conventions-review/             # 编码规范检视技能
│   ├── SKILL.md                       # 技能指令（AI 执行流程）
│   ├── schema.json                    # 输出格式定义
│   └── references/                    # 规则文件
│       ├── gate-rules-ts-family.md    # ArkTS/TS/JS 门禁规则
│       ├── ts-js-style.md             # TS/JS 编码规范
│       ├── gate-rules-cpp.md          # C/C++ 门禁规则
│       ├── check-categories.md        # 检查类别索引（48 类）
│       └── ...                        # 其他语言规则文件
```

## 工作流程

1. 开发者提交 PR 到 `openharmony/applications_app_samples`
2. 在 PR 评论中输入 `start ai-review`
3. ai-review 机器人加载 `.aw-skills/` 目录下的技能
4. 每个技能按各自的 `SKILL.md` 流程对 PR 变更文件执行检查
5. 检查结果按 `schema.json` 定义的结构输出 findings
6. 机器人将 findings 展示在 PR 评论中

## 输出格式

所有技能统一使用 `schema.json` 定义的结构化输出：

```json
{
  "schema_version": "1.0",
  "skills": "<技能名称>",
  "findings": [
    {
      "severity": "critical | major | minor | info",
      "file_path": "相对于仓库根目录的文件路径",
      "line_number": 0,
      "title": "问题一句话摘要",
      "message": "具体问题描述",
      "suggestion": "修复建议，含代码示例",
      "rationale": "规则编号 + 判定理由"
    }
  ]
}
```

## 严重度级别

| 级别 | 值 | 处置 |
|------|------|------|
| 致命 | `critical` | 必须修复，否则不允许合入 |
| 严重 | `major` | 必须修复 |
| 一般 | `minor` | 建议修复 |
| 提示 | `info` | 可选，不阻断 |
