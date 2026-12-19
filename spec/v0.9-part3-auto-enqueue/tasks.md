# Tasks: NEW 判新口径、自动入列与稍后再看源

**Input**: Design documents from `spec/v0.9-part3-auto-enqueue/`
**Prerequisites**: plan.md（已对齐）、spec.md（已对齐）

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 可并行（不同文件、无未完成依赖）
- **[Story]**: 所属用户故事（US1/US2/US3）
- 任务描述含精确文件路径

**实施轮次建议**: 单轮实施（22 任务）。批内顺序：前置实测与模型基建（T001-T007）→ US1（T008-T010）→ US2（T011-T014）→ US3（T015-T017）→ 收尾（T018-T020）→ 构建验证（T021-T022）。`SourcePage.ets` 被 US1/US2/US3 连续触达，按 T008 → T011 → T015 串行；`HomePage.ets` 按 T009 → T012 → T015 串行。

**执行约束**（实施方必读）:

- Constants 唯一真相源：新文案/键/数值只入 `service/Constants.ets`；类型色复用收藏夹 `sub_type_fav`，不新增色值
- 禁 `任何`/`unknown`/`as` 类型断言（ArkTS 严格模式）
- 注释只写代码说不出的为什么，轮次短标识 `v0.9-p3`（如 `v0.9-p3 FR-011`），不带日期
- 新代码沿用 V2 装饰器；单 struct 内不混 V1
- 稍后再看接口字段（`add_at`）以 T001 实测结论为准；不可用时按发布时间回退
- `autoEnqueueInsert` 语义：`0` 关闭（默认）/ `1` 下一项 / `2` 队列末；默认关闭
- 旧数据不做迁移；不新增兼容代码
- 每完成一批 `.ets` 改动跑 `arkts_check` 预检后再进入构建

## Path Conventions

- 单模块应用：源码路径相对仓库根 `entry/src/main/ets/`（model/service/pages 分层，依赖单向 service→model）
- 工件路径：`spec/v0.9-part3-auto-enqueue/`
- 无新增页面；`pages/AutoEnqueuePage.ets` 在本轮移除

---

## Phase 1: Setup（前置实测）

**Purpose**: 落实稍后再看接口字段，避免按错误字段实现

- [X] T001 实测登录态稍后再看列表接口：确认 `x/v2/history/toview` 返回 `add_at`，并验证 `/web` 回退字段；把结论补入 `BILI_NOTES.md` §1/§3 — `BILI_NOTES.md`（D1）

**Checkpoint**: 接口字段确定，后续任务可按实测结果落地。

---

## Phase 2: Foundational（模型与服务基建）

**Purpose**: 五源类型、三个时间字段、稍后再看取数与统一源时间规则

**⚠️ CRITICAL**: 本阶段完成前，任何用户故事不得开工

- [X] T002 [P] `BiliVideo` 增加 `favTime` / `laterTime`（默认 `0`）与 `toRecord`/`fromRecord` 序列化增补；缺失读取为 `0` — `entry/src/main/ets/model/BiliVideo.ets`（FR-001/FR-023/D2）
- [X] T003 [P] `Subscription` 增加 `TYPE_WATCH_LATER`；`autoEnqueueInsert` 三态语义（0 关闭/1 下一项/2 队列末）；模型不再包含 `autoEnqueue` 字段 — `entry/src/main/ets/model/Subscription.ets`（FR-008/FR-022/D4/D10）
- [X] T004 [P] `Constants` 新增稍后再看类型标签、菜单文案「自动入列」与三选项文案；删除自动添加总览页/跳过已播键/旧位置文案 — `entry/src/main/ets/service/Constants.ets`（FR-008/FR-017/D7）
- [X] T005 [P] `BiliService` 收藏夹解析增加 `favTime = fav_time`（`pubdate` 保持 `pubtime`）；新增 `fetchWatchLater` 与 `fetchWatchLaterWeb` 回退，映射 `add_at → laterTime` — `entry/src/main/ets/service/BiliService.ets`（FR-001/FR-023/D1/D2）
- [X] T006 新增统一源时间选择规则（收藏夹 `favTime`、稍后再看 `laterTime`、其余 `pubdate`；缺失回退 `pubdate`），供判新、角标、入列共用 — `entry/src/main/ets/model/Subscription.ets`（FR-003/FR-012/D3）
- [X] T007 `SubscriptionStore.refreshSubscription` 增加 `watchLater` 分支；刷新成功时按源类型补首次入列基线（缓存为空则保持 0）— `entry/src/main/ets/service/SubscriptionStore.ets`（FR-019/FR-023/D5/D10，依赖 T005/T006）

