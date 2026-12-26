# Tasks: 队列面板观感与删除接续

**Input**: Design documents from `spec/v0.9-part4/`
**Prerequisites**: plan.md（已对齐）、spec.md（已对齐）

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可并行（不同文件、无未完成依赖）
- **[Story]**: 所属用户故事（US1~US4）
- 任务描述含精确文件路径

**实施轮次建议**: 第一批（T001~T008）已完成；第二批分两段：US3 自动入列方向（T009~T010）→ US4 删除接续与不重播（T011~T016）→ 收尾（T017）→ 构建验证（T018~T019）。

**执行约束**（实施方必读）:

- 第二批源码改动集中在 `entry/src/main/ets/service/PlayerController.ets`，同文件任务串行
- 条目级判断一律用游程 `[start, end]`；`currentIndex ± 1` 只用于页级播放
- 复合键统一经 `BiliVideo.itemKeyOf` 生成，禁止裸拼字符串
- 不改 `playlist.json` 字段与格式；不合并 `forwardHistory` 与 `designatedNextQueue`
- 不新增设置项、交互入口、色值；不改多 P 组内前进顺序
- 注释只写代码说不出的为什么，轮次短标识 `v0.9-p4`，不带日期
- 禁 `any`/`unknown`/`as` 类型断言；每批改动后跑 `arkts_check` 再构建

## Path Conventions

- 单模块应用：源码路径相对仓库根 `entry/src/main/ets/`
- 工件路径：`spec/v0.9-part4/`

---

## Phase 1: Setup（第一批已完成）

- [X] T001 核对工作区 `component/QueueSheet.ets` 现有实现与 spec/plan 的一致性 — `entry/src/main/ets/component/QueueSheet.ets`

**Checkpoint**: 第一批偏离项为零，无需修正。

---

## Phase 2: Foundational

第一批无共享基建；第二批的共用目标解析在 T012 内一并实现。

---

## Phase 3: User Story 1 - 多选操作图标与文案统一 (Priority: P1)

- [X] T002 [US1] 「移到最后」图标 `text_and_arrow_down` + 气泡「移到最后」；「移到下一项」图标 `arrow_right_to_line` + 气泡「移到下一项」 — `entry/src/main/ets/component/QueueSheet.ets`
- [X] T003 [US1] 核对三动作按钮禁用规则与点击语义未变 — `entry/src/main/ets/component/QueueSheet.ets`

---

## Phase 4: User Story 2 - 队列列表底部留白 (Priority: P2)

- [X] T004 [US2] `LIST_BOTTOM_GAP = 12` 与内容末端偏移 `SHEET_FADE_HEIGHT + LIST_BOTTOM_GAP` — `entry/src/main/ets/component/QueueSheet.ets`

---

## Phase 5: Polish（第一批）

- [X] T005 [P] 检索多选操作行「下一首播放」残留；确认未新增色值/字号/图标资源 — `entry/src/main/ets/`
- [X] T006 第一批改动 `.ets` 的 `arkts_check` 预检 — `entry/src/main/ets/component/QueueSheet.ets`

---

## Phase 6: Verification（第一批）

<!-- verification_scope: build-only -->

- [X] T007 执行 `devecocli build` 至通过 — 仓库根
- [X] T008 收尾停点：汇总第一批改动与待真机确认项 — 无文件改动

---

## Phase 7: User Story 3 - 逆序自动入列方向 (Priority: P2)

**Goal**: 自动入列（插入位置=下一项）按模式落位；正序与追加队末不变；批内顺序与多 P 入口页沿用现状。

**Independent Test**: 逆序开启某源「下一项」入列，刷新后按下一首直接播到新集；切正序重复，落位与改动前一致。

- [X] T009 [US3] 自动入列插入位置接入「游程为锚 + 模式判定」：逆序取当前游程起点、其余取游程末 + 1，`0` 下限保护；正序与追加队末路径不受影响 — `entry/src/main/ets/service/PlayerController.ets`（FR-007/FR-010）
- [X] T010 [US3] 核对一次多条的顺序（旧→新整批落位、逆序最后插入先播）与多 P 入列（P1…Pn 原样、逆序从末页进入）未被改动 — `entry/src/main/ets/service/PlayerController.ets`（FR-008/FR-009）

