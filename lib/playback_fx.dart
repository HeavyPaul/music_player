// 這個檔案管「播放小工具」：睡眠定時、播放速度、歌曲之間的淡入淡出。
// 它只調整播放器的音量和速度，不碰播放佇列，所以不會影響換歌、排隊、片段這些功能。

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'bg_job.dart';
import 'entitlements.dart';
import 'fx_logic.dart';
import 'i18n.dart';
import 'native_tools.dart';

/// 整個 App 共用同一份播放小工具。
final PlaybackFx fx = PlaybackFx();

/// 常用的播放速度（畫面上的按鈕）。
const List<double> kSpeedPresets = <double>[
  0.1,
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
  4.0,
  5.0,
];

/// 睡眠定時可以選的分鐘數。
const List<int> kSleepChoices = <int>[5, 10, 15, 30, 45, 60, 90];

/// 歌曲之間淡入淡出可以選的秒數（0＝關閉）。
const List<int> kFadeChoices = <int>[0, 2, 3, 5, 8, 12];

/// 睡眠定時結束前的最後這段時間（毫秒），聲音會慢慢變小。
const int kSleepFadeMs = 10000;

class PlaybackFx extends ChangeNotifier {
  AudioPlayer? _player;
  bool Function()? _segmentActive;
  Timer? _timer;
  DateTime? _sleepEnd;
  DateTime? _sleepStart;
  bool _sleepPausing = false;

  /// 上一次設給播放器的音量。-1 代表「不確定，下次一定要重設」。
  double _lastVol = 1.0;

  /// 播放速度，1.0＝正常。
  double speed = 1.0;

  /// 歌曲之間淡入淡出的秒數，0＝關閉。
  int fadeSec = 0;

  /// 睡眠定時還剩幾秒，0＝沒有在計時。計時中每秒更新一次。
  final ValueNotifier<int> sleepLeftSec = ValueNotifier<int>(0);

  /// 睡眠定時開始和預定結束的時間（毫秒）；沒開著是 0。
  int get sleepStartMs => _sleepStart?.millisecondsSinceEpoch ?? 0;
  int get sleepEndMs => _sleepEnd?.millisecondsSinceEpoch ?? 0;

  /// 睡眠定時有沒有開著。
  bool get sleepActive => _sleepEnd != null;

  /// 有沒有任何一個功能開著（畫面上用來亮起圖示）。
  bool get anyActive =>
      sleepActive || fadeSec > 0 || (speed - 1.0).abs() > 0.001;

  bool get _needTimer => _sleepEnd != null || fadeSec > 0;

  /// 啟動時呼叫一次，把播放器接上來。segmentActive 回傳「現在是不是正在聽某一段」。
  void attach(AudioPlayer player, bool Function() segmentActive) {
    if (_player != null) return;
    _player = player;
    _segmentActive = segmentActive;
    vip.addListener(_onVipChanged);
    // 換歌、開始播放、載入新歌的那一瞬間，馬上重新算一次音量，才不會有一小段爆音。
    player.playingStream.listen((bool playing) {
      _tick();
    });
    player.currentIndexStream.listen((int? index) {
      _tick();
    });
    player.processingStateStream.listen((ProcessingState state) {
      _tick();
    });
    unawaited(_load());
  }

  /// 進階功能的限制變嚴格時（例如測試開關被打開），速度超過上限就拉回上限。
  void _onVipChanged() {
    if (speed > vip.maxSpeed + 0.0001) {
      unawaited(setSpeed(vip.maxSpeed));
    } else if (speed < vip.minSpeed - 0.0001) {
      unawaited(setSpeed(vip.minSpeed));
    }
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final int? sec = prefs.getInt('xfade');
      if (sec != null && sec >= 0 && sec <= 12) {
        fadeSec = sec;
      }
    } catch (_) {
      // 讀不到就維持關閉。
    }
    _syncTimer();
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // 播放速度
  // ---------------------------------------------------------------------

  /// 設定播放速度。超過現在能用的上限就停在上限。
  Future<void> setSpeed(double value) async {
    if (value.isNaN) return;
    double v = value;
    if (v < vip.minSpeed) v = vip.minSpeed;
    final double top = vip.maxSpeed;
    if (v > top) v = top;
    // 四捨五入到 0.05：畫面上好看，也避免小數誤差。
    v = (v * 20).round() / 20;
    if (v == speed) return;
    speed = v;
    notifyListeners();
    final AudioPlayer? p = _player;
    if (p == null) return;
    try {
      // 有些手機從正常速度直接跳到 4～5 倍不會生效（先到 3 倍再往上就可以），所以先墊一步 3 倍。
      if (v > 3.0 && p.speed < 3.0) {
        await p.setSpeed(3.0);
      }
      await p.setSpeed(v);
      if ((p.speed - v).abs() > 0.01) {
        // 手機的播放器沒有照設定的速度放：顯示它實際的速度，並告訴使用者。
        speed = p.speed;
        notifyListeners();
        plainToast(trNow('fx_speed_unsupported'));
      }
    } catch (_) {
      // 設定失敗就改回播放器實際的速度，並告訴使用者。
      speed = p.speed;
      notifyListeners();
      plainToast(trNow('fx_speed_unsupported'));
    }
  }

  // ---------------------------------------------------------------------
  // 睡眠定時
  // ---------------------------------------------------------------------

  /// 開始倒數 minutes 分鐘，時間到會慢慢變小聲然後暫停。
  void startSleep(int minutes) {
    if (minutes <= 0) {
      cancelSleep();
      return;
    }
    _sleepStart = DateTime.now();
    _sleepEnd = _sleepStart!.add(Duration(minutes: minutes));
    sleepLeftSec.value = minutes * 60;
    final int endMs = _sleepEnd!.millisecondsSinceEpoch;
    unawaited(nativeTools.liveNote(0, trNow('fx_sleep'), trNow('live_pause_at', <String, String>{'time': clockText(endMs)}), endMs: endMs));
    _syncTimer();
    notifyListeners();
  }

