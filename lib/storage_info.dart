// 手機儲存空間：讀剩多少、快滿的時候提醒。

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'i18n.dart';
import 'native_tools.dart';

class StorageInfo {
  const StorageInfo(this.free, this.total);

  final int free;
  final int total;

  /// 還剩幾成（0～1）。
  double get freeFrac => total <= 0 ? 1 : (free / total).clamp(0.0, 1.0);

  /// 快滿了：剩不到 10%，或不到 2 GB。
  bool get low => total > 0 && (freeFrac < 0.10 || free < 2 * 1024 * 1024 * 1024);
}

Future<StorageInfo?> readStorage() async {
  final List<int> r = await nativeTools.storageInfo();
  if (r.length < 2 || r[1] <= 0) return null;
  return StorageInfo(r[0], r[1]);
}

/// 「12.3 GB」「800 MB」。
String fmtSpace(int bytes) {
  final double gb = bytes / (1024 * 1024 * 1024);
  if (gb >= 1) return '${gb.toStringAsFixed(gb >= 100 ? 0 : 1)} GB';
  return '${(bytes / (1024 * 1024)).round()} MB';
}

/// 空間快滿就在「通知」留一則（一天最多一次）。
Future<void> checkLowSpace() async {
  try {
    final StorageInfo? s = await readStorage();
    if (s == null || !s.low) return;
    final SharedPreferences p = await SharedPreferences.getInstance();
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - (p.getInt('space_note_at') ?? 0) < 24 * 3600 * 1000) return;
    await p.setInt('space_note_at', now);
    ActivityLog.instance.add(
      ActKind.job,
      trNow('act_lowspace', <String, String>{'f': fmtSpace(s.free)}),
      go: 'space',
    );
  } catch (_) {
    // 讀不到就不提醒。
  }
}
