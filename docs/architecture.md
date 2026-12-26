# 项目结构与实现方式（architecture）

> BiliRadio 架构总览。每轮必读行为规则见 AGENTS.md；V2 迁移批次记录见 agents/v2-migration-roadmap.md。

## 技术基线

- 单模块 HarmonyOS NEXT 应用（ArkTS/ArkUI），`compatibleSdkVersion = 26.0.0`（build-profile.json5）
- 零第三方依赖（entry/oh-package.json5 `dependencies` 为空），全部平台 Kit + 自研
- 状态管理已整体迁 V2（见「状态管理现状」节）

## 源码结构

源码全在 `entry/src/main/ets/`，共 51 个 .ets：

```
entry/src/main/ets/
├── entryability/            应用入口
├── entrybackupability/      备份恢复扩展
├── pages/                   页面（7）
├── component/               共用 UI（9）
├── service/                 业务服务与基础设施（26）
└── model/                   数据模型（6）
```

### entryability/

| 文件 | 职责 |
|------|------|
| `EntryAbility.ets` | 应用入口：沉浸式窗口与避让区同步、外观/日志/播放器初始化编排、系统分享接收传输层（onCreate/onNewWant 取分享原文写全局键 `AS_SHARE_IMPORT_TEXT`，零业务逻辑） |
| `InsightIntentExecutorImpl.ets` | PlayMusicList 标准意图执行器（v0.9-p1）：播控中心「最近播放」播放键冷启动续播入口，后台模式自驱 `PlayerController.init` 后 `requestColdStartResume` 强制续播，前台模式仅补发续播请求（声明于 `insight_intent.json`） |

### pages/

| 文件 | 职责 |
|------|------|
| `Index.ets` | 唯一 `@Entry` 单页壳：五层 z 序挂载、debug 冷启动恢复、onPageShow 回前台 bump 首页刷新键 |
| `HomePage.ets` | 首页订阅源列表（新集徽标 / 长按进排序编辑态拖拽调序 / 左滑删除 / 空态）；列表底缘永久让位 MiniPlayer（v0.7-part2-refresh-share 起，原「内容从胶囊下穿过」设计废止）；把手拖拽边缘自动滚动（EdgeAutoScroller 复用）；静默刷新 CD 门/新集增量 toast；分享导入消费门控（extractBiliUrl 开面板 / 拒收 toast） |
| `SourcePage.ets` | 订阅源详情（五类源剧集列表 / 多选 / 刷新 / fav 入队 stamp 与归属回填；判新与行内日期按源类型取时间（v0.9-p3）：收藏夹/稍后再看用加入时间且不展示日期，UP/合集/系列用发布时间；··· 菜单含每源自动入列三态（关闭/下一项/队列末，v0.9-p3）；行内已入队标识——在队列且未播完显示系统图标、与已播✓ 互斥，订阅 playlistVersion 刷新（v0.9-p2）） |
| `PlayerOverlay.ets` | 播放浮层（封面取色 / 音质档位 / 倍速；播放顺序面板常驻说明「已完播剧集会自动跳过」） |
| `SettingsPage.ets` | 设置页（分组最终态：账号组含历史同步/取消收藏提醒与用户行「登出」胶囊，卡内底部音质提示按登录/会员态展示（v0.8-p5 US4 归位：未登录 64K / 非会员大会员提示，会员与冷启动占位无）；播放历史独立无标题卡片；播放设置四行（启动时自动播放 / 后台打断续播 / 音量均衡开关（volume-balance，切换即时生效）/ 单集插入位置）；网络设置组三行（Wi-Fi 与移动网络默认音质、仅在 Wi-Fi 环境播放，v0.8-p5 US4 自播放设置析出）；外观（色板行均匀分布）；系统组含订阅管理合并行 + 日志入口与关于；滚动底部净空对齐 LogPage 覆盖层模式） |
| `LogPage.ets` | 日志页（L2 层；导出 / 清空 / 分类过滤） |
| `AddSubscriptionSheet.ets` | 添加订阅面板（链接识别 / UID / UP / 合集 / 收藏夹 / 稍后再看（仅登录后，v0.9-p3）/ 分享导入 initialInput 灌入自动检索） |

### component/

