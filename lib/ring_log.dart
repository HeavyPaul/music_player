// 鬧鐘「響了」那則通知的明細：從手機原生的鬧鐘紀錄裡，找出這個鬧鐘什麼時候響、什麼時候按貪睡、什麼時候停止。
// 原生紀錄只留最近一小段（會被洗掉），所以找到之後就抄一份存進那則通知裡（ActEvent.steps），之後原生紀錄沒了也看得到。
//
// 原生紀錄每一行長這樣（沒有年份）：「12-25 05:30:00.123 訊息」。這裡只看和鬧鐘 [id] 有關的三種訊息：
//   「RING SIGNAL id=5」（貪睡後再響會多一個 (snooze)） → 響了
//   「snooze pressed id=5」                          → 按了貪睡（原生緊接著會再記一行「stop」，那一行不算）
//   「stop id=5」                                    → 停止

import 'activity.dart';
import 'native_tools.dart';

/// 一次響鈴裡的一個動作。[kind]：'r' = 響了（含貪睡之後再響），'z' = 按了貪睡，'x' = 停止。
class RingStep {
  const RingStep(this.at, this.kind);

  /// 毫秒時間戳。
  final int at;
  final String kind;

  /// 存進通知裡的樣子，例如「1766663400000:r」。
  String get code => '$at:$kind';

  static RingStep? decode(String s) {
    final List<String> p = s.split(':');
    if (p.length != 2) return null;
    final int? at = int.tryParse(p[0]);
    if (at == null || (p[1] != 'r' && p[1] != 'z' && p[1] != 'x')) return null;
    return RingStep(at, p[1]);
  }
}

/// 貪睡一共用了幾次、睡了多久。
class RingSummary {
  const RingSummary(this.snoozes, this.snoozeMs);

  /// 按了幾次貪睡。
  final int snoozes;

  /// 一共睡了多久（毫秒）：從按貪睡到再響的時間加起來；按了貪睡卻沒有再響的（例如之後把鬧鐘關掉）不算。
  final int snoozeMs;

  /// 睡了幾分鐘（四捨五入）。
  int get minutes => (snoozeMs / 60000).round();

