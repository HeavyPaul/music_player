// 這個檔案管「活動」：右上角鈴鐺點進去看到的東西。
//   通知：背景工作做完／失敗、新放進來的音樂、刪除的音樂（含時間）
//   歷史記錄：聽過哪些歌，幾月幾日幾點幾分幾秒
//   已刪除：刪掉的通知和聽歌紀錄先放在這裡 30 天，可以一筆一筆或全部復原，超過 30 天就永久刪除
//   「通知」裡最近發生的事最多留 1 天，超過的自動搬到「已刪除」
// 資料存在手機裡（SharedPreferences），最多留 400 則通知、500 筆聽歌紀錄。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'util.dart' show prettyName;

/// 通知的種類。（新的種類只能加在最後面：存檔裡記的是第幾個。）
/// favOn／favOff／plist 是自己整理音樂的紀錄（加進或拿出我的最愛、加進歌單），只放在「歷史記錄」。
/// watch 是碼錶按了「停止」留下的紀錄（放在「最近」，點開看開始、暫停、繼續、停止的時間，見 watch_log.dart）。
enum ActKind { job, added, deleted, rang, favOn, favOff, plist, watch, backup, sleep }

class ActEvent {
  ActEvent(
    this.at,
    this.kind,
    this.text, {
    this.songIds = const <int>[],
    this.fresh = false,
    this.ref,
    this.steps = const <String>[],
    this.rec,
    this.videoIds = const <int>[],
    this.hideRecent = false,
    this.hideHist = false,
    this.remind = false,
    this.go,
    this.names = const <String>[],
    this.pl,
    this.oldName,
    this.photo,
    this.count = 1,
  });

  /// 什麼時候發生的。同樣的通知又發生一次時，時間會更新成最新的（見 [ActivityLog.add]）。
  int at;

  /// 同樣的通知連續發生了幾次（顯示成「×3」）。
  int count;
  final ActKind kind;

  /// 通知的文字。歌改了名字時，「新歌」通知的文字會跟著換（見 [ActivityLog.songRenamed]）。
  String text;

  /// 「新歌」通知裡的歌（點一下可以改名字、打開資料夾）。
  final List<int> songIds;

  /// 新歌還沒改過名字：歷史記錄裡顯示一個小紅框。改完名字就變 false。
  bool fresh;

  /// 「鬧鐘 xx:xx 響了」通知：是哪一個鬧鐘（鬧鐘編號），點一下可以看響、貪睡、停止的明細。別的通知是 null。
  final int? ref;

  /// 這一次響鈴的明細（每一項是「毫秒時間:r／z／x」，見 ring_log.dart）。從手機原生的鬧鐘紀錄抄來存著，
  /// 原生紀錄只留最近一小段，被洗掉之後這裡還在。碼錶的紀錄（watch）也存在這裡：每一項是
  /// 「毫秒時間:s／p／c／x:碼錶上的毫秒」（見 watch_log.dart）。
  List<String> steps;

  /// 「新錄音」通知：錄音檔的位置。點一下打開錄音清單，紅框就會不見。別的通知是 null。
  String? rec;

  /// 「新影片」通知裡的影片（影片編號）：第一次點可以改名字，之後點跳到影片清單。
  final List<int> videoIds;

  /// 鬧鐘、倒數、提醒、碼錶的紀錄同時出現在「通知的最近發生的事」和「歷史記錄」。
  /// 在「最近」按 ✕ 只是從「最近」拿掉（[hideRecent]），歷史記錄還在；在歷史記錄按 ✕ 也只是從歷史記錄拿掉（[hideHist]）。
  /// 兩邊都拿掉了，才真的放進「已刪除」。
  bool hideRecent;
  bool hideHist;

  /// 「提醒響了」通知（[ref] 是提醒的編號）：點一下看響、貪睡、停止的明細。
  final bool remind;

  /// 點這一則要去哪裡（目前只有 'videos' = 影片做好了，跳到影片清單）。別的通知是 null。
  final String? go;

  /// 「加進歌單」那一則：加進去的每一首歌的名字（點開看清單用），和歌單的名字。
  List<String> names;
  final String? pl;

  /// 新影片、新錄音、新相片：改名字之前的名字（改過名字才有）。
  String? oldName;

  /// 新相片：照片的檔案位置（點開看資訊、跳到相片頁用）。別的通知是 null。
  final String? photo;

  /// 先在「最近」放一天、之後搬到「歷史記錄」的紀錄：鬧鐘、倒數、提醒響了，碼錶停止，睡眠定時結束，
  /// 還有自己開關鬧鐘、取消倒數、刪除提醒（這幾種的 [go] 是 'alarm'）。
  bool get shared =>
      kind == ActKind.rang ||
      kind == ActKind.watch ||
      kind == ActKind.sleep ||
      (kind == ActKind.job && (go == 'alarm' || go == 'missed' || go == 'space'));

  /// 失敗的通知（沒做成、做不到）：放「系統」，用黃色驚嘆號。
  bool get isFail => kind == ActKind.job && (go == 'fail' || (names.isNotEmpty && (go == null || go == 'videos')));

