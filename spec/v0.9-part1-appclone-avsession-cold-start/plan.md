# Implementation Plan: 应用分身 + 播控中心杀后台留存与冷启动续播

**Input**: Feature specification from `spec/v0.9-part1-appclone-avsession-cold-start/spec.md`

## Summary

两个系统级能力接入：①注册 PlayMusicList 标准意图（insight_intent.json + 执行器），使应用杀后台后仍留存播控中心「最近播放」，播放键冷启动拉起并强制续播（无视「启动自动续播」设置，沿既有守卫）；会话挂 WantAgent 支持点播控卡片快速拉起。②AppScope 声明应用分身（appClone，上限主+1）。核心设计事实：意图后台模式冷启动生命周期不含 onWindowStageCreate（SDK d.ts 实证），Index 不加载、PlayerController.init 无人触发——续播入口须同时覆盖「init 未发生（后台）」与「init 已由页面触发（前台）」两种时序。

## Technical Context

**Language/Version**: ArkTS（ArkUI Stage 模型），compatibleSdkVersion 26.0.0
**Primary Dependencies**: 零第三方依赖；系统 Kit——@kit.AbilityKit（InsightIntentExecutor、insightIntent、wantAgent）、@kit.AVSessionKit（AVSession 既有）
**State Management**: 沿用现状（V2 页面 + PlayerController 零装饰器广播模式）；本轮不新增 UI 观测状态，新增进程内瞬态标志（非持久化）
**Storage**: 沿用 AppStore（Preferences），无新增持久化键
**Testing**: 无测试套件；arkts_check 预检 + devecocli build；SC-001/002/003 为真机自查项（验证默认 build-only）
**Target Platform**: HarmonyOS NEXT 单模块应用
**Project Type**: 移动应用（单 HAP）
**Performance Goals**: 冷启动续播出声及时（复用既有起播路径，无新增性能要求）
**Constraints**: insight_intent.json 声明的必选意图受 AGC 上架校验；播控中心系统能力以真机表现为准；本地文档未随附「历史歌单」详细实现文档，细节以本机 SDK d.ts + schema 为已验证依据
**Scale/Scope**: 新增 1 配置文件 + 1 执行器文件；改 PlayerController/MediaSession/app.json5；同步 architecture.md

## Project Structure

### Documentation (this feature)

```text
spec/v0.9-part1-appclone-avsession-cold-start/
├── spec.md
├── plan.md               # This file
└── tasks.md              # (/spec-tasks output)
```

### Source Code (repository root)

```text
AppScope/app.json5                                    # 修改：+ multiAppMode（appClone，maxCount 2）
entry/src/main/resources/base/profile/
└── insight_intent.json                               # 新增：PlayMusicList 意图声明（全工程唯一）
entry/src/main/ets/entryability/
├── EntryAbility.ets                                  # 不改动
└── InsightIntentExecutorImpl.ets                     # 新增：意图执行器（default export）
entry/src/main/ets/service/
├── PlayerController.ets                              # 修改：+ requestColdStartResume()；init 恢复条件放宽
└── MediaSession.ets                                  # 修改：init 内 + setLaunchAbility(WantAgent)
docs/architecture.md                                  # 同步：源码结构表、模块职责
```

**Structure Decision**: 沿用现有项目架构（service/entryability/pages 分层，依赖单向 service→model、pages→service）。不引入 MVVM 迁移、不新建目录；意图执行器归 entryability/（与 EntryAbility 同为系统入口层），配置归 resources/base/profile/（平台约定路径）。新增文件 2 个（1 配置 + 1 执行器），改动文件 3 个，规模与功能复杂度匹配。

## Research & Decisions

- **D1 意图选型：PlayMusicList 1.0.2（MediaDomain）**
  - **Decision**: 注册 PlayMusicList，domain 取 `MediaDomain`、intentVersion 取 `1.0.2`（以本机 SDK schema 文件 `insight_intents/schema/PlayMusicList_1.0.2.json` 为准）。
  - **Rationale**: BiliRadio 为队列型音频应用，歌单语义贴合；schema 参数（entityId/entityGroupId/sceneType/city）全部可选，天然支持空调用=冷启动续播。
  - **Alternatives considered**: PlayAudio 1.0.1（听书章节语义，不贴合）。

- **D2 执行模式双注册（background + foreground），两回调统一续播入口**
  - **Decision**: insight_intent.json 的 executeMode 注册 `["background", "foreground"]`，执行器同时实现 `onExecuteInUIAbilityBackgroundMode` 与 `onExecuteInUIAbilityForegroundMode`，均走同一冷启动续播入口。
  - **Rationale**: 播控中心按场景选择模式；SDK d.ts 实证生命周期差异——后台模式冷启动序列 `onCreate → onExecuteInUIAbilityBackgroundMode → onBackground`（**不含** onWindowStageCreate，Index 不加载，PlayerController.init 无人触发）；前台模式冷启动序列 `onCreate → onWindowStageCreate → onExecuteInUIAbilityForegroundMode → onForeground`（init 已由 Index.aboutToAppear 触发，执行回调晚于页面加载）。统一入口可同时覆盖两种时序。
  - **Alternatives considered**: 仅注册 foreground（用户被拉进应用界面，违背「停留在播控中心听播」的预期）。

