import { preferences } from '@kit.ArkData';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BiliVideo } from '../model/BiliVideo';
import { PlayHistoryItem } from '../model/PlayHistoryItem';
import { AppContext } from './AppContext';
import { Constants } from './Constants';
import { FileUtil } from './FileUtil';

export class PlaylistSnapshot {
  items: BiliVideo[] = [];
  lastIndex: number = -1;
  lastPosMs: number = 0;
  // 随机播放序列与游标（v0.9-p4 FR-018）：有序复合键列表 + 当前条目在序列中的位置
  sequence: string[] = [];
  sequenceCursor: number = -1;
}

export class AppStore {
  private static prefs: preferences.Preferences | undefined = undefined;

  static async init(): Promise<void> {
    try {
      const context = AppContext.require().getApplicationContext();
      AppStore.prefs = await preferences.getPreferences(context, Constants.STORE_NAME);
    } catch (e) {
      hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'AppStore init failed');
    }
  }

  static getNumber(key: string, def: number): number {
    if (AppStore.prefs === undefined) {
      return def;
    }
    const value: preferences.ValueType = AppStore.prefs.getSync(key, def);
    return value as number;
  }

  static getString(key: string, def: string): string {
    if (AppStore.prefs === undefined) {
      return def;
    }
    const value: preferences.ValueType = AppStore.prefs.getSync(key, def);
    return value as string;
  }

  static putNumber(key: string, value: number): void {
    if (AppStore.prefs === undefined) {
      return;
    }
    AppStore.prefs.putSync(key, value);
    AppStore.prefs.flush().catch((): void => {});
  }

  static putString(key: string, value: string): void {
    if (AppStore.prefs === undefined) {
      return;
    }
    AppStore.prefs.putSync(key, value);
    AppStore.prefs.flush().catch((): void => {});
  }

  static savePlaylistFile(items: BiliVideo[], lastIndex: number, lastPosMs: number, lastQualityCode: number,
    sequence: string[], sequenceCursor: number): void {
    AppStore.putNumber(Constants.KEY_LAST_INDEX, lastIndex);
    AppStore.putNumber(Constants.KEY_LAST_POS_MS, lastPosMs);
    AppStore.putNumber(Constants.KEY_LAST_QUALITY, lastQualityCode);
    try {
      const context = AppContext.require();
      const path: string = `${context.filesDir}/playlist.json`;
      const itemRecords: Array<Record<string, Object>> = [];
      for (let i = 0; i < items.length; i++) {
        itemRecords.push(items[i].toRecord());
      }
      const rec: Record<string, Object> = {
        'lastIndex': lastIndex,
        'lastPosMs': lastPosMs,
        'items': itemRecords,
        'sequence': sequence,
        'sequenceCursor': sequenceCursor,
      };
      FileUtil.writeTextFile(path, JSON.stringify(rec));
    } catch (e) {
      hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'savePlaylistFile failed');
    }
  }

  static loadPlaylistFile(): PlaylistSnapshot {
    const snapshot: PlaylistSnapshot = new PlaylistSnapshot();
    try {
      const context = AppContext.require();
      const path: string = `${context.filesDir}/playlist.json`;
      if (!fs.accessSync(path)) {
        return snapshot;
      }
      const content: string = FileUtil.readTextFile(path);
      if (content === '') {
        return snapshot;
      }
      const root: Record<string, Object> = JSON.parse(content) as Record<string, Object>;
      if (root['items'] !== undefined) {
        const itemRecords: Object[] = root['items'] as Object[];
        for (let i = 0; i < itemRecords.length; i++) {
          const rec: Record<string, Object> = itemRecords[i] as Record<string, Object>;
          snapshot.items.push(BiliVideo.fromRecord(rec));
        }
      }
      if (root['lastIndex'] !== undefined) {
        snapshot.lastIndex = root['lastIndex'] as number;
      }
      if (root['lastPosMs'] !== undefined) {
        snapshot.lastPosMs = root['lastPosMs'] as number;
      }
      // 随机播放序列（v0.9-p4 FR-018）：旧文件缺字段按空序列（由调用方以当前条目初始化），
      // 元素非 string 逐条丢弃；旧的 designated 字段不再读取
      if (root['sequence'] !== undefined) {
        const sequence: Object[] = root['sequence'] as Object[];
        for (let i = 0; i < sequence.length; i++) {
          if (typeof sequence[i] === 'string') {
            snapshot.sequence.push(sequence[i] as string);
          }
        }
      }
      if (root['sequenceCursor'] !== undefined) {
        snapshot.sequenceCursor = root['sequenceCursor'] as number;
      }
    } catch (e) {
      hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'loadPlaylistFile failed');
    }
    return snapshot;
  }

  static loadPlayHistoryFile(): PlayHistoryItem[] {
    const records: PlayHistoryItem[] = [];
    try {
      const context = AppContext.require();
      const path: string = `${context.filesDir}/${Constants.PLAY_HISTORY_FILE}`;
      if (!fs.accessSync(path)) {
        return records;
      }
      const content: string = FileUtil.readTextFile(path);
      if (content === '') {
        return records;
      }
      const root: Record<string, Object> = JSON.parse(content) as Record<string, Object>;
      if (root['items'] !== undefined) {
        const itemRecords: Object[] = root['items'] as Object[];
        for (let i = 0; i < itemRecords.length; i++) {
          const rec: Record<string, Object> = itemRecords[i] as Record<string, Object>;
          const item: PlayHistoryItem = PlayHistoryItem.fromRecord(rec);
          if (item.bvid === '') {
            continue;
          }
          records.push(item);
        }
      }
    } catch (e) {
      hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'loadPlayHistoryFile failed');
    }
    return records;
  }

  static savePlayHistoryFile(items: PlayHistoryItem[]): void {
    try {
      const context = AppContext.require();
      const path: string = `${context.filesDir}/${Constants.PLAY_HISTORY_FILE}`;
      const itemRecords: Array<Record<string, Object>> = [];
      for (let i = 0; i < items.length; i++) {
        itemRecords.push(items[i].toRecord());
      }
      const rec: Record<string, Object> = {
        'items': itemRecords,
      };
      FileUtil.writeTextFile(path, JSON.stringify(rec));
    } catch (e) {
      hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'savePlayHistoryFile failed');
    }
  }

}
