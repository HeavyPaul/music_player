// 小工具：時間文字的轉換。不依賴 Flutter，可以單獨測試。

/// 毫秒 → 「1:05」或「1:02:03」。
String fmtMs(int ms) {
  final int total = ms < 0 ? 0 : ms ~/ 1000;
  final int h = total ~/ 3600;
  final int m = (total % 3600) ~/ 60;
  final int s = total % 60;
  final String ss = s.toString().padLeft(2, '0');
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:$ss';
  }
  return '$m:$ss';
}

/// 播放速度 → 「1×」「1.25×」「0.5×」。
String fmtSpeed(double v) {
  String s = v.toStringAsFixed(2);
  if (s.contains('.')) {
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('.')) {
      s = s.substring(0, s.length - 1);
    }
  }
  return '$s×';
}

/// 毫秒 → 「1:05.3」（多一位小數，用在剪段落的時間）。
String fmtMsTenth(int ms) {
  final int safe = ms < 0 ? 0 : ms;
  final int tenth = (safe % 1000) ~/ 100;
  return '${fmtMs(safe)}.$tenth';
}

/// 把使用者輸入的時間轉成毫秒。看不懂就回傳 null。
/// 接受：「83」（秒）、「1:23」、「1:23.5」、「1:02:03」、「1.5」（秒）。
int? parseTimeInput(String input) {
  final String s = input.trim().replaceAll('：', ':').replaceAll('。', '.');
  if (s.isEmpty) return null;
  final List<String> parts = s.split(':');
  if (parts.length > 3) return null;
  double total = 0;
  for (int i = 0; i < parts.length; i++) {
    final String p = parts[i].trim();
    if (p.isEmpty) return null;
    final bool last = i == parts.length - 1;
    final double? v = last ? double.tryParse(p) : _wholeNumber(p);
    if (v == null || v < 0 || v.isNaN || v.isInfinite) return null;
    if (!last && i > 0 && v >= 60) return null;
    total = total * 60 + v;
  }
  if (parts.length >= 2) {
    final double? lastV = double.tryParse(parts[parts.length - 1].trim());
    if (lastV == null || lastV >= 60) return null;
  }
  return (total * 1000).round();
}

double? _wholeNumber(String p) {
  final int? v = int.tryParse(p);
  if (v == null) return null;
  return v.toDouble();
}
