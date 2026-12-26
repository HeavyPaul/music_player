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


/// 長檔名變短、好看：App 自己做出來的檔名（Soundlight_20261225_231500、
/// 「歌名 0 00-0 30 20261225_201701」、合併的「A + B 0 00-0 30 …」）去掉一長串數字，後面加上日期。
/// 一般歌名原封不動。[atMs] 是找不到日期時用的時間（毫秒）。
String prettyName(String raw, [int? atMs]) {
  final String name = raw.trim();
  String two(int n) => n.toString().padLeft(2, '0');
  String stamp(DateTime d) => '${d.month}/${d.day} ${two(d.hour)}:${two(d.minute)}';
  final RegExp dt = RegExp(r'(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})?');
  DateTime? when;
  final RegExpMatch? m = dt.firstMatch(name);
  if (m != null) {
    final int y = int.parse(m.group(1)!);
    final int mo = int.parse(m.group(2)!);
    final int d = int.parse(m.group(3)!);
    final int h = int.parse(m.group(4)!);
    final int mi = int.parse(m.group(5)!);
    if (y >= 2000 && mo >= 1 && mo <= 12 && d >= 1 && d <= 31 && h < 24 && mi < 60) {
      when = DateTime(y, mo, d, h, mi);
    }
  }
  final DateTime fallback = DateTime.fromMillisecondsSinceEpoch(atMs ?? DateTime.now().millisecondsSinceEpoch);
  // 「Soundlight_20261225_231500」整個都是機器名字：只留日期。
  if (RegExp(r'^Soundlight_\d{8}_\d{4,6}').hasMatch(name)) {
    return stamp(when ?? fallback);
  }
  // 「Recording 2026-12-25 14.54.47」：留「Recording」加上日期時間（不要秒）。
  final RegExpMatch? rc = RegExp(r'^(\D+?)\s+(\d{4})-(\d{2})-(\d{2})\s+(\d{2})[.:](\d{2})').firstMatch(name);
  if (rc != null) {
    return '${rc.group(1)} · ${int.parse(rc.group(3)!)}/${int.parse(rc.group(4)!)} ${rc.group(5)}:${rc.group(6)}';
  }
  // 「歌名 0 00-0 30 20261225_201701…」：把時間範圍和後面那串切掉。
  final RegExp tail = RegExp(r'\s+(\d+)[ .](\d{2})-(\d+)[ .](\d{2})\b.*$');
  final RegExpMatch? t = tail.firstMatch(name);
  if (t != null) {
    String head = name.substring(0, t.start).trim();
    if (head.isEmpty) head = name;
    return '$head ${t.group(1)}.${t.group(2)}-${t.group(3)}.${t.group(4)}';
  }
  // 只有尾巴是日期時間（沒有時間範圍）：「歌名 20261225_201701」。
  final RegExp dateTail = RegExp(r'[\s_]+\d{8}_\d{4,6}$');
  final RegExpMatch? dtm = dateTail.firstMatch(name);
  if (dtm != null && dtm.start > 0) {
    return '${name.substring(0, dtm.start).trim()} · ${stamp(when ?? fallback)}';
  }
  return raw;
}
