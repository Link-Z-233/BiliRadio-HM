# 播控中心杀后台留存与冷启动续播——轮前探索记录

**状态**：轮前探索记录（SDD 轮未启动，spec/plan/tasks 待批准后产出）。本文档承载探索查证结论，供轮次启动时直接引用，不随对话上下文丢失。

## 1. 需求背景

用户目标：应用退出/杀后台后仍留在播控中心「最近播放」，支持两点——

1. **快速启动**：点播控中心条目/卡片拉起应用；
2. **响应媒体播放**：应用被杀后按播放键可冷启动并续播。

现状痛点：**杀后台后条目从播控中心消失**（用户实测）。

## 2. 系统规则查证（本地文档）

### 2.1 通知栏播控卡（faqs-avsession-25）

- 播控卡是随「音频流启动」自动出现的实况窗；前提：建 AVSession（'audio'/'video'）+ 设 AVMetadata + 至少注册一个控制命令。项目三点已满足（`entry/src/main/ets/service/MediaSession.ets`，'playing' 时 updateState(true)）。
- 暂停持续 10 分钟播控卡自动删除；手动删卡系统发 pause 命令，下次音频流启动恢复。
- 「最近播放」列表是系统保留的会话历史，应用侧无 API 清除。

### 2.2 杀后台消失的根因（quick-playback）

播控中心显示优先级从高到低：

1. 正在播放的应用；
2. 未播放但最近播放过的**且未销毁**的应用；
3. 未播放过的**且未销毁**的应用；
4. **最近播放过的且已销毁的应用——仅当「应用已接入冷启动」**。

BiliRadio 未接入冷启动，杀后台（进程销毁）即命中规则外场景，条目消失。非 bug，是缺意图接入。

### 2.3 现有会话时机副作用

当前 `PlayerController.init` 在应用启动即建会话并激活（`entry/src/main/ets/service/PlayerController.ets` init 内 `mediaSession.init(...)`），即使本次从未播放，退出后也会在「最近播放」留痕。用户对此无异议（目标是留存而非去痕），本轮不整改时机，仅作事实登记。

## 3. 实现路径查证

### 3.1 核心机制：播控中心「快捷播放」（quick-playback）

音乐/听书类应用注册**标准意图**其一并适配调用，即获三项能力：一键冷启动续播、历史歌单、推荐歌单。

- 音乐类应用选 `PlayMusicList`，听书类选 `PlayAudio`。
- BiliRadio 是队列型音频应用（B 站视频音频流队列），**选 `PlayMusicList`**（歌单语义贴合）。

### 3.2 本机 SDK schema（已核实存在）

`<SDK>/default/openharmony/ets/build-tools/ets-loader/insight_intents/schema/PlayMusicList_1.0.2.json`：

- `intentName: "PlayMusicList"`，`intentVersion: "1.0.2"`，`domain: "MediaDomain"`；
- 参数 `entityId`/`entityGroupId`/`sceneType`/`city` **全部可选** → 支持空调用（= 一键冷启动续播场景）；
- 结果统一 `{code, result}`，code 0 为成功。

同目录另有 `PlayAudio_1.0.1.json` 备选（未采用）。

### 3.3 意图注册与执行（intents-habit-rec-access-programme）

1. **注册**：`entry/src/main/resources/base/profile/insight_intent.json`（全工程仅一份），声明 `intentName`/`domain`/`intentVersion`/`srcEntry`/`uiAbility{ability, executeMode[]}`。
2. **执行器**：继承 `InsightIntentExecutor`（`@kit.AbilityKit`），重写 `onExecuteInUIAbilityForegroundMode(name, param, pageLoader)`，按意图名分发 → 拉起 EntryAbility 续播，返回 `insightIntent.ExecuteResult`。
3. **意图共享**（如需历史歌单/推荐）：`insightIntent.shareIntent`（`@kit.IntentsKit`）。
4. 注意：insight_intent.json 声明的必选意图**上架时会校验**（AGC）。

### 3.4 可选增强

- `AVSession.setLaunchAbility(WantAgent)`（API 10+，本机 `@ohos.multimedia.avsession.d.ts` 已验证）：给会话挂 WantAgent，点播控卡片直接拉起应用——「快速启动」的直连路径。
- 队列上报：`AVMetadata` 的 `avQueue*` 字段 + `setAVQueueItems`/`setAVQueueTitle`（SDK 已验证存在；avQueueImage 图片大小限制见 faqs-avsession-26），播控卡片下方展示「历史歌单」（最多 4 个最近歌单；用户开「播控推荐服务」后另有最多 8 个推荐位）。

### 3.5 续播数据源（项目既有，无需新建）

持久化播放队列/进度恢复路径已在 `PlayerController.init`（AppStore 恢复 + `KEY_AUTO_PLAY_ON_START` 自动续播判定，`entry/src/main/ets/service/PlayerController.ets`），意图触发时复用该路径强制续播即可。

## 4. 待办与注意点

- quick-playback 引用的「历史歌单」**详细实现文档本地未随附**，实施时需在线文档（developer.huawei.com）补齐 insight_intent.json 字段细节与歌单交互规格。
- 系统入口能力（播控中心冷启动）**必须真机验证**；本轮 verification_scope 届时需改 `build+ui` 或用户自行真机验（默认 build-only）。
- 零第三方依赖不受影响：全部走系统 Kit（`@kit.AbilityKit`/`@kit.IntentsKit`/`@kit.AVSessionKit`）。

## 5. 题外查证（同轮对话，顺带记录）

- **应用分身**：`AppScope/app.json5` 加 `multiAppMode { "multiAppModeType": "appClone", "maxCount": 2 }`；用户在「设置 > 系统 > 应用分身」创建；主/分身数据隔离、升级同步、卸载主连带卸分身。
- **图标/应用名**：三方应用不支持运行时改；构建期改静态资源——图标 `AppScope/resources/base/media/layered_image`（分层图，含前景/背景两层），应用名 `AppScope/resources/base/element/string.json` 的 `app_name`。
