# Tasks: v0.9-part2

**Input**: Design documents from `spec/v0.9-part2/`
**Prerequisites**: plan.md（已对齐）、spec.md（已对齐）

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可并行（不同文件、无未完成依赖）
- **[Story]**: 所属用户故事（US1）
- 任务描述含精确文件路径
- 本批次其余功能确定后在本文件追加任务，编号续排

**实施轮次建议**: 断流重连单批实施（4 实施/收尾任务 + 1 验证任务）；先码表与字段，再分型入口与重连流程，最后文档与构建。

**执行约束**（实施方必读）:

- Constants 唯一真相源：断流码集合与新增文案只入 `service/Constants.ets`，色彩一律 `$r('app.color.*')`、数值一律 token，禁裸数字硬编码
- 禁 `any`/`unknown`/`as` 类型断言（ArkTS 严格模式；错误对象按既有 `BusinessError` 写法处理）
- 注释只写代码说不出的为什么，轮次短标识 `v0.9-p2`（如 `v0.9-p2 FR-001`），不带日期
- 复用既有旁路预载/交接与链龄判定机制，不引入新的播放器生命周期模型
- 每完成一批 `.ets` 改动跑 `arkts_check` 预检后再进入构建

## Path Conventions

- 单模块应用：源码路径相对仓库根 `entry/src/main/ets/`（model/service/pages 分层，依赖单向 service→model）
- 工件路径：`spec/v0.9-part2/`
- 本轮均为既有文件最小增量，无新增源文件

---

## Phase 1: Foundational（断流码表与运行时状态）

- [X] T001 [P] Constants 新增 IO 断流码集合（首版仅 5400103，宁缺毋滥） — `entry/src/main/ets/service/Constants.ets`（FR-001/D1）

**Checkpoint**: 码表就绪，分型入口可开工。

---

## Phase 2: User Story 1 - 播放中 5400103 断流自动续播 (Priority: P1)

**Goal**: 5400103 播中断流不停播，自动保存断点、重取直链、从断点无感续播；失败转既有停止链路。
**Independent Test**: 播放中人为制造 5400103 断流，验证自动重连续播、进度无损、无错误提示（真机约六天一次，复验由日常使用取证，日志留触发/成功链）。

- [X] T002 [US1] 运行时状态与取流快照：`currentStreamUrls`/`reconnectUsedForLink` 字段，取流成功点位（playIndex 换档与 setQualityTier resolve 两处）随 `currentLinkDeadlineMs` 同点位刷新 — `entry/src/main/ets/service/PlayerController.ets`（FR-002/D2/D4）
- [X] T003 [US1] onError 分型改造与重连门：`attachPlayerCallbacks.onError` 先判错误码——命中 IO 断流码集合且门条件通过进入自动重连，其余码走既有停止链路原样；门内拦截准备中/旁路占用/无当前曲目/本链路已重连/索引无效；在途再报错不二次重连 — `entry/src/main/ets/service/PlayerController.ets`（FR-001/FR-004/D1/D3/D4）
- [X] T004 [US1] 重连流程与失败收口：记录断点 currentTime→取流判定（deadline 有效且持有 URL 快照：复用当前直链零 API；过期或未知：`resolveAudioTrack` 重解析一次）→旁路预载→loadToken 比对交接（用户操作优先，过期即丢弃）→seek 断点续播→交接后重设音量均衡增益；暂停态保断点停声；失败走既有停止链路（toast 分型+等人工）不连环；日志契约（触发码/断点/取流判定/交接结果/成功续播位置/失败原因各一行） — `entry/src/main/ets/service/PlayerController.ets`（FR-001/FR-002/FR-003/FR-004/D2/D3/D4）

**Checkpoint**: US1 完整可用——断流自动重连全链。

---

## Phase 3: Polish（文档与自查收尾）

- [X] T005 [P] docs/architecture.md 同步：PlayerController 职责补「IO 断流自动重连」；确认 BILI_NOTES §3.15 实测记录在位 — `docs/architecture.md`、`BILI_NOTES.md`（plan 文档同步义务）
- [X] T006 [P] token 自查：本轮改动文件色彩 `$r('app.color.*')`、数值 Constants token、无裸数字硬编码；豁免登记 `docs/token-exemptions.md` — 本轮改动 `.ets` 文件

---

## Phase 4: Verification

<!-- verification_scope: build-only -->

**Purpose**: 构建验证与收尾停点（默认停在真机前）

