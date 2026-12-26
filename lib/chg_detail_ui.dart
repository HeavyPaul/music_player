// 換鈴聲、換語言、換頭像：在通知留一則紀錄，點開看「什麼時候、從什麼換成什麼」，並可以「換回來」。
// 紀錄放在 steps：[種類, 原本的值, 現在的值, 原本的名字, 現在的名字, 補充(鈴聲的種類)]。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'bg_job.dart' show noteFail;
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'settings.dart';
import 'sheets.dart';
import 'theme.dart';
import 'video_library.dart';

const String kChgGo = 'chg';

/// 記一則「換了什麼」的通知。
void noteChange(
  String type,
  String title, {
  String from = '',
  String to = '',
  String fromShown = '',
  String toShown = '',
  String extra = '',
}) {
  ActivityLog.instance.add(
    ActKind.job,
    title,
    go: kChgGo,
    steps: <String>[type, from, to, fromShown, toShown, extra],
  );
}

String langNameOf(String code) {
  for (final AppLang l in kLanguages) {
    if (l.code == code) return l.name;
  }
  return code;
}

/// 換語言：[from] 是換之前的語言代號。
void noteLangChanged(String from, String to) {
  if (from == to) return;
  noteChange(
    'lang',
    trNow('chg_lang', <String, String>{'n': langNameOf(to)}),
    from: from,
    to: to,
    fromShown: langNameOf(from),
    toShown: langNameOf(to),
  );
}

/// 換頭像：[from]、[to] 是圖檔路徑，空字串代表小貓。
void noteAvatarChanged(String from, String to) {
  if (from == to) return;
  noteChange(
    'avatar',
    trNow(to.isEmpty ? 'chg_avatar_cat' : 'chg_avatar'),
    from: from,
    to: to,
    fromShown: from.isEmpty ? trNow('chg_cat') : '',
    toShown: to.isEmpty ? trNow('chg_cat') : '',
  );
}

String _ringKey(String kind) =>
    kind == 'notification' ? 'chg_ring_notif' : (kind == 'alarm' ? 'chg_ring_alarm' : 'chg_ring_phone');

/// 換鈴聲成功之後呼叫：記下這一種上一次從 SoundLife 設的是什麼，才能換回來。
Future<void> noteRingChanged({int? songId, String? path, required String kind, required String title}) async {
  String prev = '';
  String prevTitle = '';
  final String now = jsonEncode(<String, Object?>{'songId': songId, 'path': path, 'title': title});
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    prev = p.getString('rt_last_$kind') ?? '';
    await p.setString('rt_last_$kind', now);
    if (prev.isNotEmpty) {
      final Object? j = jsonDecode(prev);
      if (j is Map && j['title'] is String) prevTitle = j['title'] as String;
    }
  } catch (_) {
    // 讀不到上一次的就當作沒有（那就不能換回來）。
  }
  noteChange(
    'ring',
    trNow(_ringKey(kind), <String, String>{'n': title}),
    from: prev,
    to: now,
    fromShown: prevTitle,
    toShown: title,
    extra: kind,
  );
}

Future<void> showChangeDetail(BuildContext context, ActEvent e) {
  return showAppSheet<void>(context, (BuildContext sc) => _ChgDetail(event: e));
}

class _ChgDetail extends StatefulWidget {
  const _ChgDetail({required this.event});

  final ActEvent event;

  @override
  State<_ChgDetail> createState() => _ChgDetailState();
}

class _ChgDetailState extends State<_ChgDetail> {
  bool? _canBack;

