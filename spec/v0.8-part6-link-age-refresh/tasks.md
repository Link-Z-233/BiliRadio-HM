# Tasks: 链龄换链（恢复前按 deadline 判定重取直链）

**Input**: Design documents from `spec/v0.8-part6-link-age-refresh/`
**Prerequisites**: plan.md（已通过）、spec.md（已通过）

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可并行（不同文件、无未完成依赖）
- **[Story]**: 所属用户故事（US1/US2/US3）
- 任务描述含精确文件路径

**实施轮次建议**: 单轮实施（9 任务，四文件最小增量），实施+验证一批完成。

**执行约束**（实施方必读）:
- Constants 唯一真相源：新数值/新键只入 `service/Constants.ets` token
- 禁 `any`/`unknown`/`as` 类型断言（ArkTS 严格模式）
- 注释只写代码说不出的为什么，轮次短标识 `v0.8-p6`（如 `v0.8-p6 FR-002`），不带日期
- 每完成一批 `.ets` 改动跑 `arkts_check` 预检后再进入构建
- 守卫代码段（premature completed 区域）与本轮零改动（FR-007），diff 自查确认

## Path Conventions

- 单模块应用：源码路径相对仓库根 `entry/src/main/ets/`（model/service 分层，依赖单向 service→model）
- 工件路径：`spec/v0.8-part6-link-age-refresh/`
- 零新文件，全部任务落在既有四文件

---

## Phase 1: Foundational（数据模型与服务层）

**Purpose**: deadline 承载链路打通（解析→模型），日志基建两件套

- [x] T001 ResolvedAudio 增 `deadlineSec` 字段（Unix 秒，0=缺失）：字段声明+构造参数追加（默认 0），同步类头注释一行 — `entry/src/main/ets/model/AudioQuality.ets`（FR-001）
- [x] T002 resolveAudioTrack 解析 deadlineSec 并精简探针日志：dash/durl 两分支从选中音轨 URL 解析 deadline 秒数入构造（依赖 T001 字段）；两处日志行删除恒空的 `expires=` 字段、`deadline=` 保留 — `entry/src/main/ets/service/BiliService.ets`（FR-001/FR-008）
- [x] T003 [P] 日志滚动上限提升：`LOG_FILE_MAX_BYTES` 由 `512 * 1024` 改 `1024 * 1024`（滚动淘汰逻辑零改动） — `entry/src/main/ets/service/Constants.ets`（FR-009）

**Checkpoint**: 模型承载 deadline 就绪，取流日志已精简。

---

## Phase 2: User Story 1 - 长暂停后恢复不断流 (Priority: P1) 🎯 MVP

**Goal**: 就绪态恢复前判定链龄，命中经旁路交接换新链续播，回退安全。
**Independent Test**: 暂停超链龄后恢复，日志出现判定行与换链行，出声续播无报错。

- [x] T004 [US1] PlayerController 增 `currentLinkDeadlineMs` 字段（毫秒，0=未知，不加观测装饰器）并在 playIndex 取流成功点写入（与 currentQualityCode 等字段更新点并列，`deadlineSec > 0` 才换算毫秒，否则置 0） — `entry/src/main/ets/service/PlayerController.ets`（FR-001）
- [x] T005 [US1] setQualityTier 增可选第三参 `linkRefresh`（默认 false，既有调用点零改动）：true 时跳过「正在切换音质…」「音质切换失败」「已切换 XX」三处状态文案仅留日志；交接成功段写入 `currentLinkDeadlineMs`；done 日志行增 deadline 字段 — `entry/src/main/ets/service/PlayerController.ets`（FR-002/FR-005/FR-006）
- [x] T006 [US1] 新增私有判定 `isLinkAgeStale`（deadline≤0 或 duration≤0 → 跳过并留 skip 日志含原因；否则比较 `duration − currentTime > currentLinkDeadlineMs − Date.now()`，留判定日志 marginMs/remainingMs/decision）并接入 playRequest isPrepared 分支：命中则 `await setQualityTier(currentRequestedTier, false, linkRefresh)`，await 返回后重检 playIntent 再落回既有 `emitUi + play()`（换链成功落新实例、失败回退旧实例同一条 play 兼收；换链在途用户暂停不得自动起播） — `entry/src/main/ets/service/PlayerController.ets`（FR-002/FR-003/FR-004/FR-006）

