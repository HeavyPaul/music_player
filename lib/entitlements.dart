// 這個檔案管「哪些功能免費、哪些以後要買 VIP 才能用」。
//
// 現在預設是全部功能都開放（kVipLockEnabled = false），使用者完全感覺不到差別。
// 測試版（kShowTestPanel = true）可以在「設定」最下面的「進階功能測試開關」自己開關：
//   - 總開關「假裝是免費使用者」：打開後，被標成「進階」的功能就會被鎖住。
//   - 下面每個功能一個開關：決定它算不算進階功能。
// 以後要正式收費時：
//   1. 把 kVipLockEnabled 改成 true，並把 config.dart 的 kShowTestPanel 改成 false；
//   2. 使用者買了 VIP 之後，呼叫 vip.setUnlocked(true)；
//   3. 想鎖哪個功能，就在那個功能的入口加上 requireVip(context, Feature.xxx)。
// 下面這幾個入口已經加好了：片段、待播清單（免費版可以排 kFreeQueueMax 首，第 3 首開始要 VIP）、
// 超過 kFreeMaxSpeed 的播放速度。被鎖住的按鈕會變灰色，點下去才跳出提醒。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'i18n.dart';

/// 以後可能要收費的功能。
enum Feature { clips, queue, fastSpeed }

/// 正式版是否啟用「要買 VIP 才能用」的限制。false＝全部免費開放。
const bool kVipLockEnabled = false;

/// 免費版最高的播放速度。
const double kFreeMaxSpeed = 2.0;

/// 免費版最多可以同時排幾首「播放下一首」；第 3 首開始要 VIP。
const int kFreeQueueMax = 2;

/// VIP 最高的播放速度。
const double kMaxSpeed = 5.0;

class VipState extends ChangeNotifier {
  /// 使用者是不是已經買了 VIP。
  bool unlocked = false;

  /// 限制有沒有開著。預設值是 kVipLockEnabled；測試版可以在「設定」裡切換。
  bool lockOn = kVipLockEnabled;

  /// 哪些功能算進階功能（限制開著、而且沒買 VIP 的時候才會被鎖住）。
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

  void setLockOn(bool value) {
    lockOn = value;
    notifyListeners();
    unawaited(_save());
  }

  void setPremium(Feature f, bool isPremium) {
    if (isPremium) {
      premium.add(f);
    } else {
      premium.remove(f);
    }
    notifyListeners();
    unawaited(_save());
  }

  /// 讀回測試開關的設定。正式版（kShowTestPanel = false）不讀，永遠照 kVipLockEnabled。
  Future<void> load() async {
    if (!kShowTestPanel) return;
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      lockOn = p.getBool('vip_lock') ?? lockOn;
      final List<String>? names = p.getStringList('vip_premium');
      if (names != null) {
        premium
          ..clear()
          ..addAll(
            Feature.values.where((Feature f) => names.contains(f.name)),
          );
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
      await p.setStringList(
        'vip_premium',
        premium.map((Feature f) => f.name).toList(),
      );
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
  unawaited(
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(dialogContext.tr('vip_title')),
          content: Text(dialogContext.tr('vip_msg')),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.tr('ok')),
            ),
          ],
        );
      },
    ),
  );
  return false;
}
