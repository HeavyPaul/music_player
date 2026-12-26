// 錄音頁：錄音、暫停／繼續／儲存，還有已經錄好的檔案清單（可以播放、刪除）。
// 錄音檔放在 App 自己的資料夾，不會出現在「歌曲」裡。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'controller.dart';
import 'i18n.dart';
import 'config.dart';
import 'inline_rec.dart';
import 'native_tools.dart';
import 'rec_merge.dart';
import 'ringtone_ui.dart';
import 'sheets.dart';
import 'trash_files.dart';
import 'theme.dart';
import 'activity.dart' show ActivityLog;
import 'bg_job.dart' show noteFail;
import 'util.dart' show prettyName;

class RecorderPage extends StatefulWidget {
  const RecorderPage({super.key, this.embedded = false});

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

  /// 多選（合併、刪除用）：[_picked] 是選的順序，合併就照這個順序接起來。
  bool _selecting = false;
  final List<String> _picked = <String>[];

  void _startSelect(String path) {
    setState(() {
      _selecting = true;
      _picked
        ..clear()
        ..add(path);
    });
  }

  void _exitSelect() {
    setState(() {
      _selecting = false;
      _picked.clear();
    });
  }

  void _toggle(String path) {
    setState(() {
      if (!_picked.remove(path)) _picked.add(path);
    });
  }

  List<RecordingFile> _pickedFiles() {
    final List<RecordingFile> out = <RecordingFile>[];
    for (final String p in _picked) {
      for (final RecordingFile f in _files) {
        if (f.path == p) out.add(f);
      }
    }
    return out;
  }

  Future<void> _mergePicked() async {
    await _stopPlayback();
    if (!mounted) return;
    final bool started = await mergeRecsFlow(context, _pickedFiles());
    if (started && mounted) _exitSelect();
  }

  Future<void> _deletePicked() async {
    final List<RecordingFile> list = _pickedFiles();
    if (list.isEmpty) return;
    final bool yes = await askConfirm(
      context,
      title: context.tr('rec_delete_title'),
      message: '${context.trn('n_selected', list.length)}\n${context.tr('photo_delete_msg')}',
      okLabel: context.tr('delete'),
    );
    if (!yes) return;
    await _stopPlayback();
    for (final RecordingFile f in list) {
      await fileTrash.trashRecording(f.path, f.name);
    }
    if (mounted) _exitSelect();
    await _reload();
  }