**Checkpoint**: 模型、常量、稍后再看取数与统一时间规则就绪，三个 US 可开工。

---

## Phase 3: User Story 1 - NEW 按源类型正确提示 (Priority: P1) 🎯 MVP

**Goal**: 收藏夹新加入的旧视频能标 NEW；UP/合集/系列保持新发布语义；收藏夹源详情不展示日期。

**Independent Test**: 收藏一条旧视频后刷新，源页出现 NEW、首页角标 +1；收藏夹源详情无日期，播放页仍显示发布时间。

- [X] T008 [US1] `countNew` 改为按源类型取时间（收藏夹 `favTime`、其余 `pubdate`），首页角标与刷新提示共用 — `entry/src/main/ets/model/Subscription.ets`（FR-001/FR-003/FR-004/D3，依赖 T006）
- [X] T009 [US1] 源页 `isNew` 按源类型取时间；收藏夹与稍后再看行内不渲染日期，UP/合集/系列保持 — `entry/src/main/ets/pages/SourcePage.ets`（FR-006/FR-024/D3/D9）
- [X] T010 [US1] 首页角标调用点适配新 `countNew` 签名，验证三源口径一致 — `entry/src/main/ets/pages/HomePage.ets`（FR-004/D3）

**Checkpoint**: US1 独立可验；MVP 可交付。

---

## Phase 4: User Story 2 - 自动入列：源页三选一，NEW 触发 (Priority: P2)

**Goal**: 源页三态控制自动入列；有待处理内容才执行；首页显示状态图标。

**Independent Test**: 分别设置关闭/下一项/队列末，刷新含新内容，验证不入列/插入当前之后/追加队尾；首页图标同步。

- [X] T011 [US2] `autoEnqueueRefreshed` 改为：`autoEnqueueInsert !== 0` 才执行；待处理量（条目时间 > `autoEnqueueSince`）为 0 直接返回；按源取时间、旧→新排序、水位推进；固定跳过已播 — `entry/src/main/ets/service/PlayerController.ets`（FR-011~FR-015/FR-017/FR-020/D3/D6）
- [X] T012 [US2] 源页「自动入列」选单改为三行 `ListRow`（关闭无图标/下一项/队列末，选中态与播放顺序一致），顶部一行说明；选择写盘并触发首页刷新 — `entry/src/main/ets/pages/SourcePage.ets`（FR-008/FR-016/D8，依赖 T009）
- [X] T013 [US2] 首页订阅行标题右侧渲染自动入列状态图标（16、`text_secondary`、按字形墨迹右缩进 `arrow_right_to_line` 6/`text_and_arrow_down` 7 与下方小字省略号对齐、关闭不显示、编辑模式保持）；文字列右 margin 归零使文字盒右缘与封面左缘同 12vp；Index NavBar 可见时发 tick 兜底 — `entry/src/main/ets/pages/HomePage.ets`、`entry/src/main/ets/pages/Index.ets`（FR-016/D8/D11，依赖 T010）
- [X] T014 [US2] 设置页移除自动添加分组；`Index` 移除总览覆盖层；`BackHandler` 移除对应返回分支；删除 `AutoEnqueuePage` 文件 — `entry/src/main/ets/pages/SettingsPage.ets`、`entry/src/main/ets/pages/Index.ets`、`entry/src/main/ets/service/BackHandler.ets`、`entry/src/main/ets/pages/AutoEnqueuePage.ets`（FR-017/D7）

**Checkpoint**: US1 + US2 可独立验证。

---

## Phase 5: User Story 3 - 稍后再看作为订阅源 (Priority: P3)

**Goal**: 登录后可添加稍后再看源，按加入时间判新与入列，源详情不展示日期。

**Independent Test**: 登录后添加稍后再看，加入一条旧视频并刷新，验证 NEW、入列与无日期展示。