| 文件 | 职责 |
|------|------|
| `GlassSheet.ets` | 通用玻璃浮层容器（队列 / 历史面板共用） |
| `MiniPlayer.ets` | 悬浮迷你播放条（L1 胶囊） |
| `QueueSheet.ets` | 队列面板内容（多选 / 左滑删除 / 清除已播） |
| `HistorySheet.ets` | 播放历史面板内容（多选 / 已看完标记） |
| `CoverThumb.ets` | 封面缩略图（无封面显示耳机占位） |
| `SettingsGroup.ets` | 设置分组容器 |
| `ListRow.ets` | 通用列表行（图标 / 标题 / 开关 / 箭头 / 行尾 trailing 槽位；设置页在用，播放页等可复用） |
| `OptionSheet.ets` | 选项弹窗面板（固定标题/通知 + 可滚动列表 + 背景铺满；音质 / 单集插入 / 订阅管理弹窗共用） |
| `SelectCheckbox.ets` | 多选行首勾选框（宽度 / 透明度随激活态） |

### service/（按职责域分组）

**播控链**

| 文件 | 职责 |
|------|------|
| `PlayerController.ets` | 播控中枢（播放 / 队列 / 订阅收藏编排 / 队列移除联动取消收藏拦截与确认回调；音质换档双播放器旁路交接——旧实例全程出声、新档经 standbyPlayer 旁路预载就绪后停旧换新，standbyPlayer 字段为在途换档唯一归口、全部丢弃点统一释放，失败释放旁路保旧流不打断；音量均衡增益应用（volume-balance）：`currentLoudness` 随 resolve 刷新、开关按需读 AppStore、`setVolumeBalance` 即时重算应用（含在途旁路实例）；订阅刷新自动入列编排 `autoEnqueueRefreshed`（v0.9-p3：三态位置、待处理按源时间判定、磁盘权威读、水位推进、已播/重复/互动过滤、只排队不起播）；IO 断流自动重连（v0.9-p2：5400103 分型门 + 链龄复用/重解析判定 + standby 旁路预载断点交接，每链一次，失败转既有停止链路）；顺序/倒序连续播放（v0.9-p4：自动前进取相邻下标取模回绕、已完播条目照常轮转、整队完播才停；逆序「下一首播放」前插到当前游程之前并后移 currentIndex）；随机播放序列（v0.9-p4：`randomSequence` + `sequenceCursor` 单条序列替代前进记录/指定下一首两套结构，随 `playlist.json` 持久化，上一首/下一首/指定下一首/手动点播同走游标）；删除接续（v0.9-p4：先删当前组之外选中项 → 整组删当前并记锚点 → 按方向取邻居取模、多 P 按组头入口页，取消收藏同规则）；入队/重排统一（v0.9-p2：placeItemsRelative 公用方向感知定位，已在队列条目重入列按意图重排）；取流失败分类分发 + 失效 invalidSet（红 X）/ 异常 anomalySet（橙感叹号）双标记集；播控中心播放键冷启动续播入口 `requestColdStartResume`（v0.9-p1，强制标志经 init 恢复流消费，无视「启动自动续播」设置沿既有守卫）；零装饰器广播） |
| `AudioPlayer.ets` | media.AVPlayer 音频播放封装；响度增益期望值机制（volume-balance，desiredRate 同款：`setLoudnessGainDb` 存期望、prepared 统一应用、已 prepared 即时应用、失败静默日志期望值保留） |
| `MediaSession.ets` | avSession 系统播控（锁屏 / 控制中心）+ 后台长驻任务 + 播控卡片快速拉起（setLaunchAbility 挂 WantAgent，v0.9-p1） |
| `SleepTimerController.ets` | 睡眠定时（定时暂停 / 播完暂停） |

**B 站 API 链**

| 文件 | 职责 |
|------|------|
| `BiliService.ets` | B 站 API 网关（全部端点、取流、音质解析、收藏夹/稍后再看取数映射；playurl 恒携 `voice_balance=1` 并解析 `data.volume` 为 LoudnessData（volume-balance）；API 知识查 BILI_NOTES.md） |
| `BiliSession.ets` | 登录会话（cookie 持有 / 校验） |
| `AppSigner.ets` | APP 签名（TV appkey MD5 键序，UP 投稿取链） |
| `WbiSigner.ets` | WBI 签名（polymer 合集/追更接口鉴权） |
| `LinkResolver.ets` | B 站链接识别与短链解析 |
| `QrCode.ets` | 登录二维码生成（Nayuki 库 MIT 移植） |
| `CoverUrl.ets` | CDN 封面尺寸后缀工具 |
| `NetUtil.ets` | 网络状态探测（connection） |

**存储链**

| 文件 | 职责 |
|------|------|
| `AppStore.ets` | preferences 持久化封装（`KEY_*` 偏好） |
| `SecureStore.ets` | asset 安全存储（登录凭据） |
| `SubscriptionStore.ets` | 订阅源列表文件存储（加载 / 保存 / 五类源逐源刷新 / 导出 cacheDir / 导入去重合并） |
| `HistoryMapper.ets` | 本地历史 ↔ B 站历史条目映射（云端同步预留边界，零网络调用） |

