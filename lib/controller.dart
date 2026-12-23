// 這個檔案管「資料和動作」：歌曲清單、我的最愛、播放清單、播放紀錄，還有播放器本身。
// 畫面只負責顯示；需要資料或要做事情時，都來找下面的 app。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SongSort { title, artist, added }

String artistOf(SongModel s) {
  final String? a = s.artist;
  if (a == null || a.isEmpty || a == '<unknown>') return '未知演出者';
  return a;
}

String albumOf(SongModel s) {
  final String? a = s.album;
  if (a == null || a.isEmpty || a == '<unknown>') return '未知專輯';
  return a;
}

int durationMs(SongModel s) => s.duration ?? 0;

int addedAt(SongModel s) => s.dateAdded ?? 0;

/// 使用者自己建立的播放清單。
class UserPlaylist {
  UserPlaylist({required this.id, required this.name, List<int>? songIds})
      : songIds = songIds ?? <int>[];

  final String id;
  String name;
  final List<int> songIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'songs': songIds,
      };

  factory UserPlaylist.fromJson(Map<String, dynamic> j) {
    final List<int> ids = <int>[];
    final dynamic raw = j['songs'];
    if (raw is List) {
      for (final dynamic e in raw) {
        if (e is num) ids.add(e.toInt());
      }
    }
    return UserPlaylist(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      songIds: ids,
    );
  }
}

/// 專輯、演出者、資料夾共用的分組。
class LibGroup {
  LibGroup({required this.key, required this.name, required this.subtitle})
      : songs = <SongModel>[];

  final String key;
  final String name;
  final String subtitle;
  final List<SongModel> songs;
}

/// 整個 App 共用同一個控制器。
final AppController app = AppController();

class AppController extends ChangeNotifier {
  final AudioPlayer player = AudioPlayer();
  final OnAudioQuery _query = OnAudioQuery();
  bool _started = false;

  // ---- 音樂庫 ----
  bool loading = true;
  bool denied = false;
  String? error;
  List<SongModel> songs = <SongModel>[];
  List<SongModel> sorted = <SongModel>[];
  List<LibGroup> albums = <LibGroup>[];
  List<LibGroup> artists = <LibGroup>[];
  List<LibGroup> folders = <LibGroup>[];
  SongSort sortMode = SongSort.title;
  final Map<int, SongModel> _byId = <int, SongModel>{};

  // ---- 使用者資料（存在手機裡）----
  final List<int> _favOrder = <int>[];
  final Set<int> _favSet = <int>{};
  final Map<int, int> _counts = <int, int>{};
  final List<int> _recent = <int>[];
  final List<UserPlaylist> playlists = <UserPlaylist>[];

  // ---- 播放狀態 ----
  List<SongModel> _queue = <SongModel>[];
  SongModel? current;
  int? _lastRecordedId;

  List<SongModel> get queue => _queue;

  // =====================================================================
  // 啟動
  // =====================================================================

  Future<void> init() async {
    if (_started) return;
    _started = true;
    player.sequenceStateStream.listen(_onSequence);
    await _loadPrefs();
    notifyListeners();
    await loadLibrary();
  }

  Future<void> _loadPrefs() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();

      final List<String> fav = p.getStringList('fav') ?? <String>[];
      for (final String e in fav) {
        final int? id = int.tryParse(e);
        if (id != null && _favSet.add(id)) _favOrder.add(id);
      }

      final List<String> rec = p.getStringList('recent') ?? <String>[];
      for (final String e in rec) {
        final int? id = int.tryParse(e);
        if (id != null) _recent.add(id);
      }

      final String? counts = p.getString('counts');
      if (counts != null && counts.isNotEmpty) {
        final dynamic decoded = jsonDecode(counts);
        if (decoded is Map) {
          decoded.forEach((dynamic k, dynamic v) {
            final int? id = int.tryParse(k.toString());
            if (id != null && v is num) _counts[id] = v.toInt();
          });
        }
      }

