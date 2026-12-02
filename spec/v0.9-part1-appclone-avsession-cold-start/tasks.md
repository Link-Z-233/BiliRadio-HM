# Tasks: 应用分身 + 播控中心杀后台留存与冷启动续播

**Input**: Design documents from `spec/v0.9-part1-appclone-avsession-cold-start/`
**Prerequisites**: plan.md（已通过）、spec.md（已通过）

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可并行（不同文件、无未完成依赖）
- **[Story]**: 所属用户故事（US1/US2/US3/US4）
- 任务描述含精确文件路径

**实施轮次建议**: 单轮实施（9 任务，2 新文件 + 3 文件改动 + 文档同步），实施+验证一批完成。

**执行约束**（实施方必读）:
- Constants 唯一真相源：意图名常量（如 `PlayMusicList`）入 `service/Constants.ets`，禁止字面量散落
- 禁 `any`/`unknown`/`as` 类型断言（ArkTS 严格模式）
- 注释只写代码说不出的为什么，轮次短标识 `v0.9-p1`（如 `v0.9-p1 FR-004`），不带日期
- 每完成一批 `.ets` 改动跑 `arkts_check` 预检后再进入构建
- 既有恢复守卫与自动续播路径仅放宽条件（plan D3），守卫代码段 diff 自查零语义改动
- 后台模式生命周期不含 onWindowStageCreate（plan D2 关键事实）：执行器必须自行驱动 init，不得假设页面已加载

## Path Conventions

- 单模块应用：源码路径相对仓库根 `entry/src/main/ets/`（依赖单向 service→model、pages→service）
- 配置路径：`AppScope/app.json5`、`entry/src/main/resources/base/profile/insight_intent.json`
- 工件路径：`spec/v0.9-part1-appclone-avsession-cold-start/`

---

## Phase 1: Foundational（意图声明）

**Purpose**: PlayMusicList 意图声明落位，意图框架可发现

- [x] T001 新建 insight_intent.json：`insightIntents[]` 单条目——`intentName: "PlayMusicList"`、`domain: "MediaDomain"`、`intentVersion: "1.0.2"`、`srcEntry` 指向 `./entryability/InsightIntentExecutorImpl.ets`（按工程实际相对路径）、`uiAbility { ability: "EntryAbility", executeMode: ["background", "foreground"] }` — `entry/src/main/resources/base/profile/insight_intent.json`（FR-003）

**Checkpoint**: 意图声明就绪，执行器文件待建。

---

## Phase 2: User Story 1 - 杀后台后播放键冷启动续播 (Priority: P1) 🎯 MVP

**Goal**: 播控中心播放键经意图冷启动应用，恢复队列/进度直接播放（无视「启动自动续播」设置，守卫沿用）。
**Independent Test**: 真机播放后杀后台，播控中心点播放键，应用拉起并从上次进度出声（构建轮停在真机前，以日志/播控行为验）。

- [x] T002 [US1] PlayerController 新增公开方法 `requestColdStartResume(): void` 与私有强制续播标志（进程内瞬态，不持久化）：置位标志；已 initDone 且未在播 → 按恢复快照走既有 playIndex 路径起播；在播中 → 无操作（FR-007）；未 initDone → 标志由后续 init 消费 — `entry/src/main/ets/service/PlayerController.ets`（FR-004/FR-006/FR-007）
- [x] T003 [US1] init 恢复消费放宽：自动续播条件由「`KEY_AUTO_PLAY_ON_START` 开启」改为「强制标志置位 || 设置开启」，标志消费后复位；失效/异常/恢复目标标记守卫零改动 — `entry/src/main/ets/service/PlayerController.ets`（FR-004/FR-005，依赖 T002）
- [x] T004 [US1] 新建 InsightIntentExecutorImpl（default export，extends InsightIntentExecutor，意图名取 Constants 常量）：`onExecuteInUIAbilityBackgroundMode` 识别 PlayMusicList → `PlayerController.getInstance().init()`（幂等）+ `requestColdStartResume()`；`onExecuteInUIAbilityForegroundMode` → 仅 `requestColdStartResume()`；带参调用按空调用同等处理；成功返回 `{code: 0}`，未知意图 `{code: -1}` — `entry/src/main/ets/entryability/InsightIntentExecutorImpl.ets`（FR-003/FR-004/FR-006/FR-007，依赖 T001/T003）

**Checkpoint**: US1/US2 完整可用——意图触发冷启动续播，杀后台留存随同机制生效。

---

