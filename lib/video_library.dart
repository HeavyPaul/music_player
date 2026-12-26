// 這個檔案管「手機裡的影片清單」。
// 影片清單和縮圖是跟 Android 系統的媒體庫要的（原生程式在 android 資料夾，
// 由 tools/patch_android.py 自動放進去），所以這裡用一條「管道」（MethodChannel）跟它說話。

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'util.dart' show prettyName;

enum VideoSort { added, title, duration, size }

class VideoItem {
  const VideoItem({
    required this.id,
    required this.title,
    required this.durationMs,
    required this.sizeBytes,
    required this.width,
    required this.height,
    required this.addedSec,
    required this.folder,
    required this.path,
  });

  final int id;
  final String title;
  final int durationMs;
  final int sizeBytes;
  final int width;
  final int height;
  final int addedSec;
  final String folder;
  final String path;

  /// 系統媒體庫給每部影片的網址，播放器用它開檔案。
  String get uri => 'content://media/external/video/media/$id';
}

final VideoLibrary videos = VideoLibrary();

/// 「哪些影片能合在一起」：在背景一批一批讀影片的格式，讀到的記起來。只有在選影片要合併時才會用到。
final VideoFormats videoFormats = VideoFormats();

class VideoFormats extends ChangeNotifier {
  final Map<String, String> _keys = <String, String>{};
  final Set<String> _skipped = <String>{};
  int _round = 0;

  static String _slot(VideoItem v) => '${v.id}:${v.sizeBytes}';

  /// 這支影片的格式文字。還沒讀到是 null；讀不到這個檔案是空字串。文字一樣的影片才能合併。
  String? keyOf(VideoItem v) => _keys[_slot(v)];

  /// 不再讀了（離開多選的時候）。
  void stop() {
    _round += 1;
  }

  /// 把 [list] 裡還沒讀過的影片照順序讀一讀（一次 6 支，讀完一批畫面就更新一次）。
  /// 再呼叫一次會接替上一次的工作。
  Future<void> probe(List<VideoItem> list) async {
    final int mine = ++_round;
    final List<VideoItem> todo = <VideoItem>[
      for (final VideoItem v in list)
        if (!_keys.containsKey(_slot(v)) && !_skipped.contains(_slot(v))) v,
    ];
    for (int i = 0; i < todo.length; i += 6) {
      if (mine != _round) return;
      final int end = i + 6 < todo.length ? i + 6 : todo.length;
      final List<VideoItem> chunk = todo.sublist(i, end);
      final List<String> got = await nativeTools.videoFormatKeys(<int>[for (final VideoItem v in chunk) v.id]);
      if (mine != _round) return;
      if (got.length != chunk.length) {
        // 原生沒有答：這幾支當作「不知道」，這次不再問（最後合併前原生還會再檢查一次）。
        for (final VideoItem v in chunk) {
          _skipped.add(_slot(v));
        }
        continue;
      }
      for (int k = 0; k < chunk.length; k++) {
        _keys[_slot(chunk[k])] = got[k];
      }
      notifyListeners();
    }
  }
}

class VideoLibrary extends ChangeNotifier {
  static const MethodChannel _ch = MethodChannel('soundlight/media');

  bool loading = false;
  bool denied = false;

  /// Android 14 以上：使用者只選了「部分影片」，App 只看得到那幾部。
  bool limited = false;
  bool loaded = false;
  String? error;
  List<VideoItem> items = <VideoItem>[];
  VideoSort sortMode = VideoSort.added;

  final Map<String, Uint8List?> _thumbs = <String, Uint8List?>{};
  final Map<String, Future<Uint8List?>> _pending =
      <String, Future<Uint8List?>>{};

  int _int(dynamic v) => v is num ? v.toInt() : 0;

  String _str(dynamic v) => v == null ? '' : v.toString();

  /// 使用者自己改的影片名稱（只改 App 裡顯示的，不動手機裡的檔案）。
  final Map<int, String> _titles = <int, String>{};

