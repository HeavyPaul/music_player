// 小工具：淡入淡出和睡眠定時的「音量計算」。不依賴 Flutter，可以單獨測試。

import 'dart:math';

/// 把 0～1 的進度轉成音量（0～1）。用正弦曲線，聽起來比直線順。
double fadeCurve(double t) {
  if (t.isNaN || t <= 0) return 0.0;
  if (t >= 1) return 1.0;
  return sin(t * pi / 2);
}

/// 睡眠定時：還剩 leftMs 毫秒時的音量倍率。最後 fadeMs 毫秒會慢慢變小聲。
double sleepVolume(int leftMs, int fadeMs) {
  if (fadeMs <= 0 || leftMs >= fadeMs) return 1.0;
  if (leftMs <= 0) return 0.0;
  return fadeCurve(leftMs / fadeMs);
}

/// 歌曲之間的淡入淡出：回傳「現在這個時間點」的音量倍率（0～1）。
/// posMs＝這首歌播到哪裡、totalMs＝這首歌多長（不知道就傳 0）、
/// fadeMs＝淡入淡出多長（用歌曲自己的時間算）、hasNext＝後面還有歌。
/// 歌太短（不到淡入淡出長度的三倍）就不做，避免整首歌都在變大變小。
double songFadeVolume({
  required int posMs,
  required int totalMs,
  required int fadeMs,
  required bool hasNext,
}) {
  if (fadeMs <= 0 || totalMs <= 0) return 1.0;
  if (totalMs < fadeMs * 3) return 1.0;
  int pos = posMs;
  if (pos < 0) pos = 0;
  if (pos > totalMs) pos = totalMs;
  double v = 1.0;
  if (pos < fadeMs) {
    v = fadeCurve(pos / fadeMs);
  }
  final int left = totalMs - pos;
  if (hasNext && left < fadeMs) {
    final double out = fadeCurve(left / fadeMs);
    if (out < v) v = out;
  }
  return v;
}