  /// 發生不到 24 小時。
  bool get isToday => DateTime.now().millisecondsSinceEpoch - at < 24 * 3600 * 1000;

  /// 現在「通知」頁的「最近發生的事」看得到這一則嗎：發生不到 24 小時，而且沒有按 ✕ 拿掉。
  bool get inRecent => shared && !hideRecent && isToday;

  /// 現在「歷史記錄」頁看得到這一則嗎。「最近」那一類的紀錄，滿 24 小時（或在「最近」按了 ✕）才搬過來，
  /// 不會同時出現在兩邊。
  bool get inHistoryView {
    if (hideHist) return false;
    if (shared) return hideRecent || !isToday;
    return inHistory;
  }

  /// 放在「歷史記錄」的（新歌、新影片、新錄音，和最愛／歌單的整理紀錄），不放在「通知」的「最近發生的事」。
  /// 背景工作做完（影片做好了、下載完成）和刪除歌曲的通知也放在這裡：「通知」只留跟時間有關的。
  bool get inHistory =>
      kind == ActKind.added ||
      kind == ActKind.favOn ||
      kind == ActKind.favOff ||
      kind == ActKind.plist ||
      kind == ActKind.job ||
      kind == ActKind.backup ||
      kind == ActKind.deleted;

  Map<String, Object> toJson() {
    final int? r = ref;
    final String? p = rec;
    return <String, Object>{
      'a': at,
      'k': kind.index,
      't': text,
      if (songIds.isNotEmpty) 'i': songIds,
      if (fresh) 'f': 1,
      if (r != null) 'r': r,
      if (steps.isNotEmpty) 's': steps,
      if (p != null) 'p': p,
      if (videoIds.isNotEmpty) 'v': videoIds,
      if (remind) 'm': 1,
      if (go != null) 'g': go!,
      if (names.isNotEmpty) 'n': names,
      if (count > 1) 'x': count,
      if (pl != null) 'pn': pl!,
      if (oldName != null) 'o': oldName!,
      if (photo != null) 'ph': photo!,
      if (hideRecent || hideHist) 'h': (hideRecent ? 1 : 0) | (hideHist ? 2 : 0),
    };
  }

  static ActEvent? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? a = j['a'];
    final Object? k = j['k'];
    final Object? t = j['t'];
    if (a is! num || k is! num || t is! String) return null;
    if (k < 0 || k >= ActKind.values.length) return null;
    final Object? ids = j['i'];
    final Object? rf = j['r'];
    final Object? st = j['s'];
    final Object? rp = j['p'];
    final Object? vs = j['v'];
    final Object? nm = j['n'];
    return ActEvent(
      a.toInt(),
      ActKind.values[k.toInt()],
      t,
      songIds: ids is List ? <int>[for (final Object? x in ids) if (x is num) x.toInt()] : const <int>[],
      fresh: j['f'] == 1,
      ref: rf is num ? rf.toInt() : null,
      steps: st is List ? <String>[for (final Object? x in st) if (x is String) x] : const <String>[],
      rec: rp is String ? rp : null,
      videoIds: vs is List ? <int>[for (final Object? x in vs) if (x is num) x.toInt()] : const <int>[],
      remind: j['m'] == 1,
      go: j['g'] is String ? j['g'] as String : null,
      names: nm is List ? <String>[for (final Object? x in nm) if (x is String) x] : const <String>[],
      pl: j['pn'] is String ? j['pn'] as String : null,
      oldName: j['o'] is String ? j['o'] as String : null,
      photo: j['ph'] is String ? j['ph'] as String : null,
      count: j['x'] is num ? (j['x'] as num).toInt().clamp(1, 999) : 1,
      hideRecent: j['h'] is num && ((j['h'] as num).toInt() & 1) != 0,
      hideHist: j['h'] is num && ((j['h'] as num).toInt() & 2) != 0,
    );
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
  String title;
  String artist;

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

/// 「已刪除」裡的一筆：刪掉的通知或聽歌紀錄，加上是什麼時候刪的。
class TrashItem {
  TrashItem(this.deletedAt, {this.event, this.play});

  /// 刪掉的時間（毫秒時間戳）。
  final int deletedAt;
  final ActEvent? event;
  final PlayRecord? play;

  Map<String, Object> toJson() {
    final ActEvent? e = event;
    final PlayRecord? p = play;
    return <String, Object>{
      'd': deletedAt,
      if (e != null) 'e': e.toJson(),
      if (p != null) 'p': p.toJson(),
    };
  }

  static TrashItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? d = j['d'];
    if (d is! num) return null;
    final ActEvent? e = j['e'] == null ? null : ActEvent.fromJson(j['e']);
    final PlayRecord? p = j['p'] == null ? null : PlayRecord.fromJson(j['p']);
    if (e == null && p == null) return null;
    return TrashItem(d.toInt(), event: e, play: p);
  }
}

/// 「歷史記錄」和「已刪除」上面的四個標籤：全部、新的（新歌、新影片、新錄音）、Podcast 與電台、最愛與歌單。
class HistoryFilter {
  static const int all = 0;
  static const int newMusic = 1;
  static const int podcastRadio = 2;
  static const int lists = 3;

