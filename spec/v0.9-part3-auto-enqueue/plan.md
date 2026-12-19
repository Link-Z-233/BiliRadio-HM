# Implementation Plan: NEW 判新口径、自动入列与稍后再看源

**Input**: Feature specification from `spec/v0.9-part3-auto-enqueue/spec.md`

## Summary

三项需求合并为一轮实现：

1. **判新口径按源类型拆分**：收藏夹用加入收藏夹时间，稍后再看用加入稍后再看时间，UP/合集/系列用发布时间；发布时间展示保留在播放页，收藏夹与稍后再看源详情不展示日期。
2. **自动入列**：源页「···」→「自动入列」三选一（关闭/下一项/队列末）；刷新后仅当存在待处理内容时执行；收藏夹/稍后再看按加入时间，其余按发布时间；旧→新排序，去重、跳过已播与互动，只排队不起播；首页订阅行显示状态图标。
3. **稍后再看源**：作为第五种订阅源，登录后可添加，单例；按加入时间判新与入列。

技术路径：沿用现有 `model/service/pages/component` 分层，不引入 MVVM 重构。`BiliVideo` 增加两个独立时间字段，`Subscription` 扩展第五种类型，`PlayerController` 调整自动入列编排，UI 复用 `ListRow` 与 `SymbolGlyph`。

## Technical Context

**Language/Version**: ArkTS / ArkUI，HarmonyOS NEXT，compatibleSdkVersion 26.0.0

**Primary Dependencies**: 零第三方依赖；`@kit.*` 系统能力（网络、文件、 preferences、hilog）

**State Management**: 沿用现有 V2（`@ComponentV2` / `@Local` / `@Param` / `@Monitor`）；`PlayerController` 保持零装饰器广播模式

**Storage**: 文件与 preferences：`subscriptions.json`、每源剧集缓存、`playlist.json`、`AppStore` 偏好；Cookie 走 `SecureStore` + `BiliSession`

**Testing**: 无测试套件；实施后用 `arkts_check` 预检、`devecocli build` 构建验证；UI 验收按 spec 场景真机手工执行

**Target Platform**: HarmonyOS NEXT 手机

**Project Type**: 单模块移动应用

**Performance Goals**: 刷新不新增额外网络请求；稍后再看每次刷新 1 个请求；自动入列只读本地缓存

**Constraints**: 零第三方依赖；B 站接口需登录态与风控约束；单源剧集范围维持“近期一页”（稍后再看为接口返回全量）

**Scale/Scope**: 每源 20～100 条；稍后再看单例；首页订阅列表常见 10～50 源

## Project Structure

### Documentation (this feature)

```text
spec/v0.9-part3-auto-enqueue/
├── spec.md              # 需求
├── plan.md              # 本文件
└── tasks.md             # 后续 Phase 3 产出
```

### Source Code (repository root)

沿用现有单模块结构，不新增目录层级：

```text
entry/src/main/ets/
├── component/
│   ├── ListRow.ets              # 自动入列三选一选单复用（已有 rowIcon/selected）
│   └── OptionSheet.ets          # 其他选单继续使用，不改动
├── model/
│   ├── BiliVideo.ets            # 增加收藏时间 / 稍后再看加入时间
│   └── Subscription.ets         # 增加稍后再看类型；自动入列字段语义调整
├── pages/
│   ├── AddSubscriptionSheet.ets # 增加「稍后再看」入口（登录后）
│   ├── HomePage.ets             # 订阅行状态图标
│   ├── SourcePage.ets           # 判新取字段、日期展示条件、自动入列三选一
│   └── SettingsPage.ets         # 设置页
├── service/
│   ├── BackHandler.ets          # 返回层序
│   ├── BiliService.ets          # 稍后再看取数；收藏夹 fav_time 映射
│   ├── Constants.ets            # 类型标签/颜色/菜单文案
│   ├── Index.ets                # 页面层序
│   ├── PlayerController.ets     # 自动入列位置三态、待处理触发、按源取时间
│   └── SubscriptionStore.ets    # 刷新分支、判新基准、开启基线
└── resources/
    └── base/element/color.json  # 不新增；稍后再看复用收藏夹色
```

**Structure Decision**: 沿用现有项目架构，不引入 MVVM 或新目录。改动集中在既有文件，不新增页面。

