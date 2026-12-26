// 在播放畫面直接錄音：不跳頁、不動正在播的音樂。
// 播放選單的「錄音」一按就開始錄；錄的時候，歌名旁邊（和下面的迷你播放器）有一個紅色小麥克風加秒數，
// 點一下就停止，接著問一個名字。錄好的檔案和「錄音」頁是同一份清單。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'activity.dart';
import 'alarm.dart';
import 'bg_job.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'play_log.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart' show prettyName;

/// 整個 App 共用同一個錄音器（原生那邊也只能同時錄一段）。
final InlineRecorder inlineRec = InlineRecorder();

class InlineRecorder extends ChangeNotifier {
  bool recording = false;
  int seconds = 0;
  bool _busy = false;
  Timer? _timer;

  String _stamp() {
    final DateTime n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)} ${two(n.hour)}.${two(n.minute)}.${two(n.second)}';
  }

  /// 開始錄音。音樂本來在播就讓它繼續播（麥克風會一起錄到）；萬一被系統停掉，會自動接回來。
  Future<void> start() async {
    if (recording || _busy) return;
    _busy = true;
    final bool wasPlaying = app.player.playing; // 在跳出「允許麥克風」的視窗之前先記下來
    try {
      PermissionStatus st = await Permission.microphone.status;
      if (!st.isGranted) {
        st = await Permission.microphone.request();
      }
      if (!st.isGranted) {
        noteFail(trNow('rec_denied'));
        return;
      }
      playLog.add('record: start (music playing=$wasPlaying ${app.player.processingState.name})');
      final String r = await nativeTools.recStart(
        trNow('rec_name', <String, String>{'date': _stamp()}),
      );
      if (r != 'ok') {
        playLog.add('record: start failed ($r)');
        plainToast(trNow(r == 'busy' ? 'rec_inline_busy' : 'rec_error'));
        return;
      }
      recording = true;
      seconds = 0;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
        seconds += 1;
        notifyListeners();
      });
      notifyListeners();
      if (wasPlaying) unawaited(app.keepPlaying('record start'));
    } finally {
      _busy = false;
    }
  }

  /// 停止並存檔，接著問一個名字（不想改就按取消，用原本的日期當名字）。
  Future<void> stop() async {
    if (!recording || _busy) return;
    _busy = true;
    _timer?.cancel();
    _timer = null;
    final bool wasPlaying = app.player.playing;
    String r = 'error';
    try {
      r = await nativeTools.recStop();
    } finally {
      recording = false;
      seconds = 0;
      _busy = false;
      notifyListeners();
    }
    playLog.add('record: stop ($r) music playing=${app.player.playing} ${app.player.processingState.name}');
    if (wasPlaying) unawaited(app.keepPlaying('record stop'));
    if (r == 'short') {
      noteFail(trNow('rec_short'));
    } else if (r == 'error') {
      noteFail(trNow('rec_error'));
    } else if (r == 'ok') {
      plainToast(trNow('rec_saved'));
      await _askName();
      await noteNewRecording();
    }
  }

  Future<void> _askName() async {
    try {
      final List<RecordingFile> list = await nativeTools.recList();
      if (list.isEmpty) return;
      RecordingFile newest = list.first;
      for (final RecordingFile f in list) {
        if (f.modified > newest.modified) newest = f;
      }
      final BuildContext? ctx = rootNavKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      final int dot = newest.name.lastIndexOf('.');
      final String base = dot > 0 ? newest.name.substring(0, dot) : newest.name;
      final String? name = await askText(
        ctx,
        title: trNow('rename'),
        initial: base,
        hint: trNow('name_hint'),
        okLabel: trNow('save'),
        maxLength: 60,
      );
      if (name == null || name.trim().isEmpty || name.trim() == base) return;
      final bool ok = await nativeTools.recRename(newest.path, name.trim());
      if (!ok) noteFail(trNow('rename_failed'));
    } catch (e) {
      playLog.add('record: name prompt failed: $e');
    }
  }
}

/// 錄好了（名字也問過了）：在「活動」的歷史記錄記一筆「新錄音」——有小紅框，點一下跳到錄音清單，紅框就不見。
/// 從錄音清單挑最新的那個檔（錄音頁和播放畫面的錄音都用這個）。
Future<void> noteNewRecording() async {
  try {
    final List<RecordingFile> list = await nativeTools.recList();
    if (list.isEmpty) return;
    RecordingFile newest = list.first;
    for (final RecordingFile f in list) {
      if (f.modified > newest.modified) newest = f;
    }
    final int dot = newest.name.lastIndexOf('.');
    final String base = dot > 0 ? newest.name.substring(0, dot) : newest.name;
    ActivityLog.instance.add(ActKind.added, trNow('act_new_rec', <String, String>{'name': prettyName(base)}), rec: newest.path);
  } catch (_) {
    // 記不到就算了，錄音檔本身已經存好了。
  }
}

/// 錄音中的小圖示（紅色麥克風＋秒數，一閃一閃），點一下就停止。沒在錄的時候不佔任何位置。
class RecIndicator extends StatelessWidget {
  const RecIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: inlineRec,
      builder: (BuildContext c, Widget? child) {
        if (!inlineRec.recording) return const SizedBox.shrink();
        final int s = inlineRec.seconds;
        String two(int v) => v.toString().padLeft(2, '0');
        return Tooltip(
          message: c.tr('rem_stop'),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => unawaited(inlineRec.stop()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Opacity(
                opacity: s.isEven ? 1.0 : 0.5,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.mic_rounded, size: 22, color: AppColors.rose),
                    const SizedBox(width: 3),
                    Text(
                      '${two(s ~/ 60)}:${two(s % 60)}',
                      style: const TextStyle(color: AppColors.rose, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
