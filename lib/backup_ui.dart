// 這個檔案管「備份與還原」的畫面動作：存成備份檔、從備份檔還原，還有還原完的報告。
// 資料怎麼整理在 backup.dart 和 controller.dart；系統的「儲存檔案／選擇檔案」視窗在 native_tools.dart。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'activity.dart';
import 'alarm.dart';
import 'backup_extra.dart';
import 'account.dart';
import 'backup.dart';
import 'cloud_backup.dart';
import 'config.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'bg_job.dart' show noteFail;
import 'package:shared_preferences/shared_preferences.dart';

/// 把資料存成備份檔。Android 會跳出「儲存檔案」視窗，可以選手機或 Google 雲端硬碟。
Future<({String text, List<String> lines})> _makeBackup() async {
  final String base = await app.buildBackup(
    kAppVersion,
    alarmList: <Map<String, dynamic>>[
      for (final AlarmItem a in alarms.items) Map<String, dynamic>.of(a.toJson()),
    ],
    alarmOpts: <String, dynamic>{
      'snooze': alarms.snoozeMin,
      'countdown': alarms.countdown,
    },
  );
  // 歌以外的資料（筆記、電台、通知和聽歌紀錄）也放進去。
  String text = base;
  List<String> lines = <String>[];
  try {
    final Map<String, dynamic> data = Map<String, dynamic>.from(jsonDecode(base) as Map);
    data['extras'] = await buildExtras();
    final Map<String, dynamic> flat = <String, dynamic>{...data, ...(data['extras'] as Map<String, dynamic>)};
    lines = backupSummary(flat);
    text = jsonEncode(data);
  } catch (_) {
    text = base;
  }
  return (text: text, lines: lines);
}

Future<void> backupSave(BuildContext context) async {
  final ({String text, List<String> lines}) made = await _makeBackup();
  final String text = made.text;
  final List<String> lines = made.lines;
  if (!context.mounted) return;
  if (kNativeEnabled) {
    final FileReply r = await nativeTools.saveTextFile(
      backupFileName(DateTime.now()),
      text,
    );
    if (!context.mounted) return;
    if (r.status == FileStatus.ok) {
      ActivityLog.instance.add(ActKind.backup, trNow('bk_done'), names: lines);
      unawaited(_markBackedUp());
    } else if (r.status == FileStatus.error) {
      noteFail(context.tr('backup_failed'));
    }
    return;
  }
  // 沒有原生功能的版本：複製成一段文字，讓使用者自己貼到記事本或信件裡保存。
  try {
    await Clipboard.setData(ClipboardData(text: text));
    ActivityLog.instance.add(ActKind.backup, trNow('bk_done'), names: lines);
    if (!context.mounted) return;
    showToast(context, context.tr('backup_copied'));
  } catch (_) {
    if (!context.mounted) return;
    noteFail(context.tr('backup_failed'));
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
        noteFail(context.tr('restore_open_failed'));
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
  if (!context.mounted) return;
  await _applyRestore(context, text);
}

/// 把備份文字還原回 App，最後跳出報告。
Future<void> _applyRestore(BuildContext context, String text) async {
  // 還原會把備份裡的設定和資料放回來，先確認一下，免得按錯。
  final bool go = await askConfirm(
    context,
    title: context.tr('restore_confirm_title'),
    message: context.tr('restore_confirm_msg'),
    okLabel: context.tr('restore_confirm_ok'),
  );
  if (!go || !context.mounted) return;
  RestoreReport rep = await app.restoreBackup(text);
  List<String> extra = <String>[];
  List<String> lines = <String>[];
  if (rep.status == RestoreStatus.ok) {
    rep = await _restoreAlarms(text, rep);
    final Map<String, dynamic>? data = parseBackup(text);
    final Object? ex = data == null ? null : data['extras'];
    if (ex is Map) {
      try {
        extra = await restoreExtras(Map<String, dynamic>.from(ex), rep.songMap);
      } catch (_) {
        extra = <String>[];
      }
    }
    lines = <String>[
      if (rep.playlists > 0) trNow('bk_l_pl', <String, String>{'n': '${rep.playlists}'}),
      if (rep.favorites > 0) trNow('bk_l_fav', <String, String>{'n': '${rep.favorites}'}),
      if (rep.clips > 0) trNow('bk_l_clips', <String, String>{'n': '${rep.clips}'}),
      if (rep.lyrics > 0) trNow('bk_l_lyrics', <String, String>{'n': '${rep.lyrics}'}),
      if (rep.alarms > 0) trNow('bk_l_alarms', <String, String>{'n': '${rep.alarms}'}),
      ...extra,
    ];
    ActivityLog.instance.add(ActKind.backup, trNow('bk_restored'), names: lines);
  }
  if (!context.mounted) return;
  await _showReport(context, rep, lines);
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

Future<void> _showReport(BuildContext context, RestoreReport r, List<String> lines) {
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
    if (lines.isNotEmpty) {
      body = '$body\n\n${context.tr('restore_also')}\n${lines.map((String l) => '• $l').join('\n')}';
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
  // 設定放回去之後，要重新開啟 App 才會全部生效。
  final bool reopen = kNativeEnabled && r.status == RestoreStatus.ok && lastPrefsRestored > 0;
  if (reopen) {
    body = '$body\n\n${context.tr('restore_reopen')}';
  }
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
              style: TextStyle(color: reopen ? AppColors.textMid : AppColors.pink),
            ),
          ),
          if (reopen)
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(nativeTools.closeApp());
              },
              child: Text(ctx.tr('restore_close_now'), style: const TextStyle(color: AppColors.pink)),
            ),
        ],
      );
    },
  );
}