## Phase 3: User Story 2 - 杀后台后播控中心留存 (Priority: P1)

**Goal**: 应用被杀后播控中心「最近播放」仍显示应用条目。

无独立实施任务——留存与 US1 同机制（意图注册后系统显示规则第 4 条生效，plan D1/D2），随 T001/T004 达成，验收随 Verification 阶段确认。

---

## Phase 4: User Story 3 - 点播控卡片快速拉起 (Priority: P2)

**Goal**: 点播控卡片经 WantAgent 拉起应用到前台。

- [x] T005 [US3] MediaSession.init 增 setLaunchAbility：创建 WantAgent（复用 startBackground 既有 WantAgentInfo 构造模式，目标 EntryAbility）挂到会话；失败仅告警日志不阻断会话创建 — `entry/src/main/ets/service/MediaSession.ets`（FR-008）

---

## Phase 5: User Story 4 - 应用分身双开 (Priority: P2)

**Goal**: 系统设置可创建 1 个分身，数据/登录态隔离。

- [x] T006 [P] [US4] app.json5 增 `multiAppMode { "multiAppModeType": "appClone", "maxCount": 2 }` — `AppScope/app.json5`（FR-001/FR-002）

---

## Phase 6: Polish（文档同步）

- [x] T007 architecture.md 同步：源码结构表增 `InsightIntentExecutorImpl.ets` 与 `insight_intent.json`（职责一行）；模块边界/依赖关系相应更新（执行器属系统入口层，依赖 PlayerController 单向）；EntryAbility 与导航层序零变化说明 — `docs/architecture.md`（依赖 T004/T005/T006）

---

## Phase 7: Verification

<!-- verification_scope: build-only -->

**Purpose**: 构建验证与收尾停点（默认停在真机前）

- [x] T008 构建验证：`devecocli build` 绿（编译错误修复循环；本轮编辑的 `.ets` 先过 `arkts_check`）
- [x] T009 收尾停点：diff 自查（守卫代码段零语义改动、init 自动续播路径仅条件放宽、MediaSession 既有回调与后台任务逻辑零改动），输出真机待验事项（杀后台留存/播放键冷启动续播/卡片拉起/分身创建四项），停在真机前

---

## Dependencies & Execution Order

### 依赖图

```mermaid
graph TD
  T002-->T003
  T003-->T004
  T001-->T004
  T004-->T007
  T005-->T007
  T006-->T007
  T007-->T008
  T008-->T009
```

### 说明

- T002→T003：同文件（PlayerController.ets）顺序执行
- T001/T002→T004：执行器依赖意图声明与方法就绪
- T005（MediaSession.ets）、T006（app.json5）与 US1 链并行（不同文件、无交叉依赖）
- T007 文档同步在实施任务后（需终态信息）
- T008 完成即构建绿；T009 收尾停点

## Parallel Example

```text
# T005/T006 与 US1 链（T002→T003→T004）并行（不同文件、无交叉依赖）:
Task: "T005 [US3] MediaSession setLaunchAbility（service/MediaSession.ets）"
Task: "T006 [P] [US4] app.json5 multiAppMode（AppScope/app.json5）"
Task: "T002→T003→T004 [US1] 强制续播标志 + init 放宽 + 执行器（PlayerController.ets / InsightIntentExecutorImpl.ets）"
```

## Implementation Strategy

### MVP First

1. Phase 1 基建（T001）
2. Phase 2 US1 核心（T002→T003→T004）——T004 完成即 US1/US2 达成
3. T005/T006 并行补齐 US3/US4
4. T007 文档同步 → T008 构建绿 → T009 收尾停点

### 增量交付

单轮一批完成（9 任务小轮次，不拆多轮）；构建绿后四项真机待验交用户日常取证。

## Notes

- [P] 任务 = 不同文件、无未完成依赖；T002/T003 同文件顺序执行不并行
- [Story] 标签映射 spec.md 用户故事，可追溯
- US2 无独立任务：与 US1 共享同一机制（意图注册），强制拆分会制造伪任务
- 每完成一批 `.ets` 改动跑 `arkts_check`，全量过后 `devecocli build`
- **汇总**: 总任务 9（实施 7 + 验证 2）；按故事 US1 3 任务（T002-T004）、US2 零新增（同机制）、US3 1（T005）、US4 1（T006）、基建 1（T001）、文档 1（T007）；并行机会 T005/T006×US1 链；MVP 范围 T001-T004
- 验证范围 build-only：停在真机前，真机复验由用户日常使用取证（播控中心四项）
