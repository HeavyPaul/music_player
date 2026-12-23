// 歌詞的「純邏輯」：解析 LRC 時間軸歌詞、整理歌名、幫搜尋結果打分數。
// 這個檔案不依賴 Flutter，所以可以單獨測試。

/// 一行歌詞。ms 是出現的時間（毫秒）；純文字歌詞的 ms 是 -1。
class LrcLine {
  const LrcLine(this.ms, this.text);

  final int ms;
  final String text;
}

class ParsedLyrics {
  const ParsedLyrics({required this.lines, required this.synced});

  final List<LrcLine> lines;

  /// true 代表每一行都有時間，可以跟著歌曲捲動。
  final bool synced;

  bool get isEmpty => lines.isEmpty;
}

final RegExp _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final RegExp _metaTag = RegExp(r'^\s*\[([A-Za-z]+):([^\]]*)\]\s*$');
final RegExp _wordTag = RegExp(r'<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>');

int _tagToMs(Match m) {
  final int minutes = int.parse(m.group(1)!);
  final int seconds = int.parse(m.group(2)!);
  int fraction = 0;
  final String? f = m.group(3);
  if (f != null && f.isNotEmpty) {
    fraction = int.parse(f);
    if (f.length == 1) {
      fraction *= 100;
    } else if (f.length == 2) {
      fraction *= 10;
    }
  }
  return (minutes * 60 + seconds) * 1000 + fraction;
}

/// 解析歌詞文字。有時間標記（[01:23.45]）就是同步歌詞，沒有就是純文字。
ParsedLyrics parseLyrics(String raw) {
  final List<String> rows = raw.replaceAll('\r', '').split('\n');
  final List<LrcLine> timed = <LrcLine>[];
  final List<int> order = <int>[];
  final List<LrcLine> plain = <LrcLine>[];
  int offset = 0;
  int seq = 0;
  for (final String row in rows) {
    final RegExpMatch? meta = _metaTag.firstMatch(row);
    if (meta != null) {
      if (meta.group(1)!.toLowerCase() == 'offset') {
        final int? v = int.tryParse(meta.group(2)!.trim().replaceAll('+', ''));
        if (v != null) offset = v;
      }
      continue;
    }
    final List<int> times = <int>[];
    int pos = 0;
    while (true) {
      final Match? m = _timeTag.matchAsPrefix(row, pos);
      if (m == null) break;
      times.add(_tagToMs(m));
      pos = m.end;
      while (pos < row.length && row[pos] == ' ') {
        pos += 1;
      }
    }
    final String text = row.substring(pos).replaceAll(_wordTag, '').trim();
    if (times.isNotEmpty) {
      for (final int t in times) {
        timed.add(LrcLine(t, text));
        order.add(seq);
        seq += 1;
      }
    } else {
      plain.add(LrcLine(-1, text));
    }
  }
  if (timed.length >= 2) {
    final List<int> idx = <int>[];
    for (int i = 0; i < timed.length; i++) {
      idx.add(i);
    }
    idx.sort((int a, int b) {
      final int c = timed[a].ms.compareTo(timed[b].ms);
      if (c != 0) return c;
      return order[a].compareTo(order[b]);
    });
    final List<LrcLine> sorted = <LrcLine>[];
    for (final int i in idx) {
      // LRC 規格：[offset:+500] 代表歌詞要「提早」500 毫秒出現，所以是用減的。
      final int ms = timed[i].ms - offset;
      sorted.add(LrcLine(ms < 0 ? 0 : ms, timed[i].text));
    }
    return ParsedLyrics(lines: sorted, synced: true);
  }
  // 沒有時間標記：當作純文字，去掉前後的空白行。
  final List<LrcLine> all = <LrcLine>[];
  for (final String row in rows) {
    if (_metaTag.hasMatch(row)) continue;
    all.add(LrcLine(-1, row.replaceAll(_timeTag, '').trim()));
  }
  int a = 0;
  int b = all.length;
  while (a < b && all[a].text.isEmpty) {
    a += 1;
  }
  while (b > a && all[b - 1].text.isEmpty) {
    b -= 1;
  }
  return ParsedLyrics(lines: all.sublist(a, b), synced: false);
}

/// 把歌詞轉成純文字（去掉時間標記）。
String lyricsToPlainText(String raw) {
  final ParsedLyrics p = parseLyrics(raw);
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < p.lines.length; i++) {
    if (i > 0) b.write('\n');
    b.write(p.lines[i].text);
  }
  return b.toString();
}