/// 把備份放到 Google 雲端（覆蓋雲端上舊的那一份）。
Future<void> cloudBackupSave(BuildContext context) async {
  if (!account.signedIn) return;
  final ({String text, List<String> lines}) made = await _makeBackup();
  final CloudResult r = await cloudUpload(made.text);
  if (!context.mounted) return;
  if (r.status == CloudStatus.ok) {
    ActivityLog.instance.add(ActKind.backup, trNow('cloud_saved'), names: made.lines);
    unawaited(_markBackedUp());
  } else {
    noteFail(context.tr(r.status == CloudStatus.noAuth ? 'cloud_noauth' : 'cloud_failed'));
  }
}

/// 從 Google 雲端拿回備份，還原回 App（只會加上這支手機上還沒有的東西）。
Future<void> cloudBackupRestore(BuildContext context) async {
  if (!account.signedIn) return;
  final CloudResult r = await cloudDownload();
  if (!context.mounted) return;
  if (r.status == CloudStatus.empty) {
    noteFail(context.tr('cloud_empty'));
    return;
  }
  if (r.status != CloudStatus.ok) {
    noteFail(context.tr(r.status == CloudStatus.noAuth ? 'cloud_noauth' : 'cloud_failed'));
    return;
  }
  await _applyRestore(context, r.text);
}


const int _kRemindDays = 30;

/// 記下「剛剛備份過」（檔案或谷歌都算），一個月內不再提醒。
Future<void> _markBackedUp() async {
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setInt('bk_last', DateTime.now().millisecondsSinceEpoch);
  } catch (_) {
    // 記不到就算了。
  }
}

/// 超過一個月沒備份，就在「活動」的歷史記錄留一則提醒（不跳視窗、不會自己上傳）。
/// 第一次只開始計時；提醒過之後，再過一個月才會再提醒。
Future<void> remindBackupIfDue() async {
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int last = p.getInt('bk_last') ?? 0;
    final int asked = p.getInt('bk_remind') ?? 0;
    final int ref = last > asked ? last : asked;
    if (ref == 0) {
      await p.setInt('bk_remind', now);
      return;
    }
    if (now - ref < _kRemindDays * 24 * 3600 * 1000) return;
    await p.setInt('bk_remind', now);
    ActivityLog.instance.add(ActKind.backup, trNow('bk_remind'));
  } catch (_) {
    // 提醒不出來也沒關係。
  }
}
