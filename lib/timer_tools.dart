// 鬧鐘頁裡的「倒數」和「碼錶」。
// 倒數：時間到了由手機原生的鬧鐘響（手機鎖住、App 關掉也會響），這裡只記「幾點結束」並算還剩多少。
// 碼錶：只在 App 裡計時，用「現在幾點」相減，所以手機休眠、App 放在背景都不會不準。
// 畫面上的數字由畫面自己的 Ticker 更新（App 在背景時不會白白耗電），這裡不放計時器。

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'activity.dart' show ActEvent, ActKind, ActivityLog;
import 'alarm.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'watch_log.dart';

/// 倒數可以選的秒數（按鈕上 60 秒以上用「分」顯示）。
const List<int> kCountdownPresets = <int>[1, 5, 10, 30, 60, 300, 600, 3600];

/// 倒數跑到一半可以「加時間」的選項（秒）：活動頁的倒數卡片上一排按鈕，點一下就加上去。
/// 包含倒數頁原本的選項（1、5、10、30 秒，1、5、10 分，1 小時），再加 15、30 分。
const List<int> kCountdownAddOptions = <int>[1, 5, 10, 30, 60, 300, 600, 900, 1800, 3600];

/// 倒數最長 24 小時（原生排鬧鐘的上限）；加時間加到超過就不給加。
const int kCountdownMaxSec = 24 * 3600;

/// 倒數最短 1 秒。手機系統不讓鬧鐘在不到約 5 秒內響，所以 1～4 秒的倒數由原生那邊的 App 自己在剛好的時間叫鈴聲，
/// 系統鬧鐘留著當備用（App 關掉或在背景時，備用的會在約 5 秒時響）。畫面上的時間就是設的秒數。
const int kCountdownMinSec = 1;

final CountdownController countdownCtl = CountdownController();
final StopwatchController stopwatchCtl = StopwatchController();

int _nowMs() => DateTime.now().millisecondsSinceEpoch;

class CountdownController extends ChangeNotifier {
  int totalSec = 0;
  int _endMs = 0;

  /// 加時間時，上一次還在排程的話，後面點的秒數先記在這裡，等上一次排好再一起加（連點不會漏）。
  int _pendingAdd = 0;
  bool _adding = false;

  /// 這一次倒數是幾點開始的、一開始設幾秒（加時間不會改這兩個）。App 重開後不知道就是 0。
  int _startedMs = 0;
  int _firstSec = 0;

  /// 剛結束的那次倒數的明細（開始、結束，格式見 watch_log.dart），給「倒數結束」通知用。用過就清掉。
  List<String> lastRunSteps = const <String>[];

  void snapshotRun() {
    final int endAt = _endMs;
    final int tot = totalSec;
    if (endAt <= 0 || tot <= 0) return;
    final int start = _startedMs > 0 ? _startedMs : endAt - tot * 1000;
    final int first = _firstSec > 0 ? _firstSec : tot;
    lastRunSteps = <String>[WatchStep(start, 's', first * 1000).code, WatchStep(endAt, 'x', tot * 1000).code];
  }

  /// 倒數時間到時要做的事（讓 App 趕快去看鬧鐘有沒有響）。由鬧鐘控制器接上。
  void Function()? onEnd;

  /// 倒數時間到時馬上留的那則通知（響鈴那邊會補明細，不再多留一則）。
  ActEvent? endEvent;

  bool get running => _endMs > 0;

  /// 倒數幾點響（毫秒時間戳；沒在倒數是 0）。
  int get endMs => _endMs;

  int get remainingMs {
    final int r = _endMs - _nowMs();
    return r < 0 ? 0 : r;
  }

