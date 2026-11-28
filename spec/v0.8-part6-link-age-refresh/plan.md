# Implementation Plan: 链龄换链（恢复前按 deadline 判定重取直链）

**Input**: `spec/v0.8-part6-link-age-refresh/spec.md`

## Summary

就绪态恢复续播前判定「本集剩余播放时长 > 当前链 deadline 余量」，为真则复用既有旁路交接机制（setQualityTier 暂停态无声变体）重取新链换入后起播；为假直接原链起播。deadline 于取流源头解析入 ResolvedAudio，随链生命周期存于 PlayerController，不持久化。配套：取流探针日志精简（去恒空 expires，FR-008）、日志滚动上限 512KB→1MB（FR-009）。

## Technical Context

- **Language/Version**: ArkTS，compatibleSdkVersion 26.0.0，零第三方依赖
- **State Management**: 增量改动沿用现状；PlayerController 零装饰器广播模型——新增字段不加观测装饰器
- **Storage**: 无新增持久化（deadline 为内存态，与链同生命周期）
- **Testing**: 无测试套件；验证走构建 + 真机日常使用取证（BILI_NOTES §3.15 实验场景复验）
- **Constraints**: Constants 唯一真相源（新数值入 token）；禁 any/unknown/as；注释只写代码说不出的为什么，轮次短标识 `v0.8-p6`
- **Target Platform**: HarmonyOS NEXT 单模块应用

## Project Structure

### Documentation (this feature)

```text
spec/v0.8-part6-link-age-refresh/
├── spec.md
├── plan.md              # 本文件
└── tasks.md             # Phase 3 产出
```

### Source Code (repository root)

```text
entry/src/main/ets/
├── model/AudioQuality.ets        # ResolvedAudio 增 deadlineSec 字段
├── service/BiliService.ets       # resolveAudioTrack 解析 deadlineSec + 探针精简
├── service/PlayerController.ets  # 判定 helper + playRequest 接入 + 双取流点写字段 + setQualityTier 静默模式
└── service/Constants.ets         # LOG_FILE_MAX_BYTES 512KB → 1MB
```

**Structure Decision**: 沿用现有项目架构（service→model 单向依赖、零新文件），不引入 MVVM 重构。四个文件均为既有文件的最小增量改动。

## Research & Decisions

### D1 换链路径：复用 setQualityTier 旁路交接（否决全量起播）

- **Decision**: 判定命中时在 playRequest 内 `await setQualityTier(currentRequestedTier, false, linkRefresh=true)`，完成后落回既有 `emitUi + play()` 起播。
- **Rationale**: ①setQualityTier 暂停态无声变体已内建（standby 预载新链→seek 到 currentTime→替换保持暂停），换链后 playRequest 的 play() 恰好在新实例上起播——同一行 play 兼收「换链成功（新实例）」与「回退旧链（旧实例）」两条路径；②其失败路径「释放旁路实例，旧流与播放状态字段全程未动」与 FR-005 回退旧链语义完全一致，回退零额外代码；③换链在途的用户操作（暂停/切歌）已由既有交接代码收敛；④单调用点接入。
- **Alternatives**: 全量起播 `playIndex(currentIndex, currentTime)`——否决：其错误机制将瞬态取流失败按播放错误分类（可能误标条目失效/自动跳条/错误弹窗），无法回退旧链，违背 FR-005；且丢失暂停态语义。

### D2 deadline 解析落点：取流源头解析，模型承载

- **Decision**: resolveAudioTrack 从选中音轨 URL 解析 deadline（Unix 秒）入 `ResolvedAudio.deadlineSec`（0=缺失）；PlayerController 存 `currentLinkDeadlineMs`（毫秒，0=未知）。
- **Rationale**: `urlQueryParam` 为 BiliService 私有静态，解析职责在服务层（FR-001）；两条取流消费路径（playIndex / setQualityTier）统一从模型取值，无双点重复解析。
- **Alternatives**: PlayerController 持 URLs 自行解析——需将 helper 转公开、职责外泄，否决。

### D3 重取档位：沿用 currentRequestedTier