## Complexity Tracking

无架构级违反。新增复杂度仅限：

| 项目 | 原因 | 更简方案不可行的原因 |
|---|---|---|
| 第五种源类型 | 稍后再看需要独立类型、判新字段与展示规则 | 复用收藏夹类型会混淆收藏时间与稍后再看加入时间 |
| 两个新增时间字段 | 收藏时间、稍后再看加入时间与发布时间语义不同 | 合并进 `pubdate` 会污染播放页日期展示 |

## Research & Decisions

### D1 稍后再看取数接口与字段

- **Decision**: 优先使用 `x/v2/history/toview`，读取 `add_at` 作为“加入稍后再看时间”，`pubdate` 作为发布时间；若该接口在当前登录态不可用或字段缺失，回退 `x/v2/history/toview/web`，并按实测字段降级（无加入时间时回退发布时间）。
- **Rationale**: 该接口文档明确列出 `add_at`，能表达“新加入”；`/web` 接口模型只有 `pubdate`，无法区分新加入与旧视频。
- **Alternatives considered**: 只用 `/web`（无法满足“新加入旧视频”判新）；全量历史接口（语义不符、请求更大）。

### D2 时间字段拆分，不合并进 `pubdate`

- **Decision**: `BiliVideo` 新增 `favTime`（收藏夹加入时间）与 `laterTime`（稍后再看加入时间）；`pubdate` 继续承载投稿/发布时间，仅用于展示与 UP/合集/系列判新。
- **Rationale**: 播放页仍需要投稿时间；将收藏时间写入 `pubdate` 会把日期显示错，且无法回退。
- **Alternatives considered**: 改名字段（影响面大、需要缓存迁移）；单字段按源切换语义（展示层无法区分）。

### D3 判新与入列共用“按源取时间”规则

- **Decision**: 定义统一的源时间选择规则：收藏夹取 `favTime`，稍后再看取 `laterTime`，UP/合集/系列取 `pubdate`；两者缺失时回退 `pubdate`。`Subscription.countNew`、`SourcePage.isNew`、`PlayerController.autoEnqueueRefreshed` 都调用同一规则。
- **Rationale**: 避免三处各自判断导致口径漂移；回退逻辑集中一处。
- **Alternatives considered**: 每个调用点自行判断（重复、易漏）；在模型上存“有效时间”（刷新时覆盖，展示仍要原值）。

### D4 自动入列位置三态

- **Decision**: `autoEnqueueInsert` 三态：`0` 关闭（默认）、`1` 下一项、`2` 队列末。源页「自动入列」选择任一位置即开启，选择关闭即停用。
- **Rationale**: 三态同时表达开关与位置，消除“开关开但位置未设”的组合；默认关闭最安全。
- **Alternatives considered**: 保留布尔开关 + 位置两字段（组合态多、设置页与源页两处入口）；新增第三字段（重复）。

### D5 开启基线现场计算

- **Decision**: 开启自动入列时，读取该源当前缓存，按源类型取最大时间作为 `autoEnqueueSince`；缓存为空则保持 `0`，首次刷新成功后补基线。
- **Rationale**: 不新增持久化字段；收藏夹/稍后再看不能用 `latestPubAt`（发布时间）作基线，否则存量会被判为待处理。
- **Alternatives considered**: 新增 `latestFavAt`/`latestLaterAt`（多字段、刷新多写）；用墙钟时间（与内容时间不同源，停更源会漏）。

### D6 待处理量触发，调用点不变

- **Decision**: 三个刷新完成入口继续调用 `autoEnqueueRefreshed`；任务内部先计算“条目时间 > `autoEnqueueSince`”的数量，为 0 直接返回，不推进水位。
- **Rationale**: 不新增“触发层”或跨层信号；与现有调用结构一致，只把空执行挡在任务入口。
- **Alternatives considered**: NEW 数量触发（进入源页会清零，漏入列）；刷新前后快照（多一份持久化状态）。

### D7 自动添加入口只在源页，「跳过已播」固定开启

- **Decision**: 设置页不出现自动添加分组与总览页；自动入列开关只在源页。自动入列固定跳过已播，完播状态统一查 `playHistory`。
- **Rationale**: 开关收敛到源页；完播状态只有 `playHistory` 一个来源，选项没有实际配置价值。
- **Alternatives considered**: 设置页只读总览（多一处状态展示）；保留全局开关（与源页唯一入口冲突）。

