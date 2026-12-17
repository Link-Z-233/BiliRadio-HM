# Implementation Plan: v0.9-part2

**Input**: Feature specification from `spec/v0.9-part2/spec.md`

## Summary

本批次当前功能为播放断流自动重连：`attachPlayerCallbacks.onError` 分型改造——仅 5400103（`AVERR_IO`，链有效播中断流的新实测形态）触发自动重连（记录断点 → 链 deadline 有效复用当前 URL 零 API 重连、过期重解析一次 → 旁路交接 → seek 断点续播），其余码走既有停止链路；单次立即重试，失败转既有停止链路，不连环；重连在途媒体会话/后台任务不动，失败才走完整停止链路。其余功能确定后在本文追加设计。

本批次追加功能（US2/US3）：
- **US2 播放连续不中断**：`PlayerController.handleCompleted` 内顺序/倒序分支改造——到端点不再停止，改为按播放方向扫描（模长回绕、跳过已播完条目）定位下一条未播完条目播放；仅当队列全部条目完播时停止；单曲循环、随机、手动切歌路径零改动。
- **US3 源详情页「已入队」标识**：`SourcePage` 复用控制器 `playlistVersion` 广播构建队列 bvid 集合，对「在队列且未播完」的剧集行展示系统图标（`sys.symbol`），与已播✓ 互斥（播完后仅显示已播✓）。
- **US2 补充（循环跳过提示）**：播放顺序选择面板（`PlayerOverlay` 内）加一行常驻说明文字「已完播剧集会自动跳过」。
- **US4 逆序「下一首播放」**：`PlayerController.loadPlaylistAndPlay` 在 REVERSE 且 `insertAfterCurrent` 时改为插到当前条目游程之前并 `currentIndex += toAdd.length`，使逆序自动前进（下标 -1）即命中插入项；顺序/随机/追加队尾路径不变。
- **US5 入队/重排统一**：抽 `placeItemsRelative(items, toEnd)` 公用（方向感知定位：逆序当前游程前 / 其余后 / 队尾；已在队列者先摘除再插入；与当前游程重叠者排除；重排后按复合键重定位 currentIndex、同步 designatedNextQueue）。`loadPlaylistAndPlay` 改为「入队检测（新增/已在队列）→ 定位放置」，已在队列条目重入列按意图重排而非去重跳过；`moveFlatItems` 复用同一公用以消除第二条漂移路径。
- **US6 提示文案与日志**：入队 toast 按「新增/重排/混合/当前播放/起播/互动/失败」分类，无方向无计数；弃用不显示的 `statusMsg`（入队/移动改日志）；队列移动 toast 改「挪至下一项/挪至末尾」，仅选当前播放条目提示「正在播放」。

## Technical Context

**Language/Version**: ArkTS（API 26 / compatibleSdkVersion 26.0.0）
**Primary Dependencies**: 零第三方依赖；@kit.Avmedia（AVPlayer）等系统能力
**State Management**: 沿用项目现状——PlayerController 零装饰器广播模式
**Storage**: 无新增持久化；重连会话状态仅运行时
**Testing**: 无测试套件；验证按 tasks.md Verification 阶段（默认 build-only）
**Target Platform**: HarmonyOS NEXT 单模块应用
**Project Type**: mobile-app（电台类音频应用）
**Performance Goals**: 断流重连中断时长为重取直链耗时（秒级）；链有效时零额外 API 请求
**Constraints**: 不引入新的播放器生命周期模型；复用既有旁路预载/交接机制
**Scale/Scope**: 单用户本地应用；单次播放会话

## Project Structure

### Documentation (this feature)

```text
spec/v0.9-part2/
├── spec.md
├── plan.md              # 本文件
└── tasks.md             # /spec-tasks 输出
```

### Source Code (repository root)

```text
entry/src/main/ets/
├── service/
│   ├── PlayerController.ets      # onError 分型 + 断流自动重连；handleCompleted 连续播放；placeItemsRelative 公用定位（入队/重排统一，逆序方向感知，已在队列条目重排）
│   └── Constants.ets             # IO 断流码集合
├── pages/
│   ├── SourcePage.ets            # 剧集行「已入队」系统图标（与已播✓ 互斥，订阅 playlistVersion 刷新）；入队 toast 传入 hasNew/重排
│   └── PlayerOverlay.ets         # 播放顺序选择面板加常驻说明「已完播剧集会自动跳过」
├── component/
│   └── QueueSheet.ets            # 队列移动 toast「挪至下一项/挪至末尾」，仅选当前播放条目「正在播放」；入队缺失时无需改
└── docs/architecture.md          # PlayerController / SourcePage / PlayerOverlay 职责同步
```

