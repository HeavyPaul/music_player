// 點碼錶「停止」留下的那一則通知看到的明細：什麼時候開始、什麼時候暫停、什麼時候繼續、什麼時候停止，
// 暫停了幾次、一共暫停多久。資料在 watch_log.dart。

import 'package:flutter/material.dart';

import 'activity.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';
import 'watch_log.dart';

Future<void> showWatchDetail(BuildContext context, ActEvent e) {
  return showAppSheet<void>(context, (BuildContext sc) => _WatchDetail(event: e));
}

String _two(int n) => n.toString().padLeft(2, '0');

class _WatchDetail extends StatelessWidget {
  const _WatchDetail({required this.event});

  final ActEvent event;

  /// 「時:分:秒」；跟第一步不同一天的多帶月/日。
  String _clock(int at, int first) {
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(at);
    final DateTime f = DateTime.fromMillisecondsSinceEpoch(first);
    final String t = '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
    return d.day == f.day && d.month == f.month ? t : '${_two(d.month)}/${_two(d.day)} $t';
  }

  Widget _line(IconData icon, Color color, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppColors.textHi, fontSize: 15.5, height: 1.3)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<WatchStep> steps = watchStepsOf(event);
    final List<Widget> rows = <Widget>[];
    if (steps.isNotEmpty) {
      final int first = steps.first.at;
      for (final WatchStep s in steps) {
        final Map<String, String> a = <String, String>{'t': _clock(s.at, first), 'e': watchText(s.elapsedMs)};
        if (s.kind == 's') {
          rows.add(_line(Icons.play_arrow_rounded, AppColors.cyan, context.tr('act_watch_start', a)));
        } else if (s.kind == 'p') {
          rows.add(_line(Icons.pause_rounded, AppColors.amber, context.tr('act_watch_pause', a)));
        } else if (s.kind == 'c') {
          rows.add(_line(Icons.play_arrow_rounded, AppColors.cyan, context.tr('act_watch_resume', a)));
        } else {
          rows.add(_line(Icons.stop_rounded, AppColors.pink, context.tr('act_watch_stop', a)));
        }
      }
      final WatchSummary sum = summarizeWatch(steps);
      rows.add(const SizedBox(height: 6));
      rows.add(_line(
        Icons.timer_outlined,
        AppColors.violetSoft,
        context.tr('act_watch_total', <String, String>{'e': watchText(sum.totalMs)}),
      ));
      rows.add(_line(
        Icons.pause_circle_outline_rounded,
        AppColors.violetSoft,
        sum.pauses == 0
            ? context.tr('act_watch_nopause')
            : context.tr('act_watch_paused', <String, String>{'n': '${sum.pauses}', 'm': watchText(sum.pausedMs)}),
      ));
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
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('close'))),
            ),
          ),
        ],
      ),
    );
  }
}
