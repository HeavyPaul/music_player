// 錄音頁：錄音、暫停／繼續／儲存，還有已經錄好的檔案清單（可以播放、刪除）。
// 錄音檔放在 App 自己的資料夾，不會出現在「歌曲」裡。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'ringtone_ui.dart';
import 'sheets.dart';
import 'theme.dart';

class RecorderPage extends StatefulWidget {
  const RecorderPage({super.key, this.embedded = false, this.autoStart = false});

  /// true：一打開就直接開始錄（從播放選單進來時用）。
  final bool autoStart;

  /// true：放在首頁裡面（下面五個標籤還在，沒有自己的返回鍵和背景）。
  final bool embedded;

  @override
  State<RecorderPage> createState() => _RecorderPageState();
}

class _RecorderPageState extends State<RecorderPage> {
  bool _recording = false;
  bool _paused = false;
  bool _busy = false;
  int _seconds = 0;
  Timer? _timer;
  Timer? _poll;
  List<RecordingFile> _files = <RecordingFile>[];
  String? _playingPath;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted && !_recording) unawaited(_start());
      });
    }
  }

  Future<void> _reload() async {
    final List<RecordingFile> list = await nativeTools.recList();
    if (mounted) setState(() => _files = list);
  }

  String _stamp() {
    final DateTime n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)} ${two(n.hour)}.${two(n.minute)}.${two(n.second)}';
  }

  String _fmt(int s) {
    final String m = (s ~/ 60).toString().padLeft(2, '0');
    final String r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  String _dateOf(int ms) {
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  String _sizeOf(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (mounted) setState(() => _seconds += 1);
    });
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      PermissionStatus st = await Permission.microphone.status;
      if (!st.isGranted) {
        st = await Permission.microphone.request();
      }
      if (!st.isGranted) {
        if (mounted) showToast(context, context.tr('rec_denied'));
        return;
      }
      await _stopPlayback();
      // 開始錄音不動正在播的音樂（想讓它繼續播，麥克風就會一起錄到）。
      final String r = await nativeTools.recStart(
        trNow('rec_name', <String, String>{'date': _stamp()}),
      );
      if (!mounted) return;
      if (r == 'ok') {
        setState(() {
          _recording = true;
          _seconds = 0;
        });
        _startTimer();
      } else {
        showToast(context, context.tr('rec_error'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 暫停／繼續。
  Future<void> _togglePause() async {
    if (_busy || !_recording) return;
    if (_paused) {
      if (await nativeTools.recResume()) {
        _startTimer();
        if (mounted) setState(() => _paused = false);
      }
    } else {
      if (await nativeTools.recPause()) {
        _timer?.cancel();
        if (mounted) setState(() => _paused = true);
      }
    }
  }

  /// 儲存（save = true）或捨棄（save = false）這次錄音。
  Future<void> _finish(bool save) async {
    if (_busy || !_recording) return;
    setState(() => _busy = true);
    _timer?.cancel();
    String r;
    if (save) {
      r = await nativeTools.recStop();
    } else {
      await nativeTools.recDiscard();
      r = 'discard';
    }
    if (!mounted) return;
    setState(() {
      _recording = false;
      _paused = false;
      _busy = false;
      _seconds = 0;
    });
    if (r == 'ok') {
      showToast(context, context.tr('rec_saved'));
    } else if (r == 'short') {
      showToast(context, context.tr('rec_short'));
    } else if (r == 'error') {
      showToast(context, context.tr('rec_error'));
    }
    await _reload();
    if (r == 'ok' && mounted && _files.isNotEmpty) {
      // 錄好了：問一個名字（不想改就按取消，用原本的日期當名字）。
      RecordingFile newest = _files.first;
      for (final RecordingFile f in _files) {
        if (f.modified > newest.modified) newest = f;
      }
      await _rename(newest);
    }
  }

  Future<void> _togglePlay(RecordingFile f) async {
    if (_playingPath == f.path) {
      await _stopPlayback();
      return;
    }
    await _stopPlayback();
    try {
      await app.player.pause();
    } catch (_) {
      // 暫停失敗就算了。
    }
    final bool ok = await nativeTools.recPlay(f.path);
    if (!mounted) return;
    if (!ok) {
      showToast(context, context.tr('rec_error'));
      return;
    }
    setState(() => _playingPath = f.path);
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 600), (Timer t) async {
      final bool still = await nativeTools.recPlaying();
      if (!still) {
        t.cancel();
        if (mounted) setState(() => _playingPath = null);
      }
    });
  }

  Future<void> _stopPlayback() async {
    _poll?.cancel();
    if (_playingPath != null) {
      await nativeTools.recPlayStop();
      if (mounted) setState(() => _playingPath = null);
    }
  }

  Future<void> _rename(RecordingFile f) async {
    final int dot = f.name.lastIndexOf('.');
    final String base = dot > 0 ? f.name.substring(0, dot) : f.name;
    final String? name = await askText(
      context,
      title: context.tr('rename'),
      initial: base,
      hint: context.tr('name_hint'),
      okLabel: context.tr('save'),
      maxLength: 60,
    );
    if (name == null || name.trim().isEmpty || name.trim() == base) return;
    if (_playingPath == f.path) await _stopPlayback();
    final bool ok = await nativeTools.recRename(f.path, name.trim());
    if (!mounted) return;
    if (!ok) showToast(context, context.tr('rename_failed'));
    await _reload();
  }

  Future<void> _delete(RecordingFile f) async {
    final bool yes = await askConfirm(
      context,
      title: context.tr('rec_delete_title'),
      message: f.name,
      okLabel: context.tr('delete'),
    );
    if (!yes) return;
    if (_playingPath == f.path) await _stopPlayback();
    await nativeTools.recDelete(f.path);
    await _reload();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _poll?.cancel();
    unawaited(nativeTools.recPlayStop());
    if (_recording) {
      // 離開這一頁時還在錄：停下來並存好，不要白白錄了。
      unawaited(nativeTools.recStop());
    }
    super.dispose();
  }

  Widget _roundButton({
    required IconData icon,
    required Color color,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
    double size = 58,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: Icon(icon, color: iconColor, size: size * 0.5),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: AppColors.textMid, fontSize: 12.5),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    if (widget.embedded)
                      const SizedBox(width: 16)
                    else
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: AppColors.textHi,
                          size: 20,
                        ),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    Text(
                      context.tr('rec_title'),
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _fmt(_seconds),
                style: TextStyle(
                  color: _recording ? AppColors.rose : AppColors.textHi,
                  fontSize: 52,
                  fontWeight: FontWeight.w200,
                ),
              ),
              const SizedBox(height: 14),
              if (!_recording)
                GestureDetector(
                  onTap: _start,
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.violet,
                    ),
                    child: const Icon(
                      Icons.mic_rounded,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _roundButton(
                      icon: Icons.delete_outline_rounded,
                      color: AppColors.glass,
                      iconColor: AppColors.rose,
                      label: context.tr('rec_discard'),
                      onTap: () => _finish(false),
                    ),
                    const SizedBox(width: 22),
                    _roundButton(
                      icon: _paused ? Icons.mic_rounded : Icons.pause_rounded,
                      color: AppColors.rose,
                      iconColor: Colors.white,
                      size: 88,
                      label: context.tr(_paused ? 'rec_continue' : 'rec_pause'),
                      onTap: _togglePause,
                    ),
                    const SizedBox(width: 22),
                    _roundButton(
                      icon: Icons.check_rounded,
                      color: AppColors.violet,
                      iconColor: Colors.white,
                      label: context.tr('save'),
                      onTap: () => _finish(true),
                    ),
                  ],
                ),
              if (!_recording) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  context.tr('rec_start'),
                  style: const TextStyle(color: AppColors.textHi, fontSize: 15),
                ),
              ],
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Text(
                  context.tr('rec_hint'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Divider(color: AppColors.line, height: 1),
              Expanded(
                child: _files.isEmpty
                    ? Center(
                        child: Text(
                          context.tr('rec_empty'),
                          style: const TextStyle(color: AppColors.textLow),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _files.length,
                        itemBuilder: (BuildContext c, int i) {
                          final RecordingFile f = _files[i];
                          final bool playing = _playingPath == f.path;
                          return ListTile(
                            title: Text(
                              f.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.textHi),
                            ),
                            subtitle: Text(
                              '${_dateOf(f.modified)} · ${_sizeOf(f.size)}',
                              style: const TextStyle(
                                color: AppColors.textLow,
                                fontSize: 12.5,
                              ),
                            ),
                            leading: IconButton(
                              icon: Icon(
                                playing
                                    ? Icons.stop_circle_rounded
                                    : Icons.play_circle_fill_rounded,
                                color: AppColors.violetSoft,
                                size: 34,
                              ),
                              onPressed: () => _togglePlay(f),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  icon: const Icon(
                                    Icons.share_outlined,
                                    color: AppColors.textLow,
                                  ),
                                  onPressed: () async {
                                    final int dot = f.name.lastIndexOf('.');
                                    final bool ok = await nativeTools.recShare(
                                      f.path,
                                      dot > 0 ? f.name.substring(0, dot) : f.name,
                                    );
                                    if (!ok && context.mounted) {
                                      showToast(context, context.tr('rec_share_failed'));
                                    }
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.ring_volume_rounded,
                                    color: AppColors.textLow,
                                  ),
                                  onPressed: () {
                                    final int dot = f.name.lastIndexOf('.');
                                    ringtoneFlow(
                                      context,
                                      path: f.path,
                                      title: dot > 0 ? f.name.substring(0, dot) : f.name,
                                    );
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    color: AppColors.textLow,
                                  ),
                                  onPressed: () => _rename(f),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: AppColors.textLow,
                                  ),
                                  onPressed: () => _delete(f),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(child: SafeArea(child: content)),
    );
  }
}