**Structure Decision**: 沿用现有单模块架构，全部为既有文件的最小增量修改；断流重连归播控中枢 PlayerController（既有错误分型与旁路换档机制所在），不新增页面/服务。US2 仍归 PlayerController（播控边界判定所在）；US3 仅改 SourcePage 行内标记与订阅，无新增文件。

## Complexity Tracking

无 Constitution Check 违规。

## Research & Decisions

### D1 触发判定：IO 断流码分型，首版仅 5400103

- **Decision**: `attachPlayerCallbacks.onError` 先判定错误码：命中 IO 断流码集合（首版仅 5400103，`AVERR_IO`，链有效播中断流的实测形态）→ 走自动重连流程；其余码走既有停止链路不变。码集合落 Constants 便于扩充。
- **Rationale**: 5400103 为真机实测新形态（链 deadline 余 34 分钟、播中第 6 分钟断流，同期心跳全程 HTTP 200——与 5411006 的链过期形态区分，BILI_NOTES §3.15 补录）；既有链龄换链管暂停后恢复，覆盖不了播放中链有效的突发断流。码表宁缺毋滥——误把内容性错误当断流重连会掩盖既有错误分类链路；新实测码先补录 BILI_NOTES 再扩码表。
- **Alternatives considered**: 收 5411006（播中链过期，超 2 小时条目残余——v0.8-p6 已拍板不覆盖，维持原判）；收 5400105（service died 未实测，不收）；全部 error 码都试重连（内容性错误重连无意义且丢错误分类，否决）；宽码表预判（无实测依据，否决）。

### D2 重连机制：优先复用当前链 URL，旁路交接换实例

- **Decision**: 5400103 命中时：记录断点 currentTime → 取流判定：当前链 deadline 有效 → 直接复用当前直链 URL 重连（零 API 请求，与 API 风控面完全隔离）；deadline 已过 → `resolveAudioTrack` 重解析一次（1 次 playurl）→ 旁路预载新实例 → 交接 → seek 到断点续播；交接后重设音量均衡增益。重连期间不停后台播放会话（§3.15 实测：error 后内核仍出声吃缓冲约 2 分钟，旁路预载新实例就绪前无需打断）；主实例已 error 态，交接时按既有 discard 路径释放。
- **Rationale**: 复用 URL 是与取流风控面隔离的最短路径（playurl 端点有 -412 风控，直链无）；旁路预载/交接机制 v0.8-p3 无缝换档（播中）与 v0.8-p6 链龄换链（暂停态）已两次验证，本轮为错误触发变体，机制复用度最高。
- **Alternatives considered**: 无条件重解析取新链（deadline 有效时多一次 API 请求，无必要，否决）；全量 `playIndex(currentIndex, currentTime)` 重播（v0.8-p6 plan D1 已否决：其错误机制将瞬态失败按播放错误分类，无法回退；且丢失播放态语义）。

### D3 重试策略：单次立即重连，失败转停止链路

- **Decision**: 5400103 断流后立即重连 1 次（无间隔）：成功 → 无感续播；失败（取流失败/重连后再报错）→ 走既有停止链路（停 + toast 分型 + 等人工）。不设间隔重试、不设计数器。
- **Rationale**: 失败分布决定单次拿走主要收益——瞬时抖动（实测形态）一发即中；持续性故障多发无益，且间隔重试需定时器中间态（等待期用户操作/进程被杀），状态机面积徒增。单发物理上无重试链，与 v0.7-p3「防连环重试升级风控」决策形态不冲突。升级路径留痕驱动：重连触发/成功/失败日志齐全，真机数据证明「重连失败后短时自愈」占比高时，加第 2 发带间隔重试为几行改动（机制全复用）；弱网「连接短命」循环防护（条目内累计额度）同属无观测场景，随升级路径一并再议。
- **Alternatives considered**: 有界多次带退避（重试链形态与 v0.7-p3 决策有张力，中间态复杂度线性涨，当前无数据支撑，否决）；条目内累计计数额度（无观测场景支撑，否决——留作数据驱动升级路径）。