### D8 源页选单用 `ListRow`，首页图标用 `SymbolGlyph`

- **Decision**: 源页「自动入列」底部选单用三行 `ListRow`（关闭无图标、下一项 `arrow_right_to_line`、队列末 `text_and_arrow_down`，选中态高亮 + ✓），与播放顺序面板同款；选单顶部一行说明「刷新发现新内容时自动加入播放队列」，选单根用 `sheet_panel_background` + `backdropBlur`，bindSheet 透明背景 + 重遮罩。首页订阅行标题行末尾显示 16 的状态图标（颜色 `text_secondary`；右端与下方小字省略号对齐，按字形墨迹而非布局盒补偿：`arrow_right_to_line` 右缩进 6、`text_and_arrow_down` 右缩进 7——省略号墨迹距盒缘约 5vp，列表↓ 字形 bearing 更小，实机实测两图标墨迹右缘均落在省略号 1.3vp 内；关闭不显示，编辑模式仍显示）；订阅行文字列右 margin 归零，文字盒右缘与封面左缘同为 12vp；新集角标左间距 8。
- **Rationale**: `ListRow` 已支持 `rowIcon`/`selected`，无需扩展 `OptionSheet`；首页图标只表达状态，位置由菜单决定。
- **Alternatives considered**: 扩展 `OptionSheet`（改公共组件）；`···` 菜单项右侧显示状态（与选单信息重复，已排除）。

### D9 收藏夹/稍后再看源详情不展示日期

- **Decision**: `SourcePage` 行内日期仅在源类型为 UP、合集、系列时渲染；收藏夹与稍后再看不渲染。播放页日期继续显示 `pubdate`。
- **Rationale**: 收藏夹/稍后再看的时间语义是“加入时间”，与行内“发布日期”混淆；播放页仍需投稿时间。
- **Alternatives considered**: 显示加入时间（用户明确不展示）；全部源都不展示（UP/合集仍需要发布时间）。

### D10 稍后再看为单例源

- **Decision**: 新增 `Subscription.TYPE_WATCH_LATER`；`sourceId` 使用当前登录 mid，`id` 采用 `watchLater:{mid}`；同一账号只允许一个，添加时按 `id` 去重。未登录不展示入口；入口位于「我的收藏夹」分组内，不设独立标题。
- **Rationale**: 稍后再看与账号绑定且唯一；用 mid 区分账号，避免切换账号后串数据。
- **Alternatives considered**: `sourceId=0` 固定单例（切账号后无法区分）；复用收藏夹类型（判新字段冲突）。

### D11 首页状态图标刷新复用现有 tick

- **Decision**: 源页修改 `autoEnqueueInsert` 并写盘后立即发 `AS_HOME_REFRESH_TICK`，`HomePage` 的 `@Monitor('homeRefreshTick.value')` 触发 `rebuild()` 重读订阅与图标；源页 `onHidden` 继续发同一 tick。`Index` 的 `Navigation` 另挂 `onNavBarStateChange`，NavBar 重新可见（源页 pop）时发 tick，覆盖隐藏期间写入不补发的边界。
- **Rationale**: 现有链路已验证；不新增广播键或跨页状态。
- **Alternatives considered**: 新增专用 tick（重复）；首页监听 `SubscriptionStore`（无观察机制）。

### D12 源页已入队标识保持

- **Decision**: 保留 `02074d2` 的 `enqueuedSet` + `loadEnqueuedSet()` + `list_bullet_circle` 渲染，与已播 ✓ 互斥；不改动其刷新链路。
- **Rationale**: 已恢复并验证引用；自动入列状态图标与“条目已在队列”是不同含义。
- **Alternatives considered**: 用自动入列图标替代（语义混淆）。

## Data Model

### Subscription

| 字段 | 类型 | 变更 | 说明 |
|---|---|---|---|
| `type` | string | 新增取值 | `up` / `fav` / `season` / `series` / `watchLater` |
| `sourceId` | number | 无 | 稍后再看使用当前登录 mid |
| `ownerMid` | number | 无 | 稍后再看同 mid |
| `autoEnqueueInsert` | number | 新增语义 | `0` 关闭（默认）/ `1` 下一项 / `2` 队列末 |
| `autoEnqueueSince` | number | 语义扩展 | 收藏夹/稍后再看存加入时间水位；其余存发布时间水位；`0` 无基线 |
| `lastSeenAt` | number | 无 | NEW 基准 |
| `latestPubAt` | number | 无 | 最新发布时间；自动入列基线按源时间现场计算 |

