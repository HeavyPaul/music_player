// 等化器的純計算（不碰手機、不碰畫面，所以可以單獨測試）：
// 把「Rock、Pop…」這些預設，換算成這支手機實際有的每一段頻率該調多少 dB。

import 'dart:math';

/// 預設的名字（也是畫面上按鈕的順序）。「custom」是使用者自己拉的，不在這裡面。
const List<String> kEqPresets = <String>[
  'flat',
  'bass',
  'treble',
  'vocal',
  'rock',
  'pop',
  'classical',
];

/// 預設是照這五個頻率（Hz）定義的；手機有幾段就內插成幾段。
const List<double> _refHz = <double>[60, 230, 910, 3600, 14000];

/// 每個預設在上面五個頻率各調多少 dB。
const Map<String, List<double>> _presetDb = <String, List<double>>{
  'flat': <double>[0, 0, 0, 0, 0],
  'bass': <double>[6, 4, 1, 0, 0],
  'treble': <double>[0, 0, 0, 3, 6],
  'vocal': <double>[-2, -1, 3, 3, 1],
  'rock': <double>[5, 3, -1, 3, 5],
  'pop': <double>[-1, 2, 4, 2, -1],
  'classical': <double>[3, 2, 0, 2, 3],
};

double _lg(double hz) => log(hz < 1 ? 1 : hz) / ln2;

/// 預設 [preset] 在頻率 [hz] 的增益（dB）。頻率在兩個參考點中間時，用對數座標內插。
double presetDbAt(String preset, double hz) {
  final List<double> db = _presetDb[preset] ?? _presetDb['flat']!;
  final double x = _lg(hz);
  if (x <= _lg(_refHz.first)) return db.first;
  if (x >= _lg(_refHz.last)) return db.last;
  for (int i = 0; i < _refHz.length - 1; i++) {
    final double a = _lg(_refHz[i]);
    final double b = _lg(_refHz[i + 1]);
    if (x >= a && x <= b) {
      final double t = (x - a) / (b - a);
      return db[i] + (db[i + 1] - db[i]) * t;
    }
  }
  return 0;
}

/// 預設 [preset] 套在這支手機的每一段上（[freqsHz] 是每一段的中心頻率），
/// 結果限制在 [minDb]～[maxDb]，並四捨五入到 0.5 dB。
List<double> presetGains(
  String preset,
  List<int> freqsHz,
  double minDb,
  double maxDb,
) {
  return <double>[
    for (final int f in freqsHz)
      clampDb((presetDbAt(preset, f.toDouble()) * 2).roundToDouble() / 2, minDb, maxDb),
  ];
}

double clampDb(double v, double minDb, double maxDb) {
  if (v < minDb) return minDb;
  if (v > maxDb) return maxDb;
  return v;
}

/// 把使用者自己調的 [gains] 換成 [n] 段（手機的段數變了才會用到）：
/// 照位置比例內插；原本是空的就全部 0。
List<double> resampleGains(List<double> gains, int n) {
  if (n <= 0) return <double>[];
  if (gains.isEmpty) return List<double>.filled(n, 0.0);
  if (gains.length == n) return List<double>.of(gains);
  if (gains.length == 1) return List<double>.filled(n, gains.first);
  final List<double> out = <double>[];
  for (int i = 0; i < n; i++) {
    final double pos = n == 1 ? 0.0 : i * (gains.length - 1) / (n - 1);
    final int lo = pos.floor();
    final int hi = min(lo + 1, gains.length - 1);
    final double t = pos - lo;
    out.add(gains[lo] + (gains[hi] - gains[lo]) * t);
  }
  return out;
}

/// 畫面上顯示頻率：「60」「910」「3.6k」「14k」。
String fmtHz(int hz) {
  if (hz < 1000) return '$hz';
  final double k = hz / 1000.0;
  final String s = (k - k.roundToDouble()).abs() < 0.05
      ? k.round().toString()
      : k.toStringAsFixed(1);
  return '${s}k';
}

/// 畫面上顯示增益：「+3」「0」「-2.5」。
String fmtDb(double db) {
  final double r = (db * 2).roundToDouble() / 2;
  if (r == 0) return '0';
  final String s = r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(1);
  return r > 0 ? '+$s' : s;
}