  List<String> get _s => widget.event.steps;
  String _at(int i) => i < _s.length ? _s[i] : '';

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final String type = _at(0);
    final String from = _at(1);
    final String to = _at(2);
    bool ok = false;
    if (type == 'lang') {
      ok = from.isNotEmpty && settings.langCode == to && isKnownLang(from);
    } else if (type == 'avatar') {
      ok = settings.avatarPath == to && (from.isEmpty || File(from).existsSync());
    } else if (type == 'songTitle' || type == 'songArtist') {
      final SongModel? sm = app.songById(int.tryParse(_at(5)) ?? 0);
      if (sm != null) {
        final String cur = type == 'songTitle' ? sm.title : (sm.artist ?? '');
        ok = cur == to;
      }
    } else if (type == 'item') {
      final String k = _at(5);
      if (k.startsWith('v:')) {
        final int vid = int.tryParse(k.substring(2)) ?? -1;
        for (final VideoItem v in videos.items) {
          if (v.id == vid && v.title == to) ok = true;
        }
      } else if (k.startsWith('r:')) {
        ok = (await _recFile(k.substring(2))) != null;
      }
    } else if (type == 'ring') {
      if (from.isNotEmpty) {
        try {
          final SharedPreferences p = await SharedPreferences.getInstance();
          ok = p.getString('rt_last_${_at(5)}') == to;
        } catch (_) {
          ok = false;
        }
      }
    }
    if (mounted) setState(() => _canBack = ok);
  }

  /// 找名字（不含副檔名）一樣的錄音。
  Future<RecordingFile?> _recFile(String base) async {
    for (final RecordingFile x in await nativeTools.recList()) {
      final String n = x.path.split('/').last;
      final int dot = n.lastIndexOf('.');
      if ((dot > 0 ? n.substring(0, dot) : n) == base) return x;
    }
    return null;
  }

  Future<void> _back() async {
    final String type = _at(0);
    final String from = _at(1);
    final String to = _at(2);
    final NavigatorState nav = Navigator.of(context);
    nav.pop();
    if (type == 'lang') {
      await settings.setLang(from);
      app.refresh();
      noteLangChanged(to, from);
    } else if (type == 'avatar') {
      await settings.setAvatarPath(from);
      noteAvatarChanged(to, from);
    } else if (type == 'songTitle' || type == 'songArtist') {
      final SongModel? sm = app.songById(int.tryParse(_at(5)) ?? 0);
      if (sm != null) {
        if (type == 'songTitle') {
          await app.editSong(sm, title: from);
        } else {
          await app.editSong(sm, artist: from);
        }
      }
    } else if (type == 'item') {
      final String k = _at(5);
      if (k.startsWith('v:')) {
        final int vid = int.tryParse(k.substring(2)) ?? -1;
        for (final VideoItem v in videos.items) {
          if (v.id == vid) {
            await videos.renameVideo(v, from);
            break;
          }
        }
      } else if (k.startsWith('r:')) {
        final RecordingFile? f = await _recFile(k.substring(2));
        if (f != null) {
          final bool ok = await nativeTools.recRename(f.path, from);
          if (ok) {
            ActivityLog.instance.noteItemRename(to, from, key: 'r:$from');
          } else {
            noteFail(trNow('rename_failed'));
          }
        }
      }
    } else if (type == 'ring') {
      try {
        final Object? j = jsonDecode(from);
        if (j is Map) {
          final int? sid = j['songId'] is num ? (j['songId'] as num).toInt() : null;
          final String? path = j['path'] is String ? j['path'] as String : null;
          final String title = j['title'] is String ? j['title'] as String : '';
          final String kind = _at(5);
          final bool ok = await nativeTools.setRingtone(songId: sid, path: path, kind: kind, title: title);
          if (ok) {
            await noteRingChanged(songId: sid, path: path, kind: kind, title: title);
          } else {
            noteFail(trNow('rt_failed'));
          }
        }
      } catch (_) {
        noteFail(trNow('rt_failed'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ActEvent e = widget.event;
    final String emptyName = _at(0) == 'avatar' ? context.tr('chg_picture') : context.tr('chg_original');
    final String a = _at(3).isEmpty ? emptyName : _at(3);
    final String b = _at(4).isEmpty ? emptyName : _at(4);
    final Widget back = OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('act_back')));
    final bool can = _canBack == true;
    final String type = _at(0);
    final bool noFrom = _at(1).isEmpty && type != 'avatar';
    final String note = (_canBack == null || (type == 'item' && _at(5).isEmpty))
        ? ''
        : can
            ? context.tr('chg_back_ask')
            : (noFrom ? context.tr('chg_cant_back') : context.tr('chg_again'));
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(e.text),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
            child: Text(fmtStamp(e.at), style: const TextStyle(color: AppColors.textLow, fontSize: 13)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
            child: Row(
              children: <Widget>[
                const Icon(Icons.swap_horiz_rounded, color: AppColors.violetSoft, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    context.tr('chg_from_to', <String, String>{'a': a, 'b': b}),
                    style: const TextStyle(color: AppColors.textHi, fontSize: 15.5, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(color: AppColors.line, height: 1),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
              child: Text(note, style: const TextStyle(color: AppColors.textMid, fontSize: 14.5, height: 1.4)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                back,
                if (can) ...<Widget>[
                  const SizedBox(width: 10),
                  FilledButton(onPressed: () => unawaited(_back()), child: Text(context.tr('chg_back'))),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}