### D4 用户操作优先：既有 token 机制天然覆盖

- **Decision**: 重连在途时用户切歌/换条目（loadToken 递增）或换音质（setQualityTier 自身 discardStandby 既有防护）→ 本次重连结果被丢弃，不覆盖用户操作；不新增取消逻辑。
- **Rationale**: loadToken 是既有的「过期操作作废」机制，重连交接前比对 token 即可，零新状态机。

### D5 US2 连续播放：handleCompleted 顺序/倒序分支改为「回绕扫描 + 跳过已播完 + 全完播停」

- **Decision**: `handleCompleted` 在既有「播完暂停 / 用户暂停 / 单曲循环」分支之后，替换原「顺序末项 / 倒序首项即停止」分支：顺序/倒序模式下——先判 `isAllEntriesCompleted()`（既有全完播判定，条目级 bvid），true 则停止（沿用既有 `播放结束` 收口）；否则按播放方向扫描（SEQUENTIAL `+1`、REVERSE `-1`，模队列长度回绕），逐位跳过 `isEntryCompleted(bvid)` 为真的已播完条目，命中第一条未播完条目即 `playIndex` 播放；扫描最多一圈仍无未播完条目则停止。随机模式的全完播停止分支保留原样，单曲循环保持自播。
- **Rationale**: 既有 `next()` 对顺序/倒序本就做模长回绕（单手动切歌已回绕），端点停止完全来自 `handleCompleted` 的一段早返回；改造点集中、手动切歌零影响。跳过按 `isEntryCompleted`（bvid 级，全部 P 完播才真）判定：多 P 组处于未完成时不会被跳过，组内分 P 仍按 `currentIndex±1` 自然接力，语义不破坏。全完播复用既有 `isAllEntriesCompleted`，与随机停止同源。
- **Alternatives considered**: 改 `next()` 内统一跳过（会连带改手动切歌语义，违背「手动行为不变」，否决）；按分 P 粒度逐页跳过（多 P 组内进度语义复杂、易误跳未播分 P，且既有全完播即条目级，口径不一，否决）；新增独立「列表循环」播放模式（用户拍板为直接改顺序/倒序行为，不新增模式，否决）。
- **边界保持**: `playToEof`（睡眠定时本集播完暂停）与 `pausedByUser` 分支位于本改造之前，优先级不变；`currentItemEnded` 停止收口复用既有字段。

### D6 US3 已入队标识：SourcePage 复用 playlistVersion 广播派生队列 bvid 集，系统图标与已播✓ 互斥

- **Decision**: `SourcePage` 新增 `@Local enqueuedSet: Set<string>` 与 `lastQueueVersion`；`loadEnqueuedSet()` 从 `controller.playlist` 派生 bvid 集（整体换引用，V2 可观测）。`aboutToAppear` 订阅控制器（`controller.subscribe`，owner 标识隔离），回调内仅当 `controller.playlistVersion !== lastQueueVersion` 时重建集合；`aboutToDisappear` 退订。`onReady`、本页手动入队（两处 `loadPlaylistAndPlay` 完成回调）、下拉刷新自动入队（`autoEnqueueRefreshed` 之后）各补一次重建。行内第二行右侧标记区：`isPlayed(item)` 为真 → 既有已播✓；否则 `enqueuedSet.has(item.bvid)` → 已入队系统图标（`sys.symbol.list_bullet_circle`，`$r('app.color.text_secondary')`，字号复用 `TOKEN_FONT_TITLE`）；二者互斥。
- **Rationale**: 队列真相源是 `controller.playlist`，`playlistVersion` 是既有队列变更广播版本；订阅它既覆盖「本页入队/自动入队即时刷新」，也覆盖「播放层改动队列后返回本页」的及时性（FR-008），避免每行在 build 内直查 playlist 的 O(n×行) 反复扫描。已入队归属按 bvid（视频级）与源行粒度一致（多 P 不拆行，spec 假设）。互斥由 `if 已播 else if 已入队` 天然保证，无需额外状态。
- **Alternatives considered**: 仅在 onReady 构建一次（返回本页不刷新，违反 FR-008，否决）；每行 build 内直接扫描 `controller.playlist`（每次渲染 O(n×行)，且队列变化不触发重渲染，否决）；新增独立入队持久化集合（队列本身即真相源，冗余存储会漂移，否决）。

