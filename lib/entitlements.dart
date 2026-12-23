// 這個檔案管「哪些功能免費、哪些以後要買 VIP 才能用」。
//
// 自己用 GitHub 做的測試版（kStoreBuild = false）預設全部功能都開放。
// 測試版可以在「設定」最下面打開「假裝是免費使用者」：
// 打開後，進階功能（片段、待播清單第 3 首起、超過 2 倍的速度）就會變灰色，點了才會提醒。
// 上架的正式版（打包時加 --dart-define=SOUNDLIGHT_STORE=true）會自動開啟限制、隱藏測試開關。
// 使用者在 Google Play 訂閱之後，billing.dart 會呼叫 vip.confirmPaid()，限制就解開。
// 被鎖住的入口已經加好了：片段、待播清單（免費版可以排 kFreeQueueMax 首，第 3 首開始要 VIP）、
// 超過 kFreeMaxSpeed 的播放速度。被鎖住的按鈕會變灰色，點下去會跳出 VIP 頁面（vip_ui.dart）。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'vip_ui.dart';

/// 以後可能要收費的功能。
enum Feature { clips, queue, fastSpeed }

/// 是否預設啟用「要買 VIP 才能用」的限制。只有上架的正式版（kStoreBuild）是 true；測試版是 false＝全部開放。
const bool kVipLockEnabled = kStoreBuild;

/// 免費版最高的播放速度。
const double kFreeMaxSpeed = 2.0;

/// 免費版最多可以同時排幾首「播放下一首」；第 3 首開始要 VIP。
const int kFreeQueueMax = 2;

/// VIP 最高的播放速度。
const double kMaxSpeed = 5.0;

/// 向 Google Play 確認過有訂閱之後，最多可以離線多久還算 VIP（毫秒）。
const int kPaidGraceMs = 14 * 24 * 60 * 60 * 1000;

/// 上次確認有訂閱的時間 [paidAtMs]，到 [nowMs] 為止還算不算有效。
bool paidStillValid(int paidAtMs, int nowMs) {
  return paidAtMs > 0 && nowMs >= paidAtMs && nowMs - paidAtMs <= kPaidGraceMs;
}

class VipState extends ChangeNotifier {
  /// 使用者是不是已經買了 VIP。
  bool unlocked = false;

  /// 限制有沒有開著。預設值是 kVipLockEnabled；測試版可以在「設定」裡切換。
  bool lockOn = kVipLockEnabled;

  /// 哪些功能算進階功能（限制開著、而且沒買 VIP 的時候才會被鎖住）。固定不變。
  final Set<Feature> premium = <Feature>{
    Feature.clips,
    Feature.queue,
    Feature.fastSpeed,
  };

  /// 這個功能現在能不能用。
  bool can(Feature f) => !lockOn || unlocked || !premium.contains(f);

  /// 這個功能現在是不是被鎖住（畫面上用來把按鈕變成灰色，點下去才會提醒）。
  bool isLocked(Feature f) => !can(f);

  /// 現在能用的最高播放速度。
  double get maxSpeed => can(Feature.fastSpeed) ? kMaxSpeed : kFreeMaxSpeed;

  /// 還可以再排幾首「播放下一首」。免費版前兩首不用錢；
  /// 已經是 VIP（或沒開限制）就不限。[queuedNow] 是現在已經排著的首數。
  int queueSlotsLeft(int queuedNow) {
    if (can(Feature.queue)) return 1 << 30;
    final int left = kFreeQueueMax - queuedNow;
    return left < 0 ? 0 : left;
  }

  void setUnlocked(bool value) {
    unlocked = value;
    notifyListeners();
  }

  /// Google Play 剛剛確認：這個帳號有有效的 VIP 訂閱。記下時間，離線的時候靠它撐一陣子。
  void confirmPaid() {
    unlocked = true;
    notifyListeners();
    unawaited(_savePaid(DateTime.now().millisecondsSinceEpoch));
  }

  Future<void> _savePaid(int atMs) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('vip_paid_at', atMs);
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
      if (paidStillValid(
        p.getInt('vip_paid_at') ?? 0,
        DateTime.now().millisecondsSinceEpoch,
      )) {
        unlocked = true;
      }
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
bool requireVip(BuildContext context, Feature f) {
  if (vip.can(f)) return true;
  if (!context.mounted) return false;
  unawaited(showVipSheet(context, fromLock: true));
  return false;
}
