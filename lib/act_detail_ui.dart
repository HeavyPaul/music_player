// 點通知頁「最近」裡自己開關鬧鐘、取消倒數、刪除提醒的那一則，看到的明細。
//   鬧鐘開／關：有「返回」和「暫停」（目前開著）或「重新開始」（目前關著）。
//   倒數取消：看到幾點開始、幾點取消，問要不要「返還」（用同樣的時間再倒數一次）。
//   提醒刪除：問要不要「返還」（把刪掉的提醒放回來）。
// 倒數結束那一則的「返還」也用這裡的函式（見 watch_detail_ui.dart）。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'activity.dart';
import 'alarm.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';
import 'timer_tools.dart';
import 'watch_log.dart';
import 'settings.dart';
import 'bg_job.dart' show noteFail;

String _two(int n) => n.toString().padLeft(2, '0');

/// 刪提醒時，把提醒的內容存進這則紀錄（steps 的第一項），之後才能「返還」。
String reminderSnapshot(AlarmItem a) => 'rm:${jsonEncode(a.toJson())}';

/// 用同樣的秒數再倒數一次。成功回傳 true。
Future<bool> restartCountdown(int seconds) async {
  if (seconds <= 0) return false;
  final bool ok = await countdownCtl.start(
    seconds,
    trNow('cd_note_title'),
    trNow('cd_time_up'),
    source: settings.countdownSource,
  );
  if (!ok) noteFail(trNow('cd_failed'));
  return ok;
}

Future<void> showAlarmJobDetail(BuildContext context, ActEvent e) {
  return showAppSheet<void>(context, (BuildContext sc) => _JobDetail(event: e));
}

class _JobDetail extends StatelessWidget {
  const _JobDetail({required this.event});

  final ActEvent event;

  AlarmItem? _alarm() {
    final int? id = event.ref;
    if (id == null) return null;
    for (final AlarmItem a in alarms.items) {
      if (a.id == id) return a;
    }
    return null;
  }

  Widget _line(IconData icon, Color color, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.textHi, fontSize: 15.5, height: 1.3))),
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

  String _clock(int at) {
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(at);
    return '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
  }

  String _dur(int ms) {
    final int s = ms ~/ 1000;
    final int h = s ~/ 3600;
    final String base = '${_two((s % 3600) ~/ 60)}:${_two(s % 60)}';
    return h > 0 ? '$h:$base' : base;
  }

  @override
  Widget build(BuildContext context) {
    final Widget back = OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('act_back')));
    final List<Widget> rows = <Widget>[];
    Widget ask = const SizedBox.shrink();
    final List<String> steps = event.steps;
    final String? snap = steps.isNotEmpty && steps.first.startsWith('rm:') ? steps.first.substring(3) : null;
    final List<WatchStep> w = watchStepsOf(event);
    if (snap != null) {
      // 刪除提醒：可以返還
      rows.add(_line(Icons.event_busy_rounded, AppColors.rose, context.tr('act_job_rem_deleted')));
      ask = Column(children: <Widget>[
        _note(context.tr('act_give_back_ask')),
        _buttons(<Widget>[
          back,
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _restoreReminder(snap);
            },
            child: Text(context.tr('act_give_back')),
          ),
        ]),
      ]);
    } else if (w.isNotEmpty) {
      // 取消倒數：可以返還
      final int set = w.first.elapsedMs;
      rows.add(_line(Icons.play_arrow_rounded, AppColors.cyan,
          context.tr('act_cd_start', <String, String>{'t': _clock(w.first.at), 'd': _dur(set)})));
      rows.add(_line(Icons.hourglass_disabled_rounded, AppColors.rose,
          context.tr('act_cd_cancel_at', <String, String>{'t': _clock(w.last.at), 'd': _dur(w.last.elapsedMs)})));
      ask = Column(children: <Widget>[
        _note(context.tr('act_give_back_cd_ask', <String, String>{'d': _dur(set)})),
        _buttons(<Widget>[
          back,
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              unawaited(restartCountdown(set ~/ 1000));
            },
            child: Text(context.tr('act_give_back')),
          ),
        ]),
      ]);
    } else {
      // 鬧鐘開／關
      final AlarmItem? a = _alarm();
      rows.add(_line(Icons.touch_app_rounded, AppColors.violetSoft, event.names.isEmpty ? event.text : event.names.first));
      if (a == null) {
        ask = Column(children: <Widget>[_note(context.tr('act_ring_gone')), _buttons(<Widget>[back])]);
      } else if (a.on) {
        ask = Column(children: <Widget>[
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
        ]);
      } else {
        ask = Column(children: <Widget>[
          _note(context.tr('act_job_is_off')),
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
        ]);
      }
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

  void _restoreReminder(String snap) {
    try {
      final Object? j = jsonDecode(snap);
      if (j is! Map) return;
      final AlarmItem? item = AlarmItem.fromJson(<String, Object?>{...Map<String, Object?>.from(j), 'id': alarms.newId()});
      if (item == null) return;
      alarms.items.add(item);
      unawaited(alarms.save());
    } catch (_) {
      noteFail(trNow('act_give_back_failed'));
    }
  }
}

/// 打開或暫停一個鬧鐘（和鬧鐘頁的開關一樣：指定日期已經過了的就改成「下一次」響），並留一則紀錄。
void setAlarmOn(AlarmItem a, bool on) {
  a.on = on;
  if (on && !a.stillAhead) a.date = 0;
  unawaited(alarms.save());
  final String t = '${_two(a.hour)}:${_two(a.minute)}';
  ActivityLog.instance.add(
    ActKind.job,
    trNow(on ? 'act_alarm_on' : 'act_alarm_off', <String, String>{'t': t}),
    go: 'alarm',
    ref: a.id,
    steps: <String>[on ? 'on' : 'off'],
    names: <String>[trNow(on ? 'act_by_you_on' : 'act_by_you_off')],
  );
}
