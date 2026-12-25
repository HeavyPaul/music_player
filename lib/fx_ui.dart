// 這個檔案管「播放選項」的畫面：睡眠定時、播放速度、歌曲之間的淡入淡出。
// 入口有三個：播放頁下方的「播放設定」按鈕、播放頁右上角「⋮」選單最上面幾列、
// 還有「設定」頁；淡入淡出和等化器在「設定」裡也能改。

import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'entitlements.dart';
import 'inline_rec.dart';
import 'eq_controller.dart';
import 'eq_ui.dart';
import 'i18n.dart';
import 'playback_fx.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart';

// =====================================================================
// 總表
// =====================================================================

Future<void> showPlaybackOptions(BuildContext context) {
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[fx, fx.sleepLeftSec, eq]),
      builder: (BuildContext c, Widget? child) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetHandle(),
              SheetTitle(c.tr('fx_title')),
              MenuRow(
                icon: Icons.bedtime_rounded,
                color: fx.sleepActive ? AppColors.pink : null,
                label: c.tr('fx_sleep'),
                trailing: _ValueText(sleepSummary(c), on: fx.sleepActive),
                onTap: () => showSleepSheet(c),
              ),
              MenuRow(
                icon: Icons.speed_rounded,
                color: (fx.speed - 1.0).abs() > 0.001 ? AppColors.pink : null,
                label: c.tr('fx_speed'),
                trailing: _ValueText(
                  fmtSpeed(fx.speed),
                  on: (fx.speed - 1.0).abs() > 0.001,
                ),
                onTap: () => showSpeedSheet(c),
              ),
              MenuRow(
                icon: Icons.waves_rounded,
                color: fx.fadeSec > 0 ? AppColors.pink : null,
                label: c.tr('fx_fade'),
                trailing: _ValueText(fadeSummary(c), on: fx.fadeSec > 0),
                onTap: () => showFadeSheet(c),
              ),
              if (kNativeEnabled)
                MenuRow(
                  icon: Icons.equalizer_rounded,
                  color: eq.enabled ? AppColors.pink : null,
                  label: c.tr('eq_title'),
                  trailing: _ValueText(eqSummary(c), on: eq.enabled),
                  onTap: () => showEqSheet(c),
                ),
              if (kNativeEnabled)
                MenuRow(
                  icon: Icons.mic_rounded,
                  color: inlineRec.recording ? AppColors.rose : null,
                  label: c.tr(inlineRec.recording ? 'rem_stop' : 'rec_title'),
                  onTap: () {
                    Navigator.of(c).pop();
                    unawaited(inlineRec.recording ? inlineRec.stop() : inlineRec.start());
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  });
}

/// 播放頁「⋮」選單最上面那幾列：睡眠定時、播放速度、淡入淡出、等化器。
/// [context] 是選單下面那個頁面的 context（用來開下一個畫面），
/// [sheetContext] 是選單自己的 context（用來把選單關掉）。
List<Widget> playbackMenuRows(BuildContext context, BuildContext sheetContext) {
  final bool speedOn = (fx.speed - 1.0).abs() > 0.001;
  return <Widget>[
    MenuRow(
      icon: Icons.bedtime_rounded,
      color: fx.sleepActive ? AppColors.pink : null,
      label: sheetContext.tr('fx_sleep'),
      trailing: _ValueText(sleepSummary(sheetContext), on: fx.sleepActive),
      onTap: () {
        Navigator.of(sheetContext).pop();
        showSleepSheet(context);
      },
    ),
    MenuRow(
      icon: Icons.speed_rounded,
      color: speedOn ? AppColors.pink : null,
      label: sheetContext.tr('fx_speed'),
      trailing: _ValueText(fmtSpeed(fx.speed), on: speedOn),
      onTap: () {
        Navigator.of(sheetContext).pop();
        showSpeedSheet(context);
      },
    ),
    MenuRow(
      icon: Icons.waves_rounded,
      color: fx.fadeSec > 0 ? AppColors.pink : null,
      label: sheetContext.tr('fx_fade'),
      trailing: _ValueText(fadeSummary(sheetContext), on: fx.fadeSec > 0),
      onTap: () {
        Navigator.of(sheetContext).pop();
        showFadeSheet(context);
      },
    ),
    if (kNativeEnabled)
      MenuRow(
        icon: Icons.equalizer_rounded,
        color: eq.enabled ? AppColors.pink : null,
        label: sheetContext.tr('eq_title'),
        trailing: _ValueText(eqSummary(sheetContext), on: eq.enabled),
        onTap: () {
          Navigator.of(sheetContext).pop();
          showEqSheet(context);
        },
      ),
    if (kNativeEnabled)
      MenuRow(
        icon: Icons.mic_rounded,
        color: inlineRec.recording ? AppColors.rose : null,
        label: sheetContext.tr(inlineRec.recording ? 'rem_stop' : 'rec_title'),
        onTap: () {
          Navigator.of(sheetContext).pop();
          unawaited(inlineRec.recording ? inlineRec.stop() : inlineRec.start());
        },
      ),
  ];
}

/// 右邊那個小小的目前設定值。
class _ValueText extends StatelessWidget {
  const _ValueText(this.text, {this.on = false});

  final String text;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          text,
          style: TextStyle(
            color: on ? AppColors.pink : AppColors.textMid,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right_rounded, color: AppColors.textLow),
      ],
    );
  }
}