  /// 每一列右邊的「⋮」：分享、設成鈴聲、改名字、選取／合併、刪除。
  Future<void> _menu(RecordingFile f) async {
    final int dot = f.name.lastIndexOf('.');
    final String base = dot > 0 ? f.name.substring(0, dot) : f.name;
    await showAppSheet<void>(
      context,
      (BuildContext c) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(base),
          MenuRow(
            icon: Icons.share_outlined,
            label: c.tr('menu_share'),
            onTap: () async {
              Navigator.of(c).pop();
              final bool ok = await nativeTools.recShare(f.path, base);
              if (!ok && mounted) noteFail(context.tr('rec_share_failed'));
            },
          ),
          MenuRow(
            icon: Icons.ring_volume_rounded,
            label: c.tr('menu_ringtone'),
            onTap: () {
              Navigator.of(c).pop();
              ringtoneFlow(context, path: f.path, title: base);
            },
          ),
          MenuRow(
            icon: Icons.edit_outlined,
            label: c.tr('rename'),
            onTap: () {
              Navigator.of(c).pop();
              unawaited(_rename(f));
            },
          ),
          MenuRow(
            icon: Icons.checklist_rounded,
            label: c.tr('select'),
            onTap: () {
              Navigator.of(c).pop();
              _startSelect(f.path);
            },
          ),
          if (kNativeEnabled)
            MenuRow(
              icon: Icons.merge_type_rounded,
              label: c.tr('sel_merge'),
              onTap: () {
                Navigator.of(c).pop();
                _startSelect(f.path);
                showToast(context, context.tr('rmerge_need_two'));
              },
            ),
          MenuRow(
            icon: Icons.delete_outline_rounded,
            label: c.tr('delete'),
            onTap: () {
              Navigator.of(c).pop();
              unawaited(_delete(f));
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _selectHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textHi),
            onPressed: _exitSelect,
          ),
          Text(
            context.trn('n_selected', _picked.length),
            style: const TextStyle(color: AppColors.textHi, fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              context.tr('rmerge_order_hint'),
              textAlign: TextAlign.end,
              style: const TextStyle(color: AppColors.textLow, fontSize: 12, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectBar(BuildContext context) {
    Widget button(IconData icon, String label, bool enabled, VoidCallback tap) {
      return Expanded(
        child: InkWell(
          onTap: enabled ? tap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Opacity(
              opacity: enabled ? 1.0 : 0.35,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, color: AppColors.textHi),
                  const SizedBox(height: 4),
                  Text(label, style: const TextStyle(color: AppColors.textMid, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            if (kNativeEnabled) button(Icons.merge_type_rounded, context.tr('sel_merge'), _picked.length >= 2, _mergePicked),
            button(Icons.delete_outline_rounded, context.tr('delete'), _picked.isNotEmpty, _deletePicked),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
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
    if (inlineRec.recording) {
      noteFail(context.tr('rec_inline_busy'));
      return;
    }
    setState(() => _busy = true);
    try {
      PermissionStatus st = await Permission.microphone.status;
      if (!st.isGranted) {
        st = await Permission.microphone.request();
      }
      if (!st.isGranted) {
        if (mounted) noteFail(context.tr('rec_denied'));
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
        noteFail(context.tr('rec_error'));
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
      noteFail(context.tr('rec_short'));
    } else if (r == 'error') {
      noteFail(context.tr('rec_error'));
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
    if (r == 'ok') await noteNewRecording(); // 「活動」的歷史記錄記一筆新錄音（名字是剛剛問過的）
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
      noteFail(context.tr('rec_error'));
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
    if (!ok) {
      noteFail(context.tr('rename_failed'));
    } else {
      ActivityLog.instance.noteItemRename(base, name.trim(), key: 'r:${name.trim()}');
    }
    await _reload();
  }

  Future<void> _delete(RecordingFile f) async {
    final bool yes = await askConfirm(
      context,
      title: context.tr('rec_delete_title'),
      message: '${f.name}\n${context.tr('photo_delete_msg')}',
      okLabel: context.tr('delete'),
    );
    if (!yes) return;
    if (_playingPath == f.path) await _stopPlayback();
    final bool ok = await fileTrash.trashRecording(f.path, f.name);
    if (!ok && mounted) noteFail(context.tr('del_failed'));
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
              // 多選的時候，上面的時間和錄音鍵收起來，讓下面的錄音列表變大。
              if (!(_selecting && !_recording)) ...<Widget>[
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
              ],
              const SizedBox(height: 10),
              const Divider(color: AppColors.line, height: 1),
              if (_selecting) _selectHeader(context),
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
                          final int order = _picked.indexOf(f.path);
                          return ListTile(
                            onTap: _selecting ? () => _toggle(f.path) : null,
                            onLongPress: _selecting ? null : () => _startSelect(f.path),
                            title: Text(
                              prettyName(f.name),
                              maxLines: 2,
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
                            leading: _selecting
                                ? SizedBox(
                                    width: 40,
                                    child: Center(
                                      child: order >= 0
                                          ? CircleAvatar(
                                              radius: 14,
                                              backgroundColor: AppColors.pink,
                                              child: Text(
                                                '${order + 1}',
                                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                                              ),
                                            )
                                          : const Icon(Icons.radio_button_unchecked_rounded, color: AppColors.textLow),
                                    ),
                                  )
                                : IconButton(
                                    icon: Icon(
                                      playing ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                                      color: AppColors.violetSoft,
                                      size: 34,
                                    ),
                                    onPressed: () => _togglePlay(f),
                                  ),
                            trailing: _selecting
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.more_vert_rounded, color: AppColors.textMid),
                                    onPressed: () => unawaited(_menu(f)),
                                  ),
                          );
                        },
                      ),
              ),
              if (_selecting) _selectBar(context),
            ],
          );
    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(child: SafeArea(child: content)),
    );
  }
}