  /// 鬧鐘、倒數、提醒響了，和碼錶停止的紀錄。
  static const int alarmLog = 4;

  /// 自己手機裡聽過的歌（Podcast 和電台另外放在 [podcastRadio]）。
  static const int songs = 5;

  /// 還沒看過的（有小紅點或 NEW 的）。
  static const int unread = 6;

  /// 聽過的歌放在「歌曲」，Podcast 和電台放在「Podcast 與電台」。
  static bool playIn(int f, PlayRecord p) => f == all || (f == songs && p.media == 0) || (f == podcastRadio && p.media != 0);

  static bool _isAlarm(ActEvent e) => e.kind == ActKind.rang || e.kind == ActKind.watch || e.kind == ActKind.sleep;

  static bool _isList(ActEvent e) =>
      e.kind == ActKind.favOn || e.kind == ActKind.favOff || e.kind == ActKind.plist || e.kind == ActKind.backup;

  static bool eventIn(int f, ActEvent e) {
    if (f == unread) return e.fresh;
    if (e.kind == ActKind.job && e.go == 'acct') return f == all || f == lists;
    if (e.kind == ActKind.job && e.go == 'updates') return f == all || f == lists;
    if (e.kind == ActKind.job && e.go == 'alarm') return f == all || f == alarmLog;
    if (e.kind == ActKind.backup) return f == all || f == lists;
    if (e.kind == ActKind.job && e.go == 'missed') return f == all || f == alarmLog;
    if (e.kind == ActKind.job && e.go == 'space') return f == all || f == lists;
    if (e.isFail) return f == all || f == lists;
    // 換設定、改名字（go=='chg'）和移到最近刪除，都放在「系統」。
    if (e.kind == ActKind.job && e.go == 'chg') return f == all || f == lists;
    if (e.kind == ActKind.added || e.kind == ActKind.job) return f == all || f == newMusic;
    if (e.kind == ActKind.deleted) return f == all || f == lists;
    if (_isList(e)) return f == all || f == lists;
    if (_isAlarm(e)) return f == all || f == alarmLog;
    return false;
  }

  static bool trashIn(int f, TrashItem t) {
    final ActEvent? e = t.event;
    if (e != null) return eventIn(f, e);
    final PlayRecord? p = t.play;
    return p != null && playIn(f, p);
  }
}

/// 「月/日 時:分:秒」，不分語言都看得懂。
String fmtStamp(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

/// 「月/日 時:分」（每一列都標日期，不只是時間）。
String fmtDayClock(int ms) => fmtStamp(ms).substring(0, 11);

/// 「時:分」（通知頁已經用「今天／昨天」分組了，每一列只要顯示幾點）。
String fmtClock(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}';
}

/// 這個時間是哪一天（年月日合成一個數字，同一天一樣大）。
int dayKeyOf(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  return d.year * 10000 + d.month * 100 + d.day;
}

/// 差幾個「日曆天」：今天＝0，昨天＝1，更早＝更大（時鐘調快、時間在未來也當作 0）。
/// 用 UTC 算，所以跨夏令時間的那一天也不會差一天。
int dayDiff(int nowMs, int ms) {
  final DateTime a = DateTime.fromMillisecondsSinceEpoch(nowMs);
  final DateTime b = DateTime.fromMillisecondsSinceEpoch(ms);
  final int n = DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
  return n < 0 ? 0 : n;
}

class ActivityLog extends ChangeNotifier {
  ActivityLog._();

  static final ActivityLog instance = ActivityLog._();

  static const int _maxEvents = 400;
  static const int _maxPlays = 5000;
  static const int _maxTrash = 800;

  /// 刪掉的東西在「已刪除」裡留幾天。
  static const int keepDays = 30;

  /// 「通知」裡最近發生的事最多留幾天（新歌的通知在「歷史記錄」，不受這個限制）。
  static const int recentDays = 1;

  final List<ActEvent> events = <ActEvent>[]; // 最新的在最前面
  final List<PlayRecord> plays = <PlayRecord>[]; // 最新的在最前面
  final List<TrashItem> trash = <TrashItem>[]; // 最近刪的在最前面
  int _seenAt = 0;

  /// 「歷史記錄」分頁上次看是幾點（點進去就更新）。
  int _hSeenAt = 0;
  bool _loaded = false;

  /// 「通知」和「歷史記錄」上次看是幾點（通知頁打開的時候先記下來，用來把這次之後才新來的標出來）。
  int get seenAt => _seenAt;
  int get historySeenAt => _hSeenAt;

  /// 上次打開「通知」之後新增了幾則（自己整理最愛／歌單的紀錄不算，免得自己點一下愛心鈴鐺就亮紅點）。
  int get unread =>
      events.where((ActEvent e) => e.at > _seenAt && e.inRecent && e.kind != ActKind.watch).length;