**Checkpoint**: US3 可独立验证。

---

## Phase 8: User Story 4 - 删除当前条目按方向接续且不重播 (Priority: P1)

**Goal**: 删除当前条目按方向接续、多 P 整组删除、随机模式不再连播两遍。

**Independent Test**: 逆序删第 3 条播第 2 条；随机 A→上一首到 B→删 B→A 播完后不是 A。

- [X] T011 [US4] 删除判定改为条目粒度：选中键命中当前组任一分 P 时按「删当前条目」处理并展开整组键；先移除当前组之外的选中项并修正下标 — `entry/src/main/ets/service/PlayerController.ets`（FR-011/FR-012）
- [X] T012 [US4] 整组删除当前条目并记录锚点；按模式取邻居：正序取锚点、逆序取锚点前一位，越界取模；删空走既有停播链路；该目标解析抽为内部纯函数供后续复用 — `entry/src/main/ets/service/PlayerController.ets`（FR-013/FR-015，依赖 T011）
- [X] T013 [US4] 接续目标为多 P 时复用组头入口页规则：有历史用历史页，否则正序最小页、逆序最大页 — `entry/src/main/ets/service/PlayerController.ets`（FR-014，依赖 T012）
- [X] T014 [US4] 仅命中当前组非当前页的删除保持不切歌、不打断播放，剩余分 P 仍按组处理 — `entry/src/main/ets/service/PlayerController.ets`（FR-016，依赖 T011）
- [X] T015 [US4] 删除条目时同步随机播放序列：移除被删键并修正游标；删除当前条目按其方向规则接续 — `entry/src/main/ets/service/PlayerController.ets`（FR-032，依赖 T012）
- [X] T016 [US4] 取消收藏等其它删当前路径并入同一取邻居规则，移除其单独决定切歌目标的分支 — `entry/src/main/ets/service/PlayerController.ets`（FR-019，依赖 T012）

**Checkpoint**: US3 + US4 全部可独立验证。

---

## Phase 8b2: User Story 7 - 随机模式合并为持久化播放序列 (Priority: P1)

**Goal**: 用单条序列 + 游标替代「前进记录 + 指定下一首」，持久化并重启恢复。

**Independent Test**: 随机连续播 3 条后重启，下一首按序列继续；上一首回到序列前一条。

- [X] T023 [US7] 新增 `randomSequence` / `sequenceCursor` 及其持久化（`playlist.json` 新字段、旧文件以当前条目初始化）；序列追加/去重/上限裁剪 — `entry/src/main/ets/service/PlayerController.ets`、`entry/src/main/ets/service/AppStore.ets`（FR-018/FR-027/FR-030/FR-033）
- [X] T024 [US7] 随机 `next()` 改为游标后移、到末才随机抽取追加；`prev()` 改为游标前移（首条无动作）；手动点播同步游标 — `entry/src/main/ets/service/PlayerController.ets`（FR-028/FR-029/FR-031，依赖 T023）
- [X] T025 [US7] 移除 `forwardHistory` / `shuffleHistory` / `takeForwardIndex` / `pushForwardHistory` / `pushShuffleHistory` 及相关分支；入队与移动的指定登记改为写入序列 — `entry/src/main/ets/service/PlayerController.ets`（FR-018，依赖 T024）

**Checkpoint**: US7 可独立验证。

---

## Phase 8b: User Story 5 - 自动前进不跳过已完播，整队听完即停 (Priority: P1)

**Goal**: 顺序/倒序自动前进回到相邻下标 + 取模回绕，不跳过已完播；整队全部完播后停止。

**Independent Test**: 已听 3 条 + 未听 2 条的队列，播完当前条目后应重播已听条目并最终走到未听条目；全部听完后再播完一条应停在「播放结束」。

