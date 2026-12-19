import { BiliVideo } from './BiliVideo';

// 订阅源模型：五类源统一为「定期拉取剧集列表」的播客频道
@ObservedV2
export class Subscription {
  static readonly TYPE_UP: string = 'up';
  static readonly TYPE_FAV: string = 'fav';
  static readonly TYPE_SEASON: string = 'season';
  static readonly TYPE_SERIES: string = 'series';
  // 稍后再看单例源（v0.9-p3 D10）：sourceId=当前登录 mid，id=`watchLater:{mid}`
  static readonly TYPE_WATCH_LATER: string = 'watchLater';

  // ponytail: 全源统一 15min TTL（天花板；升级路径——按源类型/失败次数动态调整）
  static readonly CACHE_TTL_MS: number = 15 * 60 * 1000;

  @Trace id: string = '';            // `${type}:${sourceId}` 复合键
  @Trace type: string = '';          // TYPE_* 之一
  @Trace sourceId: number = 0;       // up:mid / fav:mediaId / season:seasonId / series:seriesId
  @Trace ownerMid: number = 0;       // season/series 拉取所需的所属 UP mid
  @Trace title: string = '';
  @Trace cover: string = '';
  @Trace upperName: string = '';
  @Trace folderOwnerMid: number = 0;  // fav:收藏夹主人 mid，0=未知
  @Trace folderOwnerName: string = '';// fav:收藏夹主人名
  @Trace lastSeenAt: number = 0;     // 秒；上次进入源详情时间，新集计数基准
  @Trace lastRefreshAt: number = 0;  // 毫秒；上次成功刷新时间，TTL 基准
  @Trace latestPubAt: number = 0;    // 秒；最新一集发布时间
  @Trace totalCount: number = 0;     // 源内总集数（列表接口 total/count 字段），0=未知回退已加载数
  @Trace sortOrder: number = 0;
  // 自动入列水位（秒；v0.9-p3 D3/D5）：收藏夹/稍后再看存加入时间，其余存发布时间；0=无基线，处理跳过防全量误入队
  @Trace autoEnqueueSince: number = 0;
  // 每源自动入列三态（v0.9-p3 D4）：0=关闭（默认） 1=下一项 2=队列末；源详情页 ··· 菜单编辑
  @Trace autoEnqueueInsert: number = 0;

  static makeId(type: string, sourceId: number): string {
    return `${type}:${sourceId}`;
  }

  // 新集计数：按源时间（v0.9-p3 D3）晚于 lastSeenAt 的剧集数（纯函数，可独立运行验证）
  // lastSeenAt=0 表示从未进入过源详情，全部视为旧内容，不显示 NEW
  static countNew(sub: Subscription, items: BiliVideo[]): number {
    if (sub.lastSeenAt === 0) {
      return 0;
    }
    let count: number = 0;
    for (let i = 0; i < items.length; i++) {
      if (Subscription.sourceTimeOf(sub.type, items[i]) > sub.lastSeenAt) {
        count++;
      }
    }
    return count;
  }

  // 统一源时间规则（v0.9-p3 D3）：判新/角标/自动入列共用；收藏夹取加入时间、稍后再看取加入时间、其余取发布时间，
  // 源专属时间为 0（接口未返回/旧缓存）时回退发布时间，保守不误报
  static sourceTimeOf(type: string, item: BiliVideo): number {
    let time: number = item.pubdate;
    if (type === Subscription.TYPE_FAV) {
      time = item.favTime > 0 ? item.favTime : item.pubdate;
    } else if (type === Subscription.TYPE_WATCH_LATER) {
      time = item.laterTime > 0 ? item.laterTime : item.pubdate;
    }
    return time;
  }

  // 缓存新鲜度判定（纯函数，可独立运行验证）
  static isCacheFresh(lastRefreshAt: number, now: number): boolean {
    return lastRefreshAt > 0 && now - lastRefreshAt < Subscription.CACHE_TTL_MS;
  }

  // 合集·前缀展示层剥除（v0.5-p3 US4 FR-011 纯函数）：仅剥「合集·」起头前缀，剥后为空返回原值；
  // 兜底命名（「合集 ${seasonId}」空格分隔）不匹配前缀自然保留
  static stripSeasonPrefix(title: string): string {
    if (title.startsWith('合集·')) {
      const stripped: string = title.substring('合集·'.length);
      if (stripped !== '') {
        return stripped;
      }
    }
    return title;
  }

  // 展示标题（v0.5-p3 US4）：合集类型剥「合集·」前缀，其余类型原样；存储与解析零变化，旧订阅免迁移
  displayTitle(): string {
    if (this.type === Subscription.TYPE_SEASON) {
      return Subscription.stripSeasonPrefix(this.title);
    }
    return this.title;
  }

  toRecord(): Record<string, Object> {
    const rec: Record<string, Object> = {
      'id': this.id,
      'type': this.type,
      'sourceId': this.sourceId,
      'ownerMid': this.ownerMid,
      'title': this.title,
      'cover': this.cover,
      'upperName': this.upperName,
      'folderOwnerMid': this.folderOwnerMid,
      'folderOwnerName': this.folderOwnerName,
      'lastSeenAt': this.lastSeenAt,
      'lastRefreshAt': this.lastRefreshAt,
      'latestPubAt': this.latestPubAt,
      'totalCount': this.totalCount,
      'sortOrder': this.sortOrder,
      'autoEnqueueSince': this.autoEnqueueSince,
      'autoEnqueueInsert': this.autoEnqueueInsert,
    };
    return rec;
  }

  static fromRecord(rec: Record<string, Object>): Subscription {
    const s = new Subscription();
    if (rec['id'] !== undefined) {
      s.id = rec['id'] as string;
    }
    if (rec['type'] !== undefined) {
      s.type = rec['type'] as string;
    }
    if (rec['sourceId'] !== undefined) {
      s.sourceId = rec['sourceId'] as number;
    }
    if (rec['ownerMid'] !== undefined) {
      s.ownerMid = rec['ownerMid'] as number;
    }
    if (rec['title'] !== undefined) {
      s.title = rec['title'] as string;
    }
    if (rec['cover'] !== undefined) {
      s.cover = rec['cover'] as string;
    }
    if (rec['upperName'] !== undefined) {
      s.upperName = rec['upperName'] as string;
    }
    if (rec['folderOwnerMid'] !== undefined) {
      s.folderOwnerMid = rec['folderOwnerMid'] as number;
    }
    if (rec['folderOwnerName'] !== undefined) {
      s.folderOwnerName = rec['folderOwnerName'] as string;
    }
    if (rec['lastSeenAt'] !== undefined) {
      s.lastSeenAt = rec['lastSeenAt'] as number;
    }
    if (rec['lastRefreshAt'] !== undefined) {
      s.lastRefreshAt = rec['lastRefreshAt'] as number;
    }
    if (rec['latestPubAt'] !== undefined) {
      s.latestPubAt = rec['latestPubAt'] as number;
    }
    if (rec['totalCount'] !== undefined) {
      s.totalCount = rec['totalCount'] as number;
    }
    if (rec['sortOrder'] !== undefined) {
      s.sortOrder = rec['sortOrder'] as number;
    }
    if (rec['autoEnqueueSince'] !== undefined) {
      s.autoEnqueueSince = rec['autoEnqueueSince'] as number;
    }
    if (rec['autoEnqueueInsert'] !== undefined) {
      s.autoEnqueueInsert = rec['autoEnqueueInsert'] as number;
    }
    return s;
  }
}
