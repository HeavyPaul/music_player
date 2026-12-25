// 預設頭像：一隻原創的灰色貓咪，戴著粉紅色耳機聽音樂。用程式畫出來，沒有用任何現成圖片。
import 'package:flutter/material.dart';

class CatPainter extends CustomPainter {
  const CatPainter();

  static const Color _fur = Color(0xFF9096AD);
  static const Color _furDark = Color(0xFF6E7390);
  static const Color _pink = Color(0xFFF472B6);
  static const Color _ink = Color(0xFF23264A);

  @override
  void paint(Canvas canvas, Size size) {
    final double k = size.shortestSide / 100.0;
    canvas.save();
    canvas.scale(k);
    // 背景
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF7C5CF0), Color(0xFFEC7CC0)],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );
    final Paint fur = Paint()..color = _fur;
    final Paint inner = Paint()..color = _pink.withOpacity(0.85);
    // 耳朵
    for (final double m in <double>[1, -1]) {
      double x(double v) => 50 + (v - 50) * m;
      final Path ear = Path()
        ..moveTo(x(24), 44)
        ..lineTo(x(28), 12)
        ..lineTo(x(47), 30)
        ..close();
      canvas.drawPath(ear, fur);
      final Path earIn = Path()
        ..moveTo(x(29), 38)
        ..lineTo(x(31), 20)
        ..lineTo(x(41), 31)
        ..close();
      canvas.drawPath(earIn, inner);
    }
    // 頭
    canvas.drawOval(const Rect.fromLTWH(20, 30, 60, 54), fur);
    // 臉頰的深色
    canvas.drawOval(const Rect.fromLTWH(36, 60, 28, 20), Paint()..color = _furDark.withOpacity(0.35));
    // 耳機頭帶
    canvas.drawArc(
      const Rect.fromLTWH(15, 22, 70, 70),
      3.14159,
      3.14159,
      false,
      Paint()
        ..color = _pink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    // 耳罩
    final Paint cup = Paint()..color = _pink;
    final Paint cupIn = Paint()..color = const Color(0xFFD14F97);
    for (final Rect r in const <Rect>[Rect.fromLTWH(10, 46, 15, 26), Rect.fromLTWH(75, 46, 15, 26)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)), cup);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.deflate(3.5), const Radius.circular(4)),
        cupIn,
      );
    }
    // 眼睛（開心地瞇著）
    final Paint line = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(34, 56)
        ..quadraticBezierTo(39, 49, 44, 56),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(56, 56)
        ..quadraticBezierTo(61, 49, 66, 56),
      line,
    );
    // 鼻子和嘴
    canvas.drawPath(
      Path()
        ..moveTo(46.5, 61)
        ..lineTo(53.5, 61)
        ..lineTo(50, 65.5)
        ..close(),
      Paint()..color = _pink,
    );
    final Paint thin = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(50, 65.5)
        ..quadraticBezierTo(46, 71, 42, 67),
      thin,
    );
    canvas.drawPath(
      Path()
        ..moveTo(50, 65.5)
        ..quadraticBezierTo(54, 71, 58, 67),
      thin,
    );
    // 鬍鬚
    for (final double m in <double>[1, -1]) {
      double x(double v) => 50 + (v - 50) * m;
      canvas.drawLine(Offset(x(36), 64), Offset(x(22), 61), thin..strokeWidth = 1.4);
      canvas.drawLine(Offset(x(36), 67), Offset(x(22), 69), thin);
    }
    // 小音符
    final Paint note = Paint()..color = Colors.white;
    canvas.drawCircle(const Offset(84, 22), 3.6, note);
    canvas.drawRect(const Rect.fromLTWH(86.4, 8, 1.8, 14.5), note);
    canvas.drawPath(
      Path()
        ..moveTo(88.2, 8)
        ..quadraticBezierTo(94, 10, 93, 16)
        ..quadraticBezierTo(91, 12.5, 88.2, 12.5)
        ..close(),
      note,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CatPainter oldDelegate) => false;
}

/// 戴耳機的貓咪（預設頭像用）。
class CatAvatar extends StatelessWidget {
  const CatAvatar({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: CatPainter()),
    );
  }
}
