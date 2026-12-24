// 這個檔案管「合併歌曲」：把多選的幾首歌，依畫面上的順序合成一首新歌（存在 Music/Soundlight Clips）。
// 原本的歌不會被改動。合併要把每首歌解開再重新壓成一個檔，所以會花一點時間。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'config.dart';
import 'bg_job.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';

/// 一次最多合併幾首、合起來最長幾分鐘（太長會等很久，也比較容易失敗）。
const int kMergeMaxSongs = 12;
const int kMergeMaxMinutes = 60;

/// 把 [list] 的歌依順序合成一首新歌。成功回傳 true。
Future<bool> mergeSongsFlow(BuildContext context, List<SongModel> list) async {
  if (!kNativeEnabled) return false;
  if (list.length < 2) {
    showToast(context, context.tr('merge_need_two'));
    return false;
  }
  if (list.length > kMergeMaxSongs) {
    showToast(
      context,
      context.tr('merge_too_many', <String, String>{'n': '$kMergeMaxSongs'}),
    );
    return false;
  }
  int totalMs = 0;
  for (final SongModel s in list) {
    totalMs += durationMs(s);
  }
  if (totalMs > kMergeMaxMinutes * 60000) {
    showToast(
      context,
      context.tr('merge_too_long', <String, String>{'n': '$kMergeMaxMinutes'}),
    );
    return false;
  }
  if (!requireVip(context, Feature.clipExport)) return false;
  final bool yes = await askConfirm(
    context,
    title: context.tr('merge_title'),
    message: context.tr('merge_confirm', <String, String>{'n': '${list.length}'}),
    okLabel: context.tr('merge_go'),
  );
  if (!yes || !context.mounted) return false;
  String suggested = '${list[0].title} + ${list[1].title}';
  if (suggested.length > 70) suggested = suggested.substring(0, 70).trim();
  final String? name = await askText(
    context,
    title: context.tr('merge_name_title'),
    initial: suggested,
    hint: context.tr('name_hint'),
    okLabel: context.tr('merge_go'),
    maxLength: 80,
  );
  if (name == null || !context.mounted) return false;
  final String finalName = name.trim().isEmpty ? suggested : name.trim();
  final String running = context.tr('merge_bg', <String, String>{'n': '${list.length}'});
  final List<int> ids = <int>[for (final SongModel s in list) s.id];
  // 在背景合併：不擋住畫面；做完原生端會發通知。
  showToast(context, context.tr('job_started'));
  unawaited(_mergeInBackground(ids, finalName, running));
  return true;
}

Future<void> _mergeInBackground(List<int> ids, String name, String running) async {
  final int made = await nativeTools.mergeSongs(
    songIds: ids,
    title: name,
    jobRun: running,
    jobOk: trNow('merge_saved'),
    jobFail: trNow('merge_failed'),
  );
  if (made > 0) {
    // 新的音檔進了手機的音樂庫：重新讀一次，歌曲清單就會多一首。
    await app.loadLibrary(silent: true);
  }
  bgToast(trNow(made > 0 ? 'merge_saved' : 'merge_failed'));
}