**Checkpoint**: US1 完整可用——判定命中换链续播、未命中原链直起、失败回退旧链。

---

## Phase 3: User Story 2 - 短暂停恢复零开销 (Priority: P2)

**Goal**: 判定不命中时零新增请求、行为与现版本一致。
**Independent Test**: 播放中暂停数秒恢复，日志判定行 decision=pass，无取流请求。

无独立实施任务——pass 路径即 T006 判定的否定分支（同一代码路径，`decision=pass` 直接落回既有 `play()`），验收随 Verification 阶段确认。

---

## Phase 4: User Story 3 - 判定过程可诊断 (Priority: P3)

**Goal**: 判定（余量/剩余/决定）与换链结果全留日志。
**Independent Test**: 触发一次 pass 与一次 refresh，日志字段完整可还原判定依据。

无独立实施任务——判定日志行随 T006、换链结果日志（done 行 deadline 字段）随 T005 落地，验收随 Verification 阶段确认。

---

## Phase 5: Polish（文档收尾）

- [x] T007 BILI_NOTES §3.15 后续路线条目更新为已实施状态（方案1 链龄换链 → v0.8-p6 落地，一行修正，其余实测记录不动） — `BILI_NOTES.md`

---

## Phase 6: Verification

<!-- verification_scope: build-only -->

**Purpose**: 构建验证与收尾停点（默认停在真机前）

- [x] T008 构建验证：`devecocli build` 绿（编译错误修复循环；本轮编辑的 `.ets` 先过 `arkts_check`）
- [x] T009 收尾停点：diff 自查守卫代码段与既有换档调用点零改动（FR-007），输出真机待验事项（过夜长暂停复现场景：判定行→换链行→续播无 5411006），停在真机前

---

## Dependencies & Execution Order

### 依赖图

```mermaid
graph TD
  T001-->T002
  T002-->T004
  T004-->T005
  T005-->T006
  T006-->T007
  T007-->T008
  T003-->T008
  T008-->T009
```

### 说明

- T001→T002：构造签名先行，解析随后（同调用链）
- T004→T005→T006：同文件（PlayerController.ets）顺序执行
- T003 与 T001/T002 链并行（不同文件）
- T006 完成即 MVP（US1 交付，US2/US3 随同路径达成）
- Verification 在全部实施任务后执行

## Parallel Example

```text
# T003 与 T001→T002 链并行（不同文件、无交叉依赖）:
Task: "T003 [P] LOG_FILE_MAX_BYTES 512KB → 1MB（service/Constants.ets）"
Task: "T001 ResolvedAudio 增 deadlineSec（model/AudioQuality.ets）→ T002 resolveAudioTrack 解析（service/BiliService.ets）"
```

## Implementation Strategy

### MVP First

1. Phase 1 基建（T001→T002，T003 并行）
2. Phase 2 US1 核心（T004→T005→T006）
3. T008 构建绿 → MVP 交付（US1 可用，US2/US3 随同路径达成）
4. T007 文档收尾 → T009 收尾停点

### 增量交付

单轮一批完成（小特性，不拆多轮）；T006 后即可真机日志验证全部三个故事。

## Notes

- [P] 任务 = 不同文件、无未完成依赖；T004-T006 同文件顺序执行不并行
- [Story] 标签映射 spec.md 用户故事，可追溯
- US2/US3 无独立任务：三故事共享同一代码路径（判定+换链），强制拆分会制造伪任务
- 每完成一批 `.ets` 改动跑 `arkts_check`，全量过后 `devecocli build`
- **汇总**: 总任务 9（实施 7 + 验证 2）；按故事 US1 3 任务（T004-T006）、US2/US3 零新增（共享路径）、基建 3（T001-T003）、文档 1（T007）；并行机会 T003×T001/T002 链；MVP 范围 T001-T006
- 验证范围 build-only：停在真机前，真机复验由用户日常使用取证（过夜场景）
