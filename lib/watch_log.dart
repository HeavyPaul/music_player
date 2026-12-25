// 碼錶的紀錄：從按「開始」到按「停止」，中間按過哪些「暫停」「繼續」，各是幾點、碼錶上跑到多少。
// 按「停止」時存成一則通知（放在通知頁的「最近」）；點開那一則就能看到每一步（見 watch_detail_ui.dart）。
// 每一步存成一個字串「毫秒時間:種類:碼錶上的毫秒」，種類 s＝開始、p＝暫停、c＝繼續、x＝停止。
// 存在通知的 steps 欄位裡（鬧鐘響的明細也放那裡，格式不同，見 ring_log.dart）。

import 'activity.dart';

/// 碼錶的數字：分:秒.百分之一秒；超過 1 小時加上時。碼錶頁和通知頁都用這個。
String watchText(int ms) {
  final int v = ms < 0 ? 0 : ms;
  String two(int n) => n.toString().padLeft(2, '0');
  final int h = v ~/ 3600000;
  final int m = (v % 3600000) ~/ 60000;
  final int s = (v % 60000) ~/ 1000;
  final int c = (v % 1000) ~/ 10;
  final String base = '${two(m)}:${two(s)}.${two(c)}';
  return h > 0 ? '$h:$base' : base;
}

/// 碼錶上的一步。
class WatchStep {
  const WatchStep(this.at, this.kind, this.elapsedMs);

  /// 幾點按的（毫秒時間戳）。
  final int at;

  /// s＝開始、p＝暫停、c＝繼續、x＝停止。
  final String kind;

  /// 按的那一刻碼錶上的數字（不含暫停的時間）。
  final int elapsedMs;

  String get code => '$at:$kind:$elapsedMs';

  static WatchStep? decode(String s) {
    final List<String> p = s.split(':');
    if (p.length != 3) return null;
    final int? at = int.tryParse(p[0]);
    final int? el = int.tryParse(p[2]);
    if (at == null || el == null || at <= 0 || el < 0) return null;
    if (p[1] != 's' && p[1] != 'p' && p[1] != 'c' && p[1] != 'x') return null;
    return WatchStep(at, p[1], el);
  }
}

/// 一則碼錶通知裡的每一步（壞掉的項目略過）。
List<WatchStep> watchStepsOf(ActEvent e) {
  final List<WatchStep> out = <WatchStep>[];
  for (final String s in e.steps) {
    final WatchStep? w = WatchStep.decode(s);
    if (w != null) out.add(w);
  }
  return out;
}

/// 整段的統整：暫停了幾次、暫停的時間一共多久、碼錶最後停在多少。
class WatchSummary {
  const WatchSummary(this.pauses, this.pausedMs, this.totalMs);

  final int pauses;
  final int pausedMs;
  final int totalMs;
}

WatchSummary summarizeWatch(List<WatchStep> steps) {
  int pauses = 0;
  int pausedMs = 0;
  int pausedAt = 0;
  int total = 0;
  for (final WatchStep s in steps) {
    if (s.kind == 'p') {
      pauses++;
      pausedAt = s.at;
    } else if ((s.kind == 'c' || s.kind == 'x') && pausedAt > 0) {
      // 暫停到「繼續」或「停止」為止
      pausedMs += s.at > pausedAt ? s.at - pausedAt : 0;
      pausedAt = 0;
    }
    total = s.elapsedMs;
  }
  return WatchSummary(pauses, pausedMs, total);
}
