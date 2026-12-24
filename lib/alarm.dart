// 鬧鐘的資料和邏輯：幾點響、星期幾、用什麼聲音。
// 排程在手機原生那邊（tools/android_native/AlarmReceiver.java.tmpl），這裡只負責清單和「響了以後放音樂」。

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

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

  /// 給原生用的內建音樂名稱（沒有就是空字串）。
  String get tune => source.startsWith('tune:') ? source.substring(5) : '';

  bool get isMusic =>
      source == 'all' ||
      source == 'fav' ||
      source == 'recent' ||
      source == 'most' ||
      source.startsWith('pl:') ||
      source.startsWith('song:');

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'hour': hour,
        'minute': minute,
        'days': days,
        'on': on,
        'source': source,
        'gradual': gradual,
      };

  Map<String, Object?> toNative() => <String, Object?>{
        'id': id,
        'hour': hour,
        'minute': minute,
        'days': days,
        'on': on,
        // 放自己的音樂時，通知本身不出聲（音樂由 App 播）；App 沒接手時，原生會在幾十秒後補響手機鬧鈴。
        'tune': isMusic ? 'silent' : tune,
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
    );
  }
}

class AlarmController extends ChangeNotifier with WidgetsBindingObserver {
  final List<AlarmItem> items = <AlarmItem>[];

  /// 'exact'、'inexact'、'unsupported'、'error'：上一次排程的結果。
  String lastSync = 'exact';

  bool _ringing = false;
  Timer? _poll;
  Timer? _ramp;

  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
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

  /// 開始留意「鬧鐘響了」：App 回到前景時看一次，之後每 15 秒看一次。
  void startWatching() {
    WidgetsBinding.instance.addObserver(this);
    _poll ??= Timer.periodic(
      const Duration(seconds: 15),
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

  Future<void> _sync() async {
    if (items.any((AlarmItem e) => e.on)) {
      try {
        await Permission.notification.request();
      } catch (_) {
        // 問不到權限就算了，鬧鐘還是會排程。
      }
    }
    lastSync = await nativeTools.alarmSync(
      items.map((AlarmItem e) => e.toNative()).toList(),
      trNow('alarm_notif_title'),
      trNow('alarm_notif_text'),
    );
    notifyListeners();
  }

  // ---------------------------------------------------------------
  // 響了
  // ---------------------------------------------------------------

  Future<void> checkFired() async {
    if (_ringing) return;
    final int id = await nativeTools.alarmFired();
    if (id < 0) return;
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
    if (hit.days == 0 && hit.on) {
      hit.on = false; // 只響一次的鬧鐘，響過就關掉
      unawaited(save());
    }
    unawaited(
      nav
          .push<void>(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (BuildContext c) => AlarmRingPage(alarm: hit!),
            ),
          )
          .whenComplete(() => _ringing = false),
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

  /// 開始放音樂。成功回傳 true；找不到歌就回傳 false（通知的鈴聲會繼續響，不會沒聲音）。
  Future<bool> startMusic(AlarmItem a) async {
    if (!a.isMusic) return false;
    final bool ok = await _startMusic(a);
    if (!ok) await nativeTools.alarmRingNow(); // 找不到歌：馬上改響手機鬧鈴，不會沒聲音
    return ok;
  }

  Future<bool> _startMusic(AlarmItem a) async {
    for (int i = 0; i < 16 && app.songs.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final List<SongModel> list = songsFor(a);
    if (list.isEmpty) return false;
    try {
      await app.player.setVolume(a.gradual ? 0.05 : 1.0);
      final int start = list.length > 1 ? math.Random().nextInt(list.length) : 0;
      final bool ok = await app.playQueue(list, start, shuffle: list.length > 1);
      if (!ok) {
        await app.player.setVolume(1.0);
        return false;
      }
      await nativeTools.alarmClear(); // 音樂接手了，通知的鈴聲就可以停
      if (a.gradual) {
        int step = 0;
        _ramp?.cancel();
        _ramp = Timer.periodic(const Duration(seconds: 1), (Timer t) {
          step += 1;
          final double v = math.min(1.0, 0.05 + step / 30.0);
          unawaited(app.player.setVolume(v));
          if (v >= 1.0) t.cancel();
        });
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopRinging(AlarmItem a, {bool snooze = false}) async {
    _ramp?.cancel();
    _ramp = null;
    if (a.isMusic) {
      try {
        await app.player.pause();
      } catch (_) {
        // 暫停失敗就算了。
      }
    }
    try {
      await app.player.setVolume(1.0);
    } catch (_) {
      // 還原音量失敗就算了。
    }
    if (snooze) {
      await nativeTools.alarmSnooze(a.id, 10);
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
    return context.tr('alarm_sys');
  }
}

final AlarmController alarms = AlarmController();
