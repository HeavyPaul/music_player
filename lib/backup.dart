// 這個檔案管「備份與還原」的計算：把使用者的資料變成一份備份檔，
// 換手機之後，再靠「歌名、演出者、長度、檔名」把它們對回新手機上的同一首歌。
// 這裡只做計算：不碰畫面，也不碰檔案。

import 'dart:convert';

/// 備份檔裡一定會有的標記，用來認得這是 Soundlight 的備份。
const String kBackupApp = 'soundlight';

/// 備份檔的格式版本。
const int kBackupFormat = 1;

/// 兩首歌的長度相差在這個範圍內（毫秒），就當作是同一首。
const int kDurTolMs = 2000;

/// 轉成小寫、去掉頭尾空白、連續的空白變成一個。
String normName(String s) {
  return s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

/// 從檔案路徑取出「檔名（不含副檔名）」，並且轉成小寫。
String fileBase(String path) {
  int cut = path.lastIndexOf('/');
  final int back = path.lastIndexOf('\\');
  if (back > cut) cut = back;
  String name = cut >= 0 ? path.substring(cut + 1) : path;
  final int dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  return normName(name);
}

/// 備份檔的名字，例如 Soundlight_backup_2026-12-23.json。
String backupFileName(DateTime now) {
  String two(int n) => n < 10 ? '0$n' : '$n';
  return 'SoundLife_backup_${now.year}-${two(now.month)}-${two(now.day)}.json';
}

/// 一首歌的「身分資料」。新手機上的歌曲編號會不一樣，所以要靠這些資料找回同一首。
class SongKey {
  const SongKey({
    required this.title,
    required this.artist,
    required this.lenMs,
    required this.file,
  });

  final String title;

  /// 沒有演出者資料的時候是空字串。
  final String artist;
  final int lenMs;

  /// 檔名（不含副檔名，已經轉成小寫）。
  final String file;

  Map<String, dynamic> toJson() => <String, dynamic>{
        't': title,
        'a': artist,
        'd': lenMs,
        'f': file,
      };

  static SongKey? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? t = j['t'];
    if (t is! String || t.trim().isEmpty) return null;
    final Object? a = j['a'];
    final Object? d = j['d'];
    final Object? f = j['f'];
    return SongKey(
      title: t,
      artist: a is String ? a : '',
      lenMs: d is num ? d.toInt() : 0,
      file: f is String ? f : '',
    );
  }
}

/// 這支手機上的一首歌（用來讓備份裡的歌對上）。
class LibEntry {
  const LibEntry({
    required this.id,
    required this.title,
    required this.artist,
    required this.lenMs,
    required this.path,
  });

  final int id;
  final String title;
  final String artist;
  final int lenMs;
  final String path;
}

class _Row {
  const _Row(this.id, this.artist, this.lenMs);

  final int id;
  final String artist;
  final int lenMs;
}

/// 把備份裡的歌，對回這支手機上的歌。
/// 比對的順序（越前面越可靠）：
///   1. 檔名一樣、長度差不多
///   2. 歌名和演出者一樣、長度差不多
///   3. 只有歌名一樣、長度差不多，而且手機上只有一首符合
class SongMatcher {
  SongMatcher(List<LibEntry> lib) {
    for (final LibEntry e in lib) {
      final _Row row = _Row(e.id, normName(e.artist), e.lenMs);
      final String f = fileBase(e.path);
      if (f.isNotEmpty) {
        _byFile.putIfAbsent(f, () => <_Row>[]).add(row);
      }
      _byTitle.putIfAbsent(normName(e.title), () => <_Row>[]).add(row);
    }
  }

  final Map<String, List<_Row>> _byFile = <String, List<_Row>>{};
  final Map<String, List<_Row>> _byTitle = <String, List<_Row>>{};

  /// 長度差不多（有一邊不知道長度的時候，就不比長度）。
  static bool _near(int a, int b) {
    return a <= 0 || b <= 0 || (a - b).abs() <= kDurTolMs;
  }

