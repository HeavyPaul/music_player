// 鬧鐘的畫面：鬧鐘清單、新增／修改、選聲音，還有鬧鐘響的時候的畫面。

import 'dart:async';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'activity_page.dart' show ActivityBell;
import 'activity.dart' show ActKind, ActivityLog;
import 'alarm.dart';
import 'config.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'timer_ui.dart';
import 'util.dart';
import 'bg_job.dart' show noteFail;

String _time(BuildContext context, int hour, int minute) =>
    TimeOfDay(hour: hour, minute: minute).format(context);

// =====================================================================
// 試聽：選聲音的時候，先點一下聽聽看，再按「選擇」
// =====================================================================

class _Preview extends ChangeNotifier {
  /// 正在試聽的是哪一個：'tune:名稱' 或 'song:編號'。
  String? key;
  Timer? _timer;

  Future<void> toggle(String kind, String value) async {
    final String k = '$kind:$value';
    if (key == k) {
      await stop();
      return;
    }
    try {
      await app.player.pause(); // 先暫停正在聽的音樂
    } catch (_) {
      // 暫停失敗就算了。
    }
    final bool ok = await nativeTools.previewPlay(kind, value);
    key = ok ? k : null;
    notifyListeners();
    _timer?.cancel();
    if (ok) {
      _timer = Timer.periodic(const Duration(milliseconds: 700), (Timer t) async {
        if (!await nativeTools.previewPlaying()) {
          t.cancel();
          key = null;
          notifyListeners();
        }
      });
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    final bool was = key != null;
    key = null;
    if (was) notifyListeners();
    await nativeTools.previewStop();
  }

  /// 畫面關掉時用：停止試聽，但不通知畫面（畫面已經不在了）。
  void reset() {
    _timer?.cancel();
    key = null;
    unawaited(nativeTools.previewStop());
  }
}

final _Preview _preview = _Preview();

// =====================================================================
// 鬧鐘清單
// =====================================================================

class AlarmPage extends StatefulWidget {
  const AlarmPage({super.key, this.embedded = false});

  /// true：放在首頁裡面（下面的五個標籤還在，沒有返回鈕）；false：自己一整頁。
  final bool embedded;

  @override
  State<AlarmPage> createState() => _AlarmPageState();
}

class _AlarmPageState extends State<AlarmPage> {
  /// 0 = 鬧鐘，1 = 倒數，2 = 碼錶。
  int _mode = 0;

  Future<void> _edit(BuildContext context, AlarmItem? existing) => openAlarmEditor(context, existing: existing);

