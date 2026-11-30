# Bugfix 登记（v0.8-part6 活跃期直接修复）

## 1. 视频失效后上一首回不去、反复点击卡在历史条目加载界面

**现象**（用户报告 + 日志 `biliradio_log_20261129_183135.txt` 实证）：

1. 顺序连播中 index=10（BV1sYW96XE5d）view 返回 -404，toast「视频已失效，已跳过」自动跳 index=11，符合预期；
2. 随机模式下随机切歌弹出**指定下一首队列残留的同一失效条目**（`designated next play | key=BV1sYW96XE5d:1`），失效条目在播放中再次出现；
3. 用户按上一首回看失效条目，playIndex(index=10, fromNav) 失败后 catch 内**无条件前跳 currentIndex+1** 弹回 index=11——回看被自动跳过吞掉，表现为「上一首回不去」；
4. 反复按上一首时每次 press 走线性 index-1（isPreparing 期 prev 退化线性），叠加取流请求在蜂窝网络挂起（无超时），UI 停在「正在解析...」、旧曲目音频继续播——加载界面与实际出声曲目错位；
5. 用户事后从历史点播同一 bvid 正常播放，证明 view -404 为瞬时假象，但 `markInvalid` 落 preferences 后**永无清除路径**，X 标记永久残留。

**根因**：

- 确定性失败 catch（PlayerController.playIndex）：自动跳过不区分导航方向，prev 的回看与前跳语义冲突；
- `markSessionPlayed`（指定下一首消费）仅在出声点运行，确定性失败的条目永远不被消费，僵尸条目留在 FIFO 被 randomIndex 重弹；
- invalidSet 只有 mark 无 clear，瞬时 -404 造成永久误标。

**修复**（PlayerController.ets）：

- playIndex 新增 `stayOnFail` 参数（仅 prev() 传入）：确定性失败时不前跳，`stopFailedPlayback` 停在失败条目展示状态文案，交还用户决定后续；
- 确定性失败即从 designatedNextQueue 出队该复合键（与成功路径消费对偶），随失败持久化落盘；
- 跳过方向跟随播放方向：REVERSE 取 currentIndex-1，其余 +1（原恒 +1 在倒序模式会于失效条目前后死循环）；
- 新增 `clearInvalidIfMarked`：AVPlayer `playing` 出声点摘除失效误标并落盘。

**验证**：arkts_check + devecocli build 通过（无测试套件，真机回归待用户实测：失效条目按上一首应停驻展示、X 标记重播后消失、随机模式不再重弹失效条目）。

**遗留**（不属本修复范围）：取流/解析请求无超时——网络挂起时加载态无限期持续且旧流继续出声（本次症状 4 的放大因素）；isPreparing 期快速连按 prev 每按一次线性 -1（现状语义保留）。
