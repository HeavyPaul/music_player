// 鬧鐘的資料和邏輯：幾點響、星期幾、用什麼聲音。
// 排程在手機原生那邊（tools/android_native/AlarmReceiver.java.tmpl），這裡只負責清單和「響了以後放音樂」。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alarm_ui.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';

/// 內建的早晨音樂（自己合成的原創音樂，檔案在 tools/alarm_tunes）。
const List<String> kAlarmTunes = <String>[
  'soundlight_sunrise',
  'soundlight_meadow',
  'soundlight_bright',
];

/// 鬧鐘響的畫面可以選的背景。
const List<String> kAlarmBgs = <String>['sunrise', 'sky', 'meadow', 'night'];

/// 整個 App 共用，讓鬧鐘響的時候可以打開鬧鐘畫面。
final GlobalKey<NavigatorState> rootNavKey = GlobalKey<NavigatorState>();

class AlarmItem {
  AlarmItem({
    required this.id,
    required this.hour,
    required this.minute,
    this.days = 0,
    this.on = true,
    this.source = 'tune:soundlight_sunrise',
    this.gradual = true,
    this.bg = 'sunrise',
  });

  final int id;
  int hour;
  int minute;

  /// 重複的星期：bit0 = 星期一 … bit6 = 星期日；0 代表只響一次。
  int days;
  bool on;

  /// 聲音來源：'sys'（手機鬧鈴）、'tune:名稱'、'all'、'fav'、'recent'、'most'、'pl:歌單編號'、'song:歌曲編號'。
  String source;

  /// 音樂從小聲慢慢變大聲。
  bool gradual;

  /// 鬧鐘響的時候的背景：'sunrise'、'sky'、'meadow'、'night'。
  String bg;

  /// 給原生用的內建音樂名稱（沒有就是空字串）。
  String get tune => source.startsWith('tune:') ? source.substring(5) : '';

  bool get isMusic =>
      source == 'all' ||
      source == 'fav' ||
      source == 'recent' ||
      source == 'most' ||
      source.startsWith('pl:') ||
      source.startsWith('song:');

  /// 用一個存好的片段當鬧鐘聲。
  bool get isClip => source.startsWith('clip:');

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'hour': hour,
        'minute': minute,
        'days': days,
        'on': on,
        'source': source,
        'gradual': gradual,
        'bg': bg,
      };

  Map<String, Object?> toNative() => <String, Object?>{
        'id': id,
        'hour': hour,
        'minute': minute,
        'days': days,
        'on': on,
        'tune': tune,
        'gradual': gradual,
      };

  static AlarmItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? h = raw['hour'];
    final Object? m = raw['minute'];
    if (id is! num || h is! num || m is! num) return null;
    final int hh = h.toInt();
    final int mm = m.toInt();
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return null;
    final Object? d = raw['days'];
    final Object? src = raw['source'];
    return AlarmItem(
      id: id.toInt(),
      hour: hh,
      minute: mm,
      days: d is num ? d.toInt() & 127 : 0,
      on: raw['on'] != false,
      source: src is String && src.isNotEmpty ? src : 'sys',
      gradual: raw['gradual'] != false,
      bg: raw['bg'] is String &&
              (kAlarmBgs.contains(raw['bg']) || (raw['bg'] as String).startsWith('photo:'))
          ? raw['bg'] as String
          : 'sunrise',
    );
  }
}

class AlarmController extends ChangeNotifier with WidgetsBindingObserver {
  final List<AlarmItem> items = <AlarmItem>[];

  /// 'exact'、'inexact'、'unsupported'、'error'：上一次排程的結果。
  String lastSync = 'exact';

  bool _ringing = false;

  /// 按了貪睡、正在等再響的鬧鐘編號。
  final Set<int> _snoozed = <int>{};

  /// 在通知列顯示「下一個鬧鐘還有多久」。
  bool countdown = true;

