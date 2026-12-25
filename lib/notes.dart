// 日記筆記：什麼時候、發生什麼事（文字，也可以附一段自己錄的聲音）。存在手機裡，不上網。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_tools.dart';

/// 筆記的「分頁」（分組）：自己取名字，把筆記搬進去，上面用標籤切換。
class NoteGroup {
  NoteGroup(this.id, this.name);

  final int id;
  String name;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'name': name};

  static NoteGroup? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? name = raw['name'];
    if (id is! num || id <= 0 || name is! String || name.trim().isEmpty) return null;
    return NoteGroup(id.toInt(), name);
  }
}

class NoteItem {
  NoteItem({required this.id, required this.whenMs, this.text = '', this.audio = '', this.group = 0});

  final int id;
  int whenMs;
  String text;

  /// 附的錄音檔完整路徑（沒有就是空字串）。
  String audio;

  /// 放在哪個分頁（[NoteGroup.id]）；0 = 沒有分頁，只在「全部」裡看得到。
  int group;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'when': whenMs,
        'text': text,
        'audio': audio,
        if (group != 0) 'g': group,
      };

  static NoteItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? when = raw['when'];
    if (id is! num || when is! num) return null;
    final Object? t = raw['text'];
    final Object? a = raw['audio'];
    final Object? g = raw['g'];
    return NoteItem(
      id: id.toInt(),
      whenMs: when.toInt(),
      text: t is String ? t : '',
      audio: a is String ? a : '',
      group: g is num ? g.toInt() : 0,
    );
  }
}

final NotesController notes = NotesController();

class NotesController extends ChangeNotifier {
  final List<NoteItem> items = <NoteItem>[];
  final List<NoteGroup> groups = <NoteGroup>[];
  bool _loaded = false;

  static const String _key = 'notes_v1';
  static const String _groupsKey = 'note_groups_v1';

  /// 新的到舊的。
  List<NoteItem> get sorted {
    final List<NoteItem> l = List<NoteItem>.of(items);
    l.sort((NoteItem a, NoteItem b) => b.whenMs.compareTo(a.whenMs));
    return l;
  }

  int newId() {
    int m = 0;
    for (final NoteItem n in items) {
      if (n.id > m) m = n.id;
    }
    final int t = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return t > m ? t : m + 1;
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? s = p.getString(_key);
      if (s != null && s.isNotEmpty) {
        final Object? raw = jsonDecode(s);
        if (raw is List) {
          for (final Object? e in raw) {
            final NoteItem? n = NoteItem.fromJson(e);
            if (n != null) items.add(n);
          }
        }
      }
      final String? g = p.getString(_groupsKey);
      if (g != null && g.isNotEmpty) {
        final Object? raw = jsonDecode(g);
        if (raw is List) {
          for (final Object? e in raw) {
            final NoteGroup? x = NoteGroup.fromJson(e);
            if (x != null) groups.add(x);
          }
        }
      }
      // 分頁被刪掉卻還留在筆記上的編號，當作沒有分頁。
      for (final NoteItem n in items) {
        if (n.group != 0 && groupById(n.group) == null) n.group = 0;
      }
    } catch (_) {
      // 讀不到就當作沒有筆記。
    }
    notifyListeners();
  }

  NoteGroup? groupById(int id) {
    for (final NoteGroup g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// 這個分頁（0 = 全部）裡的筆記，新的到舊的。
  List<NoteItem> inGroup(int group) => sorted.where((NoteItem n) => group == 0 || n.group == group).toList();

  Future<void> _saveGroups() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(_groupsKey, jsonEncode(groups.map((NoteGroup g) => g.toJson()).toList()));
    } catch (_) {
      // 存不到就算了。
    }
  }

  /// 新增一個分頁，回傳它的編號。名字最多 30 個字。
  Future<int> addGroup(String name) async {
    int m = 0;
    for (final NoteGroup g in groups) {
      if (g.id > m) m = g.id;
    }
    final String clean = name.trim();
    final NoteGroup g = NoteGroup(m + 1, clean.length > 30 ? clean.substring(0, 30) : clean);
    groups.add(g);
    notifyListeners();
    await _saveGroups();
    return g.id;
  }

  Future<void> renameGroup(NoteGroup g, String name) async {
    final String clean = name.trim();
    if (clean.isEmpty) return;
    g.name = clean.length > 30 ? clean.substring(0, 30) : clean;
    notifyListeners();
    await _saveGroups();
  }

  /// 刪掉分頁：裡面的筆記不會刪，只是回到「全部」。
  Future<void> removeGroup(NoteGroup g) async {
    groups.remove(g);
    for (final NoteItem n in items) {
      if (n.group == g.id) n.group = 0;
    }
    notifyListeners();
    await _saveGroups();
    await _save();
  }

  /// 把一則筆記搬到某個分頁（0 = 不放任何分頁）。
  Future<void> moveNote(NoteItem n, int group) async {
    n.group = group;
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(items.map((NoteItem n) => n.toJson()).toList()));
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> add(NoteItem n) async {
    items.add(n);
    notifyListeners();
    await _save();
  }

  /// 刪掉一則筆記，附的錄音也一起刪。
  Future<void> remove(NoteItem n) async {
    items.remove(n);
    notifyListeners();
    if (n.audio.isNotEmpty) {
      unawaited(nativeTools.recDelete(n.audio));
    }
    await _save();
  }

  List<NoteItem> onDay(DateTime day) {
    return sorted.where((NoteItem n) {
      final DateTime t = DateTime.fromMillisecondsSinceEpoch(n.whenMs);
      return t.year == day.year && t.month == day.month && t.day == day.day;
    }).toList();
  }
}