- [X] T007 构建验证：本轮全部改动 `.ets` 先过 `arkts_check`，再 `devecocli build` 修复循环直至绿
- [X] T008 收尾停点：diff 自查（既有换档/链龄换链调用点与停止链路零改动），输出真机待验事项（5400103 日常使用取证，日志触发/成功链），停在真机前

---

## Phase 5: User Story 2 - 播放列表连续播放不中断 (Priority: P1)

**Goal**: 顺序/倒序自动前进到端点回绕继续、跳过已播完条目，全部播完才停止；随机/单曲循环/手动切歌不变；播放顺序面板常驻提示「已完播剧集会自动跳过」。
**Independent Test**: 构造未播+已播混合队列，顺序模式播至末项，验证回绕续播最近未播条目、跳过已播完，全部播完停止；打开播放顺序面板可见提示文案。

- [X] T009 [US2] `handleCompleted` 顺序/倒序分支改造：全完播（`isAllEntriesCompleted`）→停止；否则按方向（SEQUENTIAL +1 / REVERSE -1，模长回绕）扫描跳过 `isEntryCompleted` 已播完条目，命中首条未播完条目 `playIndex` 播放，扫描一圈无未播完则停止；新增私有扫描方法；随机/单曲循环/手动 `next()/prev()` 零改动；日志留回绕/跳过/全完播停止 — `entry/src/main/ets/service/PlayerController.ets`（FR-005/D5/SC-004/SC-005）
- [X] T010 [US2] 播放顺序面板常驻提示：Constants 增文案 token「已完播剧集会自动跳过」；`PlayerOverlay`「播放顺序」`ListRow` 四模式列表附近加一行常驻说明文字（字号 `TOKEN_FONT_AUX`/色 `text_secondary`，无交互） — `entry/src/main/ets/service/Constants.ets`、`entry/src/main/ets/pages/PlayerOverlay.ets`（FR-009/D7/SC-007）

**Checkpoint**: US2 完整可用——连续播放不中断且用户可感知跳过说明。

---

## Phase 6: User Story 3 - 源详情页「已入队」标识 (Priority: P2)

**Goal**: 源详情页对「在队列且未播完」的剧集展示系统图标，与已播✓ 互斥并随队列变化刷新。
**Independent Test**: 入队若干未播集（含自动入队），验证行显图标；播完后图标被已播✓ 替换；移除后图标消失。

- [X] T011 [US3] `enqueuedSet` 派生与订阅：`@Local enqueuedSet` + `lastQueueVersion` + 退订句柄；`loadEnqueuedSet()` 从 `controller.playlist` 派生 bvid 集；`aboutToAppear` 订阅控制器（仅 `playlistVersion` 变化时重建）、`aboutToDisappear` 退订；onReady/本页手动入队两处/下拉刷新自动入队后各补重建 — `entry/src/main/ets/pages/SourcePage.ets`（FR-006/FR-008/D6）
- [X] T012 [US3] 行内第二行右侧标记区新增已入队系统图标：`if isPlayed → 已播✓ else if enqueuedSet.has(bvid) → 已入队图标`（`sys.symbol.list_bullet_circle`，`$r('app.color.text_secondary')`，字号复用 `TOKEN_FONT_TITLE`），与已播✓ 互斥 — `entry/src/main/ets/pages/SourcePage.ets`（FR-006/FR-007/D6/SC-006）

**Checkpoint**: US3 完整可用——入队状态可见。

---

## Phase 6b: User Story 4 - 逆序「下一首播放」按方向生效 (Priority: P2)

**Goal**: 逆序模式下「下一首播放」插到当前条目之前，当前条播完即播它；顺序/随机/追加队尾不变。
**Independent Test**: 逆序播放中对某未入队剧集选「下一首播放」，当前条播完立即播该条，currentIndex 高亮不错位。

- [X] T017 [US4] `loadPlaylistAndPlay` 逆序分支：`insertAfterCurrent && currentIndex>=0` 且 `playMode===REVERSE` 时 `insertAt=当前游程组首`、`currentIndex += toAdd.length`；非逆序维持组尾 +1 与 `designatedNextQueue` 登记；状态文案区分「之前/之后/末尾」三态 — `entry/src/main/ets/service/PlayerController.ets`（FR-010/D8/SC-008）

**Checkpoint**: US4 完整可用——逆序「下一首播放」即时生效。

---

## Phase 6c: User Story 5 - 入队/重排统一（已在队列条目重入列可调序）(Priority: P2)

