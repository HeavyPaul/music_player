// 「行事曆」分頁：上面是現在的日期和時間（一秒一秒跳），下面是整個月的月曆。
// 月曆上有鬧鐘、提醒、筆記的日子會有小點；點一天，下面列出那天的鬧鐘、提醒和筆記，也可以在那天新增提醒或筆記。

import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import 'alarm.dart';
import 'alarm_ui.dart' show openAlarmEditor;
import 'calendar_logic.dart';
import 'holidays.dart';
import 'i18n.dart';
import 'notes.dart';
import 'notes_ui.dart';
import 'reminder_ui.dart';
import 'sheets.dart';
import 'theme.dart';

/// 星期日開頭的簡寫 key。
const List<String> kWeekdayKeys = <String>[
  'cal_sun',
  'cal_mon',
  'cal_tue',
  'cal_wed',
  'cal_thu',
  'cal_fri',
  'cal_sat',
];

/// 現在的日期和時間，每秒更新一次（只重畫這一小塊）。
class LiveClock extends StatefulWidget {
  const LiveClock({super.key});

  @override
  State<LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<LiveClock> {
  Timer? _t;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    final String wd = context.tr(kWeekdayKeys[_now.weekday % 7]);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: <Widget>[
          Text(
            '${two(_now.hour)}:${two(_now.minute)}:${two(_now.second)}',
            style: const TextStyle(
              color: AppColors.textHi,
              fontSize: 44,
              fontWeight: FontWeight.w200,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${_now.year}/${two(_now.month)}/${two(_now.day)}  $wd',
            style: const TextStyle(color: AppColors.textMid, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class CalendarTab extends StatefulWidget {
  const CalendarTab({super.key});

  @override
  State<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<CalendarTab> {
  late DateTime _month; // 這個月的 1 號
  late DateTime _picked;

  @override
  void initState() {
    super.initState();
    final DateTime n = DateTime.now();
    _picked = DateTime(n.year, n.month, n.day);
    _month = DateTime(n.year, n.month, 1);
    // 國定假日（開關開著才會下載；已經存過就不重抓）
    unawaited(holidays.load().then((_) => holidays.refresh()));
  }

  void _shift(int d) {
    setState(() => _month = DateTime(_month.year, _month.month + d, 1));
  }

  Widget _dayCell(DateTime day, DateTime now) {
    final bool sel = day == _picked;
    final bool today = day == DateTime(now.year, now.month, now.day);
    final bool hasRing = anyRingOnDay(alarms.items, day, now);
    final bool hasNote = notes.onDay(day).isNotEmpty;
    final bool isHol = holidays.isHoliday(day);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _picked = day),
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: sel ? AppColors.violet : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: today && !sel ? Border.all(color: AppColors.pink) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              '${day.day}',
              style: TextStyle(
                color: sel ? Colors.white : (isHol ? AppColors.rose : AppColors.textHi),
                fontSize: 15,
                fontWeight: today ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (isHol) const _Dot(AppColors.rose),
                  if (hasRing) const _Dot(AppColors.amber),
                  if (hasNote) const _Dot(AppColors.cyan),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(DateTime now) {
    final int lead = sundayFirstOffset(_month);
    final int n = daysInMonth(_month.year, _month.month);
    final int rows = ((lead + n) / 7).ceil();
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final String k in kWeekdayKeys)
              Expanded(
                child: Center(
                  child: Text(context.tr(k), style: const TextStyle(color: AppColors.textLow, fontSize: 12.5)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (int r = 0; r < rows; r++)
          SizedBox(
            height: 48,
            child: Row(
              children: <Widget>[
                for (int c = 0; c < 7; c++)
                  Expanded(
                    child: () {
                      final int d = r * 7 + c - lead + 1;
                      if (d < 1 || d > n) return const SizedBox.shrink();
                      return _dayCell(DateTime(_month.year, _month.month, d), now);
                    }(),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _item(IconData icon, Color color, String text, String sub, {Widget? trailing, VoidCallback? onTap}) {
    final Widget box = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textHi, fontSize: 15)),
                if (sub.isNotEmpty) Text(sub, style: const TextStyle(color: AppColors.textLow, fontSize: 12.5)),
              ],
            ),
          ),
          trailing ?? const SizedBox(width: 8),
        ],
      ),
    );
    if (onTap == null) return box;
    return InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: box);
  }

  Widget _addBtn(String label, VoidCallback tap) {
    return Expanded(
      child: Material(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const Icon(Icons.add_circle_outline_rounded, color: AppColors.pink, size: 20),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textHi, fontSize: 13.5)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[alarms, notes, holidays]),
      builder: (BuildContext c, Widget? w) {
        final DateTime now = DateTime.now();
        String two(int n) => n.toString().padLeft(2, '0');
        final List<AlarmItem> ring = ringsForDay(alarms.items, _picked, now);
        final List<NoteItem> dayNotes = notes.onDay(_picked);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: <Widget>[
            const LiveClock(),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded, color: AppColors.textHi),
                  onPressed: () => _shift(-1),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${_month.year}/${two(_month.month)}',
                      style: const TextStyle(color: AppColors.textHi, fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded, color: AppColors.textHi),
                  onPressed: () => _shift(1),
                ),
              ],
            ),
            _grid(now),
            const SizedBox(height: 10),
            Text(
              '${_picked.year}/${two(_picked.month)}/${two(_picked.day)}  ${c.tr(kWeekdayKeys[_picked.weekday % 7])}',
              style: const TextStyle(color: AppColors.violetSoft, fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                _addBtn(c.tr('rem_add'), () => unawaited(openReminderEditor(c, day: _picked))),
                const SizedBox(width: 8),
                _addBtn(c.tr('note_add'), () => unawaited(openNoteEditor(c, day: _picked))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                _addBtn(c.tr('alarm_add'), () => unawaited(openAlarmEditor(c, day: _picked))),
              ],
            ),
            const SizedBox(height: 14),
            if (holidays.on && holidays.status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  c.tr(
                    holidays.status == 'loading'
                        ? 'hol_loading'
                        : (holidays.status == 'none' ? 'hol_none' : 'hol_offline'),
                    <String, String>{'cc': holidays.country.isEmpty ? '?' : holidays.country},
                  ),
                  style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.35),
                ),
              ),
            for (final String h in holidays.namesOn(_picked)) _item(Icons.celebration_rounded, AppColors.rose, h, c.tr('hol_label')),
            if (ring.isEmpty && dayNotes.isEmpty && holidays.namesOn(_picked).isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(c.tr('cal_nothing'), style: const TextStyle(color: AppColors.textLow, fontSize: 14)),
              ),
            for (final AlarmItem a in ring)
              _item(
                a.isReminder ? Icons.event_rounded : Icons.alarm_rounded,
                a.isReminder ? AppColors.amber : AppColors.pink,
                a.isReminder ? (a.note.isEmpty ? c.tr('rem_default') : a.note) : c.tr('alarm_title'),
                '${two(a.hour)}:${two(a.minute)}${a.isRec ? ' · ${c.tr('rem_voice')}' : ''}${a.days != 0 ? ' · ${alarms.daysText(c, a)}' : ''}',
                // 點一下可以修改（提醒：日期、時間、重複、聲音；鬧鐘：跟鬧鐘頁一樣的編輯視窗）
                onTap: () => unawaited(
                  a.isReminder ? openReminderEditor(c, existing: a) : openAlarmEditor(c, existing: a),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
                  onPressed: () {
                    alarms.removeReminder(a);
                    showToast(
                      c,
                      a.isReminder ? c.tr('rem_deleted') : c.tr('act_deleted', <String, String>{'name': c.tr('alarm_title')}),
                    );
                  },
                ),
              ),
            for (final NoteItem n in dayNotes) NoteCard(key: ValueKey<int>(n.id), note: n, showGroup: false),
          ],
        );
      },
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: 5,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