  static _Row? _best(List<_Row>? rows, int dur, String? artist) {
    if (rows == null) return null;
    _Row? best;
    int bestDiff = 0;
    for (final _Row r in rows) {
      if (artist != null && r.artist != artist) continue;
      if (!_near(r.lenMs, dur)) continue;
      final int diff =
          (r.lenMs <= 0 || dur <= 0) ? 0 : (r.lenMs - dur).abs();
      if (best == null ||
          diff < bestDiff ||
          (diff == bestDiff && r.id < best.id)) {
        best = r;
        bestDiff = diff;
      }
    }
    return best;
  }

  /// 回傳這支手機上對應的歌曲編號；找不到（或沒辦法確定是哪一首）就回傳 null。
  int? find(SongKey k) {
    if (k.file.isNotEmpty) {
      final _Row? byName = _best(_byFile[k.file], k.lenMs, null);
      if (byName != null) return byName.id;
    }
    final List<_Row>? sameTitle = _byTitle[normName(k.title)];
    if (sameTitle == null) return null;
    final _Row? withArtist =
        _best(sameTitle, k.lenMs, normName(k.artist));
    if (withArtist != null) return withArtist.id;
    int count = 0;
    _Row? only;
    for (final _Row r in sameTitle) {
      if (_near(r.lenMs, k.lenMs)) {
        count++;
        only = r;
      }
    }
    if (count == 1 && only != null) return only.id;
    return null;
  }
}

/// 還原的結果。
enum RestoreStatus {
  /// 完成了（可能有一部分的歌沒找到）。
  ok,

  /// 這不是 Soundlight 的備份檔。
  badFile,

  /// 這支手機上還找不到任何音樂。
  noLibrary,
}

class RestoreReport {
  const RestoreReport(
    this.status, {
    this.total = 0,
    this.matched = 0,
    this.playlists = 0,
    this.favorites = 0,
    this.clips = 0,
    this.lyrics = 0,
    this.alarms = 0,
    this.plChanges = 0,
    this.songMap = const <int, int>{},
    this.playlistMap = const <String, String>{},
    this.clipMap = const <String, String>{},
  });

  final RestoreStatus status;

  /// 新加進來的鬧鐘有幾個（備份裡有、這支手機上還沒有的）。
  final int alarms;

  /// 播放清單裡新增了幾個東西（新的清單，或加進清單的歌）。
  final int plChanges;

  /// 備份裡的舊編號，對應到這支手機上的新編號（鬧鐘要靠它們找回歌、歌單和片段）。
  final Map<int, int> songMap;
  final Map<String, String> playlistMap;
  final Map<String, String> clipMap;

  /// 同一份報告，只是鬧鐘的數字換成 [n]。
  RestoreReport withAlarms(int n) => RestoreReport(
        status,
        total: total,
        matched: matched,
        playlists: playlists,
        favorites: favorites,
        clips: clips,
        lyrics: lyrics,
        alarms: n,
        plChanges: plChanges,
        songMap: songMap,
        playlistMap: playlistMap,
        clipMap: clipMap,
      );

  /// 這次還原有沒有真的加進任何新東西。
  bool get changedAnything => favorites + clips + lyrics + this.alarms + plChanges > 0;

  /// 備份檔裡有幾首歌、其中幾首在這支手機上找到了。
  final int total;
  final int matched;

  /// 處理了幾個播放清單、新加了幾個最愛、片段、歌詞。
  final int playlists;
  final int favorites;
  final int clips;
  final int lyrics;

  int get missing => total > matched ? total - matched : 0;
}

/// 把 JSON 裡的整數清單讀出來（不是數字的就略過）。
List<int> intList(Object? raw) {
  final List<int> out = <int>[];
  if (raw is List) {
    for (final Object? e in raw) {
      if (e is num) out.add(e.toInt());
    }
  }
  return out;
}

/// JSON 的鍵都是文字，這裡轉回歌曲編號。
int? idOf(Object? key) => int.tryParse('$key');