**Goal**: 抽公用定位放置，入队与队列重排共用；已在队列条目重入列按意图重排（下一首按方向、添加到队列末移到队尾），不再去重跳过。
**Independent Test**: 对已在队列条目重复选择「下一首播放」/「添加至队列末」/队列内移动，验证按方向与意图重排到位、currentIndex 不错位；新条目仍正常插入。

- [X] T018 [US5] 新增私有 `placeItemsRelative(items, toEnd)` 公用（方向感知定位：逆序当前游程前 / 其余后 / 队尾；已在队列先摘除再插入；与当前游程重叠排除；重排后按复合键重定位 currentIndex + designatedNextQueue 同步）；`loadPlaylistAndPlay` 重构为「入队检测（互动过滤、不预去重）→ placeItemsRelative」，文案区分新增/调整/移队尾、`lastEnqueueSkipped` 归零；`moveFlatItems` 改为收集条目后调同一公用 — `entry/src/main/ets/service/PlayerController.ets`（FR-011/D9/SC-009）

**Checkpoint**: US5 完整可用——入队与重排行为一致。

---

## Phase 6d: User Story 6 - 入队/队列移动提示文案与日志 (Priority: P2)

**Goal**: 入队 toast 按新增/重排/混合/当前播放/起播/互动/失败分类（无方向无计数）；弃用不可见 statusMsg 改日志；队列移动 toast「挪至下一项/挪至末尾」，仅选当前播放条目提示「正在播放」。
**Independent Test**: 触发新增/重排/混合入队、只选当前播放条目移动、队列多选下一首/移到最后，核对 toast 文案与日志。

- [X] T019 [US6] 入队提示与 statusMsg 弃用（A/B）：`Constants` 删 `TOAST_SKIP_DUPLICATE`/`TOAST_SKIP_MIXED`、`TOAST_FAV_COMPLETING` 改「正在校验」、新增「位置已调整」「已入队、调整」「正在播放」；`PlayerController` 增 `lastEnqueueHasNew`/`lastEnqueueHasRepositioned` 快照并在 `loadPlaylistAndPlay` 各分支赋值、删各分支 `statusMsg` 赋值、补入队日志 `enqueue place new/exist/toEnd/mode/placed`、`enqueueToast` 扩参按两布尔三态 + DUPLICATE→正在播放；4 处调用点（SourcePage×2、HomePage、AddSubscriptionSheet）传两布尔 — `entry/src/main/ets/service/Constants.ets`、`entry/src/main/ets/service/PlayerController.ets`、`entry/src/main/ets/pages/SourcePage.ets`、`entry/src/main/ets/pages/HomePage.ets`、`entry/src/main/ets/pages/AddSubscriptionSheet.ets`（FR-012/D10/SC-010）
- [X] T020 [US6] 队列移动提示（C）：`QueueSheet.moveSelected` toast 改「挪至下一项/挪至末尾」、`moved==0`（仅选当前播放条目）弹「正在播放」且不移动/不保存/不退多选；`PlayerController.moveFlatItems` 删 `statusMsg`、保留 `move flat items` 日志；新增文案常量 — `entry/src/main/ets/component/QueueSheet.ets`、`entry/src/main/ets/service/Constants.ets`、`entry/src/main/ets/service/PlayerController.ets`（FR-012/D11/SC-010）

**Checkpoint**: US6 完整可用——提示与动作一致、日志可追溯。

---

## Phase 7: Polish（追加批次收尾）

- [X] T013 [P] docs/architecture.md 同步：PlayerController 职责补「顺序/倒序连续播放（回绕+跳过已播完+全完播停）」与「逆序『下一首播放』前插」与「入队/重排统一（placeItemsRelative）」；SourcePage 职责补「行内已入队标识」；PlayerOverlay 职责补「播放顺序面板循环跳过说明」 — `docs/architecture.md`（plan 文档同步义务）
- [X] T014 [P] token 自查：本轮改动文件色彩 `$r('app.color.*')`、数值 Constants token、无裸数字硬编码；豁免登记 `docs/token-exemptions.md` — 本轮改动 `.ets` 文件

---

## Phase 8: Verification（追加批次）

<!-- verification_scope: build-only -->

**Purpose**: 构建验证与收尾停点（默认停在真机前）