  /// 貪睡幾分鐘（預設 10）。
  int snoozeMin = 10;
  String _lastSig = '';
  Timer? _resync;
  Timer? _poll;

  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      countdown = p.getBool('alarm_countdown') ?? true;
      snoozeMin = (p.getInt('alarm_snooze_min') ?? 10).clamp(1, 60);
      final String? raw = p.getString('alarms');
      if (raw != null && raw.isNotEmpty) {
        final Object? decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final Object? e in decoded) {
            final AlarmItem? a = AlarmItem.fromJson(e);
            if (a != null) items.add(a);
          }
        }
      }
    } catch (_) {
      // 讀不到就當作沒有鬧鐘。
    }
  }

  /// 開始留意「鬧鐘響了」：App 回到前景時看一次，之後每 5 秒看一次。
  void startWatching() {
    WidgetsBinding.instance.addObserver(this);
    app.addListener(_onApp);
    _poll ??= Timer.periodic(
      const Duration(seconds: 5),
      (Timer t) => unawaited(checkFired()),
    );
    unawaited(checkFired());
    unawaited(_sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(checkFired());
    }
  }

  Future<void> setSnoozeMin(int v) async {
    snoozeMin = v;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('alarm_snooze_min', v);
    } catch (_) {
      // 存不到就算了。
    }
    await _sync();
  }

  Future<void> setCountdown(bool v) async {
    countdown = v;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('alarm_countdown', v);
    } catch (_) {
      // 存不到就算了。
    }
    await _sync();
  }

  int newId() {
    int id = 1;
    final Set<int> used = items.map((AlarmItem e) => e.id).toSet();
    while (used.contains(id)) {
      id += 1;
    }
    return id;
  }

  Future<void> save() async {
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'alarms',
        jsonEncode(items.map((AlarmItem e) => e.toJson()).toList()),
      );
    } catch (_) {
      // 存不到就算了。
    }
    await _sync();
  }

  /// 給原生的資料：放自己音樂的鬧鐘，連歌曲編號一起交給它（響的時候原生自己播，不用打開 App）。
  /// 片段編號 → 轉好的音檔名稱（給原生）。
  final Map<String, String> _clipFiles = <String, String>{};

  Future<void> _prepClips() async {
    for (final AlarmItem a in items) {
      if (!a.isClip) continue;
      final String id = a.source.substring(5);
      SavedClip? c;
      for (final SavedClip e in app.clips) {
        if (e.id == id) c = e;
      }
      if (c == null) continue;
      final String? path = await app.prepareClip(c);
      if (path != null) {
        _clipFiles[id] = path.split('/').last;
      }
    }
  }

  Map<String, Object?> _nativeOf(AlarmItem a) {
    final Map<String, Object?> m = a.toNative();
    if (a.isClip) {
      final String? f = _clipFiles[a.source.substring(5)];
      m['songs'] = f == null ? <String>[] : <String>[f];
    } else if (a.isMusic) {
      final List<SongModel> list = songsFor(a);
      m['songs'] = list.take(500).map((SongModel e) => e.id).toList();
    } else {
      m['songs'] = <int>[];
    }
    return m;
  }

  /// 放自己音樂的鬧鐘用到的歌曲編號（給原生）。歌庫載入完、或最愛／歌單改變時要重新交給原生。
  String _signature() {
    final StringBuffer b = StringBuffer();
    for (final AlarmItem a in items) {
      if (a.on && a.isMusic) {
        b.write('${a.id}:');
        for (final SongModel e in songsFor(a).take(500)) {
          b.write('${e.id},');
        }
        b.write('|');
      }
    }
    return b.toString();
  }

  void _onApp() {
    if (!items.any((AlarmItem a) => a.on && a.isMusic)) return;
    if (_signature() == _lastSig) return;
    _resync?.cancel();
    _resync = Timer(const Duration(seconds: 3), () => unawaited(_sync()));
  }

  Future<void> _sync() async {
    _lastSig = _signature();
    if (items.any((AlarmItem e) => e.on)) {
      try {
        await Permission.notification.request();
      } catch (_) {
        // 問不到權限就算了，鬧鐘還是會排程。
      }
    }
    await _prepClips();
    lastSync = await nativeTools.alarmSync(
      items.map(_nativeOf).toList(),
      trNow('alarm_notif_title'),
      trNow('alarm_notif_text'),
      trNow('alarm_ring_stop'),
      trNow('alarm_ring_snooze', <String, String>{'n': '$snoozeMin'}),
      trNow('alarm_next_title'),
      countdown,
      snoozeMin,
    );
    notifyListeners();
  }

  // ---------------------------------------------------------------
  // 響了
  // ---------------------------------------------------------------

  Future<void> checkFired() async {
    if (_ringing) return;
    final int id = await nativeTools.alarmFired();
    if (id < 0) {
      if (await nativeTools.takeOpenAlarms()) {
        rootNavKey.currentState?.push<void>(
          MaterialPageRoute<void>(builder: (BuildContext c) => const AlarmPage()),
        );
      }
      return;
    }
    AlarmItem? hit;
    for (final AlarmItem a in items) {
      if (a.id == id) hit = a;
    }
    if (hit == null) {
      await nativeTools.alarmClear();
      return;
    }
    final NavigatorState? nav = rootNavKey.currentState;
    if (nav == null) return; // 畫面還沒好，下次再看
    _ringing = true;
    _snoozed.remove(hit.id);
    unawaited(
      nav
          .push<void>(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (BuildContext c) => AlarmRingPage(alarm: hit!),
            ),
          )
          .whenComplete(() {
            _ringing = false;
            // 只響一次的鬧鐘：真的停掉了才關；按了貪睡就先開著，等 10 分鐘後再響。
            if (hit!.days == 0 && hit.on && !_snoozed.contains(hit.id)) {
              hit.on = false;
              unawaited(save());
            }
            {
              final NavigatorState? n = rootNavKey.currentState;
              if (n != null) {
                n.popUntil((Route<dynamic> r) => r.isFirst);
                if (_snoozed.contains(hit.id)) {
                  // 貪睡：直接收起 App，讓螢幕自己熄掉（要繼續睡）。
                  unawaited(nativeTools.closeApp());
                } else {
                  // 停止：回到鬧鐘頁。
                  n.push<void>(
                    MaterialPageRoute<void>(builder: (BuildContext c) => const AlarmPage()),
                  );
                }
              }
            }
          }),
    );
  }

  List<SongModel> songsFor(AlarmItem a) {
    final String s = a.source;
    if (s == 'all') return List<SongModel>.of(app.songs);
    if (s == 'fav') return app.favouriteSongs;
    if (s == 'recent') return app.recentSongs;
    if (s == 'most') return app.mostPlayedSongs;
    if (s.startsWith('pl:')) {
      final String pid = s.substring(3);
      for (final UserPlaylist p in app.playlists) {
        if (p.id == pid) return app.songsOfPlaylist(p);
      }
      return <SongModel>[];
    }
    if (s.startsWith('song:')) {
      final int? sid = int.tryParse(s.substring(5));
      return app.songs.where((SongModel e) => e.id == sid).toList();
    }
    return <SongModel>[];
  }

  /// 停止（或貪睡）正在響的鬧鐘。音樂是原生那邊在播，這裡只要通知它。
  Future<void> stopRinging(AlarmItem a, {bool snooze = false}) async {
    if (snooze) {
      _snoozed.add(a.id);
      await nativeTools.alarmSnooze(a.id, snoozeMin);
    }
    await nativeTools.alarmClear();
  }

  /// 清單上要顯示的「星期」文字，例如「一 二 三」；沒有重複就是「一次」。
  String daysText(BuildContext context, AlarmItem a) {
    if (a.days == 0) return context.tr('alarm_once');
    if (a.days == 127) return context.tr('alarm_every_day');
    final List<String> names = MaterialLocalizations.of(context).narrowWeekdays;
    final List<String> out = <String>[];
    for (int bit = 0; bit < 7; bit++) {
      if (a.days & (1 << bit) != 0) out.add(names[(bit + 1) % 7]);
    }
    return out.join(' ');
  }

  /// 聲音來源的名字。
  String sourceLabel(BuildContext context, String source) {
    if (source == 'sys') return context.tr('alarm_sys');
    if (source.startsWith('tune:')) {
      final String n = source.substring(5);
      if (kAlarmTunes.contains(n)) return context.tr('tune_${n.substring(11)}');
      return context.tr('alarm_sys');
    }
    if (source == 'all') return context.tr('alarm_all');
    if (source == 'fav') return context.tr('pl_favourites');
    if (source == 'recent') return context.tr('pl_recent');
    if (source == 'most') return context.tr('pl_most_played');
    if (source.startsWith('pl:')) {
      final String pid = source.substring(3);
      for (final UserPlaylist p in app.playlists) {
        if (p.id == pid) return p.name;
      }
      return context.tr('alarm_sys');
    }
    if (source.startsWith('song:')) {
      final int? sid = int.tryParse(source.substring(5));
      for (final SongModel s in app.songs) {
        if (s.id == sid) return s.title;
      }
    }
    if (source.startsWith('clip:')) {
      final String cid = source.substring(5);
      for (final SavedClip c in app.clips) {
        if (c.id == cid) return c.name;
      }
    }
    return context.tr('alarm_sys');
  }
}

final AlarmController alarms = AlarmController();