  Future<void> _loadTitles() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final Object? t = jsonDecode(p.getString('video_titles') ?? '{}');
      _titles.clear();
      if (t is Map) {
        t.forEach((Object? k, Object? v) {
          final int? id = int.tryParse('$k');
          if (id != null && v is String && v.trim().isNotEmpty) _titles[id] = v;
        });
      }
    } catch (_) {
      // 壞掉就當作沒改過。
    }
  }

  /// 改影片名。空白代表還原成原本的名字。
  Future<void> renameVideo(VideoItem v, String title) async {
    final String t = title.trim();
    if (t.isNotEmpty) ActivityLog.instance.noteItemRename(v.title, t, key: 'v:${v.id}');
    if (t.isEmpty) {
      _titles.remove(v.id);
    } else {
      _titles[v.id] = t;
    }
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'video_titles',
        jsonEncode(_titles.map((int k, String s) => MapEntry<String, String>('$k', s))),
      );
    } catch (_) {
      // 存不到就算了。
    }
    await load(silent: true);
  }

  /// 影片真的刪掉之後：忘掉自訂名稱，重新讀清單。
  Future<void> forgetVideo(VideoItem v) async {
    if (_titles.remove(v.id) != null) {
      try {
        final SharedPreferences p = await SharedPreferences.getInstance();
        await p.setString(
          'video_titles',
          jsonEncode(_titles.map((int k, String s) => MapEntry<String, String>('$k', s))),
        );
      } catch (_) {
        // 存不到就算了。
      }
    }
    await load(silent: true);
  }

  Future<List<VideoItem>> _query() async {
    await _loadTitles();
    final List<dynamic>? raw =
        await _ch.invokeMethod<List<dynamic>>('listVideos');
    final List<VideoItem> out = <VideoItem>[];
    if (raw == null) return out;
    for (final dynamic e in raw) {
      if (e is! Map) continue;
      final int id = _int(e['id']);
      if (id <= 0) continue;
      out.add(
        VideoItem(
          id: id,
          title: _titles[id] ?? _str(e['title']),
          durationMs: _int(e['duration']),
          sizeBytes: _int(e['size']),
          width: _int(e['width']),
          height: _int(e['height']),
          addedSec: _int(e['added']),
          folder: _str(e['folder']),
          path: _str(e['path']),
        ),
      );
    }
    return out;
  }

  bool _again = false;

  /// 讀影片清單。正在讀的時候又有人要讀（例如剛合併好一支新影片），不會被丟掉：這一輪結束後再讀一次。
  Future<void> load({bool silent = false}) async {
    if (loading) {
      _again = true;
      return;
    }
    await _loadOnce(silent);
    while (_again) {
      _again = false;
      await _loadOnce(true);
    }
  }

  Future<void> _loadOnce(bool silent) async {
    loading = true;
    if (!silent) {
      denied = false;
      error = null;
      notifyListeners();
    }
    try {
      // Android 13 以上用「影片」權限，舊版本用儲存空間權限。
      // 背景重新整理（silent）只看目前的狀態，不再跳出詢問，免得每次回到 App 都被問一次。
      PermissionStatus status =
          silent ? await Permission.videos.status : await Permission.videos.request();
      if (!status.isGranted && !status.isLimited) {
        status = silent ? await Permission.storage.status : await Permission.storage.request();
      }
      limited = status.isLimited;
      if (!status.isGranted && !status.isLimited) {
        loading = false;
        denied = true;
        notifyListeners();
        return;
      }
      List<VideoItem> list;
      try {
        list = await _query();
      } on PlatformException catch (e) {
        if (e.code != 'permission') rethrow;
        // 舊版 Android：影片權限不適用，改要儲存空間權限再試一次。
        final PermissionStatus s2 = await Permission.storage.request();
        if (!s2.isGranted) {
          loading = false;
          denied = true;
          notifyListeners();
          return;
        }
        list = await _query();
      }
      items = list;
      _applySort();
      loaded = true;
      denied = false;
      error = null;
      unawaited(_noteNewVideos());
    } catch (e) {
      error = '$e';
    }
    loading = false;
    notifyListeners();
  }

  /// 有新影片（拍的、剪出來的、合併出來的、複製進來的）就在「活動」的歷史記錄記一則通知（有小紅框）。
  /// 第一次只記下現況，不通知。
  Future<void> _noteNewVideos() async {
    final List<int> fresh = await ActivityLog.instance.noteVideos(<int>[for (final VideoItem v in items) v.id]);
    if (fresh.isEmpty) return;
    final Map<int, VideoItem> byId = <int, VideoItem>{for (final VideoItem v in items) v.id: v};
    final List<String> names = <String>[
      for (final int i in fresh.take(3))
        if (byId[i] != null) prettyName(byId[i]!.title),
    ];
    if (names.isEmpty) return;
    final String? made = fresh.length == 1 ? ActivityLog.instance.takeMade(video: true) : null;
    ActivityLog.instance.add(
      ActKind.added,
      made != null
          ? '${trNow(made)}: ${names.first}'
          : fresh.length == 1
          ? trNow('act_new_video', <String, String>{'name': names.first})
          : trNow('act_new_videos', <String, String>{'n': '${fresh.length}', 'names': names.join(', ')}),
      videoIds: fresh.take(20).toList(),
    );
  }

  void setSort(VideoSort mode) {
    sortMode = mode;
    _applySort();
    notifyListeners();
  }

  void _applySort() {
    final List<VideoItem> list = List<VideoItem>.of(items);
    switch (sortMode) {
      case VideoSort.added:
        list.sort((VideoItem a, VideoItem b) => b.addedSec.compareTo(a.addedSec));
        break;
      case VideoSort.title:
        list.sort(
          (VideoItem a, VideoItem b) =>
              a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
      case VideoSort.duration:
        list.sort(
          (VideoItem a, VideoItem b) => b.durationMs.compareTo(a.durationMs),
        );
        break;
      case VideoSort.size:
        list.sort(
          (VideoItem a, VideoItem b) => b.sizeBytes.compareTo(a.sizeBytes),
        );
        break;
    }
    items = list;
  }

  /// 影片縮圖（JPEG）。拿不到就是 null。
  Future<Uint8List?> thumb(int id, int w, int h) {
    final String key = '${id}_${w}x$h';
    if (_thumbs.containsKey(key)) {
      return Future<Uint8List?>.value(_thumbs[key]);
    }
    final Future<Uint8List?>? running = _pending[key];
    if (running != null) return running;
    final Future<Uint8List?> job = _loadThumb(key, id, w, h);
    _pending[key] = job;
    return job;
  }

  Uint8List? peekThumb(int id, int w, int h) => _thumbs['${id}_${w}x$h'];

  Future<Uint8List?> _loadThumb(String key, int id, int w, int h) async {
    Uint8List? bytes;
    try {
      bytes = await _ch.invokeMethod<Uint8List>(
        'thumb',
        <String, dynamic>{'id': id, 'w': w, 'h': h},
      );
      if (bytes != null && bytes.isEmpty) bytes = null;
    } catch (_) {
      bytes = null;
    }
    if (_thumbs.length > 240) _thumbs.clear();
    _thumbs[key] = bytes;
    _pending.remove(key);
    return bytes;
  }

  /// 看影片時讓螢幕不要自動變暗。
  Future<void> keepScreenOn(bool on) async {
    try {
      await _ch.invokeMethod<void>('keepScreenOn', <String, dynamic>{'on': on});
    } catch (_) {
      // 不支援就算了，只是螢幕可能會自己變暗。
    }
  }
}

String fmtBytes(int bytes) {
  if (bytes <= 0) return '';
  const List<String> units = <String>['B', 'KB', 'MB', 'GB'];
  double v = bytes.toDouble();
  int u = 0;
  while (v >= 1024 && u < units.length - 1) {
    v /= 1024;
    u += 1;
  }
  final String text = u >= 2 ? v.toStringAsFixed(1) : v.toStringAsFixed(0);
  return '$text ${units[u]}';
}
