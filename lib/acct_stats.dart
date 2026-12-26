// 登入／登出的紀錄和統計：什麼時候登入、什麼時候登出、總共登入多久。
// 只存在這支手機裡（SharedPreferences）。登入／登出的時候也在「歷史記錄」的「系統」記一則通知。

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'i18n.dart';

class AcctStats extends ChangeNotifier {
  int loginAt = 0;
  int logoutAt = 0;
  int totalMs = 0;
  bool _on = false;

  /// 有沒有任何紀錄（沒登入過就不顯示）。
  bool get hasData => loginAt > 0 || logoutAt > 0;

  /// 現在有沒有登入中。
  bool get on => _on;

  /// 總共登入多久（已經結束的加上現在這一次）。
  int get totalLoginMs {
    final int now = DateTime.now().millisecondsSinceEpoch;
    return totalMs + (_on && loginAt > 0 && now > loginAt ? now - loginAt : 0);
  }

  Future<void> load(bool signedIn) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      loginAt = p.getInt('acct_login_at') ?? 0;
      logoutAt = p.getInt('acct_logout_at') ?? 0;
      totalMs = p.getInt('acct_total_ms') ?? 0;
      _on = signedIn;
      if (signedIn && loginAt == 0) {
        loginAt = DateTime.now().millisecondsSinceEpoch;
        await _save();
      }
    } catch (_) {
      // 讀不到就當作沒有紀錄。
    }
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('acct_login_at', loginAt);
      await p.setInt('acct_logout_at', logoutAt);
      await p.setInt('acct_total_ms', totalMs);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> onSignIn() async {
    loginAt = DateTime.now().millisecondsSinceEpoch;
    _on = true;
    notifyListeners();
    await _save();
    ActivityLog.instance.add(ActKind.job, trNow('acct_in'), go: 'acct', steps: const <String>['in']);
  }

  Future<void> onSignOut() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (_on && loginAt > 0 && now > loginAt) totalMs += now - loginAt;
    _on = false;
    logoutAt = now;
    notifyListeners();
    await _save();
    ActivityLog.instance.add(ActKind.job, trNow('acct_out'), go: 'acct', steps: const <String>['out']);
  }
}

final AcctStats acctStats = AcctStats();
