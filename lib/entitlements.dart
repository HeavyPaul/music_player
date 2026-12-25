// 這個檔案管「哪些功能免費、哪些以後要買 VIP 才能用」。
//
// 自己用 GitHub 做的測試版（kStoreBuild = false）預設全部功能都開放。
// 測試版可以在「設定」最下面打開「假裝是免費使用者」：
// 打開後，進階功能（待播清單第 3 首起、超過 2 倍的速度）就會變灰色，點了才會提醒；
// 片段（剪下一段）免費版也能用，只是最長 30 秒、而且只留 1 個（見 kFreeClipMs），超過要 VIP。
// 上架的正式版（打包時加 --dart-define=SOUNDLIGHT_STORE=true）會自動開啟限制、隱藏測試開關。
// 使用者在 Google Play 訂閱之後，billing.dart 會呼叫 vip.confirmPaid()，限制就解開。
// 被鎖住的入口已經加好了：待播清單（免費版可以排 kFreeQueueMax 首，第 3 首開始要 VIP）、
// 超過 kFreeMaxSpeed 的播放速度；片段則是限制長度和數量（segment_ui.dart）。
// 被鎖住的按鈕會變灰色，點下去會跳出 VIP 頁面（vip_ui.dart）。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'i18n.dart';
import 'vip_ui.dart';

/// 以後可能要收費的功能。
enum Feature { queue, fastSpeed, lyricImage, clipExport, ringtone, equalizer, fadeFx, record, cover, avatar, guess }

/// 免費版每天可以合併幾次（音樂、影片合計）。
const int kFreeMergesPerDay = 1;

/// 免費版最多可以同時留幾首「剪成新歌」做出來的歌。
const int kFreeClipSongs = 2;

/// 是否預設啟用「要買 VIP 才能用」的限制。只有上架的正式版（kStoreBuild）是 true；測試版是 false＝全部開放。
const bool kVipLockEnabled = kStoreBuild && !kFriendsBuild;

/// 免費版最高的播放速度。
const double kFreeMaxSpeed = 2.0;

/// 免費版最多可以同時排幾首「播放下一首」；第 3 首開始要 VIP。
const int kFreeQueueMax = 2;

/// VIP 最高的播放速度。
const double kMaxSpeed = 5.0;

/// VIP 最慢的播放速度（0.1 倍）。
const double kMinSpeed = 0.1;

/// 免費版最慢的播放速度；比這個慢（0.1、0.25、0.5）要 VIP。
const double kFreeMinSpeed = 0.75;

/// 向 Google Play 確認過有訂閱之後，最多可以離線多久還算 VIP（毫秒）。
const int kPaidGraceMs = 14 * 24 * 60 * 60 * 1000;

/// 買「永久」的人，離線可以撐更久（120 天）；每次連上網確認過就重新計算。
const int kPaidGraceLifetimeMs = 120 * 24 * 60 * 60 * 1000;

/// 上次確認有訂閱的時間 [paidAtMs]，到 [nowMs] 為止還算不算有效。
bool paidStillValid(int paidAtMs, int nowMs, {bool lifetime = false}) {
  final int grace = lifetime ? kPaidGraceLifetimeMs : kPaidGraceMs;
  return paidAtMs > 0 && nowMs >= paidAtMs && nowMs - paidAtMs <= grace;
}

/// 免費版的片段最長多久（毫秒）：30 秒。超過要 VIP。
const int kFreeClipMs = 30 * 1000;

/// 日期往後推 [months] 個月。那個月沒有這一天的話就用最後一天（1/31 加 1 個月＝2/28）。
DateTime addMonthsClamped(DateTime d, int months) {
  final int total = d.year * 12 + (d.month - 1) + months;
  final int y = total ~/ 12;
  final int m = total % 12 + 1;
  final int last = DateTime(y, m + 1, 0).day;
  final int day = d.day > last ? last : d.day;
  return DateTime(y, m, day, d.hour, d.minute, d.second);
}

