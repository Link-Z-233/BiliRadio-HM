# Implementation Plan: 队列面板观感与删除接续

**Input**: Feature specification from `spec/v0.9-part4/spec.md`

## Summary

两批改动：

1. **观感（已实现）**：多选操作行两个移动按钮换用与源页自动入列状态图标同源的字形，长按气泡改为动作描述；队列列表内容末端偏移叠加 12vp 留白。
2. **播放语义（待实现）**：
   - 自动入列（插入位置=下一项）按播放模式落位：逆序插当前游程之前、正序插之后，0 下限保护；
   - 删除当前条目按方向接续：命中当前组即整组移除，先删组外选中项，再整组删当前并记锚点，按方向取邻居（取模）；接续目标为多 P 时按组头规则选入口页；
   - 随机模式改为单一持久化播放序列 + 游标：上一首/下一首/指定下一首都在同一序列上移动，`playlist.json` 增加 `sequence` / `sequenceCursor` 字段。

队列条目数组结构不变（仍是平铺分 P），随机模式的两套结构合并为一条序列。

## Technical Context

**Language/Version**: ArkTS / ArkUI，HarmonyOS NEXT，compatibleSdkVersion 26.0.0

**Primary Dependencies**: 零第三方依赖；系统符号库 `sys.symbol.*`

**State Management**: 沿用现有 V2（`@ComponentV2` / `@Local`）；不改状态结构，新增逻辑集中在 `PlayerController` 的方法内部

**Storage**: `playlist.json` 字段与格式不变（`items` / `lastIndex` / `lastPosMs` / `designated`）

**Testing**: 无测试套件；`arkts_check` 预检 + `devecocli build` 构建验证；语义验收按 spec 场景真机执行

**Target Platform**: HarmonyOS NEXT 手机

**Project Type**: 单模块移动应用

**Performance Goals**: 删除与入列只做数组操作，不新增网络请求与额外渲染

**Constraints**: 不新增设置项与交互入口；不改变多 P 组内前进顺序；不合并随机模式两套记录

**Scale/Scope**: 队列常见 20～100 条，多 P 组 2～10 页

## Project Structure

### Documentation (this feature)

```text
spec/v0.9-part4/
├── spec.md              # 需求工件
├── plan.md              # 本文件
└── tasks.md             # 任务拆解
```

### Source Code (repository root)

```text
entry/src/main/ets/
├── component/
│   └── QueueSheet.ets        # 第一批：字形/气泡文案、列表末端偏移
└── service/
    └── PlayerController.ets  # 第二批：自动入列落位、删除接续、随机前进记录失效
```

**Structure Decision**: 沿用项目既有分层，不引入重构；第二批改动集中在 `PlayerController` 的入列与删除方法内部。

## Research & Decisions

### D1 图标字形选择

- **Decision**: 移到最后 → `sys.symbol.text_and_arrow_down`；移到下一项 → `sys.symbol.arrow_right_to_line`
- **Rationale**: 两个字形已在源页「自动入列」选单与首页订阅行状态图标中使用（分别对应「队列末」「下一项」），复用后同一动作共享一套视觉语汇。
- **Alternatives considered**: 保留原字形仅改文案；使用 `arrow_down_to_line`/`forward_end_fill` 变体；自绘图标

### D2 气泡文案口径

- **Decision**: 长按气泡直接描述移动动作，与点击后的 toast 措辞同义
- **Rationale**: 原「下一首播放」描述的是「指定下一首」这一独立功能，与多选位置调整不同，属误标。
- **Alternatives considered**: 去掉气泡；改用 toast 原文「挪至下一项」

### D3 底部留白的落点

- **Decision**: `QueueSheet.ets` 内定义 `LIST_BOTTOM_GAP = 12`，内容末端偏移取 `Constants.SHEET_FADE_HEIGHT + LIST_BOTTOM_GAP`
- **Rationale**: 该值只服务本组件列表滚动末端补偿，不构成跨页令牌；叠加在渐隐带高度上可保证末行先脱出渐变再留间距。
- **Alternatives considered**: 改 `SHEET_FADE_HEIGHT`（影响所有面板）；写进 `contentPadding`（末行仍贴边）

### D4 第一批的行为零改动边界

- **Decision**: `moveSelected` / `moveFlatItems` / toast 常量 / 禁用态规则全部不动
- **Rationale**: 第一批只解决观感，改动行为会让已验证的多选链路重新回归。
- **Alternatives considered**: 顺带改名「插到当前之后」

### D5 自动入列复用方向落位

- **Decision**: 自动入列的插入位置计算与入队路径使用同一套「游程为锚 + 模式判定」：`REVERSE` 取当前游程起点，其余取游程末 + 1，并做 `Math.max(0, …)` 下限保护。
- **Rationale**: 入队与多选移动已具备该分支，自动入列漏掉导致同一动作两种结果；复用同一判定避免第三套写法。
- **Alternatives considered**: 自动入列单独写 `currentIndex - 1`（当前在组内时会插进组中）；只调整自动入列而不复用（三处逻辑漂移）

### D6 删除当前条目：先删组外 → 删当前组 → 按锚点取邻居

