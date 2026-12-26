// 鬧鐘的資料和邏輯：幾點響、星期幾、用什麼聲音。
// 排程在手機原生那邊（tools/android_native/AlarmReceiver.java.tmpl），這裡只負責清單和「響了以後放音樂」。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'activity_page.dart' show openActivity;
import 'alarm_ui.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'ring_log.dart';
import 'storage_info.dart';
import 'timer_tools.dart';

/// 內建的早晨音樂（自己合成的原創音樂，檔案在 tools/alarm_tunes）。
const List<String> kAlarmTunes = <String>[
  'soundlight_sunrise',
  'soundlight_meadow',
  'soundlight_bright',
];

/// 鬧鐘響的畫面可以選的背景。
const List<String> kAlarmBgs = <String>['sunrise', 'sky', 'meadow', 'night'];

/// 「測試鬧鐘」用的編號（要和原生那邊的 TEST_ID 一樣）。它不在清單裡，響完也不會動到清單。
const int kTestAlarmId = 99000;

/// 「倒數」用的編號（要和原生那邊的 TIMER_ID 一樣）。它也不在清單裡，響完不會動到清單，也沒有貪睡。
const int kTimerAlarmId = 99001;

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
    this.date = 0,
    this.note = '',
    this.rem = false,
    this.name = '',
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

  /// 只在這一天響（年月日，例如 20261231）；0 代表沒有指定日期（一般鬧鐘，或每天／每週重複的提醒）。
  /// 鬧鐘和提醒都可以指定日期；有指定日期而且 [days] 是 0，就只響那一天。
  int date;

  /// 鬧鐘的名稱（可以不填）。
  String name;

  /// 提醒的文字（行事曆提醒用）；鬧鐘用來寫「為什麼設這個鬧鐘」（可以不填）。
  String note;

  /// 行事曆提醒（有文字、可以用自己錄的聲音）。鬧鐘頁只顯示不是提醒的。
  /// 提醒可以只響一次（有 [date]）、每天或每週幾（[days] 不是 0，沒有 [date]）。
  bool rem;

  bool get isReminder => rem;

  /// 指定了日期（只響那一天）的鬧鐘或提醒，那個時間還沒到嗎？沒有指定日期的一律 true。
  bool get stillAhead {
    if (date <= 0 || days != 0) return true;
    return DateTime(date ~/ 10000, (date ~/ 100) % 100, date % 100, hour, minute).isAfter(DateTime.now());
  }

  /// 用一段自己錄的聲音當提醒聲：source 是 'rec:錄音檔的完整路徑'。
  bool get isRec => source.startsWith('rec:');

  /// 錄音檔的名字（給原生找檔案用）。
  String get recName {
    final String p = isRec ? source.substring(4) : '';
    return p.substring(p.lastIndexOf('/') + 1);
  }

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
        'date': date,
        'note': note,
        'rem': rem,
        if (name.isNotEmpty) 'name': name,
      };

  Map<String, Object?> toNative() => <String, Object?>{
        'id': id,
        'hour': hour,
        'minute': minute,
        'days': days,
        'on': on,
        'tune': tune,
        'gradual': gradual,
        'date': date,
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
    final int day = raw['date'] is num && (raw['date'] as num).toInt() >= 20000101 && (raw['date'] as num).toInt() <= 99991231
        ? (raw['date'] as num).toInt()
        : 0;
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
      date: day,
      note: raw['note'] is String ? (raw['note'] as String).trim() : '',
      rem: raw['rem'] is bool ? raw['rem'] as bool : day > 0, // 舊版存的提醒沒有這一欄：有日期的就是提醒
      name: raw['name'] is String ? (raw['name'] as String).trim() : '',
    );
  }
}

class AlarmController extends ChangeNotifier with WidgetsBindingObserver {
  final List<AlarmItem> items = <AlarmItem>[];

  /// 'exact'、'inexact'、'unsupported'、'error'：上一次排程的結果。
  String lastSync = 'exact';

  bool _ringing = false;

  /// 最近一次「測試鬧鐘」用的聲音（響的時候畫面要用）。
  AlarmItem? _testItem;

  /// 按了貪睡、正在等再響的鬧鐘編號。
  final Set<int> _snoozed = <int>{};

