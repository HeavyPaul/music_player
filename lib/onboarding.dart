// 新手提示：第一次打開 App，跳出 4 張小卡，每張一句話，可以跳過。看完就不再自動出現；
// 設定裡的「快速導覽」可以隨時重看。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'theme.dart';

const String _kDone = 'onboard_done';

/// 第一次安裝才跳出來：已經用過的人（升級上來的）不會被打擾。
Future<void> maybeShowOnboarding(BuildContext context) async {
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (p.getBool(_kDone) ?? false) return;
    // 以前裝過（有記錄上次的版本）就當作已經看過。
    if (p.containsKey('last_app_ver') || p.containsKey('lang')) {
      await p.setBool(_kDone, true);
      return;
    }
  } catch (_) {
    return;
  }
  if (!context.mounted) return;
  await showOnboarding(context);
}

/// 打開導覽（設定裡也可以打開）。看完或跳過都記下來，之後不再自動出現。
Future<void> showOnboarding(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) => const _Tour(),
  );
  try {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setBool(_kDone, true);
  } catch (_) {
    // 存不到下次再問一次也沒關係。
  }
}

class _Tour extends StatefulWidget {
  const _Tour();

  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> {
  int _i = 0;

  static const List<IconData> _icons = <IconData>[
    Icons.touch_app_rounded,
    Icons.notifications_rounded,
    Icons.cloud_upload_rounded,
    Icons.content_cut_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final bool last = _i == _icons.length - 1;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.violet.withAlpha(50)),
              child: Icon(_icons[_i], color: AppColors.violetSoft, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('tour_${_i + 1}_t'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textHi, fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('tour_${_i + 1}_b'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMid, fontSize: 15, height: 1.45),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                for (int k = 0; k < _icons.length; k++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: k == _i ? AppColors.pink : AppColors.line,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: <Widget>[
        if (!last)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('tour_skip'), style: const TextStyle(color: AppColors.textMid)),
          ),
        FilledButton(
          onPressed: () {
            if (last) {
              Navigator.of(context).pop();
            } else {
              setState(() => _i++);
            }
          },
          child: Text(context.tr(last ? 'tour_done' : 'tour_next')),
        ),
      ],
    );
  }
}