/// 推算訂閱的下一次續訂日（也就是這一期的結束）。
/// [plan] 是 'monthly' 或 'yearly'；[startMs] 是 Google Play 給的購買時間；
/// 從那天開始每個月（或每年）往後推，找出「現在」之後最近的一天。
/// 不知道方案或時間就回傳 null。這只是推算，確切日期以 Google Play 為準。
DateTime? nextRenewal(String plan, int startMs, int nowMs) {
  if (startMs <= 0) return null;
  final int step = plan == 'monthly' ? 1 : (plan == 'yearly' ? 12 : 0);
  if (step == 0) return null;
  final DateTime start = DateTime.fromMillisecondsSinceEpoch(startMs);
  // 手機時間比購買時間早一點點（時鐘誤差）也沒關係，當作剛剛購買。
  final DateTime now =
      DateTime.fromMillisecondsSinceEpoch(nowMs < startMs ? startMs : nowMs);
  // 最多推 1200 期，資料壞掉的時候才不會一直跑。
  for (int k = 1; k <= 1200; k++) {
    final DateTime t = addMonthsClamped(start, step * k);
    if (t.isAfter(now)) return t;
  }
  return null;
}

class VipState extends ChangeNotifier {
  /// 使用者是不是已經買了 VIP。
  bool unlocked = false;

  /// 限制有沒有開著。預設值是 kVipLockEnabled；測試版可以在「設定」裡切換。
  bool lockOn = kVipLockEnabled;

  /// 哪些功能算進階功能（限制開著、而且沒買 VIP 的時候才會被鎖住）。固定不變。
  final Set<Feature> premium = <Feature>{
    Feature.queue,
    Feature.fastSpeed,
    Feature.lyricImage,
    Feature.clipExport,
    Feature.ringtone,
    Feature.equalizer,
    Feature.fadeFx,
    Feature.record,
    Feature.cover,
    Feature.avatar,
    Feature.guess,
  };

  int _mergeDay = 0;
  int _mergeCount = 0;

  static int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  /// 今天還能不能合併：VIP（或沒開限制）不限；免費版每天 [kFreeMergesPerDay] 次。
  bool get mergeAllowed =>
      !lockOn || unlocked || _mergeDay != _dayKey(DateTime.now()) || _mergeCount < kFreeMergesPerDay;

  /// 合併真的開始做之後呼叫，記一次今天的次數。
  void noteMerge() {
    if (!lockOn || unlocked) return;
    final int k = _dayKey(DateTime.now());
    if (_mergeDay != k) {
      _mergeDay = k;
      _mergeCount = 0;
    }
    _mergeCount++;
    unawaited(_saveMerge());
  }

