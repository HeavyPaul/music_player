// 影片、錄音、相片的「最近刪除」：刪掉的先放進垃圾桶，約 30 天後才真的清掉，期間可以回復。
//   影片、相片：放進手機的系統垃圾桶（跟歌一樣），這裡記下是哪些。
//   錄音：App 自己的資料夾裡有一個隱藏的垃圾桶資料夾，原生端管理。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'video_library.dart';

const int kFileTrashKeepMs = 30 * 24 * 60 * 60 * 1000;

class TrashedFile {
  TrashedFile({required this.kind, required this.id, required this.path, required this.title, required this.at});

  /// 'video'、'photo'、'rec'
  final String kind;

  /// 影片、相片的系統編號；錄音是 0。
  final int id;

  /// 錄音在垃圾桶裡的檔案位置；影片、相片是空字串。
  final String path;
  final String title;
  final int at;

  int daysLeft(int nowMs) {
    final int left = at + kFileTrashKeepMs - nowMs;
    if (left <= 0) return 0;
    return (left + 86400000 - 1) ~/ 86400000;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{'k': kind, 'id': id, 'p': path, 't': title, 'a': at};

  static TrashedFile? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? k = j['k'];
    final Object? id = j['id'];
    final Object? t = j['t'];
    final Object? a = j['a'];
    if (k is! String || id is! num || t is! String || a is! num) return null;
    return TrashedFile(kind: k, id: id.toInt(), path: j['p'] is String ? j['p'] as String : '', title: t, at: a.toInt());
  }
}

class FileTrash extends ChangeNotifier {
  final List<TrashedFile> items = <TrashedFile>[];
  bool _loaded = false;

  Future<void> load() async {
    final List<TrashedFile> media = <TrashedFile>[];
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final Object? raw = jsonDecode(p.getString('trash_files') ?? '[]');
      if (raw is List) {
        for (final Object? x in raw) {
          final TrashedFile? t = TrashedFile.fromJson(x);
          if (t != null) media.add(t);
        }
      }
    } catch (_) {
      // 讀不到就當作沒有。
    }
    final int now = DateTime.now().millisecondsSinceEpoch;
    media.removeWhere((TrashedFile t) => t.daysLeft(now) <= 0);
    final List<TrashedFile> recs = await _loadRecs();
    items
      ..clear()
      ..addAll(media)
      ..addAll(recs)
      ..sort((TrashedFile a, TrashedFile b) => b.at.compareTo(a.at));
    _loaded = true;
    notifyListeners();
  }

  Future<void> ensureLoaded() async {
    if (!_loaded) await load();
  }

  Future<List<TrashedFile>> _loadRecs() async {
    final List<TrashedFile> out = <TrashedFile>[];
    for (final RecTrashEntry r in await nativeTools.recTrashList()) {
      out.add(TrashedFile(kind: 'rec', id: 0, path: r.path, title: r.name, at: r.at));
    }
    return out;
  }

  Future<void> _saveMedia() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> list = <Map<String, dynamic>>[
        for (final TrashedFile t in items)
          if (t.kind != 'rec') t.toJson(),
      ];
      await p.setString('trash_files', jsonEncode(list));
    } catch (_) {
      // 存不到就算了。
    }
  }

  int get count => items.length;

  /// 影片或相片已經被系統移進垃圾桶了：記下來。
  Future<void> addMedia(String kind, int id, String title) async {
    await ensureLoaded();
    items.removeWhere((TrashedFile t) => t.kind == kind && t.id == id);
    items.insert(0, TrashedFile(kind: kind, id: id, path: '', title: title, at: DateTime.now().millisecondsSinceEpoch));
    notifyListeners();
    await _saveMedia();
    _logDeleted(kind, id, title, '');
  }

  /// 錄音移進垃圾桶。成功回傳 true。
  Future<bool> trashRecording(String path, String name) async {
    final bool ok = await nativeTools.recTrash(path);
    if (!ok) return false;
    await load();
    final int slash = path.lastIndexOf('/');
    final String fileName = slash >= 0 ? path.substring(slash + 1) : path;
    _logDeleted('rec', 0, name, fileName.endsWith('.m4a') ? fileName.substring(0, fileName.length - 4) : fileName);
    return true;
  }

  /// 記一則「移到最近刪除」：記下是哪一個，點開才能回復。
  void _logDeleted(String kind, int id, String name, String recName) {
    ActivityLog.instance.add(
      ActKind.deleted,
      trNow('file_trashed', <String, String>{'name': name}),
      go: 'trash',
      steps: <String>[kind, '$id', name, recName],
    );
  }

  /// 在垃圾桶裡找：影片／相片用編號找，錄音用原本的名字找。
  TrashedFile? find(String kind, {int id = 0, String name = ''}) {
    for (final TrashedFile t in items) {
      if (t.kind != kind) continue;
      if (kind == 'rec' ? (t.title == name || '${t.title}.m4a' == name || t.title == '$name.m4a') : t.id == id) return t;
    }
    return null;
  }

  /// 回復。影片、相片系統會跳出確認視窗。成功回傳 true。
  Future<bool> restore(TrashedFile t) async {
    bool ok = false;
    if (t.kind == 'rec') {
      ok = await nativeTools.recRestore(t.path);
    } else {
      final MediaOutcome r = t.kind == 'video'
          ? await nativeTools.restoreVideos(<int>[t.id])
          : await nativeTools.restoreImages(<int>[t.id]);
      ok = r == MediaOutcome.ok;
    }
    if (ok) {
      items.remove(t);
      notifyListeners();
      await _saveMedia();
      if (t.kind == 'rec') await load();
      if (t.kind == 'video') await videos.load(silent: true);
    }
    return ok;
  }

  /// 永久刪除。影片、相片系統會跳出確認視窗。
  Future<bool> deleteForever(TrashedFile t) async {
    bool ok = false;
    if (t.kind == 'rec') {
      ok = await nativeTools.recPurge(t.path);
    } else {
      final MediaOutcome r = t.kind == 'video'
          ? await nativeTools.deleteVideos(<int>[t.id])
          : await nativeTools.deleteImages(<int>[t.id]);
      ok = r == MediaOutcome.ok;
    }
    if (ok) {
      items.remove(t);
      notifyListeners();
      await _saveMedia();
    }
    return ok;
  }
}

final FileTrash fileTrash = FileTrash();