### D7 US2 补充：播放顺序面板加常驻说明文字「已完播剧集会自动跳过」

- **Decision**: 在 `PlayerOverlay` 既有「播放顺序」选择面板（`ListRow` 四模式列表）内、列表附近加一行常驻说明文字，文案「已完播剧集会自动跳过」，字号/颜色复用既有辅助文本 token（`TOKEN_FONT_AUX`/`text_secondary`），不新增交互。文案 token 入 `Constants`（唯一真相源）。
- **Rationale**: 跳过已播完是新行为，用户在切换播放方式时最需要被告知；面板内常驻说明比一次性 toast 更易被回看（用户可随时打开面板确认），且无需 toast 生命周期管理。仅文字无交互，改动最小。
- **Alternatives considered**: 切换时 toast（用户未选中顺序/倒序时不触发、且一闪而过难回看，用户拍板取常驻说明，否决）；四种模式各配独立说明（信息过载，且仅顺序/倒序适用，统一一句即可，否决）。

### D8 US4 逆序「下一首播放」：插到当前游程之前并修正 currentIndex

- **Decision**: `loadPlaylistAndPlay` 中 `insertAfterCurrent && currentIndex>=0` 时按播放方向决定插入点：REVERSE 取当前条目游程组首（`groups[i][0]`）前插，随后 `currentIndex += toAdd.length` 使 currentIndex 仍指向正在播放的条目；非逆序维持插到游程组尾 +1（顺序靠线性 next 命中、随机靠 `designatedNextQueue` 消费）。逆序前插不登记 `designatedNextQueue`（避免与物理位置双重语义）。状态文案区分「插入到当前播放之前/之后/追加末尾」三态。
- **Rationale**: 逆序 `next()` 取 `currentIndex - 1`，只有插到前面才是真正的下一条；`designatedNextQueue` 仅在 `randomIndex()` 消费，无法覆盖逆序。前插后同步后移 currentIndex 保证正在播放条目不高亮错位、持久化索引正确。多 P 组前插到组首避免把分 P 拆散。
- **Alternatives considered**: 逆序也消费 `designatedNextQueue`（需改 `next()` 的顺序/倒序路径，污染既有线性语义，否决）；保持现状（逆序「下一首播放」不生效，用户否决）；前插不修 currentIndex（正在播放条目索引漂移、高亮错位、持久化错位，否决）。

### D9 US5 入队与重排统一：抽 placeItemsRelative 公用定位

- **Decision**: 新增私有 `placeItemsRelative(items: BiliVideo[], toEnd: boolean): number`：按 `playMode` 与目标（队尾 / 逆序当前游程之前 / 其余之后）计算插入点；已在队列的条目先从当前 playlist 摘除再加入待放置集；与当前播放游程重叠的条目排除（不能移动自身）；重排后按复合键重定位 currentIndex、移出旧 designated 键并在非队尾放置时按顺序前插。`loadPlaylistAndPlay` 重构为「入队检测（互动过滤；不再预去重，仅统计新增/已在队列）→ `placeItemsRelative(requestItems, !insertAfterCurrent)`」，文案区分新增/已调整位置/已移至队尾，`lastEnqueueSkipped` 归零（不再报「去重」）；`moveFlatItems` 改为收集选中条目后调同一公用。两处各自保存/广播/状态文案。
- **Rationale**: 消除两条「相对当前位置放置」逻辑的漂移（逆序/多 P/currentIndex/designated 到处重复）；一处逻辑覆盖源页入队、多选入队、分享单视频、队列内移动四入口，行为一致。「入队检测→定位放置」两步让「已在队列条目重入列可按意图调序」自然达成（检测发现已存在不再丢弃，交给放置重排）。
- **Alternatives considered**: 仅让 `moveFlatItems` 方向感知、不改去重（源页对已存在条目仍去重跳过，不满足「重入列可调序」，否决）；在 `loadPlaylistAndPlay` 内保留旧插入逻辑再另写已存在条目的移动分支（两套逻辑并存、继续漂移，否决）；改 `next()` 统一方向（影响手动切歌语义，否决）。
- **行为变更提示**: 「添加至队列末」及分享「添加单视频」对已在队列条目由「去重跳过」改为「移到队尾」；需真机回归确认可接受。