  /// 首頁在畫面上的時候，會把這個接到「切到鬧鐘那一頁」（下面的五個標籤還在）。
  void Function()? showInShell;

  /// 下一個會響的鬧鐘（只算鬧鐘，不算提醒）；沒有就回 null。
  DateTime? nextAlarmAt() {
    final DateTime now = DateTime.now();
    DateTime? best;
    for (final AlarmItem a in items) {
      if (!a.on || a.isReminder) continue;
      DateTime? t;
      if (a.days == 0) {
        if (a.date > 0) {
          t = DateTime(a.date ~/ 10000, (a.date ~/ 100) % 100, a.date % 100, a.hour, a.minute);
        } else {
          t = DateTime(now.year, now.month, now.day, a.hour, a.minute);
          if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
        }
      } else {
        for (int i = 0; i < 8 && t == null; i++) {
          final DateTime d = DateTime(now.year, now.month, now.day + i, a.hour, a.minute);
          if (d.isAfter(now) && (a.days & (1 << (d.weekday - 1))) != 0) t = d;
        }
      }
      if (t == null || !t.isAfter(now)) continue;
      if (best == null || t.isBefore(best)) best = t;
    }
    return best;
  }

  /// 打開鬧鐘頁：首頁在的話就切過去；不在就自己開一整頁。
  void openAlarmPage() {
    final void Function()? go = showInShell;
    if (go != null) {
      // 先把蓋在首頁上面的頁面（設定、播放頁…）關掉，再切到鬧鐘那一頁。
      rootNavKey.currentState?.popUntil((Route<dynamic> r) => r.isFirst);
      go();
      return;
    }
    rootNavKey.currentState?.push<void>(
      MaterialPageRoute<void>(builder: (BuildContext c) => const AlarmPage()),
    );
  }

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
    // 倒數時間到：原生鬧鐘在響，這裡趕快去看（不用等 5 秒一次的輪詢）
    countdownCtl.onEnd = () {
      Timer(const Duration(milliseconds: 1500), () => unawaited(checkFired()));
    };
    unawaited(countdownCtl.refresh());
    _poll ??= Timer.periodic(
      const Duration(seconds: 5),
      (Timer t) => unawaited(checkFired()),
    );
    // 先看有沒有「只響一次」的鬧鐘已經用完，再把清單交給原生，避免把它重新開起來。
    unawaited(() async {
      await checkFired();
      await _sync();
    }());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(checkFired());
      unawaited(countdownCtl.refresh());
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

