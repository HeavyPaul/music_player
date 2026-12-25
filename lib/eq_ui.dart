// 這個檔案管「等化器」的畫面：開關、預設按鈕、每一段的滑桿、重低音。
// 入口在播放頁右上角的調整圖示 → 等化器。

import 'dart:async';

import 'package:flutter/material.dart';
import 'entitlements.dart';

import 'eq_controller.dart';
import 'eq_logic.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';

/// 預設的名字（依語言）。
String eqPresetName(BuildContext context, String preset) {
  switch (preset) {
    case 'flat':
      return context.tr('eq_p_flat');
    case 'bass':
      return context.tr('eq_p_bass');
    case 'treble':
      return context.tr('eq_p_treble');
    case 'vocal':
      return context.tr('eq_p_vocal');
    case 'rock':
      return context.tr('eq_p_rock');
    case 'pop':
      return context.tr('eq_p_pop');
    case 'classical':
      return context.tr('eq_p_classical');
    default:
      return context.tr('eq_p_custom');
  }
}

/// 播放選項裡那一列右邊顯示的文字：「關閉」或目前的預設。
String eqSummary(BuildContext context) {
  if (!eq.enabled) return context.tr('fx_off');
  return eqPresetName(context, eq.preset);
}

Future<void> showEqSheet(BuildContext context) {
  if (!requireVip(context, Feature.equalizer)) return Future<void>.value();
  // 打開的時候順便重新接一次，這樣一定拿得到這支手機有幾段、範圍多大。
  unawaited(eq.refresh(force: true));
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return const _EqSheet();
  });
}

class _EqSheet extends StatelessWidget {
  const _EqSheet();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: eq,
      builder: (BuildContext c, Widget? child) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 14, 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        c.tr('eq_title'),
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Switch(value: eq.enabled, onChanged: eq.setEnabled),
                  ],
                ),
              ),
              if (!eq.available)
                _Unavailable(reason: eq.reason, via: eq.via)
              else
                ..._controls(c),
              const SizedBox(height: 14),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _controls(BuildContext c) {
    final double dim = eq.enabled ? 1.0 : 0.45;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String p in kEqPresets)
              _Chip(
                label: eqPresetName(c, p),
                selected: eq.preset == p,
                onTap: () => eq.setPreset(p),
              ),
            if (eq.preset == 'custom')
              _Chip(
                label: eqPresetName(c, 'custom'),
                selected: true,
                onTap: () {},
              ),
          ],
        ),
      ),
      Opacity(
        opacity: dim,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SizedBox(
            height: 210,
            child: Row(
              children: <Widget>[
                for (int i = 0; i < eq.gains.length && i < eq.freqsHz.length; i++)
                  Expanded(child: _Band(index: i)),
              ],
            ),
          ),
        ),
      ),
      if (eq.bassSupported)
        Opacity(
          opacity: dim,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 14, 0),
            child: Row(
              children: <Widget>[
                const Icon(Icons.graphic_eq_rounded, color: AppColors.textMid, size: 22),
                const SizedBox(width: 10),
                Text(
                  c.tr('eq_bass'),
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: _sliderTheme(c),
                    child: Slider(
                      min: 0,
                      max: 1,
                      divisions: 20,
                      value: eq.bass.clamp(0.0, 1.0).toDouble(),
                      onChanged: eq.setBass,
                    ),
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    '${(eq.bass * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: AppColors.textMid, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: eq.reset,
            child: Text(
              c.tr('eq_reset'),
              style: const TextStyle(color: AppColors.violetSoft),
            ),
          ),
        ),
      ),
    ];
  }
}

SliderThemeData _sliderTheme(BuildContext c) {
  return SliderTheme.of(c).copyWith(
    trackHeight: 4,
    activeTrackColor: AppColors.pink,
    inactiveTrackColor: AppColors.line,
    thumbColor: Colors.white,
    overlayColor: const Color(0x33F472B6),
  );
}

/// 一段頻率：上面是目前調多少 dB，中間是直的滑桿，下面是頻率。
class _Band extends StatelessWidget {
  const _Band({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final double v = eq.gains[index];
    final double lo = eq.minDb;
    final double hi = eq.maxDb > eq.minDb ? eq.maxDb : eq.minDb + 1;
    final int steps = ((hi - lo) * 2).round().clamp(1, 120).toInt();
    return Column(
      children: <Widget>[
        Text(
          fmtDb(v),
          style: const TextStyle(color: AppColors.textMid, fontSize: 12),
        ),
        Expanded(
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: _sliderTheme(context),
              child: Slider(
                min: lo,
                max: hi,
                divisions: steps,
                value: v.clamp(lo, hi).toDouble(),
                onChanged: (double x) => eq.setGain(index, x),
              ),
            ),
          ),
        ),
        Text(
          fmtHz(eq.freqsHz[index]),
          style: const TextStyle(color: AppColors.textLow, fontSize: 12),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.pink : AppColors.glass,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.base : AppColors.textHi,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// 等化器現在不能用的時候顯示的說明（附上原因代碼，方便回報問題）。
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.reason, required this.via});

  final String reason;
  final String via;

  @override
  Widget build(BuildContext context) {
    final String code = via.isEmpty ? reason : '$reason · $via';
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            context.tr('eq_unavailable'),
            style: const TextStyle(color: AppColors.textMid, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            code,
            style: const TextStyle(color: AppColors.textLow, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