/// 把使用者的資料整理成備份檔的內容。
/// [keys] 是「這支手機上認得的歌」的身分資料（用歌曲編號當鍵）；認不得的歌不放進備份。
Map<String, dynamic> assembleBackup({
  required String version,
  required int created,
  required Map<int, SongKey> keys,
  required List<int> fav,
  required Map<int, int> counts,
  required List<Map<String, dynamic>> playlists,
  required List<Map<String, dynamic>> clips,
  required Map<int, String> lyrics,
  required Map<String, dynamic> options,
  List<Map<String, dynamic>> alarmList = const <Map<String, dynamic>>[],
  Map<String, dynamic> alarmOptions = const <String, dynamic>{},
}) {
  final Set<int> used = <int>{};

  final List<int> favOut = <int>[];
  for (final int id in fav) {
    if (keys.containsKey(id)) {
      favOut.add(id);
      used.add(id);
    }
  }

  final Map<String, int> countsOut = <String, int>{};
  counts.forEach((int id, int n) {
    if (n > 0 && keys.containsKey(id)) {
      countsOut['$id'] = n;
      used.add(id);
    }
  });

  final List<Map<String, dynamic>> playlistsOut = <Map<String, dynamic>>[];
  for (final Map<String, dynamic> p in playlists) {
    final List<int> ids = <int>[];
    final Object? raw = p['songs'];
    if (raw is List) {
      for (final Object? e in raw) {
        if (e is int && keys.containsKey(e)) {
          ids.add(e);
          used.add(e);
        }
      }
    }
    playlistsOut.add(<String, dynamic>{
      'id': p['id'],
      'name': p['name'],
      'songs': ids,
    });
  }

  final List<Map<String, dynamic>> clipsOut = <Map<String, dynamic>>[];
  for (final Map<String, dynamic> c in clips) {
    final Object? song = c['song'];
    if (song is int && keys.containsKey(song)) {
      clipsOut.add(Map<String, dynamic>.of(c));
      used.add(song);
    }
  }

  final Map<String, String> lyricsOut = <String, String>{};
  lyrics.forEach((int id, String text) {
    if (text.trim().isNotEmpty && keys.containsKey(id)) {
      lyricsOut['$id'] = text;
      used.add(id);
    }
  });

  // 鬧鐘：聲音是歌、歌單或片段的，要確認備份裡有它們；沒有的就換成手機的鬧鈴，免得換手機後鬧鐘沒有聲音。
  final Set<String> playlistIds = <String>{
    for (final Map<String, dynamic> p in playlistsOut) '${p['id']}',
  };
  final Set<String> clipIds = <String>{
    for (final Map<String, dynamic> c in clipsOut) '${c['id']}',
  };
  final List<Map<String, dynamic>> alarmsOut = <Map<String, dynamic>>[];
  for (final Map<String, dynamic> a in alarmList) {
    final Map<String, dynamic> copy = Map<String, dynamic>.of(a);
    final Object? src = copy['source'];
    if (src is String) {
      if (src.startsWith('song:')) {
        final int? sid = int.tryParse(src.substring(5));
        if (sid != null && keys.containsKey(sid)) {
          used.add(sid);
        } else {
          copy['source'] = 'sys';
        }
      } else if (src.startsWith('pl:')) {
        if (!playlistIds.contains(src.substring(3))) copy['source'] = 'sys';
      } else if (src.startsWith('clip:')) {
        if (!clipIds.contains(src.substring(5))) copy['source'] = 'sys';
      }
    }
    alarmsOut.add(copy);
  }

  final Map<String, dynamic> songsOut = <String, dynamic>{};
  for (final int id in used) {
    final SongKey? k = keys[id];
    if (k != null) songsOut['$id'] = k.toJson();
  }

  return <String, dynamic>{
    'app': kBackupApp,
    'format': kBackupFormat,
    'version': version,
    'created': created,
    'songs': songsOut,
    'fav': favOut,
    'counts': countsOut,
    'playlists': playlistsOut,
    'clips': clipsOut,
    'lyrics': lyricsOut,
    'settings': options,
    'alarms': alarmsOut,
    'alarm_opts': alarmOptions,
  };
}

/// 備份裡的鬧鐘要怎麼放進這支手機。
class AlarmPlan {
  const AlarmPlan(this.add, this.total);

  /// 要新增的鬧鐘（還沒有編號）：hour、minute、days、on、source、gradual、bg。
  final List<Map<String, dynamic>> add;

  /// 備份裡一共有幾個鬧鐘。
  final int total;
}

