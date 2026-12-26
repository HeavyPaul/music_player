// 這個檔案管「合併歌曲」：把多選的幾首歌，依畫面上的順序合成一首新歌（存在 Music/My Clip&Merge）。
// 原本的歌不會被改動。合併要把每首歌解開再重新壓成一個檔，所以會花一點時間。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'activity.dart';
import 'config.dart';
import 'bg_job.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';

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
  if (!requireMerge(context)) return false;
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
  vip.noteMerge();
  unawaited(_mergeInBackground(ids, finalName, running));
  return true;
}

Future<void> _mergeInBackground(List<int> ids, String name, String running) async {
  // 在「Clip & Merge」歌單最上面顯示處理中的進度列，直到新歌放進歌單。
  final BgJob job = BgJobs.instance.start(BgJobKind.song, running);
  app.cutsPlaylist(); // 歌單先建好，使用者才點得進去看進度
  bool ok = false;
  try {
    final int made = await nativeTools.mergeSongs(
      songIds: ids,
      title: name,
      jobRun: running,
      jobOk: trNow('merge_saved'),
      jobFail: trNow('merge_failed'),
      jobKey: job.id,
    );
    ok = made > 0;
    if (ok) {
      ActivityLog.instance.markMade('act_made_merge_song', video: false);
      try {
        // 新的音檔進了手機的音樂庫：重新讀一次，歌曲清單就會多一首，並放進「Clip & Merge」歌單。
        await app.loadLibrary(silent: true);
        final SongModel? fresh = app.songById(made);
        if (fresh != null) app.addToCutsPlaylist(fresh);
      } catch (_) {
        // 畫面已經不在了也沒關係：新歌已經存好，下次打開 App 就會在音樂庫裡。
      }
    }
  } finally {
    BgJobs.instance.finish(job);
  }
  if (ok) {
    plainToast(trNow('merge_saved')); // 新歌會出現在「歷史記錄」，不再多記一則通知
  } else {
    unawaited(bgFail(trNow('merge_failed')));
  }
}