/// 睡眠定時現在的狀態：沒開就是「關閉」，開著就是剩下的時間。
String sleepSummary(BuildContext context) {
  if (!fx.sleepActive) return context.tr('fx_off');
  return fmtMs(fx.sleepLeftSec.value * 1000);
}

/// 淡入淡出現在的狀態：「關閉」或「3 秒」。
String fadeSummary(BuildContext context) {
  if (fx.fadeSec <= 0) return context.tr('fx_off');
  return context.tr('fx_sec', <String, String>{'n': '${fx.fadeSec}'});
}

// =====================================================================
// 睡眠定時
// =====================================================================

Future<void> showSleepSheet(BuildContext context) {
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[fx, fx.sleepLeftSec]),
      builder: (BuildContext c, Widget? child) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetHandle(),
              SheetTitle(c.tr('fx_sleep')),
              if (fx.sleepActive)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      c.tr(
                        'fx_sleep_left',
                        <String, String>{
                          'time': fmtMs(fx.sleepLeftSec.value * 1000),
                        },
                      ),
                      style: const TextStyle(
                        color: AppColors.pink,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              for (final int m in kSleepChoices)
                MenuRow(
                  icon: Icons.timer_outlined,
                  label: c.tr('fx_min', <String, String>{'n': '$m'}),
                  onTap: () {
                    fx.startSleep(m);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              if (fx.sleepActive)
                MenuRow(
                  icon: Icons.timer_off_outlined,
                  color: AppColors.pink,
                  label: c.tr('fx_sleep_cancel'),
                  onTap: () {
                    fx.cancelSleep();
                    Navigator.of(sheetContext).pop();
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  });
}

// =====================================================================
// 播放速度
// =====================================================================

Future<void> showSpeedSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    (BuildContext sheetContext) => const _SpeedSheet(),
  );
}

class _SpeedSheet extends StatefulWidget {
  const _SpeedSheet();

  @override
  State<_SpeedSheet> createState() => _SpeedSheetState();
}

class _SpeedSheetState extends State<_SpeedSheet> {
  /// 拖曳的時候有沒有碰到「現在還不能用」的速度。放開手指時才提醒一次。
  bool _blocked = false;

  void _pick(double v) {
    if (v > vip.maxSpeed + 0.0001) {
      _blocked = true;
      fx.setSpeed(vip.maxSpeed);
      return;
    }
    if (v < vip.minSpeed - 0.0001) {
      _blocked = true;
      fx.setSpeed(vip.minSpeed);
      return;
    }
    fx.setSpeed(v);
  }

  void _pickPreset(BuildContext context, double v) {
    if (v > vip.maxSpeed + 0.0001 || v < vip.minSpeed - 0.0001) {
      requireVip(context, Feature.fastSpeed);
      return;
    }
    fx.setSpeed(v);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: fx,
      builder: (BuildContext c, Widget? child) {
        final double shown = fx.speed.clamp(kMinSpeed, kMaxSpeed).toDouble();
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetHandle(),
              SheetTitle(c.tr('fx_speed')),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  fmtSpeed(fx.speed),
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SliderTheme(
                  data: SliderTheme.of(c).copyWith(
                    trackHeight: 4,
                    activeTrackColor: AppColors.pink,
                    inactiveTrackColor: AppColors.line,
                    thumbColor: Colors.white,
                    overlayColor: const Color(0x33F472B6),
                  ),
                  child: Slider(
                    min: kMinSpeed,
                    max: kMaxSpeed,
                    divisions: 98,
                    value: shown,
                    onChanged: _pick,
                    onChangeEnd: (double v) {
                      if (_blocked) {
                        _blocked = false;
                        requireVip(c, Feature.fastSpeed);
                      }
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    for (final double s in kSpeedPresets)
                      _SpeedChip(
                        speed: s,
                        selected: (fx.speed - s).abs() < 0.001,
                        locked: s > vip.maxSpeed + 0.0001 || s < vip.minSpeed - 0.0001,
                        onTap: () => _pickPreset(c, s),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
            ],
          ),
        );
      },
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.speed,
    required this.selected,
    required this.onTap,
    this.locked = false,
  });

  final double speed;
  final bool selected;
  final VoidCallback onTap;

  /// 要 VIP 才能用：變灰色加小鎖頭，但還是可以點，點了才會提醒。
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.pink : AppColors.glass,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (locked)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    color: AppColors.textLow,
                    size: 14,
                  ),
                ),
              Text(
                fmtSpeed(speed),
                style: TextStyle(
                  color: locked
                      ? AppColors.textLow
                      : (selected ? AppColors.base : AppColors.textHi),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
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
// 歌曲之間的淡入淡出
// =====================================================================

Future<void> showFadeSheet(BuildContext context) {
  if (!requireVip(context, Feature.fadeFx)) return Future<void>.value();
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return ListenableBuilder(
      listenable: fx,
      builder: (BuildContext c, Widget? child) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetHandle(),
              SheetTitle(c.tr('fx_fade')),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                child: Text(
                  c.tr('fx_fade_sub'),
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
              for (final int s in kFadeChoices)
                MenuRow(
                  icon: s == fx.fadeSec
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: s == fx.fadeSec ? AppColors.pink : null,
                  label: s == 0
                      ? c.tr('fx_off')
                      : c.tr('fx_sec', <String, String>{'n': '$s'}),
                  onTap: () {
                    fx.setFade(s);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  });
}
