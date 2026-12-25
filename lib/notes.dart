// 日記筆記：什麼時候、發生什麼事（文字，也可以附一段自己錄的聲音）。存在手機裡，不上網。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_tools.dart';

class NoteItem {
  NoteItem({required this.id, required this.whenMs, this.text = '', this.audio = ''});

  final int id;
  int whenMs;
  String text;

  /// 附的錄音檔完整路徑（沒有就是空字串）。
  String audio;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'when': whenMs, 'text': text, 'audio': audio};

  static NoteItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? when = raw['when'];
    if (id is! num || when is! num) return null;
    final Object? t = raw['text'];
    final Object? a = raw['audio'];
    return NoteItem(
      id: id.toInt(),
      whenMs: when.toInt(),
      text: t is String ? t : '',
      audio: a is String ? a : '',
    );
  }
}

final NotesController notes = NotesController();

class NotesController extends ChangeNotifier {
  final List<NoteItem> items = <NoteItem>[];
  bool _loaded = false;

  static const String _key = 'notes_v1';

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
    } catch (_) {
      // 讀不到就當作沒有筆記。
    }
    notifyListeners();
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