  /// 一共貪睡多久，「分:秒」（例如 10:03）。
  String get clock {
    final int s = (snoozeMs / 1000).round();
    final int m = s ~/ 60;
    return '$m:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// 按貪睡之後最長等多久（貪睡最長 60 分鐘，多留一點）。超過這麼久沒動靜，下一次響就算新的一次。
const int _maxGapMs = 70 * 60 * 1000;

/// 按下貪睡之後，原生緊接著記的那一行「stop」最多晚幾毫秒。
const int _snoozeStopMs = 5000;

/// 沒有「有動作的那一次」可以對上的話，最多容許差幾毫秒（App 比鬧鐘晚才發現它在響）。
const int _matchMs = 2 * 3600 * 1000;

final RegExp _logLine = RegExp(r'^(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d\d\d) (.*)$');
final RegExp _logId = RegExp(r'id=(\d+)');

class _Line {
  _Line(this.at, this.kind, this.snooze);

  final int at;
  final String kind;
  final bool snooze;
}

class _Session {
  final List<RingStep> steps = <RingStep>[];
  bool closed = false;

  int get first => steps.first.at;
  int get last => steps.last.at;
}

/// 原生紀錄那一行的時間。紀錄沒有年份：用離 [aroundMs] 最近的那一年（跨年也對）。
int _stampMs(RegExpMatch m, int aroundMs) {
  final int y0 = DateTime.fromMillisecondsSinceEpoch(aroundMs).year;
  int best = 0;
  int bestGap = -1;
  for (int y = y0 - 1; y <= y0 + 1; y++) {
    final int ms = DateTime(
      y,
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
      int.parse(m[4]!),
      int.parse(m[5]!),
      int.parse(m[6]!),
    ).millisecondsSinceEpoch;
    final int gap = (ms - aroundMs).abs();
    if (bestGap < 0 || gap < bestGap) {
      best = ms;
      bestGap = gap;
    }
  }
  return best;
}

/// 紀錄裡和鬧鐘 [id] 有關的「響／貪睡／停止」，照時間排好。
List<_Line> _alarmLines(String log, int id, int aroundMs) {
  final List<_Line> out = <_Line>[];
  for (final String raw in log.split('\n')) {
    final RegExpMatch? m = _logLine.firstMatch(raw.trimRight());
    if (m == null) continue;
    final String msg = m[7]!;
    String kind;
    bool snooze = false;
    if (msg.startsWith('RING SIGNAL ')) {
      if (msg.contains(' ignored')) continue;
      kind = 'r';
      snooze = msg.contains('(snooze)');
    } else if (msg.startsWith('snooze pressed ')) {
      kind = 'z';
    } else if (msg.startsWith('stop ')) {
      kind = 'x';
    } else {
      continue;
    }
    final RegExpMatch? who = _logId.firstMatch(msg);
    if (who == null || int.parse(who[1]!) != id) continue;
    out.add(_Line(_stampMs(m, aroundMs), kind, snooze));
  }
  out.sort((_Line a, _Line b) => a.at.compareTo(b.at));
  return out;
}

/// 從原生鬧鐘紀錄 [log] 找出鬧鐘 [id] 在 [aroundMs] 前後的那一次響鈴：
/// 一次響鈴從「響了」開始，中間可能有幾次「貪睡、再響」，到「停止」結束。找不到就回傳空的。
List<RingStep> parseRingSteps(String log, int id, int aroundMs) {
  final List<_Session> sessions = <_Session>[];
  _Session? cur;
  for (final _Line l in _alarmLines(log, id, aroundMs)) {
    _Session? c = cur;
    if (l.kind == 'r') {
      // 貪睡後再響才接在同一次；平常準時響（或隔太久）就是新的一次
      if (c == null || c.closed || !l.snooze || l.at - c.last > _maxGapMs) {
        c = _Session();
        sessions.add(c);
        cur = c;
      }
      c.steps.add(RingStep(l.at, 'r'));
    } else if (c == null || c.closed) {
      continue; // 前面沒有「響」的貪睡或停止，不理它
    } else if (l.kind == 'z') {
      c.steps.add(RingStep(l.at, 'z'));
    } else {
      final RingStep prev = c.steps.last;
      if (prev.kind == 'z' && l.at - prev.at <= _snoozeStopMs) continue; // 按貪睡時原生跟著記的那一行
      c.steps.add(RingStep(l.at, 'x'));
      c.closed = true;
    }
  }
  if (sessions.isEmpty) return const <RingStep>[];
  // 挑時間對得上的那一次：[aroundMs] 落在那一次的前後 15 秒內最好，不然挑最近的（2 小時內）
  _Session best = sessions.first;
  int bestGap = -1;
  for (final _Session s in sessions) {
    final int lo = s.first - 15000;
    final int hi = s.last + 15000;
    final int gap = aroundMs < lo ? lo - aroundMs : (aroundMs > hi ? aroundMs - hi : 0);
    if (bestGap < 0 || gap < bestGap) {
      best = s;
      bestGap = gap;
    }
  }
  if (bestGap > _matchMs) return const <RingStep>[];
  return best.steps;
}

/// 數一數貪睡：用了幾次、一共睡了多久。
RingSummary summarizeRing(List<RingStep> steps) {
  int n = 0;
  int ms = 0;
  int pressedAt = 0;
  for (final RingStep s in steps) {
    if (s.kind == 'z') {
      n++;
      pressedAt = s.at;
    } else if (s.kind == 'r') {
      if (pressedAt > 0) ms += s.at - pressedAt;
      pressedAt = 0;
    } else {
      pressedAt = 0;
    }
  }
  return RingSummary(n, ms);
}

/// 通知裡存的明細，轉回一項一項（壞掉的略過）。
List<RingStep> ringStepsOf(ActEvent e) {
  final List<RingStep> out = <RingStep>[];
  for (final String s in e.steps) {
    final RingStep? r = RingStep.decode(s);
    if (r != null) out.add(r);
  }
  return out;
}

int _lastSnapMs = 0;

/// 這一則「鬧鐘響了」還需要補明細嗎：是鬧鐘（有編號）、36 小時以內、還沒有記到「停止」。
bool _needsSteps(ActEvent e, int now) {
  if (e.kind != ActKind.rang || e.ref == null) return false;
  if (now - e.at > 36 * 3600 * 1000) return false;
  return !e.steps.any((String s) => s.endsWith(':x'));
}

/// 讀一次原生鬧鐘紀錄，把還沒補完明細的「鬧鐘響了」通知補上（找不到就維持原樣）。
/// 沒有要補的就什麼都不讀。[force] = false 時 20 秒內最多做一次（App 每 5 秒會順便叫一次）。
Future<void> snapshotRingDetails({bool force = false}) async {
  final int now = DateTime.now().millisecondsSinceEpoch;
  if (!force && now - _lastSnapMs < 20000) return;
  final List<ActEvent> todo = <ActEvent>[
    for (final ActEvent e in ActivityLog.instance.events)
      if (_needsSteps(e, now)) e,
  ];
  if (todo.isEmpty) return;
  _lastSnapMs = now;
  final String log = await nativeTools.alarmLog();
  if (log.isEmpty) return;
  for (final ActEvent e in todo) {
    final int? id = e.ref;
    if (id == null) continue;
    final List<RingStep> st = parseRingSteps(log, id, e.at);
    if (st.isEmpty) continue;
    ActivityLog.instance.setRingSteps(e, <String>[for (final RingStep s in st) s.code]);
  }
}
