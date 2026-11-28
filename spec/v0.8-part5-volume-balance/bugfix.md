# bugfix

## 1. 随机模式列表点播后 prev 回不到切换前条目

- 现象：随机播放中，在列表点击某条目切换后按上一首，播放的不是切换前条目，而是切换前条目再往前一首。
- 根因：列表点播（QueueSheet 三处）/历史点播直接调 `playIndex(idx, 0)`，不经过 `next()` 的 `pushShuffleHistory()`，离开的当前条目未入回溯栈；`prev()` 的 `takeShufflePrevIndex()` 弹出的是更早入栈的条目。
- 修复：入栈统一收口到 `playIndex` 非导航切换路径（`!fromNav && !isPreparing` 即 `pushShuffleHistory()`），`next()` 的原先行入栈移除（避免双重入栈）；`fromNav`（prev 回溯/next 重做）与准备中条目不入栈。附带行为变化：确定性失败跳播/时长异常跳播同样入栈，prev 可回到刚跳离的条目（重播失败会再走跳播路径，不死循环）。

## 2. EOS 位置跳变绕过提前 EOF 守卫致误标完播

- 现象：拉流中途 CDN 拒绝（error 5411006）后缓冲耗尽真停，熄屏冻结期间内核 EOS 的 `completed` 在解冻时送达，守卫放行 → 66% 处条目被误标「已听完」（本地 progress=-1 + 云端 played_time=-1）并自动跳下一首，用户感知「点回应用自动恢复」（11-25/11-27 两起，详见 `BILI_NOTES.md` §3.15）。
- 根因：EOS 前内核把进度位置跳变推到流声明时长附近，跳变 timeUpdate 把 `currentTime` 静默推过 `duration×PLAY_COMPLETE_RATIO` 阈值，守卫以 `currentTime` 为判定源即被绕过。
- 修复：新增持久化位置见证 `lastPersistedPosMs`（`persistProgress` 首行刷新；刻意位置变更同步基线：playIndex 起播/云端合并起点/seek/seekBy/播完续播复位），守卫判定源改 `lastPersistedPosMs + PROGRESS_SAVE_INTERVAL_MS < duration×PLAY_COMPLETE_RATIO`（+5s 容差覆盖见证落后真实进度最多一个保存节拍，防短分P/起播即停误判）；premature 路径先回滚 `currentTime = lastPersistedPosMs` 再落盘，防跳变值污染全局断点与每集进度；日志补 `persisted=` 字段供下次事故比对。
- 已知残余：跳变 tick 若恰好打开 5s 保存闸门，persistProgress 会把跳变值写入见证，守卫仍失效（两起事故均未观测到此形态）；`onPlayerTime` 的 ≥95% 即时完播标记（plan R5②）依赖 `playingNow`，onError 先清 playingNow 故事故类路径不触发，但「无 error 前置的跳变 tick + playingNow=true」几何未观测、未设防。
- 真机验证（受控复现，`BILI_NOTES.md` §3.15）：暂停过夜后恢复过期链复现 5411006 → 内核耗缓冲真停 → 3 分钟后 `completed` 携带跳变位置（=流声明时长）送达，守卫命中 `premature completed`（pos=duration vs persisted=21%），回滚落盘，无误标无跳歌，错误 toast 正常上报。