      final String? pl = p.getString('playlists');
      if (pl != null && pl.isNotEmpty) {
        final dynamic decoded = jsonDecode(pl);
        if (decoded is List) {
          for (final dynamic item in decoded) {
            if (item is Map) {
              playlists.add(
                UserPlaylist.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      }

      final int? sortIdx = p.getInt('sort');
      if (sortIdx != null && sortIdx >= 0 && sortIdx < SongSort.values.length) {
        sortMode = SongSort.values[sortIdx];
      }
    } catch (_) {
      // 讀不到就當作第一次使用，不影響播放。
    }
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setStringList(
        'fav',
        _favOrder.map((int e) => e.toString()).toList(),
      );
      await p.setStringList(
        'recent',
        _recent.map((int e) => e.toString()).toList(),
      );
      final Map<String, int> counts = <String, int>{};
      _counts.forEach((int k, int v) {
        counts[k.toString()] = v;
      });
      await p.setString('counts', jsonEncode(counts));
      await p.setString(
        'playlists',
        jsonEncode(playlists.map((UserPlaylist e) => e.toJson()).toList()),
      );
      await p.setInt('sort', sortMode.index);
    } catch (_) {
      // 存不到就算了，下次再存。
    }
  }

  // =====================================================================
  // 讀取手機裡的音樂
  // =====================================================================

  Future<void> loadLibrary({bool silent = false}) async {
    if (!silent) {
      loading = true;
      denied = false;
      error = null;
      notifyListeners();
    }
    try {
      // Android 13 以上用「音樂和音訊」權限，舊版本用儲存空間權限。
      PermissionStatus status = await Permission.audio.request();
      if (!status.isGranted) {
        status = await Permission.storage.request();
      }
      if (!status.isGranted) {
        loading = false;
        denied = true;
        notifyListeners();
        return;
      }
      final List<SongModel> all = await _query.querySongs(
        sortType: SongSortType.TITLE,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
      );
      songs = all
          .where((SongModel s) => (s.isMusic ?? true) && s.uri != null)
          .toList();
      _byId.clear();
      for (final SongModel s in songs) {
        _byId[s.id] = s;
      }
      _rebuildDerived();
      loading = false;
      denied = false;
      error = null;
    } catch (e) {
      loading = false;
      error = '$e';
    }
    notifyListeners();
  }

  void setSort(SongSort mode) {
    sortMode = mode;
    _rebuildDerived();
    notifyListeners();
    unawaited(_save());
  }

  List<SongModel> _sortedBy(SongSort mode) {
    final List<SongModel> list = List<SongModel>.of(songs);
    switch (mode) {
      case SongSort.title:
        list.sort(
          (SongModel a, SongModel b) =>
              a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
      case SongSort.artist:
        list.sort((SongModel a, SongModel b) {
          final int c =
              artistOf(a).toLowerCase().compareTo(artistOf(b).toLowerCase());
          if (c != 0) return c;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
        break;
      case SongSort.added:
        list.sort(
          (SongModel a, SongModel b) => addedAt(b).compareTo(addedAt(a)),
        );
        break;
    }
    return list;
  }

  void _rebuildDerived() {
    sorted = _sortedBy(sortMode);
    final List<SongModel> byTitle = _sortedBy(SongSort.title);

    albums = _group(
      byTitle,
      (SongModel s) => s.albumId != null ? 'id${s.albumId}' : 'n${albumOf(s)}',
      (SongModel s) => albumOf(s),
      (SongModel s) => artistOf(s),
    );
    for (final LibGroup g in albums) {
      g.songs.sort((SongModel a, SongModel b) {
        final int t = (a.track ?? 0).compareTo(b.track ?? 0);
        if (t != 0) return t;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    }

    artists = _group(
      byTitle,
      (SongModel s) => artistOf(s),
      (SongModel s) => artistOf(s),
      (SongModel s) => '',
    );

    folders = _group(
      byTitle,
      (SongModel s) => _dirOf(s),
      (SongModel s) => _baseName(_dirOf(s)),
      (SongModel s) => _dirOf(s),
    );
  }

  List<LibGroup> _group(
    List<SongModel> list,
    String Function(SongModel) keyOf,
    String Function(SongModel) nameOf,
    String Function(SongModel) subOf,
  ) {
    final Map<String, LibGroup> map = <String, LibGroup>{};
    for (final SongModel s in list) {
      final String k = keyOf(s);
      LibGroup? g = map[k];
      if (g == null) {
        g = LibGroup(key: k, name: nameOf(s), subtitle: subOf(s));
        map[k] = g;
      }
      g.songs.add(s);
    }
    final List<LibGroup> out = map.values.toList();
    out.sort(
      (LibGroup a, LibGroup b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return out;
  }

  String _dirOf(SongModel s) {
    final String path = s.data;
    final int i = path.lastIndexOf('/');
    if (i <= 0) return '/';
    return path.substring(0, i);
  }

  String _baseName(String dir) {
    final int i = dir.lastIndexOf('/');
    if (i < 0 || i == dir.length - 1) return dir.isEmpty ? '/' : dir;
    return dir.substring(i + 1);
  }

  // =====================================================================
  // 我的最愛、最近播放、最常播放、最近新增
  // =====================================================================

  List<SongModel> _mapIds(List<int> ids) {
    final List<SongModel> out = <SongModel>[];
    for (final int id in ids) {
      final SongModel? s = _byId[id];
      if (s != null) out.add(s);
    }
    return out;
  }

  List<SongModel> get favouriteSongs => _mapIds(_favOrder);

  List<SongModel> get recentSongs => _mapIds(_recent);

  List<SongModel> get mostPlayedSongs {
    final List<SongModel> list =
        songs.where((SongModel s) => (_counts[s.id] ?? 0) > 0).toList();
    list.sort(
      (SongModel a, SongModel b) =>
          (_counts[b.id] ?? 0).compareTo(_counts[a.id] ?? 0),
    );
    return list.length > 100 ? list.sublist(0, 100) : list;
  }

  List<SongModel> get recentlyAddedSongs {
    final List<SongModel> list = _sortedBy(SongSort.added);
    return list.length > 100 ? list.sublist(0, 100) : list;
  }

  bool isFav(int id) => _favSet.contains(id);

  void toggleFav(SongModel s) {
    if (_favSet.remove(s.id)) {
      _favOrder.remove(s.id);
    } else {
      _favSet.add(s.id);
      _favOrder.insert(0, s.id);
    }
    notifyListeners();
    unawaited(_save());
  }

  void _recordPlay(SongModel s) {
    if (_lastRecordedId == s.id) return;
    _lastRecordedId = s.id;
    _counts[s.id] = (_counts[s.id] ?? 0) + 1;
    _recent.remove(s.id);
    _recent.insert(0, s.id);
    if (_recent.length > 100) {
      _recent.removeRange(100, _recent.length);
    }
    unawaited(_save());
  }

  // =====================================================================
  // 自訂播放清單
  // =====================================================================

  List<SongModel> songsOfPlaylist(UserPlaylist p) => _mapIds(p.songIds);

  UserPlaylist createPlaylist(String name) {
    final UserPlaylist p = UserPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
    );
    playlists.add(p);
    notifyListeners();
    unawaited(_save());
    return p;
  }

  void renamePlaylist(UserPlaylist p, String name) {
    final String n = name.trim();
    if (n.isEmpty) return;
    p.name = n;
    notifyListeners();
    unawaited(_save());
  }

  void deletePlaylist(UserPlaylist p) {
    playlists.remove(p);
    notifyListeners();
    unawaited(_save());
  }

  /// 回傳 false 代表這首歌本來就在清單裡。
  bool addToPlaylist(UserPlaylist p, SongModel s) {
    if (p.songIds.contains(s.id)) return false;
    p.songIds.add(s.id);
    notifyListeners();
    unawaited(_save());
    return true;
  }

  void removeFromPlaylist(UserPlaylist p, SongModel s) {
    p.songIds.remove(s.id);
    notifyListeners();
    unawaited(_save());
  }

  // =====================================================================
  // 播放
  // =====================================================================

  void _onSequence(SequenceState? state) {
    final Object? tag = state?.currentSource?.tag;
    if (tag is! MediaItem) return;
    final int? id = int.tryParse(tag.id);
    if (id == null) return;
    final SongModel? song = _byId[id];
    if (song == null) return;
    if (current?.id == song.id) return;
    current = song;
    _recordPlay(song);
    notifyListeners();
  }

  /// 以 list 當作播放佇列，從第 index 首開始播。
  /// shuffle 為 null 代表維持目前的隨機設定。
  Future<bool> playQueue(
    List<SongModel> list,
    int index, {
    bool? shuffle,
  }) async {
    if (list.isEmpty || index < 0 || index >= list.length) return false;
    try {
      _queue = List<SongModel>.of(list);
      final List<AudioSource> children = <AudioSource>[];
      for (final SongModel s in _queue) {
        children.add(
          AudioSource.uri(
            Uri.parse(s.uri!),
            tag: MediaItem(
              id: s.id.toString(),
              title: s.title,
              artist: artistOf(s),
              album: s.album,
            ),
          ),
        );
      }
      if (shuffle != null) {
        await player.setShuffleModeEnabled(shuffle);
      }
      await player.setAudioSource(
        ConcatenatingAudioSource(children: children),
        initialIndex: index,
      );
      if (shuffle == true) {
        await player.shuffle();
      }
      unawaited(player.play());
      return true;
    } catch (_) {
      return false;
    }
  }

  void togglePlay() {
    if (player.playing) {
      unawaited(player.pause());
    } else {
      unawaited(player.play());
    }
  }

  void next() {
    unawaited(player.seekToNext());
  }

  void previous() {
    if (player.position.inSeconds > 3 || !player.hasPrevious) {
      unawaited(player.seek(Duration.zero));
    } else {
      unawaited(player.seekToPrevious());
    }
  }

  Future<void> jumpTo(int index) async {
    await player.seek(Duration.zero, index: index);
    unawaited(player.play());
  }

  Future<void> toggleShuffle() async {
    final bool enable = !player.shuffleModeEnabled;
    if (enable) {
      await player.shuffle();
    }
    await player.setShuffleModeEnabled(enable);
  }

  Future<void> cycleRepeat() async {
    switch (player.loopMode) {
      case LoopMode.off:
        await player.setLoopMode(LoopMode.all);
        break;
      case LoopMode.all:
        await player.setLoopMode(LoopMode.one);
        break;
      case LoopMode.one:
        await player.setLoopMode(LoopMode.off);
        break;
    }
  }
}