### BiliVideo

| 字段 | 类型 | 变更 | 说明 |
|---|---|---|---|
| `pubdate` | number | 无 | 投稿/发布时间；播放页展示；UP/合集/系列判新 |
| `favTime` | number | 新增 | 收藏夹加入时间；缺失 `0`，回退 `pubdate` |
| `laterTime` | number | 新增 | 稍后再看加入时间；缺失 `0`，回退 `pubdate` |

序列化：`toRecord` 写入新键；`fromRecord` 读取新键，缺失时置 `0`。

### 稍后再看条目映射

| 接口字段 | 模型字段 |
|---|---|
| `bvid` | `bvid` |
| `title` | `title` |
| `pic` | `cover` |
| `duration` | `duration` |
| `pubdate` | `pubdate` |
| `add_at` | `laterTime` |
| `cid` | `cid` |
| `owner.mid` / `owner.name` | `ownerMid` / `ownerName` |
| `progress` | 仅用于已播判断，不写入队列 |

### 状态与基准

| 状态 | 存储 | 推进者 |
|---|---|---|
| NEW 基准 | `lastSeenAt` | 进入源页 |
| 自动入列位置 | `autoEnqueueInsert` | 源页选单 |
| 自动入列水位 | `autoEnqueueSince` | 自动入列任务执行后 |
| 收藏夹加入时间 | `BiliVideo.favTime` | 收藏夹刷新 |
| 稍后再看加入时间 | `BiliVideo.laterTime` | 稍后再看刷新 |

## Contracts & Interfaces

### BiliService

| 接口 | 入参 | 返回 | 约束 |
|---|---|---|---|
| `fetchWatchLater` | 无 | `BiliVideo[]` | 需登录 Cookie；读取 `add_at`/`pubdate`；失败抛错，调用方保留缓存 |
| `fetchWatchLaterWeb` | 无 | `BiliVideo[]` | 回退接口；字段缺失时 `laterTime=0` |
| `fetchFolderVideos` | `mediaId, page, order, pageSize` | `FolderFetchResult` | 新增 `favTime` 映射，`pubdate` 保持 `pubtime` |

### SubscriptionStore

| 接口 | 变更 |
|---|---|
| `refreshSubscription` | 新增 `watchLater` 分支；刷新后按源类型计算 `latestPubAt`（仍为最大 `pubdate`）与首次基线补齐 |
| `countNew` | 入参改为 `Subscription` + 条目列表，内部按类型取时间 |
| `importSubscriptions` | 稍后再看源按 `id` 去重 |

### PlayerController

| 接口/字段 | 变更 |
|---|---|
| `autoEnqueueRefreshed` | 开关判断改为 `autoEnqueueInsert !== 0`；按源类型取时间；待处理量为 0 直接返回；水位推进用本次最大源时间 |
| `autoEnqueueInsert` 语义 | `0/1/2`；入列位置映射 `1=下一项`、`2=队列末` |
| 跳过已播 | 固定查询 `playHistory` |

### 页面与组件

| 文件 | 契约 |
|---|---|
| `SourcePage` | `isNew` 按源类型取时间；行内日期条件渲染；`insertPosSheet` 改为三行 `ListRow`；菜单文案「自动入列」；稍后再看类型色复用收藏夹 |
| `HomePage` | `SubRow` 直接读 `sub.autoEnqueueInsert`；标题行右侧图标映射；编辑模式保持显示 |
| `AddSubscriptionSheet` | 登录后显示「稍后再看」入口；添加后按 `watchLater:{mid}` 去重 |
| `SettingsPage` | 设置项无自动添加分组 |
| `Constants` | 新增类型标签/菜单文案；类型颜色复用收藏夹 |

### 资源

| 资源 | 变更 |
|---|---|
| `color.json` | 不新增；稍后再看复用 `sub_type_fav`（收藏夹黄） |
| `String`/`float` | 无需新增；类型标签走常量 |