- [X] T015 构建验证：本轮新增改动 `.ets` 先过 `arkts_check`，再 `devecocli build` 修复循环直至绿
- [X] T016 收尾停点：diff 自查（随机/单曲循环/手动切歌路径零改动、已播✓ 既有渲染不动），输出真机待验事项（顺序/倒序回绕续播与跳过已播完、全完播停止、播放顺序面板提示文案、源页入队图标与已播✓ 互斥及刷新），停在真机前
- [X] T021 [US6] 构建验证：T019/T020 改动 `.ets` 先过 `arkts_check`，再 `devecocli build` 修复循环直至绿；收尾停在真机前（真机待验：入队新增/重排/混合/当前播放/起播/互动/失败/正在校验各 toast、队列移动「挪至下一项/挪至末尾」、只选当前播放条目「正在播放」、日志 new/exist/toEnd/mode 与 move items）

---

## Dependencies & Execution Order

### 依赖图

```mermaid
graph TD
  T001-->T003
  T002-->T003
  T003-->T004
  T004-->T005
  T004-->T006
  T005-->T007
  T006-->T007
  T007-->T008
  T009-->T013
  T010-->T013
  T011-->T013
  T012-->T013
  T017-->T013
  T018-->T013
  T009-->T015
  T010-->T015
  T011-->T015
  T012-->T015
  T013-->T015
  T014-->T015
  T017-->T015
  T018-->T015
  T019-->T021
  T020-->T021
  T015-->T016
```

### 说明

- T001/T002 基建先行，可与彼此并行（不同关注点、同文件顺序执行）
- T003 依赖 T001 码表与 T002 字段；T004 依赖 T003 入口；T005/T006 收尾可并行；T007 验证在全部实施与收尾后执行（US1 批次已完成）
- 追加批次：T009（US2 播控）、T010（US2 提示）、T017（US4 逆序下一首）、T018（US5 统一入队/重排）相互独立可并行；T011→T012 同文件（SourcePage）顺序执行；T013/T014 收尾可并行；T015→T016 在全部实施与收尾后执行
- T017/T018 均改 `PlayerController.ets`，顺序执行不并行
- US6（T019/T020）共用 `PlayerController.ets`/`Constants.ets`，顺序执行；T019→T020→T021（构建验证）

## Parallel Example

```text
# T001 × T002 基建（不同关注点）:
Task: "T001 [P] Constants 新增 IO 断流码集合（service/Constants.ets）"
Task: "T002 [US1] PlayerController 运行时状态与取流快照（service/PlayerController.ets）"

# T005 × T006 收尾并行:
Task: "T005 [P] architecture/BILI_NOTES 文档同步"
Task: "T006 [P] token 自查（本轮改动 .ets）"

# 追加批次 T009 × T010 可并行（不同文件）:
Task: "T009 [US2] PlayerController handleCompleted 连续播放（service/PlayerController.ets）"
Task: "T010 [US2] Constants 文案 token + PlayerOverlay 面板提示（service/Constants.ets、pages/PlayerOverlay.ets）"
```

## Implementation Strategy

### MVP First

1. T001 码表 + T002 运行时状态
2. T003 分型入口与重连门 → T004 重连流程与失败收口——US1 完整交付
3. T005/T006 收尾 → T007/T008 构建验证与真机前停点

### 追加批次交付

1. US2：T009 连续播放 + T010 循环跳过提示（可并行）
2. US3：T011 enqueuedSet 订阅 → T012 行内图标（同文件顺序）
3. US4：T017 逆序「下一首播放」前插（可并行）
4. US5：T018 入队/重排统一定位（placeItemsRelative）
5. US6：T019 入队提示 + T020 队列移动提示（同文件顺序）→ T021 构建验证
6. T013/T014 收尾 → T015/T016 构建验证与真机前停点

### 增量交付

当前功能单批完成；part2 其余功能确定后在同目录追加 US/FR/D/Task，编号续排并复用同一验证阶段。

## Notes

- [P] 任务 = 不同文件、无未完成依赖；同文件任务顺序执行不并行
- 每完成一批 `.ets` 改动跑 `arkts_check`，全量过后 `devecocli build`
- **汇总（本轮追加批次）**: 实施 6（T009/T010 US2 + T011/T012 US3 + T017 US4 + T018 US5）+ 收尾 2（T013/T014）+ 验证 2（T015/T016）= 10；并行机会 T009×T010×T017（T018 与 T017 同文件顺序）；验证范围 build-only，停在真机前
- **汇总（US6 提示/日志批次）**: T019（入队 toast + statusMsg 弃用 + 日志）+ T020（队列移动 toast + 正在播放）+ T021（构建验证）= 3，待实施；T019/T020 同文件顺序
- **汇总（历史 US1 批次）**: 总任务 8（T001-T008），已完成
