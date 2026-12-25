// 行事曆提醒：選日期（日曆）、選時間、寫一句話，聲音用自己錄的一段話，或選一首歌／內建聲音。
// 時間到的時候走和鬧鐘一樣的路徑（全螢幕響鈴，App 關著也會響）；錄的聲音在響完之後自動刪掉。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alarm.dart';
import 'alarm_ui.dart' show pickAlarmSource;
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';

/// 錄音最長幾秒（到了自動停）。
const int kReminderMaxSec = 60;

Future<void> openReminderEditor(BuildContext context, {DateTime? day, AlarmItem? existing}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => ReminderEditor(day: day, existing: existing)),
  );
}

class ReminderEditor extends StatefulWidget {
  const ReminderEditor({super.key, this.day, this.existing});

  /// 先選好的日期（從行事曆點進來時）。
  final DateTime? day;

  /// 要修改的提醒（沒有就是新增）。
  final AlarmItem? existing;

  @override
  State<ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<ReminderEditor> {
  late final int _id = widget.existing?.id ?? alarms.newId();
  final TextEditingController _note = TextEditingController();

  /// 修改時原本的聲音（取消的話不能把它刪掉）。
  String? _origSource;
  late DateTime _day;
  late TimeOfDay _time;
  String _source = 'tune:soundlight_sunrise';
  bool _recording = false;
  bool _busy = false;
  bool _previewing = false;
  bool _saved = false;
  int _secs = 0;
  Timer? _tick;

  /// 重複：0 = 只一次（要選日期）；1 = 每天；2 = 每週的指定星期。
  int _rep = 0;

  /// 每週重複的星期（bit0 = 星期一），至少留一天。
  int _wdays = 0;

  late final String _recName = widget.existing == null ? 'rem_$_id' : 'rem_${_id}_${DateTime.now().millisecondsSinceEpoch}';
  bool get _hasRec => _source.startsWith('rec:');

  @override
  void initState() {
    super.initState();
    final DateTime n = DateTime.now().add(const Duration(hours: 1));
    final AlarmItem? ex = widget.existing;
    if (ex != null) {
      // 修改：把原本的設定全部放進來
      final DateTime t0 = DateTime.now();
      final DateTime d0 = ex.date > 0
          ? DateTime(ex.date ~/ 10000, (ex.date ~/ 100) % 100, ex.date % 100)
          : DateTime(t0.year, t0.month, t0.day);
      _day = d0;
      _time = TimeOfDay(hour: ex.hour, minute: ex.minute);
      _note.text = ex.note;
      _source = ex.source;
      _origSource = ex.source;
      _rep = ex.days == 0 ? 0 : (ex.days == 127 ? 1 : 2);
      _wdays = ex.days == 0 || ex.days == 127 ? 1 << (_day.weekday - 1) : ex.days;
      return;
    }
    final DateTime d0 = widget.day ?? n;
    _day = DateTime(d0.year, d0.month, d0.day);
    _time = TimeOfDay(hour: n.hour, minute: n.minute);
    _wdays = 1 << (_day.weekday - 1);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _note.dispose();
    if (_recording) unawaited(nativeTools.recDiscard());
    unawaited(nativeTools.recPlayStop());
    if (!_saved && _hasRec && _source != _origSource) unawaited(nativeTools.recDelete(_source.substring(4)));
    super.dispose();
  }

  void _toast(String key) {
    if (mounted) showToast(context, context.tr(key));
  }

  /// 之前錄的那一段丟掉（重錄，或改選別的聲音）。
  Future<void> _dropRec() async {
    await nativeTools.recPlayStop();
    if (_hasRec && _source != _origSource) {
      await nativeTools.recDelete(_source.substring(4));
    }
    _source = 'tune:soundlight_sunrise';
    _previewing = false;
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
      await _dropRec();
      await app.player.pause(); // 不然音樂會錄進去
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
        if (_secs >= kReminderMaxSec) unawaited(_stopRec());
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
          if (f.path.endsWith('/$_recName.m4a')) _source = 'rec:${f.path}';
        }
        if (!_hasRec) _toast('rem_short');
      } else if (r == 'short') {
        _toast('rem_short');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePreview() async {
    if (!_hasRec) return;
    if (_previewing) {
      await nativeTools.recPlayStop();
      if (mounted) setState(() => _previewing = false);
      return;
    }
    final bool ok = await nativeTools.recPlay(_source.substring(4));
    if (mounted) setState(() => _previewing = ok);
  }

  Future<void> _pickSound() async {
    if (_recording) await _stopRec();
    if (!mounted) return;
    final String? v = await pickAlarmSource(context);
    if (v == null || !mounted) return;
    await _dropRec();
    if (mounted) setState(() => _source = v);
  }

  Future<void> _pickTime() async {
    final TimeOfDay? t = await showTimePicker(context: context, initialTime: _time);
    if (t != null && mounted) setState(() => _time = t);
  }

  /// 每天／每週的「從哪一天開始」：選一個日期（今天以後）。
  Future<void> _pickStart() async {
    final DateTime t = DateTime.now();
    final DateTime first = DateTime(t.year, t.month, t.day);
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(first) ? first : _day,
      firstDate: first,
      lastDate: DateTime(first.year + 3, first.month, first.day),
    );
    if (d != null && mounted) setState(() => _day = DateTime(d.year, d.month, d.day));
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_recording) await _stopRec();
    if (!mounted) return;
    final bool repeat = _rep != 0;
    if (!repeat) {
      final DateTime when = DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);
      if (!when.isAfter(DateTime.now().add(const Duration(seconds: 30)))) {
        _toast('rem_past');
        return;
      }
    }
    await nativeTools.recPlayStop();
    final DateTime t0 = DateTime.now();
    final int todayKey = t0.year * 10000 + t0.month * 100 + t0.day;
    final int startKey = _day.year * 10000 + _day.month * 100 + _day.day;
    // 只一次：指定日期、days = 0；每天／每週：days 是星期的組合，日期是「從哪一天開始」
    // （選今天或更早就不用記，0 = 從現在開始）。
    final AlarmItem a = AlarmItem(
      id: _id,
      hour: _time.hour,
      minute: _time.minute,
      days: _rep == 1 ? 127 : (_rep == 2 ? _wdays : 0),
      source: _source,
      gradual: false,
      date: repeat ? (startKey > todayKey ? startKey : 0) : startKey,
      note: _note.text.trim(),
      rem: true,
    );
    final int at = alarms.items.indexWhere((AlarmItem x) => x.id == _id);
    if (at >= 0) {
      a.on = alarms.items[at].on;
      alarms.items[at] = a;
    } else {
      alarms.items.add(a);
    }
    _saved = true;
    // 修改時換了聲音：原本錄的那段不要了
    final String? old = _origSource;
    if (old != null && old.startsWith('rec:') && old != _source) unawaited(nativeTools.recDelete(old.substring(4)));
    await alarms.save();
    if (!mounted) return;
    showToast(context, context.tr('rem_saved'));
    Navigator.of(context).pop();
  }

  String _mmss(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  Widget _head(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.violetSoft,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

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

  /// 「重複」：只一次／每天／每週，每週時再選星期幾。
  Widget _repeatPart(BuildContext context, DateTime first) {
    final List<String> names = MaterialLocalizations.of(context).narrowWeekdays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _head(context.tr('alarm_repeat')),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: <Widget>[
            for (final MapEntry<String, int> e in <String, int>{
              'alarm_once': 0,
              'alarm_every_day': 1,
              'rem_rep_weekly': 2,
            }.entries)
              ChoiceChip(
                label: Text(context.tr(e.key)),
                selected: _rep == e.value,
                onSelected: (_) => setState(() => _rep = e.value),
              ),
          ],
        ),
        if (_rep == 2) ...<Widget>[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (int bit = 0; bit < 7; bit++)
                GestureDetector(
                  onTap: () => setState(() {
                    final int next = _wdays ^ (1 << bit);
                    if (next != 0) _wdays = next; // 至少要留一天
                  }),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (_wdays & (1 << bit)) != 0 ? AppColors.violet : AppColors.glass,
                    ),
                    child: Text(
                      names[(bit + 1) % 7],
                      style: const TextStyle(color: AppColors.textHi, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (_rep == 0)
          _box(
            CalendarDatePicker(
              initialDate: _day.isBefore(first) ? first : _day,
              firstDate: first,
              lastDate: DateTime(first.year + 3, first.month, first.day),
              onDateChanged: (DateTime d) => setState(() => _day = d),
            ),
          )
        else ...<Widget>[
          _box(
            ListTile(
              leading: const Icon(Icons.event_available_rounded, color: AppColors.amber),
              title: Text(
                _dateText(_day.isBefore(first) ? first : _day),
                style: const TextStyle(color: AppColors.textHi, fontSize: 20, fontWeight: FontWeight.w300),
              ),
              subtitle: Text(context.tr('rem_start'), style: const TextStyle(color: AppColors.textLow)),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textLow),
              onTap: _pickStart,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              context.tr('rem_rep_note2'),
              style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.35),
            ),
          ),
        ],
      ],
    );
  }

  /// 「2026/12/30」。
  String _dateText(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final DateTime today = DateTime.now();
    final DateTime first = DateTime(today.year, today.month, today.day);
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
                        context.tr('rem_title'),
                        style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: <Widget>[
                    _repeatPart(context, first),
                    _box(
                      ListTile(
                        leading: const Icon(Icons.schedule_rounded, color: AppColors.cyan),
                        title: Text(
                          _time.format(context),
                          style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w300),
                        ),
                        subtitle: Text(context.tr('rem_time'), style: const TextStyle(color: AppColors.textLow)),
                        onTap: _pickTime,
                      ),
                    ),
                    _box(
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: TextField(
                          controller: _note,
                          maxLength: 60,
                          style: const TextStyle(color: AppColors.textHi),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: context.tr('rem_note_hint'),
                            hintStyle: const TextStyle(color: AppColors.textLow),
                            counterText: '',
                          ),
                        ),
                      ),
                    ),
                    _head(context.tr('rem_sound')),
                    _box(
                      ListTile(
                        leading: Icon(
                          _recording ? Icons.fiber_manual_record_rounded : Icons.mic_rounded,
                          color: _recording ? AppColors.rose : AppColors.pink,
                        ),
                        title: Text(
                          _recording
                              ? '${context.tr('rem_stop')}  ${_mmss(_secs)}'
                              : (_hasRec ? context.tr('rem_voice') : context.tr('rem_record')),
                          style: const TextStyle(color: AppColors.textHi, fontSize: 15),
                        ),
                        subtitle: Text(
                          context.tr('rem_voice_note'),
                          style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                        ),
                        trailing: _hasRec && !_recording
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
                    _box(
                      ListTile(
                        leading: const Icon(Icons.music_note_rounded, color: AppColors.pink),
                        title: Text(
                          context.tr('rem_choose'),
                          style: const TextStyle(color: AppColors.textHi, fontSize: 15),
                        ),
                        subtitle: _hasRec
                            ? null
                            : Text(
                                alarms.sourceLabel(context, _source),
                                style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                              ),
                        trailing: _hasRec ? null : const Icon(Icons.check_circle_rounded, color: AppColors.cyan),
                        onTap: _pickSound,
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
                    child: Text(context.tr('rem_save')),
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
