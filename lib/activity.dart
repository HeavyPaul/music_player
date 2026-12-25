// 這個檔案管「活動」：右上角鈴鐺點進去看到的東西。
//   通知：背景工作做完／失敗、新放進來的音樂、刪除的音樂（含時間）
//   歷史記錄：聽過哪些歌，幾月幾日幾點幾分幾秒
// 資料存在手機裡（SharedPreferences），最多留 150 則通知、500 筆聽歌紀錄。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 通知的種類。
enum ActKind { job, added, deleted, rang }

class ActEvent {
  ActEvent(this.at, this.kind, this.text);

  final int at;
  final ActKind kind;
  final String text;

  Map<String, Object> toJson() => <String, Object>{'a': at, 'k': kind.index, 't': text};

  static ActEvent? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? a = j['a'];
    final Object? k = j['k'];
    final Object? t = j['t'];
    if (a is! num || k is! num || t is! String) return null;
    if (k < 0 || k >= ActKind.values.length) return null;
    return ActEvent(a.toInt(), ActKind.values[k.toInt()], t);
  }
}

class PlayRecord {
  PlayRecord(
    this.at,
    this.songId,
    this.title,
    this.artist, {
    this.media = 0,
    this.uri = '',
    this.startMs = 0,
    this.listenedMs = 0,
    this.endAt = 0,
  });

  final int at;
  final int songId;
  final String title;
  final String artist;

  /// 0 = 手機裡的歌；1 = Podcast；2 = 電台。
  final int media;

  /// 網路節目的串流網址（點歷史記錄要再播它用）。
  final String uri;

  /// 開始聽的時候，節目播到第幾毫秒（Podcast 點一下要跳回這裡）。
  final int startMs;

  /// 這一次一共聽了多久（毫秒），聽的時候會一直更新。
  int listenedMs;

  /// 最後一次更新的時間（毫秒時間戳），也就是「聽到幾點」。
  int endAt;

  Map<String, Object> toJson() => <String, Object>{
        'a': at,
        'i': songId,
        't': title,
        'r': artist,
        if (media != 0) 'o': media,
        if (uri.isNotEmpty) 'u': uri,
        if (startMs != 0) 's': startMs,
        if (listenedMs != 0) 'l': listenedMs,
        if (endAt != 0) 'e': endAt,
      };

  static PlayRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? a = j['a'];
    final Object? i = j['i'];
    final Object? t = j['t'];
    final Object? r = j['r'];
    if (a is! num || i is! num || t is! String) return null;
    int n(Object? v) => v is num ? v.toInt() : 0;
    final Object? u = j['u'];
    return PlayRecord(
      a.toInt(),
      i.toInt(),
      t,
      r is String ? r : '',
      media: n(j['o']),
      uri: u is String ? u : '',
      startMs: n(j['s']),
      listenedMs: n(j['l']),
      endAt: n(j['e']),
    );
  }
}

/// 「月/日 時:分:秒」，不分語言都看得懂。
String fmtStamp(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

class ActivityLog extends ChangeNotifier {
  ActivityLog._();

  static final ActivityLog instance = ActivityLog._();

  static const int _maxEvents = 150;
  static const int _maxPlays = 500;

  final List<ActEvent> events = <ActEvent>[]; // 最新的在最前面
  final List<PlayRecord> plays = <PlayRecord>[]; // 最新的在最前面
  int _seenAt = 0;
  bool _loaded = false;

  /// 上次打開「通知」之後新增了幾則。
  int get unread => events.where((ActEvent e) => e.at > _seenAt).length;

  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      _seenAt = p.getInt('act_seen') ?? 0;
      final Object? e = jsonDecode(p.getString('act_events') ?? '[]');
      if (e is List) {
        for (final Object? x in e) {
          final ActEvent? v = ActEvent.fromJson(x);
          if (v != null) events.add(v);
        }
      }
      final Object? pl = jsonDecode(p.getString('act_plays') ?? '[]');
      if (pl is List) {
        for (final Object? x in pl) {
          final PlayRecord? v = PlayRecord.fromJson(x);
          if (v != null) plays.add(v);
        }
      }
    } catch (_) {
      // 讀不到就當作是空的。
    }
    _loaded = true;
    notifyListeners();
  }

  void add(ActKind kind, String text) {
    events.insert(0, ActEvent(DateTime.now().millisecondsSinceEpoch, kind, text));
    if (events.length > _maxEvents) events.removeRange(_maxEvents, events.length);
    notifyListeners();
    unawaited(_saveEvents());
  }

  void addPlay(int songId, String title, String artist) {
    plays.insert(0, PlayRecord(DateTime.now().millisecondsSinceEpoch, songId, title, artist));
    if (plays.length > _maxPlays) plays.removeRange(_maxPlays, plays.length);
    notifyListeners();
    unawaited(_savePlays());
  }

  /// 網路節目（Podcast／電台）開始聽：記一筆，之後用 [touchPlay] 更新聽了多久。
  PlayRecord addOnlinePlay(int songId, String title, String artist, {required int media, required String uri, required int startMs}) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final PlayRecord r = PlayRecord(now, songId, title, artist, media: media, uri: uri, startMs: startMs, endAt: now);
    plays.insert(0, r);
    if (plays.length > _maxPlays) plays.removeRange(_maxPlays, plays.length);
    notifyListeners();
    unawaited(_savePlays());
    return r;
  }

  /// 又聽了 [addMs] 毫秒。
  void touchPlay(PlayRecord r, int addMs) {
    if (!plays.contains(r)) return; // 已經被刪掉了
    r.listenedMs += addMs;
    r.endAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    unawaited(_savePlays());
  }

  /// 刪掉一筆聽歌紀錄。
  void removePlay(PlayRecord r) {
    if (!plays.remove(r)) return;
    notifyListeners();
    unawaited(_savePlays());
  }

  void markSeen() {
    _seenAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    unawaited(_saveSeen());
  }

  void clearEvents() {
    events.clear();
    notifyListeners();
    unawaited(_saveEvents());
  }

  void clearPlays() {
    plays.clear();
    notifyListeners();
    unawaited(_savePlays());
  }

  /// 每次讀完音樂庫都呼叫：跟上次記下的歌比，找出新放進來的歌。
  /// 第一次執行（沒有舊紀錄）只記下現況，不產生通知。回傳新歌的編號（照 [ids] 的順序）。
  Future<List<int>> noteLibrary(List<int> ids) async {
    if (!_loaded) return <int>[];
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? old = p.getString('act_ids');
      await p.setString('act_ids', ids.join(','));
      if (old == null) return <int>[];
      final Set<int> before = <int>{
        for (final String s in old.split(',')) if (int.tryParse(s) != null) int.parse(s),
      };
      return <int>[for (final int i in ids) if (!before.contains(i)) i];
    } catch (_) {
      return <int>[];
    }
  }

  Future<void> _saveEvents() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('act_events', jsonEncode(events.map((ActEvent e) => e.toJson()).toList()));
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> _savePlays() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('act_plays', jsonEncode(plays.map((PlayRecord e) => e.toJson()).toList()));
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> _saveSeen() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('act_seen', _seenAt);
    } catch (_) {
      // 存不到就算了。
    }
  }
}
