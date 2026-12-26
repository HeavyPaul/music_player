// 備份裡「歌以外」的資料：筆記、我的電台和追蹤的節目、通知和聽歌紀錄。
// （歌單、最愛、播放次數、片段、歌詞、鬧鐘和提醒在 backup.dart／controller.dart。）

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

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
    'prefs': await dumpPrefs(),
  };
}

/// 不放進備份的設定：登入和會員資料（跟帳號、Google Play 有關，換手機要重新登入／還原購買）、
/// 這支手機專用的暫存，和已經另外備份的東西（歌單、最愛、鬧鐘、筆記、電台、通知…）。
bool _skipPref(String k) {
  if (k.startsWith('acct_') || k.startsWith('vip_') || k.startsWith('act_')) return true;
  if (k.startsWith('flutter.')) return true;
  const Set<String> done = <String>{
    'fav', 'counts', 'playlists', 'clips', 'trash', 'alarms', 'notes_v1', 'note_groups_v1',
    'online_stations', 'online_shows', 'play_log_v1', 'last_app_ver', 'hol_data', 'ly_idx',
    'video_titles', 'merge_day', 'merge_n', 'avatar_path', 'recent', 'isHoliday',
  };
  if (done.contains(k)) return true;
  return k.startsWith('lyr_') || k.startsWith('ly_');
}

/// 跟歌曲編號有關的設定：還原時要把舊編號換成這支手機上的新編號。
const Set<String> _idPrefs = <String>{'song_titles', 'song_artists', 'song_covers', 'clip_songs', 'countdown_song'};

/// 把所有設定（沒列在 [_skipPref] 的）都收進備份，連以後新增的設定也自動包含。
Future<Map<String, Object>> dumpPrefs() async {
  final Map<String, Object> out = <String, Object>{};
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    for (final String k in p.getKeys()) {
      if (_skipPref(k)) continue;
      final Object? v = p.get(k);
      if (v is String) {
        out[k] = <String, Object>{'t': 's', 'v': v};
      } else if (v is int) {
        out[k] = <String, Object>{'t': 'i', 'v': v};
      } else if (v is double) {
        out[k] = <String, Object>{'t': 'd', 'v': v};
      } else if (v is bool) {
        out[k] = <String, Object>{'t': 'b', 'v': v};
      } else if (v is List) {
        out[k] = <String, Object>{'t': 'l', 'v': <String>[for (final Object? e in v) '$e']};
      }
    }
  } catch (_) {
    // 讀不到設定就不放，其他資料照樣備份。
  }
  return out;
}

/// 把歌曲編號換成這支手機上的新編號。
String _remapIds(String key, String raw, Map<int, int> map) {
  try {
    final Object? j = jsonDecode(raw);
    if (j is Map) {
      final Map<String, Object?> o = <String, Object?>{};
      j.forEach((Object? k, Object? v) {
        final int? old = int.tryParse('$k');
        final int? n = old == null ? null : map[old];
        if (n != null) o['$n'] = v;
      });
      return jsonEncode(o);
    }
    if (j is List) {
      return jsonEncode(<int>[
        for (final Object? e in j)
          if (e is num && map[e.toInt()] != null) map[e.toInt()]!,
      ]);
    }
    if (j is num) {
      final int? n = map[j.toInt()];
      return n == null ? '' : '$n';
    }
  } catch (_) {
    // 壞掉的就不還原這一項。
  }
  return '';
}

/// 還原設定：備份裡有的，就用備份的值（歌曲編號會換成新的）。回傳還原了幾項。
/// 設定要重新開啟 App 才會全部生效。
/// 最近一次還原，放回了幾項設定（大於 0 就要請使用者重新開啟 App）。
int lastPrefsRestored = 0;

Future<int> restorePrefs(Object? raw, Map<int, int> songMap) async {
  lastPrefsRestored = 0;
  if (raw is! Map) return 0;
  int n = 0;
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    for (final MapEntry<dynamic, dynamic> e in raw.entries) {
      final String k = '${e.key}';
      final Object? m = e.value;
      if (_skipPref(k) || m is! Map) continue;
      final Object? v = m['v'];
      switch (m['t']) {
        case 's':
          if (v is! String) continue;
          if (_idPrefs.contains(k)) {
            final String r = _remapIds(k, v, songMap);
            if (r.isEmpty) continue;
            await p.setString(k, r);
          } else {
            await p.setString(k, v);
          }
        case 'i':
          if (v is num) {
            await p.setInt(k, v.toInt());
          } else {
            continue;
          }
        case 'd':
          if (v is num) {
            await p.setDouble(k, v.toDouble());
          } else {
            continue;
          }
        case 'b':
          if (v is bool) {
            await p.setBool(k, v);
          } else {
            continue;
          }
        case 'l':
          if (v is List) {
            await p.setStringList(k, <String>[for (final Object? x in v) '$x']);
          } else {
            continue;
          }
        default:
          continue;
      }
      n++;
    }
  } catch (_) {
    // 寫不進去就算了。
  }
  lastPrefsRestored = n;
  return n;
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
    ..._line('bk_l_prefs', len('prefs')),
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
    out.addAll(_line('bk_l_trash', ActivityLog.instance.importTrashFromBackup(act['trash'])));
  }
  final int prefs = await restorePrefs(data['prefs'], songMap);
  out.addAll(_line('bk_l_prefs', prefs));
  return out;
}
