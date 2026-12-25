// 這個檔案管「等化器和重低音」的狀態：開關、哪個預設、每一段調多少、重低音多強。
// 設定會存在手機裡；真正改變聲音的是原生那一半（native_tools.dart → ToolsChannel）。
//
// 會不會成功，要看這支手機和播放器：如果拿不到正在播放的聲音（audio session），
// 或這支手機沒有等化器，available 會是 false，reason 是原因代碼，畫面會把它顯示出來。

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'eq_logic.dart';
import 'native_tools.dart';

/// 整個 App 共用同一份等化器。
final EqController eq = EqController();

class EqController extends ChangeNotifier {
  AudioPlayer? _player;
  StreamSubscription<int?>? _sessionSub;
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _pushTimer;
  DateTime _lastTry = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  bool _again = false;

  // ---- 使用者的設定（存在手機裡）----

  /// 總開關。關掉的時候等化器和重低音都不作用。
  bool enabled = false;

  /// 目前的預設：kEqPresets 裡的一個，或 'custom'（自己拉的）。
  String preset = 'flat';

  /// 每一段的增益（dB）。段數要等手機回報之後才知道，之前是空的。
  List<double> gains = <double>[];

  /// 重低音強度，0～1。
  double bass = 0;

  // ---- 手機的狀況 ----

  /// 等化器已經接上正在播放的聲音。
  bool available = false;

  /// 不能用的原因代碼；能用的時候是空字串。
  String reason = 'no_session';

  /// 每一段的中心頻率（Hz）。
  List<int> freqsHz = <int>[];

  double minDb = -12;
  double maxDb = 12;
  bool bassSupported = false;

  /// 這一輪是怎麼找到 audio session 的（dart 或 native），給除錯看。
  String via = '';

  /// 要接上播放器、並載入存好的設定。重複呼叫沒有影響。
  Future<void> attach(AudioPlayer player) async {
    if (_player != null || !kNativeEnabled) return;
    _player = player;
    await _load();
    _sessionSub = player.androidAudioSessionIdStream.listen((int? id) {
      // 等化器沒開的時候不去碰播放器的音訊：剛開始播放的那一瞬間，播放器最脆弱。
      // （打開等化器頁面、或把它開起來的時候，才會接上去。）
      if (enabled && id != null && id > 0) unawaited(refresh(force: true));
    });
    _stateSub = player.playerStateStream.listen((PlayerState s) {
      if (s.processingState == ProcessingState.ready && enabled) {
        unawaited(refresh());
      }
    });
    if (enabled) unawaited(refresh(force: true));
  }

  Future<void> _load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      enabled = p.getBool('eq_on') ?? false;
      final String? pr = p.getString('eq_preset');
      if (pr != null && (pr == 'custom' || kEqPresets.contains(pr))) preset = pr;
      final String? g = p.getString('eq_gains');
      if (g != null && g.isNotEmpty) {
        gains = <double>[
          for (final String e in g.split(','))
            if (double.tryParse(e) != null) double.parse(e),
        ];
      }
      bass = (p.getDouble('eq_bass') ?? 0).clamp(0.0, 1.0).toDouble();
    } catch (_) {
      // 讀不到就用預設值。
    }
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('eq_on', enabled);
      await p.setString('eq_preset', preset);
      await p.setString(
        'eq_gains',
        gains.map((double e) => e.toStringAsFixed(1)).join(','),
      );
      await p.setDouble('eq_bass', bass);
    } catch (_) {
      // 存不到就算了。
    }
  }

  // ---------------------------------------------------------------------
  // 跟手機對話
  // ---------------------------------------------------------------------

  int get _sessionId => _player?.androidAudioSessionId ?? 0;

  /// 重新把等化器接上播放中的聲音，並把設定套上去。
  /// 沒有 [force] 的時候，兩次之間至少隔 2.5 秒（避免一直問）。
  Future<void> refresh({bool force = false}) async {
    if (!kNativeEnabled) return;
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastTry).inMilliseconds < 2500) return;
    _lastTry = now;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      final NativeEq r = await nativeTools.eqBind(_sessionId);
      _take(r);
      if (r.ok) {
        await _pushNow();
      }
    } finally {
      _busy = false;
    }
    if (_again) {
      _again = false;
      unawaited(refresh(force: true));
    }
  }

  void _take(NativeEq r) {
    via = r.via;
    available = r.ok;
    reason = r.ok ? '' : r.reason;
    if (r.ok) {
      freqsHz = r.freqsHz;
      minDb = r.minMb / 100.0;
      maxDb = r.maxMb / 100.0;
      bassSupported = r.bassSupported;
      _fit();
    }
    notifyListeners();
  }

  /// 讓 gains 的段數跟手機一致；不是自己拉的預設就重新算。
  void _fit() {
    final int n = freqsHz.length;
    if (n == 0) return;
    if (preset != 'custom') {
      gains = presetGains(preset, freqsHz, minDb, maxDb);
    } else {
      gains = <double>[
        for (final double g in resampleGains(gains, n)) clampDb(g, minDb, maxDb),
      ];
    }
  }

  Future<void> _pushNow() async {
    if (!available) return;
    final NativeEq r = await nativeTools.eqApply(
      sessionId: _sessionId,
      enabled: enabled,
      levelsMb: <int>[for (final double g in gains) (g * 100).round()],
      bass: bassSupported ? (bass * 1000).round() : 0,
    );
    if (!r.ok) {
      available = false;
      reason = r.reason.isEmpty ? 'apply_failed' : r.reason;
      notifyListeners();
    }
  }

  /// 拉滑桿的時候不要每個像素都送一次，稍等一下再送。
  void _schedulePush() {
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(milliseconds: 120), () {
      unawaited(_pushNow());
    });
  }

  // ---------------------------------------------------------------------
  // 畫面會呼叫的動作
  // ---------------------------------------------------------------------

  void setEnabled(bool v) {
    if (enabled == v) return;
    enabled = v;
    notifyListeners();
    unawaited(_save());
    if (available) {
      _schedulePush();
    } else {
      unawaited(refresh(force: true));
    }
  }

  void setPreset(String p) {
    preset = p;
    if (freqsHz.isNotEmpty && p != 'custom') {
      gains = presetGains(p, freqsHz, minDb, maxDb);
    }
    notifyListeners();
    unawaited(_save());
    _schedulePush();
  }

  void setGain(int band, double db) {
    if (band < 0 || band >= gains.length) return;
    gains[band] = clampDb(db, minDb, maxDb);
    preset = 'custom';
    notifyListeners();
    unawaited(_save());
    _schedulePush();
  }

  void setBass(double v) {
    bass = v.clamp(0.0, 1.0).toDouble();
    notifyListeners();
    unawaited(_save());
    _schedulePush();
  }

  /// 回到沒有調整的狀態（預設＝Flat、重低音＝0；總開關不動）。
  void reset() {
    bass = 0;
    setPreset('flat');
  }

  /// 現在是不是「真的有在改聲音」（拿來決定圖示要不要亮起來）。
  bool get active => enabled && available;
}
