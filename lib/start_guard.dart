// 判斷「剛點的歌，是不是被播放器自己跳掉了」。
// 這裡只放純函式（不碰播放器），方便用測試檢查每一個條件。

/// 歌載入好、開始播放之後，多久以內被自己跳掉算不正常（毫秒）。
const int kFalseSkipWindowMs = 1500;

/// 一首歌要至少這麼長（用實際播放速度算）才看守；
/// 太短的歌本來就可能一下子播完，不是毛病。
const int kFalseSkipMinNaturalMs = 6000;

/// 剛點的歌已經載入並開始播放，但播放器在我們沒下任何換歌指令的情況下，
/// 一下子就跳到別首：回傳 true，代表應該重新載入一次那首歌。
///
/// 只有下面全部成立才算：
/// - 這次載入有在看守（不是片段、電台、Podcast，而且知道歌曲長度）。
/// - 播放器真的停在目標那首過，而且載入已經完成。
/// - 換歌發生在載入完成後 [kFalseSkipWindowMs] 毫秒內，而且是從目標跳到別首。
/// - 這段期間我們沒有下過任何換歌或改佇列的指令。
/// - 還在播放中，而且以實際速度算，這首歌不可能自己播完。
bool looksLikeFalseSkip({
  required bool armed,
  required bool targetSeen,
  required int okAtMs,
  required int nowMs,
  required int prevUid,
  required int newUid,
  required int targetUid,
  required int cmdsNow,
  required int cmdsAtArm,
  required int songMs,
  required double speed,
  required bool playing,
}) {
  if (!armed || !targetSeen || okAtMs <= 0) return false;
  if (newUid == targetUid || prevUid != targetUid) return false;
  if (cmdsNow != cmdsAtArm) return false;
  if (!playing) return false;
  final int since = nowMs - okAtMs;
  if (since < 0 || since >= kFalseSkipWindowMs) return false;
  if (songMs <= 0) return false;
  final double sp = speed < 0.25 ? 0.25 : speed;
  if (songMs / sp < kFalseSkipMinNaturalMs) return false;
  return true;
}
