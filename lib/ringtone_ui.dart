// 把歌或錄音設成來電鈴聲、通知聲、鬧鐘聲。

import 'package:flutter/material.dart';

import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';

/// 跳出選單，讓使用者選要當哪一種聲音。歌就給 [songId]，錄音就給 [path]。
Future<void> ringtoneFlow(
  BuildContext context, {
  int? songId,
  String? path,
  required String title,
}) async {
  if (!requireVip(context, Feature.ringtone)) return;
  final String? kind = await showAppSheet<String>(
    context,
    (BuildContext c) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
          child: Text(
            c.tr('rt_title'),
            style: const TextStyle(
              color: AppColors.textHi,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        MenuRow(
          icon: Icons.ring_volume_rounded,
          label: c.tr('rt_phone'),
          onTap: () => Navigator.of(c).pop('ringtone'),
        ),
        MenuRow(
          icon: Icons.notifications_active_outlined,
          label: c.tr('rt_notif'),
          onTap: () => Navigator.of(c).pop('notification'),
        ),
        MenuRow(
          icon: Icons.alarm_rounded,
          label: c.tr('rt_alarm'),
          onTap: () => Navigator.of(c).pop('alarm'),
        ),
        const SizedBox(height: 12),
      ],
    ),
  );
  if (kind == null || !context.mounted) return;
  if (!await nativeTools.canWriteSettings()) {
    if (!context.mounted) return;
    final bool go = await askConfirm(
      context,
      title: context.tr('rt_perm_title'),
      message: context.tr('rt_perm_msg'),
      okLabel: context.tr('rt_open'),
    );
    if (go) await nativeTools.openWriteSettings();
    return;
  }
  final bool ok = await nativeTools.setRingtone(
    songId: songId,
    path: path,
    kind: kind,
    title: title,
  );
  if (!context.mounted) return;
  showToast(
    context,
    ok
        ? context.tr(kind == 'notification'
            ? 'rt_done_notif'
            : kind == 'alarm'
                ? 'rt_done_alarm'
                : 'rt_done_phone')
        : context.tr('rt_failed'),
  );
}
