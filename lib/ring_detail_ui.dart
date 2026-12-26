// 點「鬧鐘 xx:xx 響了」那一則通知看到的明細：什麼時候響、什麼時候按了貪睡、什麼時候停止，
// 貪睡用了幾次、一共幾分鐘；最後問要不要把同一個鬧鐘再打開（要的話，那個鬧鐘的開關又會打勾）。
// 只有一般鬧鐘有這個畫面（倒數、提醒沒有）。

import 'dart:async';

import 'package:flutter/material.dart';

import 'act_detail_ui.dart' show setAlarmOn;
import 'activity.dart';
import 'alarm.dart';
import 'i18n.dart';
import 'reminder_ui.dart' show ReminderEditor;
import 'ring_log.dart';
import 'sheets.dart';
import 'theme.dart';

/// 打開這一則「鬧鐘響了」通知的明細。先去原生紀錄補一次最新的明細。
Future<void> showRingDetail(BuildContext context, ActEvent e) async {
  await snapshotRingDetails(force: true);
  if (!context.mounted) return;
  await showAppSheet<void>(context, (BuildContext sc) => _RingDetail(event: e));
}

String _two(int n) => n.toString().padLeft(2, '0');

class _RingDetail extends StatelessWidget {
  const _RingDetail({required this.event});

  final ActEvent event;

  /// 這則通知說的那個鬧鐘（已經刪掉了就是 null）。
  AlarmItem? _alarm() {
    final int? id = event.ref;
    if (id == null) return null;
    for (final AlarmItem a in alarms.items) {
      if (a.id == id && a.isReminder == event.remind) return a;
    }
    return null;
  }

  /// 「時:分:秒」；跟第一項不同一天的多帶月/日。
  String _clock(int at, int first) {
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(at);
    final DateTime f = DateTime.fromMillisecondsSinceEpoch(first);
    final String t = '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
    return d.day == f.day && d.month == f.month ? t : '${_two(d.month)}/${_two(d.day)} $t';
  }

  Widget _line(IconData icon, Color color, String text, {Color textColor = AppColors.textHi}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Text(text, style: TextStyle(color: textColor, fontSize: 15.5, height: 1.3)),
          ),
        ],
      ),
    );
  }

  Widget _note(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
      child: Text(text, style: const TextStyle(color: AppColors.textMid, fontSize: 14.5, height: 1.4)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<RingStep> steps = ringStepsOf(event);
    final AlarmItem? a = _alarm();
    final List<Widget> rows = <Widget>[];
    if (steps.isEmpty) {
      rows.add(_note(context.tr('act_ring_nodetail')));
    } else {
      final int first = steps.first.at;
      bool rangBefore = false;
      bool stopped = false;
      for (final RingStep s in steps) {
        final String t = _clock(s.at, first);
        if (s.kind == 'r') {
          rows.add(_line(
            Icons.alarm_rounded,
            AppColors.pink,
            context.tr(rangBefore ? 'act_ring_again' : 'act_ring_rang', <String, String>{'t': t}),
          ));
          rangBefore = true;
        } else if (s.kind == 'z') {
          rows.add(_line(Icons.snooze_rounded, AppColors.amber, context.tr('act_ring_snooze', <String, String>{'t': t})));
        } else {
          rows.add(_line(Icons.alarm_off_rounded, AppColors.cyan, context.tr('act_ring_stop', <String, String>{'t': t})));
          stopped = true;
        }
      }
      if (!stopped) {
        rows.add(_line(Icons.help_outline_rounded, AppColors.textLow, context.tr('act_ring_nostop'), textColor: AppColors.textMid));
      }
      final RingSummary sum = summarizeRing(steps);
      final String summary = sum.snoozes == 0
          ? context.tr('act_ring_nosnooze')
          : (sum.snoozeMs > 0
              ? context.tr('act_ring_snoozed', <String, String>{'n': '${sum.snoozes}', 't': sum.clock})
              : context.tr('act_ring_snoozed_n', <String, String>{'n': '${sum.snoozes}'}));
      rows.add(const SizedBox(height: 6));
      rows.add(_line(Icons.bedtime_rounded, AppColors.violetSoft, summary));
    }

    final Widget close = OutlinedButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(context.tr('close')),
    );
    final Widget back = OutlinedButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(context.tr('act_back')),
    );
    final Widget ask;
    if (event.remind) {
      // 提醒：沒有「再打開」。想再提醒就新增一個。
      ask = Column(
        children: <Widget>[
          _note(context.tr(a == null ? 'act_rem_gone' : 'act_rem_there')),
          _buttons(<Widget>[
            close,
            FilledButton(
              onPressed: () {
                final NavigatorState nav = Navigator.of(context);
                nav.pop();
                unawaited(nav.push<void>(MaterialPageRoute<void>(builder: (BuildContext c) => const ReminderEditor())));
              },
              child: Text(context.tr('rem_add')),
            ),
          ]),
        ],
      );
    } else if (a == null) {
      ask = Column(children: <Widget>[_note(context.tr('act_ring_gone')), _buttons(<Widget>[close])]);
    } else if (a.on) {
      ask = Column(
        children: <Widget>[
          _note(context.tr('act_job_is_on')),
          _buttons(<Widget>[
            back,
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                setAlarmOn(a, false);
              },
              child: Text(context.tr('act_pause')),
            ),
          ]),
        ],
      );
    } else {
      final String time = '${_two(a.hour)}:${_two(a.minute)}';
      ask = Column(
        children: <Widget>[
          _note(context.tr('act_ring_ask', <String, String>{'t': time})),
          _buttons(<Widget>[
            back,
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                setAlarmOn(a, true);
              },
              child: Text(context.tr('act_restart')),
            ),
          ]),
        ],
      );
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(event.text),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
            child: Text(fmtStamp(event.at), style: const TextStyle(color: AppColors.textLow, fontSize: 13)),
          ),
          ...rows,
          const SizedBox(height: 8),
          const Divider(color: AppColors.line, height: 1),
          ask,
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buttons(List<Widget> buttons) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          for (int i = 0; i < buttons.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 10),
            buttons[i],
          ],
        ],
      ),
    );
  }
}