**UI / 系统支撑**

| 文件 | 职责 |
|------|------|
| `Appearance.ets` | 主题外观（强调色 / 深浅色模式设置与解析） |
| `CoverPalette.ets` | 播放页封面取色（palette-glow 光晕 / palette-bg 背景渐变） |
| `GripDetector.ets` | 握持手势检测（驱动胶囊侧别） |
| `Logger.ets` | 日志（hilog + 沙箱滚动文件 + 导出） |
| `V2State.ets` | V2 全局键基础设施（AppStorageV2 包装类） |
| `SelectLogic.ets` | 多选共享逻辑与边缘自动滚动器（源页 / 队列 / 历史多选、首页把手拖拽共用） |
| `BackHandler.ets` | 返回链统一入口（逐层关闭浮层；首页编辑态句柄最前消费） |
| `Constants.ets` | 唯一常量真相源（存储键 / AppStorage 键 / 令牌 / 魔法数字） |
| `AppContext.ets` | UIAbilityContext 全局持有 |
| `FileUtil.ets` | 公共文件读写工具（含用户文件 URI 分块读取） |

### model/

| 文件 | 职责 |
|------|------|
| `BiliVideo.ets` | 视频条目（`@ObservedV2`，多分P 经 audio 分P 页兼容；`folderOwnerMid` 收藏夹主人归属；`favTime`/`laterTime` 收藏/稍后再看加入时间，缺失 0） |
| `AudioQuality.ets` | 音质档位枚举（QualityTier）+ AudioTrack 音轨 + LoudnessData 响度数据（volume-balance：解析/增益公式与守卫静态工具，区间常量类内定义免依赖 Constants）+ 静态映射工具 |
| `PlayHistoryItem.ets` | 播放历史条目（progress/duration 秒；-1 已看完） |
| `Subscription.ets` | 订阅源（五类源统一为定期拉取剧集列表的播客频道：UP/收藏夹/合集/系列/稍后再看；`sourceTimeOf` 统一判新/角标/入列时间口径；fav 源含 `folderOwnerMid/folderOwnerName` 归属字段；自动入列水位与三态位置 `autoEnqueueSince`/`autoEnqueueInsert`（v0.9-p3）） |
| `Season.ets` | 合集 / 剧集元数据 |
| `FavFolder.ets` | 收藏夹元数据 |

## 模块依赖与边界

### 边界契约

| 模块 | 职责 | 允许依赖 | 禁止依赖 |
|---|---|---|---|
| `entryability/` | 系统入口层（UIAbility、标准意图执行器） | service/、model/ | — |
| `model/` | 纯数据类（无逻辑、无状态观测） | model/ 内部、内建类型 | service/、pages/、component/ |
| `service/` | 业务逻辑/B 站 API/存储/播控（单例范式 `X.getInstance()`） | model/、service/ 内部（含 `Constants`） | pages/（反向）、component/（反向） |
| `pages/` | 页面组装与交互 | service/、model/、component/、pages/ 内部 | — |
| `component/` | 可复用 UI | model/、`Constants`、service/ 单例（见耦合点）、component/ 内部 | pages/ |
| `service/Constants.ets` | 唯一常量真相源（存储键/AppStorage 键/令牌/色值/超时/页大小） | 内建类型（零 import） | 任何业务模块（防循环） |

全量 import 审计（engineering-refactor）：反向依赖零命中；`Constants` 零业务 import；model/ 零外部依赖（仅 model 内部：`PlayHistoryItem`/`Subscription` → `BiliVideo`）。

### 已知耦合点（登记，不拆分）

| 耦合点 | 现状 | 处理 |
|---|---|---|
| `MiniPlayer`/`QueueSheet` 直接持有 `PlayerController`/`AppStore` 单例 | 单例范式的组成部分（组件直调服务），非反向依赖、不属违规 | 不拆 |
| `PlayerController`（播控+队列+订阅+收藏） | 上帝对象候选 | 登记不拆分；拆分方案列远期 |
| `BiliService`（全部 B 站 API，约 1800 行） | 职责单一（B 站 API 网关），体量大但内聚 | 登记不拆分；文件拆分列远期 |
| `SettingsPage`（1300+ 行） | 页面体量大（分组+多面板） | 登记不拆分；远期可按面板抽组件 |

### 契约执行约定

