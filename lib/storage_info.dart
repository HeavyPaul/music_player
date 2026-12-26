// 手機儲存空間：讀剩多少、快滿的時候提醒，還有「沙漏」圖案（沙在上面＝還有很多空間，漏到下面＝用掉了）。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'theme.dart';

class StorageInfo {
  const StorageInfo(this.free, this.total);

  final int free;
  final int total;

  /// 還剩幾成（0～1）。
  double get freeFrac => total <= 0 ? 1 : (free / total).clamp(0.0, 1.0);

  /// 快滿了：剩不到 10%，或不到 2 GB。
  bool get low => total > 0 && (freeFrac < 0.10 || free < 2 * 1024 * 1024 * 1024);
}

Future<StorageInfo?> readStorage() async {
  final List<int> r = await nativeTools.storageInfo();
  if (r.length < 2 || r[1] <= 0) return null;
  return StorageInfo(r[0], r[1]);
}

/// 「12.3 GB」「800 MB」。
String fmtSpace(int bytes) {
  final double gb = bytes / (1024 * 1024 * 1024);
  if (gb >= 1) return '${gb.toStringAsFixed(gb >= 100 ? 0 : 1)} GB';
  return '${(bytes / (1024 * 1024)).round()} MB';
}

/// 空間快滿就在「通知」留一則（一天最多一次）。
Future<void> checkLowSpace() async {
  try {
    final StorageInfo? s = await readStorage();
    if (s == null || !s.low) return;
    final SharedPreferences p = await SharedPreferences.getInstance();
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - (p.getInt('space_note_at') ?? 0) < 24 * 3600 * 1000) return;
    await p.setInt('space_note_at', now);
    ActivityLog.instance.add(
      ActKind.job,
      trNow('act_lowspace', <String, String>{'f': fmtSpace(s.free)}),
      go: 'space',
    );
  } catch (_) {
    // 讀不到就不提醒。
  }
}

/// 沙漏：上面的沙＝剩下的空間，下面的沙＝用掉的。
class HourglassGlass extends StatelessWidget {
  const HourglassGlass({super.key, required this.freeFrac, this.size = 54});

  final double freeFrac;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Color sand = freeFrac < 0.10 ? AppColors.rose : (freeFrac < 0.20 ? AppColors.amber : AppColors.cyan);
    return SizedBox(
      width: size * 0.72,
      height: size,
      child: CustomPaint(painter: _GlassPainter(freeFrac, sand)),
    );
  }
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.frac, this.sand);

  final double frac;
  final Color sand;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double mid = h / 2;
    final Path top = Path()
      ..moveTo(3, 3)
      ..lineTo(w - 3, 3)
      ..lineTo(w / 2 + 2, mid)
      ..lineTo(w / 2 - 2, mid)
      ..close();
    final Path bottom = Path()
      ..moveTo(w / 2 - 2, mid)
      ..lineTo(w / 2 + 2, mid)
      ..lineTo(w - 3, h - 3)
      ..lineTo(3, h - 3)
      ..close();
    final Paint fill = Paint()..color = sand.withAlpha(220);
    // 上面的沙：從下面（漏口）往上堆，高度＝剩下的比例。
    final double topH = (mid - 3) * frac;
    canvas.save();
    canvas.clipPath(top);
    canvas.drawRect(Rect.fromLTWH(0, mid - topH, w, topH), fill);
    canvas.restore();
    // 下面的沙：用掉的比例，從底部往上堆。
    final double botH = (mid - 3) * (1 - frac);
    canvas.save();
    canvas.clipPath(bottom);
    canvas.drawRect(Rect.fromLTWH(0, h - 3 - botH, w, botH), fill);
    canvas.restore();
    // 漏下來的一條細線
    if (frac > 0.02 && frac < 0.98) {
      canvas.drawLine(Offset(w / 2, mid), Offset(w / 2, h - 3 - botH), Paint()..color = sand..strokeWidth = 1.4);
    }
    final Paint line = Paint()
      ..color = AppColors.textMid
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(top, line);
    canvas.drawPath(bottom, line);
    canvas.drawLine(const Offset(0, 1.5), Offset(w, 1.5), line);
    canvas.drawLine(Offset(0, h - 1.5), Offset(w, h - 1.5), line);
  }

  @override
  bool shouldRepaint(covariant _GlassPainter old) => old.frac != frac || old.sand != sand;
}