### D10 US6 入队 toast 分类 + statusMsg 弃用改日志（A/B）

- **Decision**: `PlayerController` 增两个公开布尔快照 `lastEnqueueHasNew` / `lastEnqueueHasRepositioned`，`loadPlaylistAndPlay` 各返回分支赋值（STARTED：hasNew=requestItems>0、repositioned=false；DUPLICATE：均 false；APPENDED：hasNew=newCount>0、repositioned=existCount>0）。`enqueueToast(result, skipped, interactiveSkipped, hasNew, hasRepositioned)`：APPENDED 按两布尔三态（仅新增→已入队 / 仅重排→位置已调整 / 混合→已入队、调整）；DUPLICATE→正在播放；STARTED/INTERACTIVE/FAILED 沿用；互动跳过>0 仍优先「跳过 N 个互动视频」。删除 `TOAST_SKIP_DUPLICATE`/`TOAST_SKIP_MIXED`、`TOAST_FAV_COMPLETING` 改「正在校验」、新增位置已调整/已入队、调整/正在播放文案。`loadPlaylistAndPlay` 删除各分支 `statusMsg` 赋值（不显示不日志），成功处补一行日志 `enqueue place new/exist/toEnd/mode/placed`。
- **Rationale**: toast 唯一用户可见，须如实反映「重排」；`statusMsg` 既不渲染也不记日志，承载入队结果无意义；日志承载细节便于排查且与展示解耦。
- **Alternatives considered**: 继续用 statusMsg 承载（无效，否决）；toast 里塞方向/计数（用户明确要「方向归排序、不计数」，否决）；仅新增/不区分重排（旧「已入队」歧义，否决）。

### D11 US6 队列移动提示 + 只选当前播放反馈（C）

- **Decision**: `QueueSheet.moveSelected` toast 改「挪至下一项」/「挪至末尾」（无计数）；`moved==0`（仅选中当前播放条目）时弹「正在播放」，不移动、不保存、不退多选。`moveFlatItems` 删除 `statusMsg`，保留 `move flat items` 日志（count/toEnd/mode）。新增文案常量 `TOAST_MOVE_NEXT`/`TOAST_MOVE_END`/`TOAST_ITEM_PLAYING`（与 A 复用「正在播放」）。
- **Rationale**: 队列移动的用户可见反馈是 QueueSheet toast；方向不进文案（底层定位决定）「挪至下一项」对顺序/逆序都成立；只选当前播放条目原本静默无反馈（用户实测「点了没反应」），补同文案提示消除困惑。
- **Alternatives considered**: 保留「已插入 N 项到当前播放之后」（逆序下不符、带计数，否决）；moved==0 时禁用按钮（需额外选中态判断、且与用户「点击给提示」诉求不符，否决）；moved==0 自动退多选（无操作却退多选反而突兀，否决）。

## Data Model

### 断流重连状态（PlayerController 运行时，不持久化）

| 字段 | 类型 | 语义 |
|---|---|---|
| `currentStreamUrls` | string[] | 当前直链 URL 快照，链龄复用判定依据 |
| `reconnectUsedForLink` | boolean | 本链路已用过自动重连；每次取流成功复位，保证同一直链只重连一次 |
| 重连在途标志 | 复用 `isPreparing` | 防重连中再报错二次触发 |
| IO 断流码集合 | Constants 常量 | 首版 [5400103] |

### 连续播放 / 已入队标识（运行时，不持久化）

| 归属 | 字段 | 类型 | 语义 |
|---|---|---|---|
| PlayerController | 无新增字段 | — | 复用 `isAllEntriesCompleted()` / `isEntryCompleted(bvid)` / `playlistVersion`；新增私有扫描方法（顺序/倒序回绕跳播定位） |
| SourcePage | `enqueuedSet` | `Set<string>`（`@Local`） | 队列现存 bvid 集；整体换引用驱动行标记刷新 |
| SourcePage | `lastQueueVersion` | number | 上次构建 `enqueuedSet` 时的 `controller.playlistVersion`，用于订阅回调节流 |
| SourcePage | 退订句柄 | `() => void` / undefined | `controller.subscribe` 返回的退订函数，`aboutToDisappear` 调用 |