/// 算出備份裡哪些鬧鐘要加進這支手機（只做計算）。
/// 歌、歌單、片段的編號換成這支手機的；找不到的就用手機的鬧鈴。
/// 時間、星期、聲音都一樣的鬧鐘已經有了，不重複加。
AlarmPlan planAlarms({
  required Map<String, dynamic> data,
  required Map<int, int> songMap,
  required Map<String, String> playlistMap,
  required Map<String, String> clipMap,
  required List<Map<String, dynamic>> existing,
}) {
  final Object? raw = data['alarms'];
  if (raw is! List) return const AlarmPlan(<Map<String, dynamic>>[], 0);
  final Set<String> seen = <String>{
    for (final Map<String, dynamic> e in existing)
      '${e['hour']}:${e['minute']}:${e['days']}:${e['source']}:${e['date'] ?? 0}:${e['rem'] == true}:${e['note'] ?? ''}:${e['name'] ?? ''}',
  };
  final List<Map<String, dynamic>> add = <Map<String, dynamic>>[];
  int total = 0;
  for (final Object? item in raw) {
    if (item is! Map) continue;
    final Object? h = item['hour'];
    final Object? m = item['minute'];
    if (h is! num || m is! num) continue;
    final int hh = h.toInt();
    final int mm = m.toInt();
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) continue;
    total++;
    final Object? d = item['days'];
    final int days = d is num ? d.toInt() & 127 : 0;
    final Object? src = item['source'];
    String source = src is String && src.isNotEmpty ? src : 'sys';
    if (source.startsWith('song:')) {
      final int? old = int.tryParse(source.substring(5));
      final int? mapped = old == null ? null : songMap[old];
      source = mapped == null ? 'sys' : 'song:$mapped';
    } else if (source.startsWith('pl:')) {
      final String? mapped = playlistMap[source.substring(3)];
      source = mapped == null ? 'sys' : 'pl:$mapped';
    } else if (source.startsWith('clip:')) {
      final String? mapped = clipMap[source.substring(5)];
      source = mapped == null ? 'sys' : 'clip:$mapped';
    }
    final Object? dt = item['date'];
    final int date = dt is num && dt.toInt() >= 20000101 && dt.toInt() <= 99991231 ? dt.toInt() : 0;
    final String note = item['note'] is String ? (item['note'] as String).trim() : '';
    final String name = item['name'] is String ? (item['name'] as String).trim() : '';
    final bool rem = item['rem'] is bool ? item['rem'] as bool : date > 0;
    if (!seen.add('$hh:$mm:$days:$source:$date:$rem:$note:$name')) continue;
    final Object? bg = item['bg'];
    add.add(<String, dynamic>{
      'date': date,
      'note': note,
      'name': name,
      'rem': rem,
      'hour': hh,
      'minute': mm,
      'days': days,
      'on': item['on'] != false,
      'source': source,
      'gradual': item['gradual'] != false,
      'bg': bg is String && !bg.startsWith('photo:') ? bg : 'sunrise',
    });
  }
  return AlarmPlan(add, total);
}

/// 讀備份檔。不是 Soundlight 的備份（或格式太新）就回傳 null。
Map<String, dynamic>? parseBackup(String text) {
  try {
    final dynamic j = jsonDecode(text.trim());
    if (j is! Map) return null;
    if (j['app'] != kBackupApp) return null;
    final dynamic f = j['format'];
    if (f is! num || f.toInt() < 1 || f.toInt() > kBackupFormat) return null;
    return Map<String, dynamic>.from(j);
  } catch (_) {
    return null;
  }
}

/// 備份檔裡的歌有幾首。
int songTotal(Map<String, dynamic> data) {
  final Object? raw = data['songs'];
  return raw is Map ? raw.length : 0;
}

/// 備份檔裡每一首歌（舊編號），對應到這支手機的哪一首（新編號）。找不到的不會出現在結果裡。
Map<int, int> mapSongs(Map<String, dynamic> data, SongMatcher matcher) {
  final Map<int, int> out = <int, int>{};
  final Object? raw = data['songs'];
  if (raw is Map) {
    raw.forEach((dynamic k, dynamic v) {
      final int? oldId = idOf(k);
      final SongKey? key = SongKey.fromJson(v);
      if (oldId == null || key == null) return;
      final int? newId = matcher.find(key);
      if (newId != null) out[oldId] = newId;
    });
  }
  return out;
}