- **D3 冷启动续播集成：PlayerController 新增 requestColdStartResume()，init 消费强制标志**
  - **Decision**: 新公开方法置进程内强制续播标志；initDone 后直接按恢复快照起播，未完成则由 init 流程消费。init 内自动续播条件由「KEY_AUTO_PLAY_ON_START 开启」放宽为「强制标志置位 || 设置开启」。失效/异常/恢复目标标记守卫全部沿用既有逻辑。
  - **Rationale**: 后台模式执行器须自行驱动 init（无页面），前台模式执行器只补发请求（init 进行中或已完成）；单一标志贯通两种时序，避免复制恢复逻辑。在播中收到请求则无操作（FR-007 不打断、不重复初始化）。
  - **Alternatives considered**: 执行器内自行重建恢复逻辑（复制 init 恢复路径，漂移风险大）。

- **D4 setLaunchAbility 挂 WantAgent（快速拉起）**
  - **Decision**: MediaSession.init 内构建 WantAgent（复用 startBackground 既有 WantAgentInfo 构造模式，目标 EntryAbility）并 `session.setLaunchAbility(agent)`。
  - **Rationale**: 点播控卡片由系统经 WantAgent 拉起应用，机制独立于意图入口（触发源不同：卡片点击 vs 播放键），并存不冲突。
  - **Alternatives considered**: 不挂（快速启动目标无从落地）。

- **D5 应用分身：纯 AppScope 配置**
  - **Decision**: AppScope/app.json5 增 `multiAppMode { "multiAppModeType": "appClone", "maxCount": 2 }`。
  - **Rationale**: 官方接入方式即配置声明；主/分身数据、登录态、通知由系统隔离，应用侧零代码零感知。
  - **Alternatives considered**: 无（唯一路径）。

- **D6 insight_intent.json 发现机制：路径约定自动发现**
  - **Decision**: 按 `entry/src/main/resources/base/profile/insight_intent.json` 固定路径放置（全工程唯一），module.json5 不新增声明。
  - **Rationale**: 官方文档规定指定目录约定发现；实施时以构建产物（HAP 内打包确认）与真机播控行为验证发现是否生效，失效则回查在线文档补充声明方式。
  - **Alternatives considered**: module.json5 显式引用（文档未要求，不加）。

## Data Model

无新增持久化实体。新增进程内瞬态状态：

- **强制续播标志（PlayerController 私有布尔字段）**：进程生命周期，不持久化；由 requestColdStartResume() 置位，init 恢复流程消费（消费后复位）；语义=「本次启动须无视 KEY_AUTO_PLAY_ON_START 直接续播」。

分身与意图均为纯系统声明，不产生应用侧数据结构。

## Contracts & Interfaces

- **insight_intent.json**（新文件）：`insightIntents[]` 单条目——`intentName: "PlayMusicList"`、`domain: "MediaDomain"`、`intentVersion: "1.0.2"`、`srcEntry` 指向执行器源文件、`uiAbility { ability: "EntryAbility", executeMode: ["background", "foreground"] }`。
- **InsightIntentExecutorImpl**（新文件，default export，extends InsightIntentExecutor）：
  - `onExecuteInUIAbilityBackgroundMode(name: string, param: Record<string, Object>)`：识别 PlayMusicList → `PlayerController.getInstance().init()`（幂等）+ `requestColdStartResume()`；未知意图返回 `{code: -1}`。
  - `onExecuteInUIAbilityForegroundMode(name: string, param: Record<string, Object>, pageLoader: window.WindowStage)`：识别 PlayMusicList → 仅 `requestColdStartResume()`（init 已由页面触发）；未知意图返回 `{code: -1}`。
  - 成功返回 `{code: 0}`；带参调用按空调用同等处理（不消费歌单参数）。
- **PlayerController.requestColdStartResume(): void**（新公开方法）：置强制续播标志；已 initDone 且未在播 → 按恢复快照起播（复用既有 playIndex(autoStartIndex, autoStartPos) 路径与守卫）；在播中 → 无操作；未 initDone → 由后续 init 消费。
- **MediaSession**：init 签名不变，内部增补 setLaunchAbility(WantAgent) 调用（失败仅告警日志，不阻断会话创建）。
- **app.json5**：`app` 节点增 `multiAppMode` 字段（见 D5）。
