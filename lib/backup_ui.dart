// 這個檔案管「備份與還原」的畫面動作：存成備份檔、從備份檔還原，還有還原完的報告。
// 資料怎麼整理在 backup.dart 和 controller.dart；系統的「儲存檔案／選擇檔案」視窗在 native_tools.dart。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'alarm.dart';
import 'backup.dart';
import 'config.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';

/// 把資料存成備份檔。Android 會跳出「儲存檔案」視窗，可以選手機或 Google 雲端硬碟。
Future<void> backupSave(BuildContext context) async {
  final String text = await app.buildBackup(
    kAppVersion,
    alarmList: <Map<String, dynamic>>[
      for (final AlarmItem a in alarms.items) Map<String, dynamic>.of(a.toJson()),
    ],
    alarmOpts: <String, dynamic>{
      'snooze': alarms.snoozeMin,
      'countdown': alarms.countdown,
    },
  );
  if (!context.mounted) return;
  if (kNativeEnabled) {
    final FileReply r = await nativeTools.saveTextFile(
      backupFileName(DateTime.now()),
      text,
    );
    if (!context.mounted) return;
    if (r.status == FileStatus.ok) {
      showToast(context, context.tr('backup_saved'));
    } else if (r.status == FileStatus.error) {
      showToast(context, context.tr('backup_failed'));
    }
    return;
  }
  // 沒有原生功能的版本：複製成一段文字，讓使用者自己貼到記事本或信件裡保存。
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    showToast(context, context.tr('backup_copied'));
  } catch (_) {
    if (!context.mounted) return;
    showToast(context, context.tr('backup_failed'));
  }
}

/// 從備份檔還原（換新手機的時候，先把音樂複製過去，再來這裡選備份檔）。
Future<void> backupRestore(BuildContext context) async {
  String text = '';
  if (kNativeEnabled) {
    final FileReply r = await nativeTools.openTextFile();
    if (r.status == FileStatus.cancel) return;
    if (r.status != FileStatus.ok) {
      if (context.mounted) {
        showToast(context, context.tr('restore_open_failed'));
      }
      return;
    }
    text = r.text;
  } else {
    try {
      final ClipboardData? d = await Clipboard.getData(Clipboard.kTextPlain);
      text = d?.text ?? '';
    } catch (_) {
      text = '';
    }
  }
  RestoreReport rep = await app.restoreBackup(text);
  if (rep.status == RestoreStatus.ok) {
    rep = await _restoreAlarms(text, rep);
  }
  if (!context.mounted) return;
  await _showReport(context, rep);
}

/// 備份裡的鬧鐘：只加這支手機上還沒有的（歌、歌單、片段的編號換成這支手機的），鬧鐘的設定也一起還原。
Future<RestoreReport> _restoreAlarms(String text, RestoreReport rep) async {
  final Map<String, dynamic>? data = parseBackup(text);
  if (data == null) return rep;
  final AlarmPlan plan = planAlarms(
    data: data,
    songMap: rep.songMap,
    playlistMap: rep.playlistMap,
    clipMap: rep.clipMap,
    existing: <Map<String, dynamic>>[
      for (final AlarmItem a in alarms.items) Map<String, dynamic>.of(a.toJson()),
    ],
  );
  int added = 0;
  for (final Map<String, dynamic> m in plan.add) {
    final AlarmItem? item = AlarmItem.fromJson(<String, Object?>{...m, 'id': alarms.newId()});
    if (item == null) continue;
    alarms.items.add(item);
    added++;
  }
  final Object? opts = data['alarm_opts'];
  if (opts is Map) {
    final Object? snooze = opts['snooze'];
    if (snooze is num && snooze.toInt() != alarms.snoozeMin) {
      await alarms.setSnoozeMin(snooze.toInt().clamp(1, 60).toInt());
    }
    final Object? countdown = opts['countdown'];
    if (countdown is bool && countdown != alarms.countdown) {
      await alarms.setCountdown(countdown);
    }
  }
  if (added > 0) await alarms.save();
  return rep.withAlarms(added);
}

Future<void> _showReport(BuildContext context, RestoreReport r) {
  String body = '';
  if (r.status == RestoreStatus.badFile) {
    body = context.tr('restore_bad_file');
  } else if (r.status == RestoreStatus.noLibrary) {
    body = context.tr('restore_no_library');
  } else {
    body = context.tr('restore_result', <String, String>{
      'matched': '${r.matched}',
      'total': '${r.total}',
      'pl': '${r.playlists}',
      'fav': '${r.favorites}',
      'clips': '${r.clips}',
      'lyrics': '${r.lyrics}',
      'alarms': '${r.alarms}',
    });
    if (!r.changedAnything) {
      body = '$body\n\n${context.tr('restore_nothing_new')}';
    }
    if (r.missing > 0) {
      final String more = context.tr(
        'restore_missing',
        <String, String>{'n': '${r.missing}'},
      );
      body = '$body\n\n$more';
    }
  }
  final String title = context.tr(
    r.status == RestoreStatus.ok ? 'restore_title' : 'backup_restore',
  );
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) {
      return AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.textHi,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            body,
            style: const TextStyle(
              color: AppColors.textMid,
              fontSize: 14.5,
              height: 1.45,
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              ctx.tr('ok'),
              style: const TextStyle(color: AppColors.pink),
            ),
          ),
        ],
      );
    },
  );
}