- [X] T020 [US5] `handleCompleted` 顺序/倒序分支改为「整队全部完播则停，否则调 `next()` 取相邻下标」；删除按完播扫描目标下标的方法 — `entry/src/main/ets/service/PlayerController.ets`（FR-021/FR-022）
- [X] T021 [US5] 核对手动上一首/下一首不受全完播停止限制；单曲循环、随机全完播停止、睡眠播完即停、用户暂停四条路径未受影响 — `entry/src/main/ets/service/PlayerController.ets`（FR-023）

**Checkpoint**: US5 可独立验证。

---

## Phase 8c: User Story 6 - 首页订阅行新集徽标移入标题行 (Priority: P3)

**Goal**: 徽标移入标题行、位于自动入列图标左侧并靠右；显隐与样式不变。

**Independent Test**: 有/无新集、开/关自动入列四种组合下核对标题行内元素顺序与对齐。

- [X] T022 [US6] 将新集徽标从文字列之后移入标题行，排在自动入列 `SymbolGlyph` 之前，标题保持弹性宽度使徽标与图标靠右成组；沿用既有样式与间距，不新增资源 — `entry/src/main/ets/pages/HomePage.ets`（FR-024~FR-026）

**Checkpoint**: US6 可独立验证。

---

## Phase 9: Polish（第二批）

- [X] T017 同步活文档：`docs/PROJECT_NOTES.md` 中「插入位置随播放方向修正」候选条目按实现结果销项或改写；对改动 `.ets` 执行 `arkts_check` — `docs/PROJECT_NOTES.md`、`entry/src/main/ets/service/PlayerController.ets`

---

## Phase 10: Verification（第二批）

<!-- verification_scope: build-only -->

- [X] T018 执行 `devecocli build`，按错误逐轮修复并重跑，直到构建通过 — 仓库根
- [X] T019 收尾停点：汇总改动文件、构建结果与待真机确认项（逆序自动入列落位、逆序/正序删除接续、多 P 整组删除与入口页、随机模式不重播、取消收藏接续） — 无文件改动

---

## Dependencies & Execution Order

- 第一批（T001~T008）已完成。
- 第二批：US3（T009→T010）与 US4（T011→T012→T013/T015/T016，T014 依赖 T011）串行；T017 在源码落定后；T018/T019 最后。
- 同文件（`PlayerController.ets`）任务不得并行。

## Parallel Execution Guide

| Phase | Tasks | Required Files | Execution Notes |
|---|---|---|---|
| US3 | T009 / T010 | `PlayerController.ets` | 同文件串行；T010 为只读核对 |
| US4 | T011 / T012 / T014 / T013 / T015 / T016 | `PlayerController.ets` | 同文件串行；T012 后 T013/T015/T016 可任意顺序 |
| Polish | T017 | `docs/PROJECT_NOTES.md` + 源码 | 文档与静态检查，需源码落定 |

## Implementation Strategy

1. T009 补自动入列方向 → T010 回归核对 → 停点验证逆序入列
2. T011~T012 删除判定与接续 → T013/T014 入口页与部分页删除 → T015/T016 随机记录与取消收藏
3. T017 文档与静态检查 → T018 构建 → T019 交真机确认

## Parallel Example

```bash
# 第二批只有只读核对可与其他步骤交错
Task: "T010 核对批内顺序与多 P 入列未被改动"
```

## Notes

- 总任务数：25（第一批 8 已完成 / 第二批 17）
- 第二批构成：US3 2 / US4 6 / US5 2 / US6 1 / US7 3 / Polish 1 / Verification 2
- 独立测试判据：US3 看逆序自动入列后下一次前进是否直达；US4 看删除接续方向、整组删除、随机不重播；US5 看已完播条目是否照常重播、整队完播后是否停止；US6 看标题行元素顺序与对齐；US7 看随机序列重启后能否继续、上一首是否按序列回退
- 风险点：删除流程改造会触及多选批删与取消收藏两条调用链，需在 T012 后逐条回归；US5 移除完播扫描后，顺序/倒序的终点只依赖「整队完播」判定；US7 引入持久化字段，需兼容旧 `playlist.json` 并回归入队/移动/删除三处登记
