// 播放記錄（debug）：播放器的狀態變化、錯誤、自動恢復、錄音開始／結束，都記在這裡。
// 設定 > 播放記錄 可以看、可以複製。音樂停掉或卡住的時候，把它貼給開發者，就能找到真正的原因。
// 只留最近 400 行，存在手機裡，App 重開之後還看得到。

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';

/// 整個 App 共用同一份播放記錄。
final PlayLog playLog = PlayLog();

class PlayLog extends ChangeNotifier {
  static const int _max = 400;
  static const String _key = 'play_log_v1';

  final List<String> _lines = <String>[]; // 最舊的在最前面
  Timer? _saveTimer;

  List<String> get lines => _lines;

  String get text => '$kAppName $kAppVersion\n${_lines.join('\n')}';

  /// 啟動時呼叫一次：把上次留下的記錄接回來。
  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final List<String>? old = p.getStringList(_key);
      if (old != null && old.isNotEmpty) {
        _lines.insertAll(0, old);
        if (_lines.length > _max) _lines.removeRange(0, _lines.length - _max);
        notifyListeners();
      }
    } catch (_) {
      // 讀不到就從空的開始。
    }
  }

  void add(String msg) {
    final DateTime n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final String ms = n.millisecond.toString().padLeft(3, '0');
    _lines.add('${two(n.month)}/${two(n.day)} ${two(n.hour)}:${two(n.minute)}:${two(n.second)}.$ms  $msg');
    if (_lines.length > _max) _lines.removeRange(0, _lines.length - _max);
    notifyListeners();
    _saveTimer ??= Timer(const Duration(seconds: 2), () {
      _saveTimer = null;
      unawaited(_save());
    });
  }

  /// 這首歌的檔案資訊（檔案還在不在、多大）。載入失敗或卡住的時候記一下，方便找原因。
  Future<void> addSongInfo(SongModel s) async {
    try {
      final String path = s.data;
      final File f = File(path);
      final bool ex = await f.exists();
      final int len = ex ? await f.length() : 0;
      add('song ${s.id} "${s.title}" ext=${s.fileExtension} dur=${s.duration}ms fileExists=$ex fileSize=$len path=$path');
    } catch (e) {
      add('song ${s.id}: could not read file info ($e)');
    }
  }

  void clear() {
    _lines.clear();
    notifyListeners();
    unawaited(_save());
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setStringList(_key, List<String>.of(_lines));
    } catch (_) {
      // 存不到就算了。
    }
  }
}

void openPlayLog(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const PlayLogPage()),
  );
}

class PlayLogPage extends StatelessWidget {
  const PlayLogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: playLog,
            builder: (BuildContext c, Widget? child) {
              final List<String> shown = playLog.lines.reversed.toList();
              return Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textHi, size: 20),
                          onPressed: () => Navigator.of(c).maybePop(),
                        ),
                        Expanded(
                          child: Text(
                            c.tr('playlog_title'),
                            style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: playLog.text));
                            if (c.mounted) showToast(c, c.tr('playlog_copied'));
                          },
                          child: Text(c.tr('playlog_copy'), style: const TextStyle(color: AppColors.pink)),
                        ),
                        TextButton(
                          onPressed: playLog.clear,
                          child: Text(c.tr('act_clear'), style: const TextStyle(color: AppColors.textMid)),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Text(
                      c.tr('playlog_sub'),
                      style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(
                            child: Text(
                              c.tr('playlog_empty'),
                              style: const TextStyle(color: AppColors.textLow, fontSize: 14),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            itemCount: shown.length,
                            itemBuilder: (BuildContext c2, int i) => Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text(
                                shown[i],
                                style: const TextStyle(color: AppColors.textMid, fontSize: 11.5, height: 1.3),
                              ),
                            ),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
