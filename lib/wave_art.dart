// 沒有封面的歌，用「海浪」當封面：漸層的天空和海，加上幾層起伏的浪。
// App 裡的清單用 WavePainter 直接畫；通知列和鎖屏要的是圖片檔，所以另外畫成 png 放在快取資料夾。

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 12 組海的顏色：(上面亮的, 下面深的)。
const List<List<Color>> kWavePalettes = <List<Color>>[
  <Color>[Color(0xFF38BDF8), Color(0xFF0B3B6E)],
  <Color>[Color(0xFF22D3EE), Color(0xFF0E4B5A)],
  <Color>[Color(0xFF60A5FA), Color(0xFF1E1B6B)],
  <Color>[Color(0xFF2DD4BF), Color(0xFF0B3B3F)],
  <Color>[Color(0xFF818CF8), Color(0xFF2A1B5E)],
  <Color>[Color(0xFFA78BFA), Color(0xFF2B1760)],
  <Color>[Color(0xFF5EEAD4), Color(0xFF134E5E)],
  <Color>[Color(0xFF93C5FD), Color(0xFF1D3A6E)],
  <Color>[Color(0xFFF0ABFC), Color(0xFF4A1D6E)],
  <Color>[Color(0xFFFDA4AF), Color(0xFF4C1D5E)],
  <Color>[Color(0xFF67E8F9), Color(0xFF164E63)],
  <Color>[Color(0xFF7DD3FC), Color(0xFF312E81)],
];

int waveBucket(int songId) => songId.abs() % kWavePalettes.length;

class WavePainter extends CustomPainter {
  const WavePainter(this.bucket);

  final int bucket;

  @override
  void paint(Canvas canvas, Size size) {
    final List<Color> pal = kWavePalettes[bucket % kWavePalettes.length];
    final Rect r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          <Color>[pal[0], pal[1]],
        ),
    );
    // 太陽（月亮）的光暈。
    canvas.drawCircle(
      Offset(size.width * (0.28 + 0.06 * (bucket % 5)), size.height * 0.26),
      size.width * 0.16,
      Paint()..color = const Color(0x33FFFFFF),
    );
    // 四層浪，越靠下越深、越高頻。
    for (int i = 0; i < 4; i++) {
      final Path p = Path()..moveTo(0, size.height);
      final double base = size.height * (0.46 + 0.13 * i);
      final double amp = size.height * (0.055 - 0.006 * i);
      final double phase = bucket * 0.9 + i * 1.4;
      final double freq = 1.1 + i * 0.4;
      const int steps = 48;
      for (int s = 0; s <= steps; s++) {
        final double x = size.width * s / steps;
        final double y =
            base + amp * math.sin(x / size.width * 2 * math.pi * freq + phase);
        p.lineTo(x, y);
      }
      p
        ..lineTo(size.width, size.height)
        ..close();
      final Color layer = Color.lerp(pal[0], pal[1], 0.25 + i * 0.25)!;
      canvas.drawPath(p, Paint()..color = layer.withAlpha(150 + i * 25));
    }
  }

  @override
  bool shouldRepaint(WavePainter old) => old.bucket != bucket;
}

/// 通知列和鎖屏用的封面圖檔。
class WaveArt {
  WaveArt._();

  static final List<Uri?> _uris = List<Uri?>.filled(kWavePalettes.length, null);

  /// 啟動時呼叫一次：把還沒畫的圖畫好。出錯就算了，通知列只是沒有封面。
  static Future<void> init() async {
    try {
      final Directory dir =
          Directory('${Directory.systemTemp.path}/soundlight_art');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      for (int i = 0; i < kWavePalettes.length; i++) {
        final File f = File('${dir.path}/wave1_$i.png');
        if (!f.existsSync() || f.lengthSync() == 0) {
          final ui.PictureRecorder rec = ui.PictureRecorder();
          final Canvas c = Canvas(rec);
          WavePainter(i).paint(c, const Size(512, 512));
          final ui.Image img = await rec.endRecording().toImage(512, 512);
          final ByteData? data =
              await img.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) continue;
          await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
        }
        _uris[i] = Uri.file(f.path);
      }
    } catch (_) {
      // 畫不出來就沒有封面，不影響播放。
    }
  }

  static Uri? forSong(int songId) => _uris[waveBucket(songId)];
}
