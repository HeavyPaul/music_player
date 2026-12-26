// 點碼錶「停止」留下的那一則通知看到的明細：什麼時候開始、什麼時候暫停、什麼時候繼續、什麼時候停止，
// 暫停了幾次、一共暫停多久。資料在 watch_log.dart。

import 'dart:async';

import 'package:flutter/material.dart';

import 'act_detail_ui.dart' show restartCountdown;
import 'activity.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';
import 'watch_log.dart';

Future<void> showWatchDetail(BuildContext context, ActEvent e) {
  return showAppSheet<void>(context, (BuildContext sc) => _WatchDetail(event: e));
}

/// 倒數結束那一則通知的明細：從幾點開始、一開始設多久、中間加了多少時間、幾點結束。
Future<void> showCountdownDetail(BuildContext context, ActEvent e) {
  return showAppSheet<void>(context, (BuildContext sc) => _WatchDetail(event: e, countdown: true));
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 倒數的長度：不到 1 小時是「分:秒」，1 小時以上是「時:分:秒」。
String _dur(int ms) {
  final int s = ms ~/ 1000;
  final int h = s ~/ 3600;
  final String base = '${_two((s % 3600) ~/ 60)}:${_two(s % 60)}';
  return h > 0 ? '$h:$base' : base;
}

class _WatchDetail extends StatelessWidget {
  const _WatchDetail({required this.event, this.countdown = false});

  final ActEvent event;

  /// true＝倒數結束的明細（開始、加時間、結束），false＝碼錶。
  final bool countdown;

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
    if (countdown && steps.length >= 2) {
      final int first = steps.first.at;
      final int set = steps.first.elapsedMs;
      final int total = steps.last.elapsedMs;
      rows.add(_line(Icons.play_arrow_rounded, AppColors.cyan,
          context.tr('act_cd_start', <String, String>{'t': _clock(steps.first.at, first), 'd': _dur(set)})));
      if (total > set) {
        rows.add(_line(Icons.more_time_rounded, AppColors.amber,
            context.tr('act_cd_added', <String, String>{'d': _dur(total - set)})));
      }
      rows.add(_line(Icons.alarm_on_rounded, AppColors.pink,
          context.tr('act_cd_end', <String, String>{'t': _clock(steps.last.at, first), 'd': _dur(total)})));
    } else if (steps.isNotEmpty) {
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
          if (countdown && steps.length >= 2) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
              child: Text(
                context.tr('act_give_back_cd_ask', <String, String>{'d': _dur(steps.first.elapsedMs)}),
                style: const TextStyle(color: AppColors.textMid, fontSize: 14.5, height: 1.4),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('act_back'))),
                if (countdown && steps.length >= 2) ...<Widget>[
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      unawaited(restartCountdown(steps.first.elapsedMs ~/ 1000));
                    },
                    child: Text(context.tr('act_give_back')),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
