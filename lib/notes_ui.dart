// 「筆記」分頁：記下什麼時候、發生什麼事。可以打字（鍵盤上的麥克風也能直接講話變成字），
// 也可以錄一段聲音附在筆記上，之後點播放聽。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'notes.dart';
import 'sheets.dart';
import 'theme.dart';

/// 一段筆記錄音最長幾秒。
const int kNoteMaxSec = 180;

String noteStamp(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

Future<void> openNoteEditor(BuildContext context, {DateTime? day}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => NoteEditor(day: day)),
  );
}

/// 一則筆記的卡片（筆記分頁和行事曆都用）。
class NoteCard extends StatefulWidget {
  const NoteCard({super.key, required this.note});

  final NoteItem note;

  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard> {
  bool _playing = false;

  @override
  void dispose() {
    if (_playing) unawaited(nativeTools.recPlayStop());
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await nativeTools.recPlayStop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    await app.player.pause();
    final bool ok = await nativeTools.recPlay(widget.note.audio);
    if (mounted) setState(() => _playing = ok);
  }

  @override
  Widget build(BuildContext context) {
    final NoteItem n = widget.note;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.edit_note_rounded, color: AppColors.cyan, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(noteStamp(n.whenMs), style: const TextStyle(color: AppColors.textLow, fontSize: 12.5)),
                if (n.text.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(n.text, style: const TextStyle(color: AppColors.textHi, fontSize: 15, height: 1.3)),
                ],
                if (n.audio.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: GestureDetector(
                      onTap: _toggle,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            _playing ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded,
                            color: AppColors.pink,
                            size: 26,
                          ),
                          const SizedBox(width: 6),
                          Text(context.tr('rem_voice'), style: const TextStyle(color: AppColors.textMid, fontSize: 13.5)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
            onPressed: () {
              unawaited(notes.remove(n));
              showToast(context, context.tr('note_deleted'));
            },
          ),
        ],
      ),
    );
  }
}

