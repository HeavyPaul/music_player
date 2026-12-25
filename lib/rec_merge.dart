// 錄音合併：把幾段錄音（依照選的順序）接成一段新錄音（會員功能，在背景做，做完記在歷史記錄）。

import 'dart:async';

import 'package:flutter/material.dart';

import 'activity.dart';
import 'bg_job.dart';
import 'config.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';

const int kRecMergeMax = 20;

/// 回傳 true 代表已經開始合併（可以結束多選）。
Future<bool> mergeRecsFlow(BuildContext context, List<RecordingFile> list) async {
  if (!kNativeEnabled) return false;
  if (list.length < 2) {
    showToast(context, context.tr('rmerge_need_two'));
    return false;
  }
  if (list.length > kRecMergeMax) {
    showToast(context, context.tr('rmerge_too_many', <String, String>{'n': '$kRecMergeMax'}));
    return false;
  }
  if (!requireMerge(context)) return false;
  final bool yes = await askConfirm(
    context,
    title: context.tr('rmerge_title'),
    message: context.tr('rmerge_confirm', <String, String>{'n': '${list.length}'}),
    okLabel: context.tr('merge_go'),
  );
  if (!yes || !context.mounted) return false;
  String suggested = list.first.name;
  if (suggested.length > 60) suggested = suggested.substring(0, 60).trim();
  final String? name = await askText(
    context,
    title: context.tr('rmerge_name_title'),
    initial: suggested,
    hint: context.tr('name_hint'),
    okLabel: context.tr('merge_go'),
    maxLength: 60,
  );
  if (name == null || !context.mounted) return false;
  final String finalName = name.trim().isEmpty ? suggested : name.trim();
  final String running = context.tr('rmerge_bg', <String, String>{'n': '${list.length}'});
  showToast(context, context.tr('job_started'));
  vip.noteMerge();
  unawaited(_mergeInBackground(<String>[for (final RecordingFile f in list) f.path], finalName, running));
  return true;
}

Future<void> _mergeInBackground(List<String> paths, String name, String running) async {
  final BgJob job = BgJobs.instance.start(BgJobKind.rec, running);
  String? made;
  try {
    made = await nativeTools.mergeRecs(
      paths: paths,
      title: name,
      jobRun: running,
      jobOk: trNow('rmerge_saved'),
      jobFail: trNow('rmerge_failed'),
      jobKey: job.id,
    );
  } finally {
    BgJobs.instance.finish(job);
  }
  if (made == null) {
    bgToast(trNow('rmerge_failed'));
    return;
  }
  plainToast(trNow('rmerge_saved'));
  // 新錄音記在歷史記錄（有紅框，第一次點可以改名字）
  final String file = made.split('/').last;
  final int dot = file.lastIndexOf('.');
  ActivityLog.instance.add(
    ActKind.added,
    trNow('act_new_rec', <String, String>{'name': dot > 0 ? file.substring(0, dot) : file}),
    rec: made,
  );
}