- 新代码必须落位正确模块：数据类 → `model/`、业务逻辑 → `service/`、可复用 UI → `component/`、页面组装 → `pages/`
- 新增常量一律入 `Constants`（唯一真相源），禁止散落字面量
- 审计脚本口径（供复查）：`service → pages|component` 命中即违规；`Constants.ets` 出现业务 import 即违规

## 导航与五层 z 序

- 唯一 `@Entry`：`Index`（`main_pages.json` 注册）；`Navigation` + `NavPathStack` 仅存 `sourcePage` 单路由（`router_map.json`）
- 五层 z 序（高层物理覆盖低层）：

| 层 | 内容 | 实现 |
|----|------|------|
| L1 | 导航首页 + 胶囊（MiniPlayer） | Navigation |
| L2 | 设置层 + 日志层 | Stack 条件渲染（去路由） |
| L3 | 播放浮层 PlayerOverlay | Stack 条件渲染（非 `bindContentCover`——KI-5：ModalPage 渲染管线在 API 24 平板断裂） |
| L4 | 历史面板 | Index 单一挂载 GlassSheet（入口在设置页） |
| L5 | 队列面板 | Index 单一挂载 GlassSheet（非系统 sheet） |

- 返回链统一 `BackHandler.dismissOverlaysForBack` 逐层关闭（系统返回仅达 Index @Entry）

## 状态管理现状

- **V2 迁移整体完结**：模型层 6 类 `@ObservedV2`+`@Trace`；7 页面 + 挂键组件（ListRow/MiniPlayer/QueueSheet 等）全部 `@ComponentV2`（`@Local`/`@Param`/`@Monitor`）；CoverThumb/SettingsGroup 免迁（`@Prop`-only）
- **`PlayerController` 零装饰器纯类**：手动 `subscribe`/`emitUi` 广播 + 版本计数，消费方（MiniPlayer/QueueSheet/PlayerOverlay/SettingsPage）`syncFrom` 拷贝进 `@Local`，代际无关
- **双轨存储**：`AS_*` 瞬态键经 `V2State.ets` 包装类（BoolState/NumState/StrState）走 `AppStorageV2.connect`，读写一律 `.value`，同 key 共享实例天然双向；`KEY_*` 持久化走 `AppStore`（preferences）。键清单集中在 `Constants.ets`
- **单例统一范式**：`X.getInstance()`（见 `Constants.ets` 文件头注释）
- **维度说明**：V2 仅覆盖「状态管理」一个维度，不等于整体重构；路由重构/服务拆分与 V1/V2 正交
- 行为规则（新代码代际规则、V2 边界 4 规则）见 AGENTS.md「状态管理」节；不可变模型数组 `@State` 持有 `@ObservedV2` 实例实测正常（批次 1），批次决策与实测细节见 agents/v2-migration-roadmap.md

## 资源与配置

| 路径 | 作用 |
|------|------|
| `build-profile.json5` | 构建配置（compatibleSdkVersion 26.0.0、签名配置） |
| `oh-package.json5` / `entry/oh-package.json5` | 包管理（零依赖） |
| `hvigorfile.ts` / `code-linter.json5` | 构建脚本 / linter 配置 |
| `signing.local.json5` | 本地签名（不入 git，见 docs/SECURITY.md） |
| `AppScope/app.json5` | 应用级配置（bundleName / 版本号 / 应用分身 multiAppMode：appClone 上限主+1） |
| `entry/src/main/module.json5` | 模块清单（权限 / routerMap / mainPages） |
| `resources/base/element/` | color.json（令牌色）/ float.json / string.json |
| `resources/base/media/` | 图标与图片资源 |
| `resources/base/profile/` | main_pages.json（页面注册）/ router_map.json（路由表）/ backup_config.json（备份声明）/ insight_intent.json（PlayMusicList 标准意图声明，路径约定自动发现，module.json5 零声明） |

## 文档分工索引

| 想查什么 | 去哪 |
|---------|------|
| 每轮行为规则（协作/编码/构建/提交） | AGENTS.md |
| V2 迁移批次决策与实测 | docs/agents/v2-migration-roadmap.md |
| B 站 API 端点/字段/风控 | BILI_NOTES.md |
| 已知问题/登记/恢复线索 | docs/PROJECT_NOTES.md |
| 令牌豁免登记 | docs/token-exemptions.md |
| 签名与提交安全 | docs/SECURITY.md |
| 验证流程与经验（构建/功能验证分编） | docs/agents/verifying.md |
| 版本发行操作与口径 | docs/agents/release.md |
| 历轮 spec/plan/tasks 工件 | spec/（feature.json 指向活跃目录） |