- **Decision**: 链龄换链按当前曲目最近取流档重取，不读网络默认档。
- **Rationale**: 保持暂停前后音质一致（换链对用户完全无感）；网络变化场景由既有 applyDefaultTierForNetwork 在网络稳定切换时独立换档（换档即换链），与本判定互不依赖、天然互补。
- **Alternatives**: `readDefaultTierForNetwork()`——暂停期间改过设置/切过网络时音质无预告跳变，破坏无感目标。

### D4 判定公式：精确比较，无防护余量

- **Decision**: `remaining > margin` 即换链，不加缓冲常量。
- **Rationale**: 不换链时 play() 立即执行（播放器已就绪），margin 与 remaining 随播放 1:1 递减，关系保持到本集播完；边界情况（margin≈remaining 时旧链差最后几秒）由守卫兜底（FR-007 纵深防御）。取流实测耗时亚秒级，无加缓冲的实测依据。
- **Alternatives**: 固定 +30s 防护余量——无数据支撑，徒增常量，否决。

### D5 换链期状态文案：静默模式

- **Decision**: setQualityTier 增可选 `linkRefresh` 参数（默认 false，既有调用点零改动）：跳过「正在切换音质…」「音质切换失败」「已切换 XX」三处状态文案写入，仅留日志。
- **Rationale**: 链龄换链的用户语义是「恢复播放」而非「切音质」，换档文案误导；失败回退旧链继续播，弹「失败」反而困惑。播放键已即时翻转、1-2 秒内出声，无需额外提示。
- **Alternatives**: 复用现有换档文案（语义错误）；新增「正在恢复…」文案（非必要提示噪音）。

### D6 日志上限：token 单点改

- **Decision**: `Constants.LOG_FILE_MAX_BYTES` 由 `512 * 1024` 改 `1024 * 1024`。
- **Rationale**: Logger 滚动逻辑（超限保留最新一半重写）纯按 token 驱动，单点改动全局生效（FR-009），无其他调用点受影响。

## Data Model

- **ResolvedAudio**（model/AudioQuality.ets）：增字段 `deadlineSec: number`（Unix 秒，0=URL 无 deadline 参数或解析失败）；构造参数追加，默认 0。dash/durl 两分支均解析（durl 带 deadline 则用，缺失走跳过判定）。
- **PlayerController.currentLinkDeadlineMs: number = 0**（毫秒，0=未知）：写入点为 playIndex 取流成功后、setQualityTier 交接成功后（与 currentQualityCode 等字段的更新点一致）；换曲经 playIndex 自然覆写；非就绪态判定不可达（playRequest 路由保证），无需显式清理。
- **Constants.LOG_FILE_MAX_BYTES**：值变更 512KB → 1MB（唯一真相源，滚动淘汰逻辑不动）。

## Contracts & Interfaces

- **setQualityTier(tier: QualityTier, writeBack: boolean, linkRefresh?: boolean)**：第三可选参数默认 false。linkRefresh=true 时：不写三处换档状态文案；done 日志增新链 deadline 字段（FR-006）；失败路径仅日志（回退语义由调用方 play() 兜底）。
- **isLinkAgeStale()（PlayerController 私有）**：`currentLinkDeadlineMs ≤ 0` 或 `duration ≤ 0` → 跳过（留 skip 日志含原因）；否则比较 `duration - currentTime > currentLinkDeadlineMs - Date.now()`，留判定日志（marginMs/remainingMs/决定）。
- **playRequest isPrepared 分支顺序**：判定 → 命中则 await 换链（失败不中断、不改变播放意图）→ 既有 `emitUi + play()`。
- **判定日志行**：`link age check | marginMs=X remainingMs=Y decision=refresh|pass|skip(reason)`（FR-006）。
- **触点清单**：
  - `model/AudioQuality.ets`：ResolvedAudio 字段与构造（全库仅 BiliService 两处构造调用）
  - `service/BiliService.ets`：resolveAudioTrack 两分支解析 deadlineSec；两处日志行去 `expires=`（FR-008）
  - `service/PlayerController.ets`：字段、判定 helper、playRequest 接入、playIndex/setQualityTier 写字段、setQualityTier linkRefresh 参数
  - `service/Constants.ets`：LOG_FILE_MAX_BYTES
- **零改动面**：UI 组件、页面、路由、持久化、媒体会话、守卫（FR-007）、既有换档调用点。
