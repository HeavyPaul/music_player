// 影片合併：把幾支格式一樣的影片接成一支新影片（會員功能，在背景做，做完發通知）。

import 'dart:async';

import 'package:flutter/material.dart';

import 'activity.dart';
import 'bg_job.dart';
import 'config.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'video_library.dart';

const int kVideoMergeMax = 6;
const int kVideoMergeMaxGb = 3;

/// 回傳 true 代表已經開始合併（可以結束多選）。
Future<bool> mergeVideosFlow(BuildContext context, List<VideoItem> list) async {
  if (!kNativeEnabled) return false;
  if (list.length < 2) {
    showToast(context, context.tr('vmerge_need_two'));
    return false;
  }
  if (list.length > kVideoMergeMax) {
    showToast(context, context.tr('vmerge_too_many', <String, String>{'n': '$kVideoMergeMax'}));
    return false;
  }
  int total = 0;
  for (final VideoItem v in list) {
    total += v.sizeBytes;
  }
  if (total > kVideoMergeMaxGb * 1024 * 1024 * 1024) {
    showToast(context, context.tr('vmerge_too_big', <String, String>{'n': '$kVideoMergeMaxGb'}));
    return false;
  }
  if (!requireMerge(context)) return false;
  final bool yes = await askConfirm(
    context,
    title: context.tr('vmerge_title'),
    message: context.tr('vmerge_confirm', <String, String>{'n': '${list.length}'}),
    okLabel: context.tr('merge_go'),
  );
  if (!yes || !context.mounted) return false;
  String suggested = list.first.title;
  if (suggested.length > 70) suggested = suggested.substring(0, 70).trim();
  final String? name = await askText(
    context,
    title: context.tr('vmerge_name_title'),
    initial: suggested,
    hint: context.tr('name_hint'),
    okLabel: context.tr('merge_go'),
    maxLength: 80,
  );
  if (name == null || !context.mounted) return false;
  final String finalName = name.trim().isEmpty ? suggested : name.trim();
  final String running = context.tr('vmerge_bg', <String, String>{'n': '${list.length}'});
  final List<int> ids = <int>[for (final VideoItem v in list) v.id];
  showToast(context, context.tr('job_started'));
  vip.noteMerge();
  unawaited(_mergeVideosInBackground(ids, finalName, running));
  return true;
}

Future<void> _mergeVideosInBackground(List<int> ids, String name, String running) async {
  final BgJob job = BgJobs.instance.start(BgJobKind.video, running);
  bool ok = false;
  try {
    ok = await nativeTools.mergeVideos(
      videoIds: ids,
      title: name,
      jobRun: running,
      jobOk: trNow('vmerge_saved'),
      jobFail: trNow('vmerge_failed'),
      jobKey: job.id,
    );
    if (ok) {
      ActivityLog.instance.markMade('act_made_merge_video', video: true);
      try {
        await videos.load(silent: true);
      } catch (_) {
        // 畫面已經不在了也沒關係：影片已經存好。
      }
    }
  } finally {
    BgJobs.instance.finish(job);
  }
  if (ok) {
    // 做好的新影片會自己出現在「歷史記錄」（有小紅點），這裡只跳提示，不再多記一則通知。
    plainToast(trNow('vmerge_saved'));
  } else {
    bgToast(trNow('vmerge_failed'));
  }
}
