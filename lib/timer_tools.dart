// 鬧鐘頁裡的「倒數」和「碼錶」。
// 倒數：時間到了由手機原生的鬧鐘響（手機鎖住、App 關掉也會響），這裡只記「幾點結束」並算還剩多少。
// 碼錶：只在 App 裡計時，用「現在幾點」相減，所以手機休眠、App 放在背景都不會不準。
// 畫面上的數字由畫面自己的 Ticker 更新（App 在背景時不會白白耗電），這裡不放計時器。

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'alarm.dart';
import 'i18n.dart';
import 'native_tools.dart';

/// 倒數可以選的秒數（按鈕上 60 秒以上用「分」顯示）。
const List<int> kCountdownPresets = <int>[1, 5, 10, 30, 60, 300, 600, 3600];

/// 倒數最短 1 秒。手機系統不讓鬧鐘在不到約 5 秒內響，所以 1～4 秒的倒數由原生那邊的 App 自己在剛好的時間叫鈴聲，
/// 系統鬧鐘留著當備用（App 關掉或在背景時，備用的會在約 5 秒時響）。畫面上的時間就是設的秒數。
const int kCountdownMinSec = 1;

final CountdownController countdownCtl = CountdownController();
final StopwatchController stopwatchCtl = StopwatchController();

int _nowMs() => DateTime.now().millisecondsSinceEpoch;

class CountdownController extends ChangeNotifier {
  int totalSec = 0;
  int _endMs = 0;

  /// 倒數時間到時要做的事（讓 App 趕快去看鬧鐘有沒有響）。由鬧鐘控制器接上。
  void Function()? onEnd;

  bool get running => _endMs > 0;

  /// 倒數幾點響（毫秒時間戳；沒在倒數是 0）。
  int get endMs => _endMs;

  int get remainingMs {
    final int r = _endMs - _nowMs();
    return r < 0 ? 0 : r;
  }

  /// 開始倒數。成功回傳 true；原生排不出鬧鐘就回傳 false（畫面不要假裝在倒數）。
  /// 已經有一個倒數在跑的話，會換成新的（原生那邊也只留一個）。
  Future<bool> start(
    int seconds,
    String title,
    String text, {
    String source = '',
  }) async {
    final Map<String, Object?> snd = alarms.nativeSoundOf(source);
    final int end = await nativeTools.timerStart(
      seconds,
      title,
      text,
      tune: snd['tune'] as String?,
      songs: (snd['songs'] as List<Object>?) ?? const <Object>[],
    );
    if (end <= 0) return false;
    totalSec = seconds < kCountdownMinSec ? kCountdownMinSec : seconds;
    _endMs = end;
    _note();
    notifyListeners();
    return true;
  }

  /// 通知欄的倒數小卡。
  void _note() {
    unawaited(nativeTools.liveNote(1, trNow('alm_tab_countdown'),
        trNow('live_rings_at', <String, String>{'time': clockText(_endMs)}), endMs: _endMs));
  }

  Future<void> cancel() async {
    await nativeTools.timerCancel();
    unawaited(nativeTools.liveClear(1));
    _endMs = 0;
    totalSec = 0;
    notifyListeners();
  }

  /// 問原生「倒數還有沒有在等」：App 重開、回到前景、響完之後都要對一下。
  Future<void> refresh() async {
    final List<int> st = await nativeTools.timerState();
    final int end = st[0];
    if (end > _nowMs()) {
      if (end == _endMs) return;
      _endMs = end;
      totalSec = st[1];
      _note();
    } else {
      if (_endMs == 0) return;
      _endMs = 0;
      totalSec = 0;
    }
    notifyListeners();
  }

  /// 畫面每個畫格都會問一次：時間到了就結束倒數（只做一次），並通知 App 去看鬧鐘。
  void checkEnd() {
    if (_endMs > 0 && remainingMs <= 0) {
      unawaited(nativeTools.liveClear(1));
      _endMs = 0;
      totalSec = 0;
      notifyListeners();
      onEnd?.call();
    }
  }
}

class StopwatchController extends ChangeNotifier {
  /// 暫停之前已經累積的毫秒。
  int _acc = 0;

  /// 這一段從幾點開始跑（0 = 沒在跑）。
  int _since = 0;

  bool get running => _since > 0;

  /// 暫停中（有時間，但沒在跑）。
  bool get paused => _since == 0 && _acc > 0;

  int get elapsedMs => _acc + (_since > 0 ? _nowMs() - _since : 0);

  void _note() {
    final bool on = running;
    unawaited(nativeTools.liveNote(
      2,
      trNow('alm_tab_stopwatch'),
      trNow(on ? 'live_running' : 'live_paused'),
      down: false,
      elapsedMs: elapsedMs,
      running: on,
    ));
  }

  void start() {
    if (running) return;
    _since = _nowMs();
    _note();
    notifyListeners();
  }

  void pause() {
    if (!running) return;
    _acc = elapsedMs;
    _since = 0;
    _note();
    notifyListeners();
  }

  /// 結束：停下來並歸零。
  void stop() {
    _acc = 0;
    _since = 0;
    unawaited(nativeTools.liveClear(2));
    notifyListeners();
  }
}
