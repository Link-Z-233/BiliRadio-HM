import { InsightIntentExecutor, insightIntent } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { Constants } from '../service/Constants';
import { PlayerController } from '../service/PlayerController';
import { Logger } from '../service/Logger';

// PlayMusicList 标准意图执行器（v0.9-p1 FR-003）：播控中心「最近播放」播放键冷启动入口。
// 后台模式冷启动生命周期为 onCreate → onExecuteInUIAbilityBackgroundMode → onBackground，
// 不含 onWindowStageCreate（plan D2 SDK 实证）：Index 不加载、init 无人触发，执行器必须自行驱动。
export default class InsightIntentExecutorImpl extends InsightIntentExecutor {
  onExecuteInUIAbilityBackgroundMode(name: string, param: Record<string, Object>):
    insightIntent.ExecuteResult | Promise<insightIntent.ExecuteResult> {
    if (name !== Constants.INTENT_PLAY_MUSIC_LIST) {
      return { code: -1, result: { 'message': 'unknown intent' } };
    }
    Logger.log('intent', 'execute background', `name=${name}`);
    // 意图参数不消费（spec 假设）：带参按空调用同等处理，恢复上次队列
    const player: PlayerController = PlayerController.getInstance();
    player.init().then((): void => {
      player.requestColdStartResume();
    }).catch((): void => {});
    return { code: 0 };
  }

  onExecuteInUIAbilityForegroundMode(name: string, param: Record<string, Object>, pageLoader: window.WindowStage):
    insightIntent.ExecuteResult | Promise<insightIntent.ExecuteResult> {
    if (name !== Constants.INTENT_PLAY_MUSIC_LIST) {
      return { code: -1, result: { 'message': 'unknown intent' } };
    }
    Logger.log('intent', 'execute foreground', `name=${name}`);
    // 前台模式 init 已由 Index.aboutToAppear 触发，仅补发续播请求；
    // pageLoader 不使用（续播走既有播放路径，不另加载页面），保留签名以匹配基类
    PlayerController.getInstance().requestColdStartResume();
    return { code: 0 };
  }
}