  Future<void> _persist() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'alarms',
        jsonEncode(items.map((AlarmItem e) => e.toJson()).toList()),
      );
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> save() async {
    notifyListeners();
    await _persist();
    await _sync();
  }

  /// 正在響的鬧鐘編號（沒有就是 -1）。
  int _ringingId = -1;

  /// 原生那邊記得「只響一次」的鬧鐘已經用完了：把它們在清單裡關掉。回傳有沒有改動。
  Future<bool> _absorbOnceOff(int except) async {
    final List<int> used = await nativeTools.takeOnceOff(except: except);
    bool changed = false;
    for (final AlarmItem a in items) {
      if (used.contains(a.id) && a.days == 0 && a.on) {
        a.on = false;
        changed = true;
      }
    }
    // 響完（或過期）的「指定日期」提醒和鬧鐘：從清單拿掉，錄的聲音也一起刪掉。
    final List<AlarmItem> gone =
        items.where((AlarmItem a) => a.date > 0 && a.days == 0 && !a.on && used.contains(a.id)).toList();
    for (final AlarmItem a in gone) {
      removeReminder(a, save: false);
      changed = true;
    }
    return changed;
  }

  /// 一般鬧鐘（不含行事曆提醒）：鬧鐘頁只顯示這些。
  List<AlarmItem> get plain => items.where((AlarmItem a) => !a.isReminder).toList();

  /// 行事曆提醒（依響的時間排）。
  List<AlarmItem> get reminders {
    final List<AlarmItem> r = items.where((AlarmItem a) => a.isReminder).toList();
    r.sort((AlarmItem a, AlarmItem b) => (a.date * 10000 + a.hour * 100 + a.minute).compareTo(b.date * 10000 + b.hour * 100 + b.minute));
    return r;
  }

  /// 刪掉一個行事曆提醒，錄的聲音也一起刪。save=false 時呼叫的人自己會存。
  void removeReminder(AlarmItem a, {bool save = true}) {
    items.removeWhere((AlarmItem e) => e.id == a.id);
    if (a.isRec) {
      unawaited(nativeTools.recDelete(a.source.substring(4)));
    }
    if (save) unawaited(this.save());
  }

  /// 給原生的資料：放自己音樂的鬧鐘，連歌曲編號一起交給它（響的時候原生自己播，不用打開 App）。
  Map<String, Object?> _nativeOf(AlarmItem a) {
    final Map<String, Object?> m = a.toNative();
    if (a.isRec) {
      m['songs'] = <String>['rec_${a.recName}'];
    } else if (a.isClip) {
      // 不用先轉檔：原生直接播原本那首歌的這一段，播到尾巴就跳回頭重複。
      final String id = a.source.substring(5);
      final List<String> ref = <String>[];
      for (final SavedClip c in app.clips) {
        if (c.id == id) ref.add('c_${c.songId}_${c.startMs}_${c.endMs}');
      }
      m['songs'] = ref;
    } else if (a.isMusic) {
      final List<SongModel> list = songsFor(a);
      if (list.isNotEmpty || app.songs.isNotEmpty) {
        m['songs'] = list.take(500).map((SongModel e) => e.id).toList();
      } // 歌庫還沒讀好：不送清單，原生會保留上次的。
    } else {
      m['songs'] = <int>[];
    }
    return m;
  }

  /// 倒數用：把選的聲音來源（''＝內建、'sys'、'tune:…'、歌、歌單、片段）變成原生要的 tune 和 songs。
  Map<String, Object?> nativeSoundOf(String source) {
    if (source.isEmpty) return <String, Object?>{'tune': null, 'songs': <Object>[]};
    final AlarmItem a = AlarmItem(id: kTimerAlarmId, hour: 0, minute: 0, source: source);
    final Map<String, Object?> m = _nativeOf(a);
    final Object? songs = m['songs'];
    return <String, Object?>{
      'tune': a.tune,
      'songs': songs is List ? List<Object>.from(songs.cast<Object>()) : <Object>[],
    };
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
      } else if (a.on && a.isClip) {
        b.write('${a.id}:');
        for (final SavedClip c in app.clips) {
          if (c.id == a.source.substring(5)) b.write('${c.songId}_${c.startMs}_${c.endMs}');
        }
        b.write('|');
      }
    }
    return b.toString();
  }

  void _onApp() {
    if (!items.any((AlarmItem a) => a.on && (a.isMusic || a.isClip))) return;
    if (_signature() == _lastSig) return;
    _resync?.cancel();
    _resync = Timer(const Duration(seconds: 3), () => unawaited(_sync()));
  }

  Future<void> _sync() async {
    // 先聽聽原生有沒有用完的「只響一次」鬧鐘，免得把它又重新開起來。
    if (await _absorbOnceOff(_ringingId)) {
      notifyListeners();
      await _persist();
    }
    _lastSig = _signature();
    if (items.any((AlarmItem e) => e.on)) {
      try {
        await Permission.notification.request();
      } catch (_) {
        // 問不到權限就算了，鬧鐘還是會排程。
      }
    }
    lastSync = await nativeTools.alarmSync(
      items.map(_nativeOf).toList(),
      trNow('alarm_notif_title'),
      trNow('alarm_notif_text'),
      trNow('alarm_ring_stop'),
      trNow('alarm_ring_snooze', <String, String>{'n': '$snoozeMin'}),
      trNow('alarm_next_title'),
      trNow('alarm_missed_title'),
      countdown,
      snoozeMin,
    );
    notifyListeners();
  }

  /// 「測試鬧鐘」：[seconds] 秒後，走和真的鬧鐘一樣的路徑響一次（用第一個開著的鬧鐘的聲音，沒有就用手機鬧鈴）。
  /// 回傳有沒有排成功。
  Future<bool> startTest({int seconds = 10}) async {
    String source = 'sys';
    for (final AlarmItem a in items) {
      if (a.on) {
        source = a.source;
        break;
      }
    }
    final AlarmItem t = AlarmItem(id: kTestAlarmId, hour: 0, minute: 0, source: source);
    _testItem = t;
    try {
      await Permission.notification.request();
    } catch (_) {
      // 問不到權限就算了，照樣測。
    }
    return nativeTools.alarmTest(_nativeOf(t), seconds);
  }

  // ---------------------------------------------------------------
  // 響了
  // ---------------------------------------------------------------

  /// 沒響成的鬧鐘（手機關機、重開機…）：在「通知」記一則（原生端本來就會發系統通知，這裡讓 App 裡也看得到）。
  Future<void> _noteMissed() async {
    for (final int ms in await nativeTools.missedTake()) {
      final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
      String two(int v) => v.toString().padLeft(2, '0');
      ActivityLog.instance.add(
        ActKind.job,
        trNow('act_missed', <String, String>{'t': '${two(d.hour)}:${two(d.minute)}'}),
        go: 'missed',
      );
    }
    unawaited(checkLowSpace());
  }

  Future<void> checkFired() async {
    unawaited(_noteMissed());
    if (_ringing) return;
    final int id = await nativeTools.alarmFired();
    if (await _absorbOnceOff(id)) await save();
    if (id < 0) {
      // 沒有鬧鐘在響：順便把剛響完的鬧鐘的明細（貪睡、停止的時間）補進通知裡（沒有要補的就不會去讀紀錄）
      unawaited(snapshotRingDetails());
      if (await nativeTools.takeOpenAlarms()) openAlarmPage();
      if (await nativeTools.takeOpenActivity()) {
        final BuildContext? c = rootNavKey.currentContext;
        if (c != null && c.mounted) {
          rootNavKey.currentState?.popUntil((Route<dynamic> r) => r.isFirst);
          openActivity(c);
        }
      }
      return;
    }
    unawaited(nativeTools.alarmLogAdd('opened while ringing id=$id, alarms in list=${items.length}'));
    AlarmItem? hit;
    if (id == kTestAlarmId) {
      hit = _testItem ?? AlarmItem(id: kTestAlarmId, hour: 0, minute: 0, source: 'sys');
    } else if (id == kTimerAlarmId) {
      hit = AlarmItem(id: kTimerAlarmId, hour: 0, minute: 0, source: 'sys');
    } else {
      for (final AlarmItem a in items) {
        if (a.id == id) hit = a;
      }
    }
    if (hit == null) {
      unawaited(nativeTools.alarmLogAdd('ringing alarm $id is not in the list: cleared'));
      await nativeTools.alarmClear();
      return;
    }
    final NavigatorState? nav = rootNavKey.currentState;
    if (nav == null) {
      unawaited(nativeTools.alarmLogAdd('screen not ready, will look again'));
      return; // 畫面還沒好，下次再看
    }
    // 通知頁記一筆：什麼時候響了、為什麼響（測試鬧鐘不記）。
    if (hit.id != kTestAlarmId) {
      String two(int v) => v.toString().padLeft(2, '0');
      final String what = hit.id == kTimerAlarmId
          ? trNow('act_rang_timer')
          : (hit.isReminder
              ? trNow('act_rang_reminder', <String, String>{'note': hit.note.isEmpty ? trNow('rem_default') : hit.note})
              : trNow('act_rang_alarm', <String, String>{'t': '${two(hit.hour)}:${two(hit.minute)}'}));
      // 鬧鐘和提醒都記下編號：通知頁點那一則可以看響、貪睡、停止的明細（倒數另外有自己的明細）。
      final bool isTimer = hit.id == kTimerAlarmId;
      if (isTimer && countdownCtl.lastRunSteps.isEmpty) countdownCtl.snapshotRun();
      final ActEvent? early = isTimer ? countdownCtl.endEvent : null;
      if (early != null && ActivityLog.instance.events.contains(early)) {
        // 倒數時間一到就已經留了通知，這裡只補明細。
        if (countdownCtl.lastRunSteps.isNotEmpty) ActivityLog.instance.setRingSteps(early, List<String>.of(countdownCtl.lastRunSteps));
      } else {
        ActivityLog.instance.add(
          ActKind.rang,
          what,
          ref: isTimer ? null : hit.id,
          remind: hit.isReminder,
          steps: isTimer ? countdownCtl.lastRunSteps : const <String>[],
        );
      }
      if (isTimer) {
        countdownCtl.lastRunSteps = const <String>[];
        countdownCtl.endEvent = null;
      }
    }
    _ringing = true;
    _ringingId = hit.id;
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
            _ringingId = -1;
            unawaited(_afterRing(hit!));
          }),
    );
  }

  /// 響鈴畫面是因為「使用者自己把 App 點開（回到前景）」才關的。這時候絕對不能再把 App 收起來，
  /// 不然使用者一點開程式它就自己退出去，要點第二次才開得起來。
  bool ringClosedByResume = false;

  /// 響鈴畫面關掉之後：這一次響鈴期間按了貪睡（包含在通知上按的）就收起 App；停止就回到鬧鐘頁。
  /// 貪睡是不是「這一次」按的：同一個鬧鐘再響、按停止、改時間、關掉，舊的貪睡都會在原生那邊被取消，
  /// 所以這裡看到還有貪睡，就一定是剛剛按的。
  Future<void> _afterRing(AlarmItem a) async {
    final bool byUser = ringClosedByResume;
    ringClosedByResume = false;
    if (a.id == kTimerAlarmId) unawaited(countdownCtl.refresh()); // 倒數響完了：畫面上的倒數也要結束
    unawaited(snapshotRingDetails(force: true)); // 剛按了貪睡或停止：把明細補進通知
    if (a.id == kTestAlarmId || a.id == kTimerAlarmId) return; // 測試鬧鐘、倒數：回到原本的畫面就好，不動清單
    final bool snoozing = _snoozed.contains(a.id) || await nativeTools.snoozePending(a.id);
    if (snoozing) _snoozed.add(a.id);
    // 只響一次的鬧鐘：真的停掉了才關；按了貪睡就先開著，等貪睡響完再關。
    if (a.days == 0 && a.on && !snoozing) {
      // 要原生那邊也說「這個鬧鐘用完了」才關：響的如果是舊時間的貪睡、而鬧鐘已經改成新時間，新的不能被關掉。
      if (await _absorbOnceOff(-1)) await save();
    }
    final NavigatorState? n = rootNavKey.currentState;
    if (n == null) return;
    n.popUntil((Route<dynamic> r) => r.isFirst);
    if (snoozing && !byUser) {
      unawaited(nativeTools.closeApp());
    } else {
      openAlarmPage();
    }
  }

  List<SongModel> songsFor(AlarmItem a) {
    final String s = a.source;
    if (s == 'all') return app.libraryOnly;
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
    if (snooze && a.id != kTestAlarmId && a.id != kTimerAlarmId) {
      _snoozed.add(a.id);
      await nativeTools.alarmSnooze(a.id, snoozeMin);
    }
    await nativeTools.alarmClear();
  }

  /// 清單上要顯示的「星期」文字，例如「一 二 三」；沒有重複就是「一次」。
  /// 每天／每週的提醒如果指定了還沒到的開始日期，後面接「· 從 MM/DD 開始」。
  String daysText(BuildContext context, AlarmItem a) {
    String two(int v) => v.toString().padLeft(2, '0');
    final String md = '${two((a.date ~/ 100) % 100)}/${two(a.date % 100)}';
    if (a.days == 0 && a.date > 0) {
      return context.tr('alarm_on_day', <String, String>{'d': md});
    }
    if (a.days == 0) return context.tr('alarm_once');
    String text;
    if (a.days == 127) {
      text = context.tr('alarm_every_day');
    } else {
      final List<String> names = MaterialLocalizations.of(context).narrowWeekdays;
      final List<String> out = <String>[];
      for (int bit = 0; bit < 7; bit++) {
        if (a.days & (1 << bit) != 0) out.add(names[(bit + 1) % 7]);
      }
      text = out.join(' ');
    }
    final DateTime n = DateTime.now();
    if (a.date > n.year * 10000 + n.month * 100 + n.day) {
      text = '$text · ${context.tr('alarm_from_day', <String, String>{'d': md})}';
    }
    return text;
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
    if (source.startsWith('rec:')) return context.tr('rem_voice');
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
