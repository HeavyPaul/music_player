// 這個檔案管「合併歌曲」：把多選的幾首歌，依畫面上的順序合成一首新歌（存在 Music/Soundlight Clips）。
// 原本的歌不會被改動。合併要把每首歌解開再重新壓成一個檔，所以會花一點時間。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'config.dart';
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
  final String working =
      context.tr('merge_working', <String, String>{'n': '${list.length}'});
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (BuildContext c) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: AppColors.surface,
          content: Row(
            children: <Widget>[
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.pink),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  working,
                  style: const TextStyle(color: AppColors.textHi),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  final int made = await nativeTools.mergeSongs(
    songIds: <int>[for (final SongModel s in list) s.id],
    title: finalName,
  );
  if (made > 0) {
    // 新的音檔進了手機的音樂庫：重新讀一次，歌曲清單就會多一首。
    await app.loadLibrary(silent: true);
  }
  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
    showToast(context, context.tr(made > 0 ? 'merge_saved' : 'merge_failed'));
  }
  return made > 0;
}