- [X] T015 [US3] 添加订阅面板在登录后显示「稍后再看」入口；按 `watchLater:{mid}` 单例去重，未登录不展示 — `entry/src/main/ets/pages/AddSubscriptionSheet.ets`（FR-022/D10）
- [X] T016 [US3] 源页与首页类型分支支持稍后再看：类型标签、颜色复用收藏夹、详情不展示日期 — `entry/src/main/ets/pages/SourcePage.ets`、`entry/src/main/ets/pages/HomePage.ets`（FR-024/D9/D10，依赖 T009/T013）
- [X] T017 [US3] 稍后再看判新与入列回归：按 `laterTime` 判定；条目被移除后不产生 NEW、不入列 — `entry/src/main/ets/service/PlayerController.ets`、`entry/src/main/ets/service/SubscriptionStore.ets`（FR-023/FR-025/FR-026/D3/D10，依赖 T007/T011）

**Checkpoint**: 三个 US 全部可用。

---

## Phase 6: Polish（文档、清理、静态检查）

- [X] T018 [P] 同步活文档：`docs/architecture.md` 源类型与文件职责、`BILI_NOTES.md` 稍后再看实测、`AGENTS.md` 五源表述 — `docs/architecture.md`、`BILI_NOTES.md`、`AGENTS.md`
- [X] T019 清理残留：确认无旧自动添加键/文案/页面引用；检查类型色复用与常量无裸数字 — `entry/src/main/ets/service/Constants.ets` 等改动文件
- [X] T020 对全部改动 `.ets` 执行 `arkts_check` 预检并修复问题 — `entry/src/main/ets/`

---

## Phase 7: Verification

<!-- verification_scope: build-only -->

**Purpose**: 构建验证与收尾停点；默认停在真机前，不部署、不做 UI 验证

- [X] T021 执行 `devecocli build`，按错误逐轮修复并重跑，直到构建通过 — 仓库根
- [X] T022 收尾停点：汇总改动文件、构建结果与待真机验证项（NEW 三源口径、自动入列三态、稍后再看添加/移除、首页图标刷新），交用户真机确认 — 无文件改动

---

## Dependencies & Execution Order

### Phase Dependencies

- Setup（Phase 1）→ Foundational（Phase 2）→ US1 → US2 → US3 → Polish → Verification
- Foundational 完成前不得开始任何 US
- US1 是 US2/US3 的判新基础；US2 与 US3 可在 US1 后并行，但 `SourcePage`/`HomePage` 同文件需按 T012→T016、T013→T016 串行

### User Story Dependencies

- **US1**：依赖 T002/T006，独立可交付（MVP）
- **US2**：依赖 T003/T006/T011，依赖 US1 的判新口径
- **US3**：依赖 T001/T005/T007/T016，依赖 US1/US2 的展示与入列链路

### Parallel Opportunities

- T002/T003/T004/T005 不同文件，可并行
- T018 可与 T019/T020 并行（文档与源码不同文件）
- 其余任务按文件与依赖串行

---

## Parallel Execution Guide

| Phase | Tasks | Required Files | Execution Notes |
|---|---|---|---|
| Foundational | T002 / T003 / T004 / T005 | `BiliVideo.ets` / `Subscription.ets` / `Constants.ets` / `BiliService.ets` | 四文件互不重叠，可并行 |
| Polish | T018 / T019 | 文档 vs 源码 | 文档与清理可并行；T020 需等源码改动完成 |

---

## Parallel Example

```bash
# Foundational：四个不同文件可并行
Task: "T002 BiliVideo 增加 favTime/laterTime"
Task: "T003 Subscription 增加 TYPE_WATCH_LATER 与三态语义"
Task: "T004 Constants 文案与清理"
Task: "T005 BiliService 收藏夹 favTime 与稍后再看取数"

# Polish：文档与源码清理可并行
Task: "T018 同步 architecture.md / BILI_NOTES.md / AGENTS.md"
Task: "T019 清理旧键、旧文案与常量"
```

---

## Implementation Strategy

### MVP First

1. 完成 T001-T007（接口实测与基建）
2. 完成 T008-T010（US1）
3. 停点验证：收藏夹旧视频 NEW、日期展示、三源口径回归

### Incremental Delivery

1. US1 → 验证 → 可交付
2. US2 → 验证自动入列三态与首页图标
3. US3 → 验证稍后再看添加、判新、入列、移除

---

## Notes

- `SourcePage.ets` 与 `HomePage.ets` 为多 US 共用文件，严格按任务顺序修改，避免同文件并发
- 稍后再看字段结论（T001）决定 T005/T007 的最终映射；若 `add_at` 不可用，按 `pubdate` 回退并在 `BILI_NOTES` 记录
- 不新增类型颜色；稍后再看复用收藏夹 `sub_type_fav`
- 构建通过即收尾，不执行部署与 UI 自动化验证