/// 「筆記」分頁。
class NotesTab extends StatelessWidget {
  const NotesTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: notes,
      builder: (BuildContext c, Widget? w) {
        final List<NoteItem> list = notes.sorted;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: <Widget>[
            Material(
              color: AppColors.glass,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => unawaited(openNoteEditor(c)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.add_circle_outline_rounded, color: AppColors.pink, size: 24),
                      const SizedBox(width: 12),
                      Text(c.tr('note_add'), style: const TextStyle(color: AppColors.textHi, fontSize: 14.5)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  c.tr('note_empty'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textLow, fontSize: 14, height: 1.4),
                ),
              )
            else
              for (final NoteItem n in list) NoteCard(key: ValueKey<int>(n.id), note: n),
          ],
        );
      },
    );
  }
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, this.day});

  /// 先選好的日期（從行事曆點進來時）。
  final DateTime? day;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final int _id = notes.newId();
  final TextEditingController _text = TextEditingController();
  late DateTime _day;
  late TimeOfDay _time;
  String _audio = '';
  bool _recording = false;
  bool _busy = false;
  bool _previewing = false;
  bool _saved = false;
  int _secs = 0;
  Timer? _tick;

  String get _recName => 'note_$_id';

  @override
  void initState() {
    super.initState();
    final DateTime n = DateTime.now();
    final DateTime d = widget.day ?? n;
    _day = DateTime(d.year, d.month, d.day);
    _time = TimeOfDay(hour: n.hour, minute: n.minute);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _text.dispose();
    if (_recording) unawaited(nativeTools.recDiscard());
    unawaited(nativeTools.recPlayStop());
    if (!_saved && _audio.isNotEmpty) unawaited(nativeTools.recDelete(_audio));
    super.dispose();
  }

  void _toast(String key) {
    if (mounted) showToast(context, context.tr(key));
  }

  Future<void> _startRec() async {
    if (_busy || _recording) return;
    setState(() => _busy = true);
    try {
      final PermissionStatus st = await Permission.microphone.request();
      if (!st.isGranted) {
        _toast('rem_mic');
        return;
      }
      await nativeTools.recPlayStop();
      if (_audio.isNotEmpty) {
        await nativeTools.recDelete(_audio);
        _audio = '';
      }
      await app.player.pause();
      final String r = await nativeTools.recStart(_recName);
      if (r != 'ok') {
        _toast('rem_mic');
        return;
      }
      _secs = 0;
      _recording = true;
      _tick = Timer.periodic(const Duration(seconds: 1), (Timer t) {
        if (!mounted) return;
        setState(() => _secs += 1);
        if (_secs >= kNoteMaxSec) unawaited(_stopRec());
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopRec() async {
    if (!_recording) return;
    _tick?.cancel();
    _tick = null;
    setState(() {
      _recording = false;
      _busy = true;
    });
    try {
      final String r = await nativeTools.recStop();
      if (r == 'ok') {
        final List<RecordingFile> list = await nativeTools.recList();
        for (final RecordingFile f in list) {
          if (f.path.endsWith('/$_recName.m4a')) _audio = f.path;
        }
        if (_audio.isEmpty) _toast('rem_short');
      } else if (r == 'short') {
        _toast('rem_short');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePreview() async {
    if (_audio.isEmpty) return;
    if (_previewing) {
      await nativeTools.recPlayStop();
      if (mounted) setState(() => _previewing = false);
      return;
    }
    final bool ok = await nativeTools.recPlay(_audio);
    if (mounted) setState(() => _previewing = ok);
  }

  Future<void> _pickDay() async {
    final DateTime now = DateTime.now();
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (d != null && mounted) setState(() => _day = d);
  }

  Future<void> _pickTime() async {
    final TimeOfDay? t = await showTimePicker(context: context, initialTime: _time);
    if (t != null && mounted) setState(() => _time = t);
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_recording) await _stopRec();
    if (!mounted) return;
    final String text = _text.text.trim();
    if (text.isEmpty && _audio.isEmpty) {
      _toast('note_need');
      return;
    }
    await nativeTools.recPlayStop();
    final DateTime when = DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);
    _saved = true;
    await notes.add(NoteItem(id: _id, whenMs: when.millisecondsSinceEpoch, text: text, audio: _audio));
    if (!mounted) return;
    showToast(context, context.tr('note_saved'));
    Navigator.of(context).pop();
  }

  String _mmss(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  Widget _box(Widget child) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textHi, size: 20),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Text(
                        context.tr('note_title'),
                        style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: <Widget>[
                    _box(
                      ListTile(
                        leading: const Icon(Icons.event_rounded, color: AppColors.amber),
                        title: Text(
                          '${_day.year}/${two(_day.month)}/${two(_day.day)}',
                          style: const TextStyle(color: AppColors.textHi, fontSize: 18),
                        ),
                        onTap: _pickDay,
                      ),
                    ),
                    _box(
                      ListTile(
                        leading: const Icon(Icons.schedule_rounded, color: AppColors.cyan),
                        title: Text(
                          _time.format(context),
                          style: const TextStyle(color: AppColors.textHi, fontSize: 18),
                        ),
                        onTap: _pickTime,
                      ),
                    ),
                    _box(
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: TextField(
                          controller: _text,
                          minLines: 4,
                          maxLines: 10,
                          maxLength: 2000,
                          style: const TextStyle(color: AppColors.textHi, height: 1.3),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: context.tr('note_hint'),
                            hintStyle: const TextStyle(color: AppColors.textLow),
                            counterText: '',
                          ),
                        ),
                      ),
                    ),
                    _box(
                      ListTile(
                        leading: Icon(
                          _recording ? Icons.fiber_manual_record_rounded : Icons.mic_rounded,
                          color: _recording ? AppColors.rose : AppColors.pink,
                        ),
                        title: Text(
                          _recording
                              ? '${context.tr('rem_stop')}  ${_mmss(_secs)}'
                              : (_audio.isNotEmpty ? context.tr('rem_voice') : context.tr('rem_record')),
                          style: const TextStyle(color: AppColors.textHi, fontSize: 15),
                        ),
                        trailing: _audio.isNotEmpty && !_recording
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  IconButton(
                                    icon: Icon(
                                      _previewing ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded,
                                      color: AppColors.textHi,
                                    ),
                                    onPressed: _togglePreview,
                                  ),
                                  const Icon(Icons.check_circle_rounded, color: AppColors.cyan),
                                ],
                              )
                            : null,
                        onTap: _busy ? null : (_recording ? _stopRec : _startRec),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: AppColors.violet,
                    ),
                    child: Text(context.tr('note_save')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
