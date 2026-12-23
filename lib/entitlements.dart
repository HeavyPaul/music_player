// 這個檔案管「哪些功能免費、哪些以後要買 VIP 才能用」。
//
// 現在全部功能都開放（kVipLockEnabled = false），所以使用者完全感覺不到差別。
// 以後要開始收費時：
//   1. 把 kVipLockEnabled 改成 true；
//   2. 使用者買了 VIP 之後，呼叫 vip.setUnlocked(true)；
//   3. 想鎖哪個功能，就在那個功能的入口加上 requireVip(context, Feature.xxx)。
// 下面這幾個入口已經加好了：片段、待播清單、超過 kFreeMaxSpeed 的播放速度。

import 'dart:async';

import 'package:flutter/material.dart';

import 'i18n.dart';

/// 以後可能要收費的功能。
enum Feature { clips, queue, fastSpeed }

/// 是否啟用「要買 VIP 才能用」的限制。false＝全部免費開放。
const bool kVipLockEnabled = false;

/// 免費版最高的播放速度。
const double kFreeMaxSpeed = 2.0;

/// VIP 最高的播放速度。
const double kMaxSpeed = 5.0;

class VipState extends ChangeNotifier {
  /// 使用者是不是已經買了 VIP。
  bool unlocked = false;

  /// 這個功能現在能不能用。
  bool can(Feature f) => !kVipLockEnabled || unlocked;

  /// 現在能用的最高播放速度。
  double get maxSpeed => can(Feature.fastSpeed) ? kMaxSpeed : kFreeMaxSpeed;

  void setUnlocked(bool value) {
    unlocked = value;
    notifyListeners();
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