  /// 歷史記錄上還沒看過的：新放進去的紀錄（新歌、新影片、新錄音、最愛／歌單、鬧鐘響了、碼錶）。
  /// 聽過的歌和節目天天都有，不算（不然鈴鐺會一直亮）。
  int get unreadHistory => events.where((ActEvent e) => e.at > _hSeenAt && e.inHistoryView).length;

  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      _seenAt = p.getInt('act_seen') ?? 0;
      final int? hs = p.getInt('act_hseen');
      _hSeenAt = hs ?? DateTime.now().millisecondsSinceEpoch; // 第一次：舊的紀錄不算新的
      if (hs == null) unawaited(_saveSeen());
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
      final Object? tr = jsonDecode(p.getString('act_trash') ?? '[]');
      if (tr is List) {
        for (final Object? x in tr) {
          final TrashItem? v = TrashItem.fromJson(x);
          if (v != null) trash.add(v);
        }
      }
      final bool aged = _ageEvents();
      final bool purged = _purgeTrash();
      if (aged) unawaited(_saveEvents());
      if (aged || purged) unawaited(_saveTrash());
    } catch (_) {
      // 讀不到就當作是空的。
    }
    _tidy();
    _loaded = true;
    notifyListeners();
  }

  /// 兩則通知的鑰匙一樣就算「同一件事」。null＝永遠不合併。
  String? _mergeKey(ActEvent e) {
    if (e.kind == ActKind.added) {
      if (e.videoIds.isNotEmpty) return 'v|${e.videoIds.join(',')}';
      if (e.rec != null) return 'r|${e.rec}';
      if (e.photo != null) return 'p|${e.photo}';
      return null;
    }
    if (e.kind != ActKind.job || e.go == 'alarm' || e.go == 'updates') return null;
    if (e.go == 'chg') {
      if (e.steps.length < 3 || e.steps[0] == 'item') return null; // 改名是各自不同的事，不合併
      return 'c|${dayKeyOf(e.at)}|${e.steps[0]}|${e.steps.length > 5 ? e.steps[5] : ''}';
    }
    if (e.songIds.isNotEmpty || e.videoIds.isNotEmpty || e.rec != null) return null;
    return 'j|${dayKeyOf(e.at)}|${e.go}|${e.text}|${e.names.join(',')}';
  }

  /// 把舊的那一則併進新的：次數相加；設定更改保留「最早改之前」的值，才能換得回去。
  void _absorb(ActEvent keep, ActEvent old) {
    keep.count += old.count;
    if (keep.go == 'chg' && keep.steps.length >= 4 && old.steps.length >= 4) {
      final List<String> st = List<String>.of(keep.steps);
      st[1] = old.steps[1];
      st[3] = old.steps[3];
      keep.steps = st;
    }
  }

  /// 開 App 時整理一次：以前已經洗版的重複通知也合起來。
  void _tidy() {
    final Map<String, ActEvent> seen = <String, ActEvent>{};
    events.removeWhere((ActEvent e) {
      final String? key = _mergeKey(e);
      if (key == null) return false;
      final ActEvent? newer = seen[key];
      if (newer == null) {
        seen[key] = e;
        return false;
      }
      if (e.kind != ActKind.added) _absorb(newer, e);
      return true;
    });
  }

  void add(
    ActKind kind,
    String text, {
    List<int> songIds = const <int>[],
    int? ref,
    String? rec,
    List<int> videoIds = const <int>[],
    List<String> steps = const <String>[],
    bool remind = false,
    String? go,
    List<String> names = const <String>[],
    String? pl,
    String? photo,
  }) {
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final ActEvent made = ActEvent(
      nowMs,
      kind,
      text,
      songIds: songIds,
      fresh: kind == ActKind.added,
      ref: ref,
      rec: rec,
      videoIds: videoIds,
      steps: steps,
      remind: remind,
      go: go,
      names: names,
      pl: pl,
      photo: photo,
    );
    // 規則一：同一個新影片、聲音筆記、相片只通知一次。
    // 規則二：同一天裡一樣的系統訊息、同一種設定更改，只留最新一則，圖示上顯示次數。
    final String? key = _mergeKey(made);
    final int at = key == null ? -1 : events.indexWhere((ActEvent f) => _mergeKey(f) == key);
    if (at >= 0) {
      if (kind == ActKind.added) return;
      _absorb(made, events.removeAt(at));
    }
    events.insert(0, made);
    if (events.length > _maxEvents) events.removeRange(_maxEvents, events.length);
    if (_ageEvents()) unawaited(_saveTrash());
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 「鬧鐘響了」通知補上明細（響、貪睡、停止的時間）。
  void setRingSteps(ActEvent e, List<String> steps) {
    if (listEquals(e.steps, steps)) return;
    e.steps = steps;
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 歌改了名字或歌手：聽歌紀錄裡那首歌的名字、「新歌」通知的文字都跟著改。[retext] 算出一則新歌通知現在該寫什麼。
  void songRenamed(int id, String title, String artist, String Function(ActEvent e) retext) {
    bool changed = false;
    for (final PlayRecord p in plays) {
      if (p.media == 0 && p.songId == id && (p.title != title || p.artist != artist)) {
        p.title = title;
        p.artist = artist;
        changed = true;
      }
    }
    for (final ActEvent e in events) {
      if (e.kind == ActKind.added && e.songIds.contains(id)) {
        final String t = retext(e);
        if (t != e.text) {
          e.text = t;
          changed = true;
        }
      }
    }
    if (!changed) return;
    notifyListeners();
    unawaited(_savePlays());
    unawaited(_saveEvents());
  }

  /// 手機裡的歌開始聽：記一筆，回傳這一筆，之後用 [touchPlay] 更新聽了多久。
  PlayRecord addPlay(int songId, String title, String artist) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final PlayRecord r = PlayRecord(now, songId, title, artist, endAt: now);
    plays.insert(0, r);
    if (plays.length > _maxPlays) plays.removeRange(_maxPlays, plays.length);
    notifyListeners();
    unawaited(_savePlays());
    return r;
  }

  /// 網路節目（Podcast／電台）開始聽：記一筆，之後用 [touchPlay] 更新聽了多久。
  PlayRecord addOnlinePlay(int songId, String title, String artist, {required int media, required String uri, required int startMs}) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final PlayRecord r = PlayRecord(now, songId, title, artist, media: media, uri: uri, startMs: startMs, endAt: now);
    if (media == 2) {
      // 電台：同一個電台只留一筆最新的（舊的拿掉，新的放在最上面）。
      // 同一個電台：之前不到 3 秒的誤點拿掉；比較久的留著（「顯示之前播的」可以看，也用來算統計）。
      plays.removeWhere((PlayRecord p) =>
          p.media == 2 && (p.songId == songId || (uri.isNotEmpty && p.uri == uri)) && p.listenedMs < 3000);
    }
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

  /// 刪掉一則通知（先放進「已刪除」，30 天內可以復原）。
  void removeEvent(ActEvent e) {
    if (!events.remove(e)) return;
    _toTrash(<TrashItem>[TrashItem(DateTime.now().millisecondsSinceEpoch, event: e)]);
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 在「最近發生的事」按 ✕：鬧鐘、倒數、提醒、碼錶的紀錄只從「最近」拿掉，歷史記錄裡還在；
  /// 歷史記錄那邊也已經拿掉的話，才放進「已刪除」。別種通知（背景工作、刪除歌曲）照舊直接放進「已刪除」。
  void removeFromRecent(ActEvent e) {
    if (e.shared && !e.hideHist) {
      if (e.hideRecent) return;
      e.hideRecent = true;
      notifyListeners();
      unawaited(_saveEvents());
      return;
    }
    removeEvent(e);
  }

  /// 在「歷史記錄」按 ✕：鬧鐘、倒數、提醒、碼錶的紀錄只從歷史記錄拿掉，「最近」裡還在（如果還沒過 1 天）；
  /// 「最近」那邊也已經拿掉的話，才放進「已刪除」。
  void removeFromHistory(ActEvent e) {
    if (e.shared && !e.hideRecent) {
      if (e.hideHist) return;
      e.hideHist = true;
      notifyListeners();
      unawaited(_saveEvents());
      return;
    }
    removeEvent(e);
  }

  /// 刪掉一筆聽歌紀錄（先放進「已刪除」，30 天內可以復原）。
  void removePlay(PlayRecord r) {
    if (!plays.remove(r)) return;
    _toTrash(<TrashItem>[TrashItem(DateTime.now().millisecondsSinceEpoch, play: r)]);
    notifyListeners();
    unawaited(_savePlays());
  }

  /// 把刪掉的東西放到「已刪除」的最前面（同一批刪的，維持原本的順序）。
  void _toTrash(List<TrashItem> items) {
    trash.insertAll(0, items);
    _purgeTrash();
    unawaited(_saveTrash());
  }

  /// 超過 [keepDays] 天的永久刪除；太多的也砍掉最舊的。有變動就回傳 true。
  bool _purgeTrash() {
    final int cutoff = DateTime.now().millisecondsSinceEpoch - keepDays * 24 * 3600 * 1000;
    final int before = trash.length;
    trash.removeWhere((TrashItem t) => t.deletedAt < cutoff);
    if (trash.length > _maxTrash) trash.removeRange(_maxTrash, trash.length);
    return trash.length != before;
  }

  /// 把超過 [recentDays] 天的通知搬到「已刪除」。刪除時間記成它「到期」的那一刻（不是現在），
  /// 所以再過 [keepDays] 天就永久刪除；久到連「已刪除」都過期的，直接丟掉。有變動就回傳 true。
  bool _ageEvents() {
    final int now = DateTime.now().millisecondsSinceEpoch;
    const int day = 24 * 3600 * 1000;
    final int cutoff = now - recentDays * day;
    bool changed = false;
    // 鬧鐘、倒數、提醒、碼錶的紀錄：超過 1 天只是從「最近」消失，歷史記錄還留著（留到 30 天）。
    for (final ActEvent e in events) {
      if (e.shared && !e.hideRecent && e.at < cutoff) {
        e.hideRecent = true;
        changed = true;
      }
    }
    final int histCutoff = now - keepDays * day;
    final List<ActEvent> old = events.where((ActEvent e) {
      if (e.kind == ActKind.job || e.kind == ActKind.deleted) return e.at < histCutoff;
      if (e.inHistory) return false;
      if (e.shared) return e.hideRecent && e.hideHist; // 歷史記錄不會自己刪掉，只有使用者自己刪
      return e.at < cutoff;
    }).toList();
    if (old.isEmpty) return changed;
    events.removeWhere((ActEvent e) => old.contains(e));
    for (final ActEvent e in old) {
      final int gone = e.at + (e.shared || e.inHistory ? keepDays : recentDays) * day;
      if (gone + keepDays * day <= now) continue; // 連「已刪除」都過期了
      final TrashItem t = TrashItem(gone, event: e);
      final int i = trash.indexWhere((TrashItem x) => x.deletedAt < gone);
      trash.insert(i < 0 ? trash.length : i, t);
    }
    _purgeTrash();
    return true;
  }

  /// 開啟 App 時呼叫：版本跟上次不一樣就留一則「已更新到 x.y.z」（第一次安裝不留）。點它看更新內容。
  Future<void> noteAppUpdated(String version) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? last = p.getString('last_app_ver');
      if (last == version) return;
      await p.setString('last_app_ver', version);
      if (last == null) return;
      add(ActKind.job, trNow('act_updated', <String, String>{'v': version}), go: 'updates');
    } catch (_) {
      // 讀不到就算了。
    }
  }

  /// 備份用：通知和聽歌紀錄的內容。
  Map<String, Object> exportForBackup() => <String, Object>{
        'events': <Object>[for (final ActEvent e in events) e.toJson()],
        'plays': <Object>[for (final PlayRecord p in plays) p.toJson()],
        'trash': <Object>[for (final TrashItem t in trash) t.toJson()],
      };

  /// 還原用：把備份裡的通知和聽歌紀錄「加進來」（已經有的不重複）。歌的編號換成這支手機的，對不到的歌就略過。
  /// 回傳 [通知新增幾筆, 聽歌紀錄新增幾筆]。
  /// 備份裡的「已刪除」也加回來（同一時間、同一段文字的不重複）。回傳新增幾筆。
  int importTrashFromBackup(Object? rawTrash) {
    if (rawTrash is! List) return 0;
    final Set<String> have = <String>{
      for (final TrashItem t in trash)
        if (t.event != null) '${t.event!.at}|${t.event!.kind.index}|${t.event!.text}',
    };
    int n = 0;
    for (final Object? x in rawTrash) {
      final TrashItem? t = TrashItem.fromJson(x);
      if (t == null || t.event == null) continue; // 聽歌紀錄的編號換手機會不一樣，只還原通知
      final ActEvent e = t.event!;
      if (!have.add('${e.at}|${e.kind.index}|${e.text}')) continue;
      trash.add(t);
      n++;
    }
    if (n > 0) {
      trash.sort((TrashItem a, TrashItem b) => b.deletedAt.compareTo(a.deletedAt));
      notifyListeners();
      unawaited(_saveTrash());
    }
    return n;
  }

  List<int> importFromBackup(Object? rawEvents, Object? rawPlays, Map<int, int> songMap) {
    int ne = 0;
    int np = 0;
    if (rawEvents is List) {
      final Set<String> have = <String>{for (final ActEvent e in events) '${e.at}|${e.kind.index}|${e.text}'};
      for (final Object? x in rawEvents) {
        if (x is! Map) continue;
        final Map<String, Object?> j = Map<String, Object?>.from(x);
        final Object? ids = j['i'];
        if (ids is List) {
          j['i'] = <int>[
            for (final Object? v in ids)
              if (v is num && songMap[v.toInt()] != null) songMap[v.toInt()]!,
          ];
        }
        j.remove('v'); // 影片編號換了手機就不一樣，略過
        final ActEvent? e = ActEvent.fromJson(j);
        if (e == null || !have.add('${e.at}|${e.kind.index}|${e.text}')) continue;
        events.add(e);
        ne++;
      }
      events.sort((ActEvent a, ActEvent b) => b.at.compareTo(a.at));
      if (events.length > _maxEvents) events.removeRange(_maxEvents, events.length);
    }
    if (rawPlays is List) {
      final Set<String> have = <String>{for (final PlayRecord p in plays) '${p.at}|${p.songId}'};
      for (final Object? x in rawPlays) {
        final PlayRecord? r0 = PlayRecord.fromJson(x);
        if (r0 == null) continue;
        PlayRecord r = r0;
        if (r0.media == 0) {
          final int? n = songMap[r0.songId];
          if (n == null) continue;
          r = PlayRecord(r0.at, n, r0.title, r0.artist, listenedMs: r0.listenedMs, endAt: r0.endAt);
        }
        if (!have.add('${r.at}|${r.songId}')) continue;
        plays.add(r);
        np++;
      }
      plays.sort((PlayRecord a, PlayRecord b) => b.at.compareTo(a.at));
      if (plays.length > _maxPlays) plays.removeRange(_maxPlays, plays.length);
    }
    if (ne + np > 0) {
      notifyListeners();
      unawaited(_saveEvents());
      unawaited(_savePlays());
    }
    return <int>[ne, np];
  }

  /// 打開「活動」頁或「已刪除」時呼叫：超過 1 天的通知搬去「已刪除」，過了 30 天的永久刪除。
  void purgeTrash() {
    final bool aged = _ageEvents();
    final bool purged = _purgeTrash();
    if (!aged && !purged) return;
    notifyListeners();
    if (aged) unawaited(_saveEvents());
    unawaited(_saveTrash());
  }

  /// 復原一筆：放回原本的清單，照時間排在原本的位置。
  void restore(TrashItem t) {
    if (!trash.remove(t)) return;
    _putBack(t);
    notifyListeners();
    unawaited(_saveTrash());
    if (t.event != null) unawaited(_saveEvents());
    if (t.play != null) unawaited(_savePlays());
  }

  /// 全部復原（[filter] 不是「全部」的時候，只復原那個標籤看得到的）。
  void restoreAll({int filter = HistoryFilter.all}) {
    final List<TrashItem> all = trash.where((TrashItem t) => HistoryFilter.trashIn(filter, t)).toList();
    if (all.isEmpty) return;
    trash.removeWhere((TrashItem t) => all.contains(t));
    for (final TrashItem t in all) {
      _putBack(t);
    }
    notifyListeners();
    unawaited(_saveTrash());
    unawaited(_saveEvents());
    unawaited(_savePlays());
  }

  void _putBack(TrashItem t) {
    final ActEvent? e = t.event;
    if (e != null) {
      e.hideRecent = false;
      e.hideHist = false;
      final int i = events.indexWhere((ActEvent x) => x.at < e.at);
      events.insert(i < 0 ? events.length : i, e);
      if (events.length > _maxEvents) events.removeRange(_maxEvents, events.length);
    }
    final PlayRecord? p = t.play;
    if (p != null) {
      final int i = plays.indexWhere((PlayRecord x) => x.at < p.at);
      plays.insert(i < 0 ? plays.length : i, p);
      if (plays.length > _maxPlays) plays.removeRange(_maxPlays, plays.length);
    }
  }

  // 剛用「合併」或「剪輯」做出來的新檔：記一下，等新檔被發現時標題就用「新的合併影片」這類字，不用長檔名。
  String? _madeKey;
  bool _madeVideo = false;
  int _madeAt = 0;

  void markMade(String key, {required bool video}) {
    _madeKey = key;
    _madeVideo = video;
    _madeAt = DateTime.now().millisecondsSinceEpoch;
  }

  /// 取出（並清掉）標記；超過 10 分鐘或種類不同就不用。
  String? takeMade({required bool video}) {
    final String? k = _madeKey;
    if (k == null || _madeVideo != video) return null;
    if (DateTime.now().millisecondsSinceEpoch - _madeAt > 600000) {
      _madeKey = null;
      return null;
    }
    _madeKey = null;
    return k;
  }

  /// 新歌改過名字了：紅框拿掉。
  void markRead(ActEvent e) {
    if (!e.fresh) return;
    e.fresh = false;
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 改過名字：通知上顯示的文字換成新的；錄音檔改名之後檔案位置也換了。
  void renamedTo(ActEvent e, String text, {String? recPath, String? shown}) {
    e.text = text;
    if (recPath != null) e.rec = recPath;
    if (shown != null) e.names = <String>[shown];
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 影片、錄音、相片改了名字：記一則通知。
  void noteItemRename(String oldName, String newName, {String key = ''}) {
    if (oldName == newName) return;
    final String a = prettyName(oldName);
    final String b = prettyName(newName);
    add(
      ActKind.job,
      trNow('chg_item', <String, String>{'b': b}),
      go: 'chg',
      steps: <String>['item', oldName, newName, a, b, key],
    );
  }

  /// 新影片、新錄音、新相片改過名字了：記下原來的名字（之後點開要顯示「從什麼改成什麼」）。
  void noteRenamed(ActEvent e, String oldName) {
    e.oldName ??= oldName;
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 還沒改名字（有紅框）的新歌有幾則。
  int get freshCount => events.where((ActEvent e) => e.kind == ActKind.added && e.fresh).length;

  /// 點進「歷史記錄」分頁：上面的新紀錄都算看過。
  void markHistorySeen() {
    _hSeenAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    unawaited(_saveSeen());
  }

  void markSeen() {
    _seenAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    unawaited(_saveSeen());
  }

  /// 清除之前先拍一張照：回傳的函式可以把清單和每一則的「最近／歷史拿掉了沒」都放回原樣（按「復原」用）。
  VoidCallback _snapshot() {
    final List<ActEvent> evs = List<ActEvent>.of(events);
    final Map<ActEvent, int> flags = <ActEvent, int>{
      for (final ActEvent e in events) e: (e.hideRecent ? 1 : 0) | (e.hideHist ? 2 : 0),
    };
    final List<PlayRecord> ps = List<PlayRecord>.of(plays);
    final List<TrashItem> tr = List<TrashItem>.of(trash);
    return () {
      events
        ..clear()
        ..addAll(evs);
      for (final MapEntry<ActEvent, int> f in flags.entries) {
        f.key.hideRecent = (f.value & 1) != 0;
        f.key.hideHist = (f.value & 2) != 0;
      }
      plays
        ..clear()
        ..addAll(ps);
      trash
        ..clear()
        ..addAll(tr);
      notifyListeners();
      unawaited(_saveEvents());
      unawaited(_savePlays());
      unawaited(_saveTrash());
    };
  }

  /// 「通知」頁的全部清掉。鬧鐘、倒數、提醒、碼錶的紀錄只從「最近」拿掉（歷史記錄還在）；別種通知放進「已刪除」。
  /// 放在「歷史記錄」的（新歌、新影片、新錄音、最愛和歌單的紀錄）這裡不動它。
  /// 有清掉東西就回傳「復原」用的函式，沒東西可清就回傳 null。
  VoidCallback? clearEvents() {
    final List<ActEvent> gone = events.where((ActEvent e) => e.inRecent).toList();
    if (gone.isEmpty) return null;
    final VoidCallback undo = _snapshot();
    _dropFromView(gone, recent: true);
    return undo;
  }

  /// 「歷史記錄」頁的清除：只清現在這個標籤看得到的（[filter] 見 [HistoryFilter]），也是先放進「已刪除」。
  /// 鬧鐘、倒數、提醒、碼錶的紀錄只從歷史記錄拿掉。有清掉東西就回傳「復原」用的函式。
  VoidCallback? clearHistory(int filter) {
    final List<PlayRecord> ps = plays.where((PlayRecord p) => HistoryFilter.playIn(filter, p)).toList();
    final List<ActEvent> es = events.where((ActEvent e) => e.inHistoryView && HistoryFilter.eventIn(filter, e)).toList();
    if (ps.isEmpty && es.isEmpty) return null;
    final VoidCallback undo = _snapshot();
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (ps.isNotEmpty) {
      _toTrash(<TrashItem>[for (final PlayRecord p in ps) TrashItem(now, play: p)]);
      plays.removeWhere((PlayRecord p) => ps.contains(p));
      unawaited(_savePlays());
    }
    _dropFromView(es, recent: false);
    return undo;
  }

  /// 一批通知從「最近」（[recent]）或「歷史記錄」拿掉：兩邊都有的先只拿掉這一邊，另一邊也拿掉了才放進「已刪除」。
  void _dropFromView(List<ActEvent> list, {required bool recent}) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final List<ActEvent> toTrash = <ActEvent>[];
    for (final ActEvent e in list) {
      if (!e.shared) {
        toTrash.add(e);
      } else if (recent) {
        if (e.hideHist) {
          toTrash.add(e);
        } else {
          e.hideRecent = true;
        }
      } else {
        if (e.hideRecent) {
          toTrash.add(e);
        } else {
          e.hideHist = true;
        }
      }
    }
    if (toTrash.isNotEmpty) {
      _toTrash(<TrashItem>[for (final ActEvent e in toTrash) TrashItem(now, event: e)]);
      events.removeWhere((ActEvent e) => toTrash.contains(e));
    }
    notifyListeners();
    unawaited(_saveEvents());
  }

  /// 每次讀完音樂庫都呼叫：跟上次記下的歌比，找出新放進來的歌。
  /// 第一次執行（沒有舊紀錄）只記下現況，不產生通知。回傳新歌的編號（照 [ids] 的順序）。
  Future<List<int>> noteLibrary(List<int> ids) => _noteIds('act_ids', ids);

  /// 每次讀完影片清單都呼叫：跟上次記下的影片比，找出新放進來的影片（拍的、剪的、合併的、複製進來的）。
  /// 第一次執行只記下現況，不產生通知。
  Future<List<int>> noteVideos(List<int> ids) => _noteIds('act_vids', ids, keepOld: true);

  /// [keepOld]＝以前看過的編號一直記著（影片被移到最近刪除又復原回來，不能當成新影片）。
  Future<List<int>> _noteIds(String key, List<int> ids, {bool keepOld = false}) {
    // 一次只做一個：兩次同時比對會把同一個新檔案通知兩次。
    final Future<List<int>> next = _noteLock.then((_) => _noteIdsNow(key, ids, keepOld: keepOld));
    _noteLock = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _noteLock = Future<void>.value();

  Future<List<int>> _noteIdsNow(String key, List<int> ids, {bool keepOld = false}) async {
    if (!_loaded) return <int>[];
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? old = p.getString(key);
      final Set<int> before = <int>{
        if (old != null)
          for (final String s in old.split(',')) if (int.tryParse(s) != null) int.parse(s),
      };
      if (keepOld) {
        final List<int> all = <int>[...before.where((int i) => !ids.contains(i)), ...ids];
        final List<int> cut = all.length > 5000 ? all.sublist(all.length - 5000) : all;
        await p.setString(key, cut.join(','));
      } else {
        await p.setString(key, ids.join(','));
      }
      if (old == null) return <int>[];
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

  Future<void> _saveTrash() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('act_trash', jsonEncode(trash.map((TrashItem e) => e.toJson()).toList()));
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> _saveSeen() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('act_seen', _seenAt);
      await p.setInt('act_hseen', _hSeenAt);
    } catch (_) {
      // 存不到就算了。
    }
  }
}