/// 現在播到的那一行（最後一個時間 <= posMs 的行）。還沒到第一行回傳 -1。
int lineIndexAt(List<LrcLine> lines, int posMs) {
  int lo = 0;
  int hi = lines.length - 1;
  int ans = -1;
  while (lo <= hi) {
    final int mid = (lo + hi) ~/ 2;
    if (lines[mid].ms <= posMs) {
      ans = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return ans;
}

// =====================================================================
// 整理歌名、猜演出者
// =====================================================================

const String _noiseWords =
    r'official|video|mv|m/v|lyrics?|audio|hd|hq|4k|1080p|720p|官方|歌詞|歌词|字幕|完整版|高音質|高音质|無損|无损|動態|动态|純享|纯享';

final RegExp _bracketed = RegExp(r'\([^)]*\)|\[[^\]]*\]|（[^）]*）|【[^】]*】');
final RegExp _noiseInside = RegExp(_noiseWords, caseSensitive: false);
final RegExp _trailingNoise = RegExp(
  r'(?:\s*(?:官方版|官方|完整版|高音質|高音质|歌詞版|歌詞|歌词|動態歌詞|动态歌词|MV|M/V|Official\s+Music\s+Video|Official\s+Video|Official\s+Audio|Official\s+Lyric\s+Video|Lyric\s+Video|Lyrics?|Audio))+\s*$',
  caseSensitive: false,
);
final RegExp _leadingNumber = RegExp(r'^\s*\d{1,3}\s*[-._、)]\s*');
final RegExp _extension = RegExp(
  r'\.(?:mp3|m4a|aac|flac|wav|ogg|opus|wma)$',
  caseSensitive: false,
);
final RegExp _spaces = RegExp(r'\s+');

/// 把檔名式的歌名整理乾淨：去掉副檔名、前面的編號、(Official Video) 之類的雜訊。
String cleanTitle(String raw) {
  String s = raw.replaceAll('_', ' ');
  s = s.replaceAll(_extension, '');
  s = s.replaceAll(_leadingNumber, '');
  s = s.replaceAllMapped(_bracketed, (Match m) {
    final String inner = m.group(0)!;
    return _noiseInside.hasMatch(inner) ? ' ' : inner;
  });
  s = s.replaceAll(_trailingNoise, '');
  s = s.replaceAll(_spaces, ' ').trim();
  if (s.isEmpty) {
    final String fallback = raw.replaceAll('_', ' ').replaceAll(_spaces, ' ').trim();
    return fallback;
  }
  return s;
}

/// 搜尋歌詞時用的「演出者＋歌名」組合。
class LyricQuery {
  const LyricQuery(this.artist, this.track);

  final String artist;
  final String track;

  String get asText => artist.isEmpty ? track : '$artist $track';
}

final RegExp _dash = RegExp(r'\s*[-–—－]\s*');
final RegExp _quoted = RegExp(r'^(.*?)\s*[《「『【“"](.+?)[》」』】”"]');

/// 去掉「(feat. 某人)」「[Remastered 2011]」「ft. 某人」這類額外的標註，只留歌名本身。
final RegExp _extras = RegExp(
  r'\s*(?:\([^)]*\)|\[[^\]]*\]|（[^）]*）|【[^】]*】)|\s+(?:feat|ft|featuring)\b\.?.*$',
  caseSensitive: false,
);

String stripExtras(String s) {
  final String t = s.replaceAll(_extras, '').replaceAll(_spaces, ' ').trim();
  return t.isEmpty ? s : t;
}

/// 從歌名（和演出者標籤，可能是空的）推測出可能的「演出者＋歌名」組合，最可能的排最前面。
/// 檔名常常是「陳雪凝 - 避臉」、「陳雪凝-避臉」、「避臉 - 陳雪凝」、「陳雪凝《避臉》」。
List<LyricQuery> buildQueries(String title, String artist) {
  final String a = artist.trim();
  final String cleaned = cleanTitle(title);
  final String bare = stripExtras(cleaned);
  final List<LyricQuery> out = <LyricQuery>[];
  final Set<String> seen = <String>{};

  void add(String art, String track) {
    final String t = track.trim();
    final String r = art.trim();
    if (t.isEmpty) return;
    final String key = '${r.toLowerCase()}|${t.toLowerCase()}';
    if (seen.add(key)) {
      out.add(LyricQuery(r, t));
    }
  }

  void addFromPatterns(String c) {
    final RegExpMatch? q = _quoted.firstMatch(c);
    if (q != null) {
      add(q.group(1)!, q.group(2)!);
    }
    final RegExpMatch? d = _dash.firstMatch(c);
    if (d != null) {
      final String left = c.substring(0, d.start).trim();
      final String right = c.substring(d.end).trim();
      if (left.isNotEmpty && right.isNotEmpty) {
        if (a.isNotEmpty) {
          // 已知演出者：哪一邊跟演出者像，另一邊就是歌名。
          final String na = normText(a);
          if (normText(left).contains(na) || na.contains(normText(left))) {
            add(a, right);
          } else if (normText(right).contains(na) ||
              na.contains(normText(right))) {
            add(a, left);
          }
        }
        add(left, right);
        add(right, left);
      }
    }
  }

  if (a.isNotEmpty) add(a, cleaned);
  addFromPatterns(cleaned);
  if (bare != cleaned) {
    // 沒有 (feat. …)、[Remastered] 這些標註的版本，比較容易在資料庫裡找到。
    if (a.isNotEmpty) add(a, bare);
    addFromPatterns(bare);
    add('', bare);
  }
  add('', cleaned);
  return out;
}

// =====================================================================
// 比對與打分數
// =====================================================================

/// 小寫、去掉空白和標點，只留下文字和數字（中文、日文…都保留）。
String normText(String s) {
  final StringBuffer b = StringBuffer();
  for (final int c in s.toLowerCase().runes) {
    if (c < 128) {
      if ((c >= 48 && c <= 57) || (c >= 97 && c <= 122)) {
        b.writeCharCode(c);
      }
      continue;
    }
    if (c >= 0x2000 && c <= 0x206F) continue;
    if (c >= 0x3000 && c <= 0x303F) continue;
    if (c >= 0xFF00 && c <= 0xFF0F) continue;
    if (c >= 0xFF1A && c <= 0xFF20) continue;
    if (c >= 0xFF3B && c <= 0xFF40) continue;
    if (c >= 0xFF5B && c <= 0xFF65) continue;
    if (c == 0xA0 || c == 0xB7 || c == 0xD7) continue;
    b.writeCharCode(c);
  }
  return b.toString();
}

Set<String> _bigrams(String s) {
  final Set<String> out = <String>{};
  for (int i = 0; i + 1 < s.length; i++) {
    out.add(s.substring(i, i + 2));
  }
  return out;
}

/// 兩段（已整理過的）文字有多像，0～1。
double textSimilarity(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 0.0;
  if (a == b) return 1.0;
  if (a.contains(b) || b.contains(a)) {
    final int shorter = a.length < b.length ? a.length : b.length;
    final int longer = a.length < b.length ? b.length : a.length;
    return 0.5 + 0.5 * shorter / longer;
  }
  if (a.length < 2 || b.length < 2) return 0.0;
  final Set<String> sa = _bigrams(a);
  final Set<String> sb = _bigrams(b);
  int inter = 0;
  for (final String x in sa) {
    if (sb.contains(x)) inter += 1;
  }
  return 2.0 * inter / (sa.length + sb.length);
}

class HitScore {
  const HitScore(this.total, this.title, this.durDiffSec);

  final double total;
  final double title;

  /// 長度差幾秒；任何一邊不知道長度時是 -1。
  final int durDiffSec;
}

HitScore scoreHit({
  required String wantTrack,
  required String wantArtist,
  required int wantDurSec,
  required String hitTrack,
  required String hitArtist,
  required int hitDurSec,
}) {
  final double titleSim = textSimilarity(normText(wantTrack), normText(hitTrack));
  double artistSim = 0.5;
  if (wantArtist.trim().isNotEmpty) {
    artistSim = textSimilarity(normText(wantArtist), normText(hitArtist));
  }
  int diff = -1;
  double durScore = 0.4;
  if (wantDurSec > 0 && hitDurSec > 0) {
    diff = wantDurSec > hitDurSec ? wantDurSec - hitDurSec : hitDurSec - wantDurSec;
    if (diff <= 2) {
      durScore = 1.0;
    } else if (diff <= 5) {
      durScore = 0.8;
    } else if (diff <= 10) {
      durScore = 0.5;
    } else if (diff <= 20) {
      durScore = 0.2;
    } else {
      durScore = 0.0;
    }
  }
  final double total = 0.5 * titleSim + 0.2 * artistSim + 0.3 * durScore;
  return HitScore(total, titleSim, diff);
}