- **Decision**: 批量删除分两步——先移除当前组之外的选中键并修正下标；再整组移除当前条目并记录它消失的位置作为锚点；随后正序取锚点、逆序取锚点前一位，越界取模。目标为多 P 时入口页按「历史页 → 正序最小页 / 逆序最大页」选取。删空走既有停播链路。
- **Rationale**: 先删当前组后数组中不存在被删区间，不需要逐条跳过扫描；锚点取整组而非当前页，避免算到组内下一页。
- **Alternatives considered**: 先算目标再跳过被删集合（要带最大圈数防护并处理组内页）；直接调 `next()`（`currentIndex` 已指向滑入槽位，会跳过一条）

### D7 随机模式合并为播放序列 + 游标

- **Decision**: 删除 `forwardHistory` / `shuffleHistory` 与 `designatedNextQueue` 的分叉，改为单条持久化序列 `randomSequence`（复合键数组）与游标 `sequenceCursor`：播完前进取游标 +1，末尾则按既有排除规则随机抽取并追加；上一首取游标 -1，首条无动作；「下一首播放」追加到游标之后并按复合键去重；手动点播同步游标；删除条目时移除对应键并修正游标。序列与游标写入 `playlist.json`。
- **Rationale**: 两套结构都指向“下一个播什么”，同时持有同一键会出现重复兑现；合并为一条序列后顺序来源唯一，上一首与下一首都在同一列表上移动，重启可继续。
- **Alternatives considered**: 仅合并消费入口、仍是两份存储（残留键问题仍在）；仅持久化待播队列、上一首回落播放列表下标（用户选择了序列模型）

### D8 顺序与页序沿用现状

- **Decision**: 一次多条入列/指定按插入顺序整批落位，逆序最后插入的先播；多 P 插入按 P1…Pn 原样落位、逆序从末页进入；组内前进顺序不改。
- **Rationale**: 这几条已由 v0.9-p2 定义并被真机验证过，本轮只把自动入列接入同一方向判定，不重新设计顺序。
- **Alternatives considered**: 插入时把批次倒序落位（增加一处特判）；组内统一正序（需另开一轮）

### D9 自动前进取相邻下标并去掉完播跳过

- **Decision**: 顺序/倒序自动前进在 `handleCompleted` 内只做两步——整队全部完播则停，否则调用 `next()` 取相邻下标（取模回绕，不看完播标记）；删除按完播扫描目标下标的方法。
- **Rationale**: 跳过已完播会让已听条目在新一轮被无声略过，用户无法按队列顺序复听；保留「全完播即停」使顺序/倒序与随机模式的终点规则一致，且不会无限循环。
- **Alternatives considered**: 保留跳过扫描（已听内容被略过）；取消全完播停止实现永久循环（与随机模式终点不一致，需改随机抽取语义）

### D10 新集徽标移入标题行

- **Decision**: 徽标从文字列（`Column`）之后挪到标题行 `Row` 内，位于自动入列 `SymbolGlyph` 之前；标题保留弹性宽度，使徽标与图标靠右成组；移出后文字列不再有徽标兄弟节点。
- **Rationale**: 徽标描述的是标题的新集数量，归入标题行后文字列宽度不再被右侧徽标挤占，行内元素对齐稳定；不新增样式与资源。
- **Alternatives considered**: 保留原位只调 margin（文字列仍被挤窄）；把徽标放到标题文字后紧贴（长标题时位置飘移）

## Data Model

新增随机播放序列（仅随机模式使用）：

- `randomSequence: string[]`：按播放顺序存放复合键（`bvid:page`），每键唯一
- `sequenceCursor: number`：指向当前条目在序列中的位置
- 持久化：写入 `playlist.json` 新字段 `sequence` / `sequenceCursor`；旧文件缺少字段时以当前条目作为唯一序列项初始化，忽略旧 `designated`
- 上限：沿用 `Constants` 历史上的限值，超出时从游标之前裁剪

涉及的既有结构：

- 队列条目分组（单条目 / 多 P 组）与扁平下标映射：入列与删除按游程 `[start, end]` 计算
- 删除过程新增局部「锚点」变量，不落盘
- 移除 `forwardHistory` / `shuffleHistory` 与 `designatedNextQueue` 的读取分支（`playlist.json` 的 `designated` 字段改为序列内容）

## Contracts & Interfaces

- `PlayerController.enqueueVideos(...)` / 自动入列入口：签名不变，插入位置计算接入模式判定
- `PlayerController.removeSelectedFromPlaylist(keys: string[]): Promise<void>`：签名不变，内部改为「先删组外 → 删当前组 → 按锚点取邻居」，并同步移除序列中的被删键
- `PlayerController.moveFlatItems(...)`：不变（仅回归）
- 新增内部方法：序列追加/去重/裁剪、游标前进后退、按键定位并同步游标
- `next()` / `prev()` 随机分支改为序列游标移动；`randomIndex()` 仅在游标到末时调用
- 移除 `takeForwardIndex()` / `pushShuffleHistory()` / `pushForwardHistory()` 及其调用点
- `Constants.TOAST_MOVE_NEXT` / `Constants.TOAST_MOVE_END`：不变
- 文件内常量 `LIST_BOTTOM_GAP`：仅 `QueueSheet.ets` 内可见

## Complexity Tracking

第一批为零复杂度视觉调整；第二批在 `PlayerController` 内改造删除流程、自动入列落位，并把随机模式两套结构替换为一条序列 + 游标；`playlist.json` 增加两个字段并做旧文件兼容初始化。

## Complexity Tracking

第一批为零复杂度视觉调整；第二批在 `PlayerController` 内新增一个目标解析纯函数、改造删除流程与前进记录取用，不新增数据实体、不改持久化格式、不合并既有结构。