  Future<void> _saveMerge() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('merge_day', _mergeDay);
      await p.setInt('merge_n', _mergeCount);
    } catch (_) {
      // 存不到就算了。
    }
  }

  /// 目前訂閱的方案：'monthly'、'yearly'，不知道就是空字串。只用來在「帳號」頁顯示。
  String plan = '';

  /// 這個訂閱在 Google Play 的購買時間（毫秒）；0＝不知道。只用來推算續訂日。
  int sinceMs = 0;

  /// 推算的下一次續訂日（也是這一期的結束）。不是 VIP 或不知道就是 null。
  DateTime? get renewsAt => unlocked
      ? nextRenewal(plan, sinceMs, DateTime.now().millisecondsSinceEpoch)
      : null;

  /// 片段不限長度、不限數量：已經是 VIP，或限制沒開（測試版預設）。
  bool get clipsUnlimited => !lockOn || unlocked;

  /// 這個長度（毫秒）的片段現在能不能用。免費版最長 [kFreeClipMs]。
  bool clipLengthOk(int lengthMs) => clipsUnlimited || lengthMs <= kFreeClipMs;

  /// 這個功能現在能不能用。
  bool can(Feature f) => !lockOn || unlocked || !premium.contains(f);

  /// 現在能用的最高播放速度。
  double get maxSpeed => can(Feature.fastSpeed) ? kMaxSpeed : kFreeMaxSpeed;

  /// 現在能用的最低播放速度。
  double get minSpeed => can(Feature.fastSpeed) ? kMinSpeed : kFreeMinSpeed;

  /// 還可以再排幾首「播放下一首」。免費版前兩首不用錢；
  /// 已經是 VIP（或沒開限制）就不限。[queuedNow] 是現在已經排著的首數。
  int queueSlotsLeft(int queuedNow) {
    if (can(Feature.queue)) return 1 << 30;
    final int left = kFreeQueueMax - queuedNow;
    return left < 0 ? 0 : left;
  }

  /// Google Play 剛剛確認：這個帳號有有效的 VIP 訂閱。記下時間，離線的時候靠它撐一陣子。
  /// [plan] 和 [sinceMs] 是方案和購買時間（知道才給），只用來在「帳號」頁顯示續訂日。
  void confirmPaid({String plan = '', int sinceMs = 0}) {
    unlocked = true;
    if (plan.isNotEmpty) this.plan = plan;
    if (sinceMs > 0) this.sinceMs = sinceMs;
    notifyListeners();
    unawaited(_savePaid(DateTime.now().millisecondsSinceEpoch));
  }

  /// 測試版專用：假裝是 VIP（只存在這次執行，重開就沒了），用來看「帳號」頁的會員畫面。
  void simulateVip(bool on) {
    if (!kShowTestPanel) return;
    unlocked = on;
    plan = on ? 'monthly' : '';
    sinceMs = on
        ? DateTime.now().millisecondsSinceEpoch - 5 * 24 * 60 * 60 * 1000
        : 0;
    notifyListeners();
  }

  Future<void> _savePaid(int atMs) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('vip_paid_at', atMs);
      await p.setString('vip_plan', plan);
      await p.setInt('vip_since', sinceMs);
    } catch (_) {
      // 存不到就算了，下次啟動會再向 Google Play 確認。
    }
  }

  void setLockOn(bool value) {
    lockOn = value;
    notifyListeners();
    unawaited(_save());
  }

  /// 讀回上次確認有訂閱的時間，還有測試開關的設定（正式版不讀，永遠照 kVipLockEnabled）。
  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String savedPlan = p.getString('vip_plan') ?? '';
      if (paidStillValid(
        p.getInt('vip_paid_at') ?? 0,
        DateTime.now().millisecondsSinceEpoch,
        lifetime: savedPlan == 'lifetime',
      )) {
        unlocked = true;
        plan = savedPlan;
        sinceMs = p.getInt('vip_since') ?? 0;
      }
      _mergeDay = p.getInt('merge_day') ?? 0;
      _mergeCount = p.getInt('merge_n') ?? 0;
      if (kShowTestPanel) {
        lockOn = p.getBool('vip_lock') ?? lockOn;
      }
    } catch (_) {
      // 讀不到就用預設值。
    }
    notifyListeners();
  }

  Future<void> _save() async {
    if (!kShowTestPanel) return;
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('vip_lock', lockOn);
    } catch (_) {
      // 存不到就算了。
    }
  }
}

final VipState vip = VipState();

/// 檢查現在能不能用某個功能。可以用就回傳 true；
/// 不能用的話，跳出「這是進階功能」的提示並回傳 false。
/// 合併前檢查：免費版今天用完了就跳 VIP 頁面。
bool requireMerge(BuildContext context) {
  if (vip.mergeAllowed) return true;
  if (!context.mounted) return false;
  unawaited(showVipSheet(context, fromLock: true, message: context.tr('merge_vip_msg')));
  return false;
}

bool requireVip(BuildContext context, Feature f) {
  if (vip.can(f)) return true;
  if (!context.mounted) return false;
  unawaited(showVipSheet(context, fromLock: true));
  return false;
}
