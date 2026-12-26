// 備份裡「歌以外」的資料：筆記、我的電台和追蹤的節目、通知和聽歌紀錄。
// （歌單、最愛、播放次數、片段、歌詞、鬧鐘和提醒在 backup.dart／controller.dart。）

import 'activity.dart';
import 'i18n.dart';
import 'notes.dart';
import 'online.dart';

/// 做出要放進備份檔的額外資料。
Future<Map<String, dynamic>> buildExtras() async {
  await notes.load();
  await online.load();
  return <String, dynamic>{
    'notes': <Object>[for (final NoteItem n in notes.items) n.toJson()],
    'note_groups': <Object>[for (final NoteGroup g in notes.groups) g.toJson()],
    'stations': <Object>[for (final RadioStation s in online.stations) s.toJson()],
    'shows': <Object>[for (final PodcastShow s in online.shows) s.toJson()],
    'activity': ActivityLog.instance.exportForBackup(),
  };
}

/// 一行說明（給通知上的「備份了什麼」用）。[n] 是 0 就不顯示。
List<String> _line(String key, int n) => n > 0 ? <String>[trNow(key, <String, String>{'n': '$n'})] : <String>[];

/// 備份了哪些東西（一行一項）。[data] 是做好的備份內容。
List<String> backupSummary(Map<String, dynamic> data) {
  int len(String k) {
    final Object? v = data[k];
    if (v is List) return v.length;
    if (v is Map) return v.length;
    return 0;
  }

  int alarmsOnly = 0;
  int reminders = 0;
  final Object? al = data['alarms'];
  if (al is List) {
    for (final Object? a in al) {
      if (a is Map && (a['rem'] == true || (a['rem'] == null && (a['date'] ?? 0) is num && (a['date'] as num) > 0))) {
        reminders++;
      } else {
        alarmsOnly++;
      }
    }
  }
  int hist = 0;
  final Object? act = data['activity'];
  if (act is Map) {
    final Object? e = act['events'];
    final Object? p = act['plays'];
    hist = (e is List ? e.length : 0) + (p is List ? p.length : 0);
  }
  return <String>[
    ..._line('bk_l_pl', len('playlists')),
    ..._line('bk_l_fav', len('fav')),
    ..._line('bk_l_counts', len('counts')),
    ..._line('bk_l_clips', len('clips')),
    ..._line('bk_l_lyrics', len('lyrics')),
    ..._line('bk_l_alarms', alarmsOnly),
    ..._line('bk_l_rem', reminders),
    ..._line('bk_l_notes', len('notes')),
    ..._line('bk_l_radio', len('stations')),
    ..._line('bk_l_pod', len('shows')),
    ..._line('bk_l_hist', hist),
    <String>[trNow('bk_l_settings')].first,
  ];
}

/// 還原額外資料：只「加進來」，不刪掉現在有的。回傳新增的各項說明（一行一項）。
Future<List<String>> restoreExtras(Map<String, dynamic> data, Map<int, int> songMap) async {
  final List<String> out = <String>[];
  await notes.load();
  await online.load();

  // 筆記：同一時間、同一段文字的不重複加；分頁用名字對。
  final Map<int, int> groupMap = <int, int>{};
  final Object? rg = data['note_groups'];
  if (rg is List) {
    for (final Object? x in rg) {
      final NoteGroup? g = NoteGroup.fromJson(x);
      if (g == null) continue;
      int? found;
      for (final NoteGroup h in notes.groups) {
        if (h.name.trim().toLowerCase() == g.name.trim().toLowerCase()) found = h.id;
      }
      groupMap[g.id] = found ?? await notes.addGroup(g.name);
    }
  }
  int notesAdded = 0;
  final Object? rn = data['notes'];
  if (rn is List) {
    for (final Object? x in rn) {
      final NoteItem? n = NoteItem.fromJson(x);
      if (n == null) continue;
      final bool same = notes.items.any((NoteItem e) => e.whenMs == n.whenMs && e.text == n.text && e.audio == n.audio);
      if (same) continue;
      await notes.add(NoteItem(
        id: notes.newId(),
        whenMs: n.whenMs,
        text: n.text,
        audio: n.audio,
        group: groupMap[n.group] ?? 0,
      ));
      notesAdded++;
    }
  }
  out.addAll(_line('bk_l_notes', notesAdded));

  int st = 0;
  final Object? rs = data['stations'];
  if (rs is List) {
    for (final Object? x in rs) {
      final RadioStation? s = RadioStation.fromJson(x);
      if (s != null && !online.hasStation(s.id)) {
        await online.toggleStation(s);
        st++;
      }
    }
  }
  out.addAll(_line('bk_l_radio', st));

  int sh = 0;
  final Object? rw = data['shows'];
  if (rw is List) {
    for (final Object? x in rw) {
      final PodcastShow? s = PodcastShow.fromJson(x);
      if (s != null && !online.hasShow(s.feedUrl)) {
        await online.toggleShow(s);
        sh++;
      }
    }
  }
  out.addAll(_line('bk_l_pod', sh));

  final Object? act = data['activity'];
  if (act is Map) {
    final List<int> r = ActivityLog.instance.importFromBackup(act['events'], act['plays'], songMap);
    out.addAll(_line('bk_l_hist', r[0] + r[1]));
  }
  return out;
}