  /// 睡眠定時結束：在通知留一則（開始、結束時間，和這段時間聽了哪些歌）。
  void _logSleep() {
    final DateTime? st = _sleepStart;
    if (st == null) return;
    final int a = st.millisecondsSinceEpoch;
    final int b = DateTime.now().millisecondsSinceEpoch;
    final List<String> titles = sleepSongs(a, b);
    ActivityLog.instance.add(
      ActKind.sleep,
      trNow('act_sleep_done', <String, String>{'n': '${titles.length}'}),
      names: titles,
      steps: <String>['$a', '$b'],
    );
    _sleepStart = null;
  }

  void cancelSleep() {
    if (_sleepEnd == null) return;
    _sleepEnd = null;
    _sleepStart = null;
    sleepLeftSec.value = 0;
    unawaited(nativeTools.liveClear(0));
    _syncTimer();
    notifyListeners();
  }

  Future<void> _finishSleep() async {
    final AudioPlayer? p = _player;
    _logSleep();
    _sleepEnd = null;
    sleepLeftSec.value = 0;
    unawaited(nativeTools.liveClear(0));
    // 暫停完成之前，不要讓別的地方去改音量（不然會有一瞬間突然變大聲）。
    _sleepPausing = true;
    notifyListeners();
    if (p != null) {
      try {
        await p.setVolume(0.0);
        _lastVol = 0.0;
        await p.pause();
      } catch (_) {
        // 暫停失敗就算了。
      }
    }
    _sleepPausing = false;
    // 把音量還原，下次按播放才是正常大小。
    _lastVol = -1.0;
    _syncTimer();
  }

  // ---------------------------------------------------------------------
  // 歌曲之間的淡入淡出
  // ---------------------------------------------------------------------

  Future<void> setFade(int sec) async {
    int v = sec;
    if (v < 0) v = 0;
    if (v > 12) v = 12;
    if (v == fadeSec) return;
    fadeSec = v;
    _syncTimer();
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt('xfade', v);
    } catch (_) {
      // 存不到就算了。
    }
  }

  // ---------------------------------------------------------------------
  // 音量控制（睡眠定時和淡入淡出共用）
  // ---------------------------------------------------------------------

  /// 需要的時候才啟動計時器；什麼都沒開就關掉並把音量還原。
  void _syncTimer() {
    if (_needTimer) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 100), (Timer t) {
        _tick();
      });
      _tick();
    } else {
      _timer?.cancel();
      _timer = null;
      if (!_sleepPausing) {
        _setVol(1.0);
      }
    }
  }

  void _tick() {
    final AudioPlayer? p = _player;
    if (p == null || _sleepPausing || !_needTimer) return;
    double v = 1.0;
    final DateTime? end = _sleepEnd;
    if (end != null) {
      final int leftMs = end.difference(DateTime.now()).inMilliseconds;
      if (leftMs <= 0) {
        unawaited(_finishSleep());
        return;
      }
      final int leftSec = (leftMs + 999) ~/ 1000;
      if (sleepLeftSec.value != leftSec) {
        sleepLeftSec.value = leftSec;
      }
      v = sleepVolume(leftMs, kSleepFadeMs);
    }
    v *= _songVolume(p);
    _setVol(v);
  }

  /// 歌曲淡入淡出現在該有的音量倍率。
  double _songVolume(AudioPlayer p) {
    if (fadeSec <= 0) return 1.0;
    final bool Function()? seg = _segmentActive;
    if (seg != null && seg()) return 1.0;
    // 單曲重複時前後沒有別的歌，不淡入淡出。
    if (p.loopMode == LoopMode.one) return 1.0;
    // 新的歌還在載入：先靜音，載好之後再從小聲開始。
    if (p.processingState == ProcessingState.loading) return 0.0;
    final Duration? total = p.duration;
    if (total == null) return 1.0;
    return songFadeVolume(
      posMs: p.position.inMilliseconds,
      totalMs: total.inMilliseconds,
      fadeMs: (fadeSec * 1000 * p.speed).round(),
      hasNext: p.hasNext,
    );
  }

  void _setVol(double v) {
    final AudioPlayer? p = _player;
    if (p == null || v.isNaN) return;
    double x = v;
    if (x < 0.0) x = 0.0;
    if (x > 1.0) x = 1.0;
    if (x == _lastVol) return;
    // 變化很小就不用麻煩播放器（但 0 和 1 一定要設到）。
    if ((x - _lastVol).abs() < 0.01 && x > 0.0 && x < 1.0) return;
    _lastVol = x;
    unawaited(_applyVol(p, x));
  }

  Future<void> _applyVol(AudioPlayer p, double v) async {
    try {
      await p.setVolume(v);
    } catch (_) {
      // 設定失敗就算了，下一次會再試。
      _lastVol = -1.0;
    }
  }
}

/// 這段時間（毫秒）聽過的歌名（不重複，照聽的先後）。
List<String> sleepSongs(int fromMs, int toMs) {
  final List<PlayRecord> list = ActivityLog.instance.plays
      .where((PlayRecord p) => p.at >= fromMs - 1000 && p.at <= toMs)
      .toList()
    ..sort((PlayRecord x, PlayRecord y) => x.at.compareTo(y.at));
  final List<String> out = <String>[];
  for (final PlayRecord p in list) {
    if (!out.contains(p.title)) out.add(p.title);
  }
  return out;
}