  @override
  Widget build(BuildContext context) {
    final Widget content = ListenableBuilder(
      listenable: alarms,
      builder: (BuildContext context, Widget? child) {
        return Column(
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
                  // 長按標題：打開「測試鬧鐘／鬧鐘紀錄」（給回報問題用，平常不顯示）。
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: () => unawaited(showAlarmTools(context)),
                    child: Text(
                      context.tr('clock_title'),
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const ActivityBell(),
                ],
              ),
            ),
            _modeBar(context),
            if (_mode == 1)
              const Expanded(child: CountdownView())
            else if (_mode == 2)
              const Expanded(child: StopwatchView())
            else ...<Widget>[
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(
                context.tr('alarm_countdown'),
                style: const TextStyle(color: AppColors.textHi, fontSize: 14.5),
              ),
              value: alarms.countdown,
              onChanged: alarms.setCountdown,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(
                context.tr('alarm_snooze_len'),
                style: const TextStyle(color: AppColors.textHi, fontSize: 14.5),
              ),
              trailing: Text(
                context.tr('alarm_min', <String, String>{'n': '${alarms.snoozeMin}'}),
                style: const TextStyle(color: AppColors.violetSoft, fontSize: 14.5),
              ),
              onTap: () async {
                final int? v = await showAppSheet<int>(
                  context,
                  (BuildContext c) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox(height: 8),
                      for (final int m in <int>[1, 3, 5, 10, 15, 20, 30])
                        MenuRow(
                          icon: alarms.snoozeMin == m
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          label: c.tr('alarm_min', <String, String>{'n': '$m'}),
                          onTap: () => Navigator.of(c).pop(m),
                        ),
                      const SizedBox(height: 12),
                    ],
                  ),
                );
                if (v != null) await alarms.setSnoozeMin(v);
              },
            ),
            if (alarms.lastSync == 'inexact')
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('alarm_inexact'),
                        style: const TextStyle(
                          color: AppColors.amber,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await nativeTools.alarmSettings();
                      },
                      child: Text(context.tr('alarm_allow')),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                children: <Widget>[
                  if (alarms.plain.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 28, 16, 20),
                      child: Text(
                        context.tr('alarm_empty'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textLow,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  for (final AlarmItem a in alarms.plain) _card(context, a),
                  if (alarms.plain.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 14, 6, 0),
                      child: Text(
                        context.tr('alarm_tip'),
                        style: const TextStyle(
                          color: AppColors.textLow,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  const _AlarmHealthCard(key: ValueKey<String>('alarm-health')),
                  const SizedBox(height: 28),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _edit(context, null),
                  icon: const Icon(Icons.add_alarm_rounded),
                  label: Text(context.tr('alarm_add')),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
            ],
          ],
        );
      },
    );
    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(child: SafeArea(child: content)),
    );
  }

  /// 標題下面的三個小標籤：鬧鐘／倒數／碼錶。
  Widget _modeBar(BuildContext context) {
    final List<String> names = <String>[
      context.tr('alm_tab_alarm'),
      context.tr('alm_tab_countdown'),
      context.tr('alm_tab_stopwatch'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < names.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _mode = i),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    gradient: _mode == i ? AppColors.accent : null,
                    color: _mode == i ? null : AppColors.glass,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    names[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _mode == i ? Colors.white : AppColors.textMid,
                      fontSize: 14,
                      fontWeight: _mode == i ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context, AlarmItem a) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _edit(context, a),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _time(context, a.hour, a.minute),
                        style: TextStyle(
                          color: a.on ? AppColors.textHi : AppColors.textLow,
                          fontSize: 32,
                          fontWeight: FontWeight.w300,
                        ),
                      ),
                      if (a.name.isNotEmpty)
                        Text(
                          a.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textHi, fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        '${alarms.daysText(context, a)} · ${alarms.sourceLabel(context, a.source)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMid,
                          fontSize: 13,
                        ),
                      ),
                      if (a.note.isNotEmpty)
                        Text(
                          a.note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                        ),
                    ],
                  ),
                ),
                Switch(
                  value: a.on,
                  onChanged: (bool v) {
                    a.on = v;
                    // 指定日期的鬧鐘，日期已經過了又打開：改成「下一次」響。
                    if (v && !a.stillAhead) a.date = 0;
                    unawaited(alarms.save());
                    final String hhmm = '${a.hour.toString().padLeft(2, '0')}:${a.minute.toString().padLeft(2, '0')}';
                    ActivityLog.instance.add(
                      ActKind.job,
                      context.tr(v ? 'act_alarm_on' : 'act_alarm_off', <String, String>{'t': hhmm}),
                      go: 'alarm',
                      ref: a.id,
                      steps: <String>[v ? 'on' : 'off'],
                      names: <String>[context.tr(v ? 'act_by_you_on' : 'act_by_you_off')],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// 新增／修改一個鬧鐘
// =====================================================================

/// 新增或修改一個鬧鐘。[day] 有給的話（從行事曆來），新的鬧鐘只在那一天響。
Future<void> openAlarmEditor(BuildContext context, {AlarmItem? existing, DateTime? day}) async {
  final bool isNew = existing == null;
  // 新增鬧鐘：一開始的時間是「下一分鐘」（只算到分；例如現在 01:00:30 就是 01:01）。指定了別天的話還是 7:00。
  final DateTime now = DateTime.now();
  final bool today = day == null || (day.year == now.year && day.month == now.month && day.day == now.day);
  final DateTime nextMin = DateTime(now.year, now.month, now.day, now.hour, now.minute).add(const Duration(minutes: 1));
  // 改的是複本：按取消就不會動到原本的鬧鐘。
  final AlarmItem draft = AlarmItem(
    id: existing?.id ?? alarms.newId(),
    hour: existing?.hour ?? (today ? nextMin.hour : 7),
    minute: existing?.minute ?? (today ? nextMin.minute : 0),
    days: existing?.days ?? 0,
    source: existing?.source ?? 'tune:soundlight_sunrise',
    gradual: existing?.gradual ?? true,
    bg: existing?.bg ?? 'sunrise',
    date: existing?.date ?? (day == null ? 0 : day.year * 10000 + day.month * 100 + day.day),
    name: existing?.name ?? '',
    note: existing?.note ?? '',
  );
  final bool? saved = await showAppSheet<bool>(
    context,
    (BuildContext c) => _AlarmEditor(draft: draft, isNew: isNew),
  );
  if (saved == true) {
    draft.on = true;
    if (draft.days != 0) draft.date = 0; // 有選重複，就不是「只響那一天」了
    final int at = alarms.items.indexWhere((AlarmItem e) => e.id == draft.id);
    if (at >= 0) {
      alarms.items[at] = draft;
    } else {
      alarms.items.add(draft);
    }
    await alarms.save();
  } else if (saved == false && !isNew) {
    alarms.items.removeWhere((AlarmItem e) => e.id == draft.id);
    await alarms.save();
  }
}

/// 選聲音來源（內建音樂、手機鬧鈴、歌、歌單、片段）。回傳來源字串；沒選就是 null。鬧鐘和倒數都用這個。
Future<String?> pickAlarmSource(BuildContext context) async {
    final String? v = await showAppSheet<String>(
      context,
      (BuildContext c) => const _SourceSheet(),
    );
    if (v == null || !context.mounted) return null;
    if (v == 'sys' || v.startsWith('tune:')) {
      return v;
    }
    if (v == 'clip:pick') {
      final String? clip = await showAppSheet<String>(
        context,
        (BuildContext c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.6),
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                  child: Text(
                    c.tr('alarm_a_clip'),
                    style: const TextStyle(
                      color: AppColors.textHi,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final SavedClip k in app.clips)
                  ListenableBuilder(
                    listenable: _preview,
                    builder: (BuildContext c2, Widget? child) {
                      final String segKey = '${k.songId}_${k.startMs}_${k.endMs}';
                      final bool on = _preview.key == 'seg:$segKey';
                      return ListTile(
                        leading: IconButton(
                          icon: Icon(
                            on ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                            color: AppColors.violetSoft,
                            size: 32,
                          ),
                          onPressed: () => _preview.toggle('seg', segKey),
                        ),
                        title: Text(k.name, style: const TextStyle(color: AppColors.textHi)),
                        subtitle: Text(
                          fmtMs(k.lengthMs),
                          style: const TextStyle(color: AppColors.textLow),
                        ),
                        trailing: TextButton(
                          onPressed: () => Navigator.of(c).pop('clip:${k.id}'),
                          child: Text(c.tr('alarm_select')),
                        ),
                        onTap: () => _preview.toggle('seg', segKey),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      );
      unawaited(_preview.stop());
      return clip;
    }
    // 點到「全部歌曲／我的最愛／歌單」：打開裡面的歌，可以選單獨一首，或整份歌單。
    final bool one = v == 'song:pick';
    final String source = one ? 'all' : v;
    final List<SongModel> songs =
        alarms.songsFor(AlarmItem(id: 0, hour: 0, minute: 0, source: source));
    final String? picked = await showAppSheet<String>(
      context,
      (BuildContext c) => _SongPickSheet(songs: songs, whole: one ? null : v),
    );
    return picked;
}

class _AlarmEditor extends StatefulWidget {
  const _AlarmEditor({required this.draft, required this.isNew});

  final AlarmItem draft;
  final bool isNew;

  @override
  State<_AlarmEditor> createState() => _AlarmEditorState();
}

class _AlarmEditorState extends State<_AlarmEditor> {
  AlarmItem get a => widget.draft;

  late final TextEditingController _nameCtl = TextEditingController(text: widget.draft.name);
  late final TextEditingController _noteCtl = TextEditingController(text: widget.draft.note);

  @override
  void dispose() {
    _nameCtl.dispose();
    _noteCtl.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final TimeOfDay? t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: a.hour, minute: a.minute),
    );
    if (t != null) {
      setState(() {
        a.hour = t.hour;
        a.minute = t.minute;
      });
    }
  }

  Future<void> _pickSource() async {
    final String? v = await pickAlarmSource(context);
    if (v != null && mounted) setState(() => a.source = v);
  }

  @override
  Widget build(BuildContext context) {
    final List<String> names = MaterialLocalizations.of(context).narrowWeekdays;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        20,
        22,
        22 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            context.tr(widget.isNew ? 'alarm_add' : 'alarm_edit'),
            style: const TextStyle(
              color: AppColors.textHi,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: _pickTime,
              child: Text(
                _time(context, a.hour, a.minute),
                style: const TextStyle(
                  color: AppColors.textHi,
                  fontSize: 52,
                  fontWeight: FontWeight.w300,
                ),
              ),
            ),
          ),
          TextField(
            controller: _nameCtl,
            maxLength: 40,
            style: const TextStyle(color: AppColors.textHi),
            decoration: InputDecoration(labelText: context.tr('alarm_name_hint'), counterText: ''),
            onChanged: (String v) => a.name = v.trim(),
          ),
          TextField(
            controller: _noteCtl,
            maxLength: 120,
            minLines: 1,
            maxLines: 3,
            style: const TextStyle(color: AppColors.textHi),
            decoration: InputDecoration(labelText: context.tr('alarm_why_hint'), counterText: ''),
            onChanged: (String v) => a.note = v.trim(),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('alarm_repeat'),
            style: const TextStyle(color: AppColors.textMid, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final MapEntry<String, int> e in <String, int>{
                'alarm_once': 0,
                'alarm_every_day': 127,
                'alarm_weekdays': 31,
                'alarm_weekends': 96,
              }.entries)
                ChoiceChip(
                  label: Text(context.tr(e.key)),
                  selected: a.days == e.value,
                  onSelected: (_) => setState(() => a.days = e.value),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (int bit = 0; bit < 7; bit++)
                GestureDetector(
                  onTap: () => setState(() => a.days ^= (1 << bit)),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (a.days & (1 << bit)) != 0
                          ? AppColors.violet
                          : AppColors.glass,
                    ),
                    child: Text(
                      names[(bit + 1) % 7],
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            alarms.daysText(context, a),
            style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.music_note_rounded, color: AppColors.textHi),
            title: Text(
              context.tr('alarm_source'),
              style: const TextStyle(color: AppColors.textHi),
            ),
            subtitle: Text(
              alarms.sourceLabel(context, a.source),
              style: const TextStyle(color: AppColors.textMid),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textLow,
            ),
            onTap: _pickSource,
          ),
          if (a.isMusic)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.tr('alarm_gradual'),
                style: const TextStyle(color: AppColors.textHi),
              ),
              value: a.gradual,
              onChanged: (bool v) => setState(() => a.gradual = v),
            ),
          const SizedBox(height: 6),
          Text(
            context.tr('alarm_bg'),
            style: const TextStyle(color: AppColors.textMid, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (final String k in kAlarmBgs)
                GestureDetector(
                  onTap: () => setState(() => a.bg = k),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: alarmBgColors(k),
                          ),
                          border: Border.all(
                            color: a.bg == k ? AppColors.textHi : AppColors.line,
                            width: a.bg == k ? 3 : 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr('bg_$k'),
                        style: const TextStyle(color: AppColors.textMid, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              GestureDetector(
                onTap: () async {
                  final String path = await nativeTools.pickImage();
                  if (path.isNotEmpty && mounted) {
                    setState(() => a.bg = 'photo:$path');
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 58,
                      height: 58,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.glass,
                        border: Border.all(
                          color: a.bg.startsWith('photo:') ? AppColors.textHi : AppColors.line,
                          width: a.bg.startsWith('photo:') ? 3 : 1,
                        ),
                      ),
                      child: a.bg.startsWith('photo:')
                          ? Image.file(
                              File(a.bg.substring(6)),
                              fit: BoxFit.cover,
                              cacheWidth: 120,
                              errorBuilder: (BuildContext c, Object e, StackTrace? st) =>
                                  const Icon(Icons.add_photo_alternate_outlined, color: AppColors.textHi),
                            )
                          : const Icon(Icons.add_photo_alternate_outlined, color: AppColors.textHi),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.tr('bg_photo'),
                      style: const TextStyle(color: AppColors.textMid, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              if (!widget.isNew)
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    context.tr('delete'),
                    style: const TextStyle(color: AppColors.rose),
                  ),
                ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.tr('cancel')),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  if (!a.stillAhead) {
                    noteFail(context.tr('rem_past'));
                    return;
                  }
                  Navigator.of(context).pop(true);
                },
                child: Text(context.tr('save')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceSheet extends StatefulWidget {
  const _SourceSheet({this.songOnly = false});

  /// true = 只是要挑「一首歌」（設定的換音效用）：不顯示內建鈴聲、手機鬧鈴、片段，點歌單就進去選歌。
  final bool songOnly;

  @override
  State<_SourceSheet> createState() => _SourceSheetState();
}

class _SourceSheetState extends State<_SourceSheet> {
  @override
  void dispose() {
    _preview.reset();
    super.dispose();
  }

  Widget _group(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 4),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.textLow,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
          ),
        ),
      );

  Widget _row(BuildContext context, IconData icon, String label, String value) {
    return ListTile(
      leading: Icon(icon, color: AppColors.textHi),
      title: Text(label, style: const TextStyle(color: AppColors.textHi)),
      onTap: () => Navigator.of(context).pop(value),
    );
  }

  Widget _tuneRow(BuildContext context, String t) {
    return ListenableBuilder(
      listenable: _preview,
      builder: (BuildContext c, Widget? child) {
        final bool on = _preview.key == 'tune:$t';
        return ListTile(
          leading: Icon(
            on ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
            color: AppColors.violetSoft,
            size: 32,
          ),
          title: Text(
            c.tr('tune_${t.substring(11)}'),
            style: const TextStyle(color: AppColors.textHi),
          ),
          trailing: TextButton(
            onPressed: () => Navigator.of(c).pop('tune:$t'),
            child: Text(c.tr('alarm_select')),
          ),
          onTap: () => _preview.toggle('tune', t),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            if (!widget.songOnly) ...<Widget>[
              _group(context.tr('alarm_grp_tunes')),
              for (final String t in kAlarmTunes) _tuneRow(context, t),
              _row(context, Icons.alarm_rounded, context.tr('alarm_sys'), 'sys'),
            ],
            _group(context.tr('alarm_grp_music')),
            _row(context, Icons.shuffle_rounded, context.tr('alarm_all'), 'all'),
            _row(context, Icons.favorite_rounded, context.tr('pl_favourites'), 'fav'),
            _row(context, Icons.history_rounded, context.tr('pl_recent'), 'recent'),
            _row(context, Icons.trending_up_rounded, context.tr('pl_most_played'), 'most'),
            for (final UserPlaylist p in app.playlists)
              _row(context, Icons.queue_music_rounded, p.name, 'pl:${p.id}'),
            if (!widget.songOnly)
              _row(context, Icons.music_note_rounded, context.tr('alarm_one_song'), 'song:pick'),
            if (!widget.songOnly && kNativeEnabled && app.clips.isNotEmpty)
              _row(context, Icons.content_cut_rounded, context.tr('alarm_a_clip'), 'clip:pick'),
          ],
        ),
      ),
    );
  }
}

/// 挑一首歌（設定的「換音效」用）：先選「全部歌曲／我的最愛／最近播放／歌單…」，再從裡面挑一首。
/// 在挑歌的畫面按返回，會回到歌單那一層。回傳歌曲編號；整個取消就回傳 null。
Future<int?> pickOneSong(BuildContext context) async {
  while (context.mounted) {
    final String? v = await showAppSheet<String>(
      context,
      (BuildContext c) => const _SourceSheet(songOnly: true),
    );
    if (v == null || !context.mounted) return null;
    final List<SongModel> songs =
        alarms.songsFor(AlarmItem(id: 0, hour: 0, minute: 0, source: v == 'song:pick' ? 'all' : v));
    final String? picked = await showAppSheet<String>(
      context,
      (BuildContext c) => _SongPickSheet(songs: songs),
    );
    unawaited(_preview.stop());
    if (picked != null && picked.startsWith('song:')) return int.tryParse(picked.substring(5));
  }
  return null;
}

class _SongPickSheet extends StatefulWidget {
  const _SongPickSheet({required this.songs, this.whole});

  final List<SongModel> songs;

  /// 不是 null 的話，最上面多一列「用整份歌單（隨機播）」，按了就回傳這個來源。
  final String? whole;

  @override
  State<_SongPickSheet> createState() => _SongPickSheetState();
}

class _SongPickSheetState extends State<_SongPickSheet> {
  String _q = '';

  @override
  void dispose() {
    _preview.reset();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String q = _q.trim().toLowerCase();
    final List<SongModel> list = q.isEmpty
        ? widget.songs
        : widget.songs
            .where(
              (SongModel s) =>
                  s.title.toLowerCase().contains(q) ||
                  (s.artist ?? '').toLowerCase().contains(q),
            )
            .toList();
    final bool hasWhole = widget.whole != null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: TextField(
                  autofocus: false,
                  style: const TextStyle(color: AppColors.textHi),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: context.tr('search_hint'),
                  ),
                  onChanged: (String v) => setState(() => _q = v),
                ),
              ),
              if (hasWhole)
                ListTile(
                  leading: const Icon(Icons.shuffle_rounded, color: AppColors.violetSoft),
                  title: Text(
                    context.tr('alarm_pick_whole'),
                    style: const TextStyle(
                      color: AppColors.violetSoft,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () => Navigator.of(context).pop(widget.whole),
                ),
              if (hasWhole)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 2),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      context.tr('alarm_pick_song'),
                      style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                    ),
                  ),
                ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          context.tr('list_empty'),
                          style: const TextStyle(color: AppColors.textLow),
                        ),
                      )
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (BuildContext c, int i) {
                          final SongModel s = list[i];
                          return ListenableBuilder(
                            listenable: _preview,
                            builder: (BuildContext c2, Widget? child) {
                              final bool on = _preview.key == 'song:${s.id}';
                              return ListTile(
                                leading: Icon(
                                  on
                                      ? Icons.stop_circle_rounded
                                      : Icons.play_circle_fill_rounded,
                                  color: AppColors.violetSoft,
                                  size: 32,
                                ),
                                title: Text(
                                  s.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.textHi),
                                ),
                                subtitle: Text(
                                  s.artist ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.textLow),
                                ),
                                trailing: TextButton(
                                  onPressed: () =>
                                      Navigator.of(context).pop('song:${s.id}'),
                                  child: Text(context.tr('alarm_select')),
                                ),
                                onTap: () => _preview.toggle('song', '${s.id}'),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// 鬧鐘響了
// =====================================================================

/// 會自己擋掉背景程式的手機廠牌：要請使用者把電池用量設成「不受限制」。
const List<String> _kAggressiveMakers = <String>[
  'xiaomi',
  'redmi',
  'poco',
  'huawei',
  'honor',
  'oppo',
  'realme',
  'oneplus',
  'vivo',
  'samsung',
  'meizu',
];

/// 鬧鐘紀錄：顯示、複製、清除（回報問題時用）。
Future<void> showAlarmLog(BuildContext context) async {
  final String text = await nativeTools.alarmLog();
  if (!context.mounted) return;
  final String shown = text.isEmpty ? context.tr('alarm_log_empty') : text;
  await showDialog<void>(
    context: context,
    builder: (BuildContext dc) => AlertDialog(
      title: Text(dc.tr('alarm_log_title')),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          reverse: true,
          child: SelectableText(
            shown,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11, height: 1.35),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            unawaited(Clipboard.setData(ClipboardData(text: text)));
            showToast(dc, dc.tr('alarm_log_copied'));
          },
          child: Text(dc.tr('alarm_log_copy')),
        ),
        TextButton(
          onPressed: () {
            unawaited(nativeTools.alarmLogClear());
            Navigator.of(dc).pop();
          },
          child: Text(dc.tr('alarm_log_clear')),
        ),
        TextButton(onPressed: () => Navigator.of(dc).pop(), child: Text(dc.tr('close'))),
      ],
    ),
  );
}

/// 長按鬧鐘頁標題會出現：測試鬧鐘（10 秒後響一次）和鬧鐘紀錄。
Future<void> showAlarmTools(BuildContext context) {
  return showAppSheet<void>(
    context,
    (BuildContext c) => Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: 8),
        MenuRow(
          icon: Icons.notifications_active_outlined,
          label: c.tr('alarm_test'),
          onTap: () async {
            Navigator.of(c).pop();
            final bool ok = await alarms.startTest();
            if (!context.mounted) return;
            showToast(context, context.tr(ok ? 'alarm_test_started' : 'alarm_test_failed'));
          },
        ),
        MenuRow(
          icon: Icons.receipt_long_outlined,
          label: c.tr('alarm_log_title'),
          onTap: () {
            Navigator.of(c).pop();
            unawaited(showAlarmLog(context));
          },
        ),
        const SizedBox(height: 12),
      ],
    ),
  );
}

