// 鬧鐘頁裡的「倒數」和「碼錶」畫面。邏輯在 timer_tools.dart。

import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alarm.dart';
import 'alarm_ui.dart';
import 'i18n.dart';
import 'settings.dart';
import 'sheets.dart';
import 'theme.dart';
import 'timer_tools.dart';
import 'watch_log.dart' show watchText;
import 'bg_job.dart' show noteFail;

String _two(int v) => v.toString().padLeft(2, '0');

/// 倒數的數字：不到 1 小時是「分:秒」，1 小時以上是「時:分:秒」。秒數往上進位，所以最後一秒顯示 0:01，歸零時鬧鐘就響。
String countdownText(int ms) {
  final int total = (ms + 999) ~/ 1000;
  final int h = total ~/ 3600;
  final int m = (total % 3600) ~/ 60;
  final int s = total % 60;
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

/// 碼錶的數字：分:秒.百分之一秒；超過 1 小時加上時。（算法在 watch_log.dart，通知頁也用同一個。）
String stopwatchText(int ms) => watchText(ms);

const TextStyle _bigDigits = TextStyle(
  color: AppColors.textHi,
  fontSize: 54,
  fontWeight: FontWeight.w200,
  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
);

// =====================================================================
// 倒數
// =====================================================================

/// 倒數按鈕上的字：整分鐘用「分」，其他用「秒」（60 → 1 分，300 → 5 分，3600 → 60 分）。
String countdownLabel(BuildContext context, int seconds) {
  if (seconds >= 60 && seconds % 60 == 0) {
    return context.tr('cd_btn_min', <String, String>{'n': '${seconds ~/ 60}'});
  }
  return context.tr('cd_btn_sec', <String, String>{'n': '$seconds'});
}

/// 倒數跑到一半加時間（活動頁的倒數卡片用）：聲音和標題沿用倒數頁的設定。排不出來就跳出提示。
Future<void> addCountdownTime(BuildContext context, int seconds) async {
  if (!countdownCtl.running) return;
  final bool ok = await countdownCtl.addTime(
    seconds,
    trNow('cd_note_title'),
    trNow('cd_time_up'),
    source: settings.countdownSource,
  );
  if (!ok && context.mounted && countdownCtl.running) {
    noteFail(context.tr('cd_failed'));
  }
}

class CountdownView extends StatefulWidget {
  const CountdownView({super.key});

  @override
  State<CountdownView> createState() => _CountdownViewState();
}

class _CountdownViewState extends State<CountdownView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((Duration elapsed) {
      countdownCtl.checkEnd();
      if (mounted) setState(() {});
    });
    countdownCtl.addListener(_onChange);
    unawaited(countdownCtl.refresh());
    _syncTicker();
  }

  void _onChange() {
    if (!mounted) return;
    _syncTicker();
    setState(() {});
  }

  void _syncTicker() {
    if (countdownCtl.running) {
      if (!_ticker.isActive) _ticker.start();
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    countdownCtl.removeListener(_onChange);
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _pickSound() async {
    final String? v = await pickAlarmSource(context);
    if (v != null) await settings.setCountdownSource(v);
    if (mounted) setState(() {});
  }

  Widget _soundRow(BuildContext context) {
    final String src = settings.countdownSource;
    return Material(
      color: AppColors.glass,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => unawaited(_pickSound()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: <Widget>[
              const Icon(Icons.music_note_rounded, color: AppColors.violetSoft),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      context.tr('cd_sound'),
                      style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      src.isEmpty ? context.tr('cd_sound_default') : alarms.sourceLabel(context, src),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              if (src.isNotEmpty)
                IconButton(
                  tooltip: context.tr('cd_sound_default'),
                  icon: const Icon(Icons.close_rounded, color: AppColors.textLow),
                  onPressed: () async {
                    await settings.setCountdownSource('');
                    if (mounted) setState(() {});
                  },
                )
              else
                const Icon(Icons.chevron_right_rounded, color: AppColors.textLow),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _start(int seconds) async {
    if (_busy) return;
    _busy = true;
    try {
      try {
        await Permission.notification.request(); // 響的時候要能顯示通知
      } catch (_) {
        // 問不到權限就算了，倒數還是會排程。
      }
      final bool ok = await countdownCtl.start(
        seconds,
        trNow('cd_note_title'),
        trNow('cd_time_up'),
        source: settings.countdownSource,
      );
      if (!ok && mounted) noteFail(context.tr('cd_failed'));
    } finally {
      _busy = false;
    }
  }

  Widget _preset(BuildContext context, int seconds) {
    return Material(
      color: AppColors.glass,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => unawaited(_start(seconds)),
        child: Center(
          child: Text(
            countdownLabel(context, seconds),
            style: const TextStyle(color: AppColors.textHi, fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Widget _idle(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      children: <Widget>[
        Text(
          context.tr('cd_hint'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textLow, fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 18),
        _soundRow(context),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.25,
          children: <Widget>[
            for (final int s in kCountdownPresets) _preset(context, s),
          ],
        ),
      ],
    );
  }

  Widget _running(BuildContext context) {
    final int total = countdownCtl.totalSec <= 0 ? 1 : countdownCtl.totalSec;
    final int left = countdownCtl.remainingMs;
    final double fraction = (left / (total * 1000)).clamp(0.0, 1.0).toDouble();
    return Column(
      children: <Widget>[
        const Spacer(),
        SizedBox(
          width: 250,
          height: 250,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: fraction,
                  strokeWidth: 8,
                  color: AppColors.pink,
                  backgroundColor: AppColors.line,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(countdownText(left), style: _bigDigits),
                  const SizedBox(height: 4),
                  Text(
                    countdownLabel(context, total),
                    style: const TextStyle(color: AppColors.textMid, fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => unawaited(countdownCtl.cancel()),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                foregroundColor: AppColors.textHi,
              ),
              child: Text(context.tr('cancel'), style: const TextStyle(fontSize: 16)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return countdownCtl.running ? _running(context) : _idle(context);
  }
}

// =====================================================================
// 碼錶
// =====================================================================

class StopwatchView extends StatefulWidget {
  const StopwatchView({super.key});

  @override
  State<StopwatchView> createState() => _StopwatchViewState();
}

class _StopwatchViewState extends State<StopwatchView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((Duration elapsed) {
      if (mounted) setState(() {});
    });
    stopwatchCtl.addListener(_onChange);
    _syncTicker();
  }

  void _onChange() {
    if (!mounted) return;
    _syncTicker();
    setState(() {});
  }

  void _syncTicker() {
    if (stopwatchCtl.running) {
      if (!_ticker.isActive) _ticker.start();
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    stopwatchCtl.removeListener(_onChange);
    _ticker.dispose();
    super.dispose();
  }

  Widget _button(String label, VoidCallback onTap, {required bool primary}) {
    final ButtonStyle style = primary
        ? FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18))
        : OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 18),
            foregroundColor: AppColors.textHi,
          );
    final Widget text = Text(label, style: const TextStyle(fontSize: 17));
    return primary
        ? FilledButton(onPressed: onTap, style: style, child: text)
        : OutlinedButton(onPressed: onTap, style: style, child: text);
  }

  @override
  Widget build(BuildContext context) {
    final bool running = stopwatchCtl.running;
    final bool paused = stopwatchCtl.paused;
    final Widget buttons;
    if (!running && !paused) {
      buttons = SizedBox(
        width: double.infinity,
        child: _button(context.tr('sw_start'), stopwatchCtl.start, primary: true),
      );
    } else {
      buttons = Row(
        children: <Widget>[
          Expanded(child: _button(context.tr('sw_stop'), stopwatchCtl.stop, primary: false)),
          const SizedBox(width: 14),
          Expanded(
            child: _button(
              context.tr(running ? 'sw_pause' : 'sw_resume'),
              running ? stopwatchCtl.pause : stopwatchCtl.start,
              primary: true,
            ),
          ),
        ],
      );
    }
    return Column(
      children: <Widget>[
        const Spacer(),
        Text(stopwatchText(stopwatchCtl.elapsedMs), style: _bigDigits.copyWith(fontSize: 60)),
        const Spacer(),
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 22), child: buttons),
      ],
    );
  }
}
