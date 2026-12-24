import 'package:flutter/material.dart';

import 'alarm.dart' show rootNavKey;
import 'sheets.dart';

/// 背景工作（合併、剪影片、存成新歌）做完時，如果 App 還開著，就跳一則提示。
/// 系統通知是原生端另外發的，所以 App 關掉了使用者也會收到。
void bgToast(String message) {
  final BuildContext? c = rootNavKey.currentContext;
  if (c != null && c.mounted) showToast(c, message);
}