/// 「鬧鐘檢查」：看這支手機上有沒有會讓鬧鐘不準的設定，有的話才顯示，並給一個「前往設定」的按鈕。
class _AlarmHealthCard extends StatefulWidget {
  const _AlarmHealthCard({super.key});

  @override
  State<_AlarmHealthCard> createState() => _AlarmHealthCardState();
}

class _AlarmHealthCardState extends State<_AlarmHealthCard> with WidgetsBindingObserver {
  Map<String, Object?>? _health;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 從系統設定回來之後，重新看一次。
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final Map<String, Object?> h = await nativeTools.alarmHealth();
    if (!mounted) return;
    setState(() => _health = h);
  }

  /// 有問題的項目：每一個是 [文字的鍵, 要打開的設定頁]。
  List<List<String>> _issues(Map<String, Object?> h) {
    final List<List<String>> out = <List<String>>[];
    if (h['notif'] == false) out.add(<String>['alarm_h_notif', 'notif']);
    if (h['full'] == false) out.add(<String>['alarm_h_full', 'full']);
    final Object? maker = h['maker'];
    if (h['battery'] == false &&
        maker is String &&
        _kAggressiveMakers.any((String m) => maker.contains(m))) {
      out.add(<String>['alarm_h_battery', 'battery']);
    }
    final Object? vol = h['vol'];
    if (vol is num && vol.toInt() == 0) out.add(<String>['alarm_h_vol', 'sound']);
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? h = _health;
    if (h == null || h.isEmpty) return const SizedBox.shrink();
    final List<List<String>> issues = _issues(h);
    // 一切正常的時候不顯示（畫面保持乾淨）；有問題才出現，告訴使用者要去哪裡打開。
    if (issues.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.amber,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Text(
                  context.tr('alarm_health_title'),
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            for (final List<String> it in issues)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr(it[0]),
                        style: const TextStyle(color: AppColors.textMid, fontSize: 12.5, height: 1.4),
                      ),
                    ),
                    TextButton(
                      onPressed: () => unawaited(nativeTools.openSystemPage(it[1])),
                      child: Text(context.tr('alarm_h_fix')),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class AlarmRingPage extends StatefulWidget {
  const AlarmRingPage({super.key, required this.alarm});

  final AlarmItem alarm;

  @override
  State<AlarmRingPage> createState() => _AlarmRingPageState();
}

class _AlarmRingPageState extends State<AlarmRingPage> with WidgetsBindingObserver {
  Timer? _watch;
  bool _closed = false;

  /// 關掉這個畫面，而且只關一次。（按「停止」、計時器、回到 App 三條路都可能同時想關它，
  /// 關兩次就會把下面的首頁也關掉，剩下黑屏。）
  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    _watch?.cancel();
    final NavigatorState nav = Navigator.of(context);
    final ModalRoute<dynamic>? route = ModalRoute.of(context);
    if (route == null) return;
    if (route.isCurrent) {
      nav.pop();
    } else if (route.isActive) {
      // 上面還蓋著別的畫面（例如對話框）：只拿掉自己，不要把別人關掉。
      nav.removeRoute(route);
    }
  }

  /// 回到 App 時馬上看一次：鬧鐘如果已經在通知上停掉了，這個畫面就關掉（背景裡的計時器不一定會跑）。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(() async {
      if (await nativeTools.alarmFired() < 0 && mounted && !_closed) {
        unawaited(nativeTools.alarmLogAdd('ring page closed itself: alarm already stopped'));
        // 使用者自己把 App 點開了：之後不要再把 App 收起來
        alarms.ringClosedByResume = true;
        _close();
      }
    }());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 音樂是原生那邊播的。如果它已經停了（例如在通知上按了「停止」），這個畫面就自己關掉。
    _watch = Timer.periodic(const Duration(seconds: 2), (Timer t) async {
      if (await nativeTools.alarmFired() < 0) _close();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watch?.cancel();
    super.dispose();
  }

  Future<void> _end(bool snooze) async {
    await alarms.stopRinging(widget.alarm, snooze: snooze);
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final AlarmItem a = widget.alarm;
    final bool test = a.id == kTestAlarmId;
    final bool timer = a.id == kTimerAlarmId;
    final DateTime clock = DateTime.now();
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.base,
        body: _RingBackground(
          bg: a.bg,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: <Widget>[
                  const Spacer(),
                  Icon(timer ? Icons.timer_rounded : Icons.alarm_rounded, color: AppColors.amber, size: 56),
                  const SizedBox(height: 14),
                  Text(
                    timer
                        ? context.tr('cd_time_up')
                        : (test ? _time(context, clock.hour, clock.minute) : _time(context, a.hour, a.minute)),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textHi,
                      fontSize: timer ? 46 : 64,
                      fontWeight: FontWeight.w200,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    timer
                        ? context.tr('cd_note_title')
                        : (test
                            ? context.tr('alarm_test')
                            : (a.isReminder
                                ? (a.note.isEmpty ? context.tr('rem_default') : a.note)
                                : alarms.sourceLabel(context, a.source))),
                    style: const TextStyle(color: AppColors.textMid, fontSize: 16),
                  ),
                  const Spacer(),
                  if (!test && !timer) ...<Widget>[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => _end(true),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          foregroundColor: AppColors.textHi,
                          backgroundColor: const Color(0x66000000),
                        ),
                        child: Text(
                          context.tr('alarm_ring_snooze', <String, String>{'n': '${alarms.snoozeMin}'}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => _end(false),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                      child: Text(
                        context.tr('alarm_ring_stop'),
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// 每種背景的漸層顏色（上到下）。
List<Color> alarmBgColors(String k) {
  switch (k) {
    case 'sky':
      return const <Color>[Color(0xFF0F3D6E), Color(0xFF2E7CC7), Color(0xFF8EC9F0), Color(0xFFFFE9B0)];
    case 'meadow':
      return const <Color>[Color(0xFF0B3B2E), Color(0xFF1F7A55), Color(0xFF8BC96B), Color(0xFFF6E27A)];
    case 'night':
      return const <Color>[Color(0xFF0B0B1A), Color(0xFF1B1840), Color(0xFF2B2160), Color(0xFF3A2A6E)];
    default:
      return const <Color>[Color(0xFF1B1B3A), Color(0xFF7B2D6B), Color(0xFFE8604C), Color(0xFFFFB347)];
  }
}

/// 鬧鐘響的時候的背景：用漸層畫出的早晨天空，下面有一顆發光的太陽。
class _RingBackground extends StatelessWidget {
  const _RingBackground({required this.bg, required this.child});

  final String bg;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (bg.startsWith('photo:')) {
      final File f = File(bg.substring(6));
      if (f.existsSync()) {
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Image.file(
              f,
              fit: BoxFit.cover,
              cacheWidth: 1080,
              errorBuilder: (BuildContext c, Object e, StackTrace? st) =>
                  const ColoredBox(color: Color(0xFF1B1B3A)),
            ),
            const ColoredBox(color: Color(0x73000000)),
            child,
          ],
        );
      }
      return _RingBackground(bg: 'sunrise', child: child);
    }
    if (bg == 'night') return AuroraBackground(child: child);
    final List<Color> colors = alarmBgColors(bg);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Align(
            alignment: const Alignment(0, 1.25),
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: const <Color>[
                    Color(0xF2FFF3C4),
                    Color(0x8CFFD27A),
                    Color(0x00FFD27A),
                  ],
                  stops: const <double>[0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