## Contracts & Interfaces

### PlayerController 内部改造（无新公开接口）

- `attachPlayerCallbacks.onError` 内部分型：命中断流码集合且门条件通过 → 自动重连；否则原样走既有停止链路。
- 重连门条件：命中码集合、非准备中、无旁路实例占用、`currentCid > 0`、本链路未用过重连、当前索引有效。
- 页面层零感知，不新增公开方法或状态。

### 连续播放（PlayerController 内部改造，无新公开接口）

- `handleCompleted` 顺序/倒序分支：全完播 → 停止；否则按方向回绕扫描跳过已播完条目 → `playIndex` 下一条未播完条目。随机/单曲循环/手动 `next()/prev()` 零改动。
- 新增私有扫描方法（方向 + 模长回绕 + `isEntryCompleted` 跳过），纯计算无副作用、不广播。

### 已入队标识（SourcePage 内部，无跨模块新接口）

- 订阅 `controller.subscribe`，按 `playlistVersion` 变化重建 `enqueuedSet`；行内标记 `if isPlayed → 已播✓ else if enqueuedSet.has(bvid) → 已入队图标`。
- 复用控制器既有 `playlist`（公开只读）与 `playlistVersion`；不新增 PlayerController 接口。

### 循环跳过提示（PlayerOverlay 内部，无新接口）

- 播放顺序面板内加常驻说明文字「已完播剧集会自动跳过」；文案 token 入 Constants；无交互、无状态。

### 逆序「下一首播放」（loadPlaylistAndPlay 内部，无新接口）

- `insertAfterCurrent` 时按 `playMode` 选插入点：REVERSE 前插到当前游程组首并后移 currentIndex；其余插到组尾 +1。非队尾放置统一登记指定下一首队列（随机消费），逆序靠物理位置、随机靠指定队列，不冲突。

### 入队/重排统一（placeItemsRelative 内部公用，无新接口）

- `loadPlaylistAndPlay` 与 `moveFlatItems` 均改为收集条目后调 `placeItemsRelative(items, toEnd)`；后者完成方向感知定位 + 已在队列摘除重插 + currentIndex 重定位 + designatedNextQueue 同步，不落盘不广播（由调用方保存/广播）。

### 提示与日志（US6，无跨模块新接口）

- 入队 toast 由 `enqueueToast(result, skipped, interactiveSkipped, hasNew, hasRepositioned)` 生成；`lastEnqueueHasNew`/`lastEnqueueHasRepositioned` 由 `loadPlaylistAndPlay` 赋值，调用方（SourcePage×2、HomePage、AddSubscriptionSheet）传入。
- 入队/移动不再写 `statusMsg`（不显示不日志）；入队成功日志 `enqueue place new/exist/toEnd/mode/placed`，移动日志 `move flat items count/toEnd/mode`。
- 队列移动 toast「挪至下一项 / 挪至末尾」，moved==0 时「正在播放」。

### 日志契约

- 触发（码/断点/取流判定：复用链或重解析）、交接结果、成功续播位置、暂停态收口、失败原因各一行，为重试策略升级提供数据。
- 连续播放：自动前进命中回绕 / 跳过条数 / 全部播完停止各留一行（便于真机排查循环与跳过是否符合预期）。
- 入队：`enqueue place new/exist/toEnd/mode/placed` 一行；队列移动：`move flat items count/toEnd/mode` 一行。

### 文档同步义务

- `BILI_NOTES.md` §3.15 已记录 5400103 播中断流实测形态；实施中如再发现新断流码，先补录实测结论再扩码表。
- `docs/architecture.md`：PlayerController 职责补「IO 断流自动重连」与「顺序/倒序连续播放（回绕+跳过已播完+全完播停）」及「逆序『下一首播放』前插」与「入队/重排统一（placeItemsRelative）」；SourcePage 职责补「行内已入队标识」；PlayerOverlay 职责补「播放顺序面板循环跳过说明」。