  /// 開始倒數。成功回傳 true；原生排不出鬧鐘就回傳 false（畫面不要假裝在倒數）。
  /// 已經有一個倒數在跑的話，會換成新的（原生那邊也只留一個）。
  /// [total]：畫面上「一共設了幾秒」（加時間時是原本加上新加的；不給就是 [seconds]）。
  Future<bool> start(
    int seconds,
    String title,
    String text, {
    String source = '',
    int total = 0,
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
    final int newTotal = total > 0 ? total : (seconds < kCountdownMinSec ? kCountdownMinSec : seconds);
    if (total <= 0) {
      _startedMs = _nowMs();
      _firstSec = newTotal;
    }
    totalSec = newTotal;
    _endMs = end;
    _note();
    notifyListeners();
    return true;
  }

  /// 倒數跑到一半加時間：把結束時間往後延 [seconds] 秒（原生那邊用同一個聲音重新排一次）。
  /// 連點時，上一次還沒排好的話，這次的秒數會接著一起加。成功（或已經排進去）回傳 true；
  /// 沒在倒數回傳 false；加完會超過 24 小時，或原生排不出來，也回傳 false，原本的倒數不變。
  Future<bool> addTime(
    int seconds,
    String title,
    String text, {
    String source = '',
  }) async {
    if (!running || seconds <= 0) return false;
    _pendingAdd += seconds;
    if (_adding) return true;
    _adding = true;
    bool ok = true;
    try {
      while (_pendingAdd > 0 && running) {
        final int add = _pendingAdd;
        _pendingAdd = 0;
        // 畫面上的剩餘時間是「無條件進位到秒」，所以新的剩餘也進位：畫面上剛好多出 add 秒。
        final int left = (remainingMs + add * 1000 + 999) ~/ 1000;
        if (left > kCountdownMaxSec) {
          ok = false;
          break;
        }
        ok = await start(left, title, text, source: source, total: totalSec + add);
        if (!ok) break;
      }
    } finally {
      _pendingAdd = 0;
      _adding = false;
    }
    return ok;
  }

  /// 通知欄的倒數小卡。
  void _note() {
    unawaited(nativeTools.liveNote(1, trNow('alm_tab_countdown'),
        trNow('live_rings_at', <String, String>{'time': clockText(_endMs)}), endMs: _endMs));
  }

  Future<void> cancel() async {
    if (_endMs > _nowMs()) {
      final int now = _nowMs();
      final int first = _firstSec > 0 ? _firstSec : totalSec;
      final int start = _startedMs > 0 ? _startedMs : _endMs - totalSec * 1000;
      ActivityLog.instance.add(
        ActKind.job,
        trNow('act_cd_cancelled'),
        go: 'alarm',
        steps: <String>[WatchStep(start, 's', first * 1000).code, WatchStep(now, 'x', (totalSec * 1000) - remainingMs).code],
        names: <String>[trNow('act_by_you_cancel')],
      );
    }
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
      snapshotRun();
      _endMs = 0;
      totalSec = 0;
    }
    notifyListeners();
  }

  /// 畫面每個畫格都會問一次：時間到了就結束倒數（只做一次），並通知 App 去看鬧鐘。
  void checkEnd() {
    if (_endMs > 0 && remainingMs <= 0) {
      unawaited(nativeTools.liveClear(1));
      snapshotRun();
      _endMs = 0;
      totalSec = 0;
      // 時間一到就先在通知留一則（不用等響鈴提示處理完）；響鈴那邊之後只補明細，不會多一則。
      ActivityLog.instance.add(ActKind.rang, trNow('act_rang_timer'), steps: List<String>.of(lastRunSteps));
      endEvent = ActivityLog.instance.events.isEmpty ? null : ActivityLog.instance.events.first;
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

  /// 這一次從「開始」到現在按過的每一步（格式見 watch_log.dart）。按「停止」時存成一則通知。
  final List<String> _steps = <String>[];

  bool get running => _since > 0;

  /// 暫停中（開始過，但現在沒在跑）。
  bool get paused => _since == 0 && (_acc > 0 || _steps.isNotEmpty);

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

  /// 開始（暫停之後再按就是「繼續」，會接著算）。
  void start() {
    if (running) return;
    final int now = _nowMs();
    _steps.add(WatchStep(now, _steps.isEmpty ? 's' : 'c', _acc).code);
    _since = now;
    _note();
    notifyListeners();
  }

  void pause() {
    if (!running) return;
    final int now = _nowMs();
    _acc = _acc + (now - _since);
    _since = 0;
    _steps.add(WatchStep(now, 'p', _acc).code);
    _note();
    notifyListeners();
  }

  /// 結束：停下來並歸零。開始過的話，留一則通知（在通知頁的「最近」），點開看每一步的時間。
  void stop() {
    if (_steps.isNotEmpty) {
      final int now = _nowMs();
      final int total = _acc + (_since > 0 ? now - _since : 0);
      _steps.add(WatchStep(now, 'x', total).code);
      ActivityLog.instance.add(
        ActKind.watch,
        trNow('act_watch_done', <String, String>{'t': watchText(total)}),
        steps: List<String>.of(_steps),
      );
    }
    _steps.clear();
    _acc = 0;
    _since = 0;
    unawaited(nativeTools.liveClear(2));
    notifyListeners();
  }
}
