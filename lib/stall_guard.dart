// 「歌卡住不會播」的判斷。這裡只放純函式（不碰播放器），方便用測試檢查每一個條件。
//
// 從使用者貼的播放記錄看到的毛病：歌自己從上一首接到下一首（無縫接歌）的時候，
// 如果兩首歌的檔案格式不一樣（例如 m4a 接 mp3），播放器偶爾會卡在「載入中」十幾秒不動；
// 自己點下一首、拖進度條就不會（那條路每次都很快）。
// 所以做兩件事：
//   1. 格式不一樣的兩首歌之間，由 App 在快結束的時候自己切到下一首（走「手動換歌」那條穩的路）。
//   2. 不管為什麼卡住：只要「載入中／轉圈」連續超過 [kStallFastMs] 毫秒，馬上重新載入這一首。

/// 本機的歌：播放中卻一直「載入中／轉圈」，連續這麼久（毫秒）就算卡住，馬上重新載入。
/// 正常換歌、拖進度條，轉圈最多不到 1 秒。
const int kStallFastMs = 2000;

/// 離結尾還剩這麼久（毫秒，一倍速）就由 App 自己切到下一首。
const int kHandoffMs = 450;

/// 歌太短（毫秒）不做這件事。
const int kHandoffMinSongMs = 4000;

/// 播到這麼久以後（毫秒）才會做（剛開始播的時候不動）。
const int kHandoffMinPosMs = 1500;

/// 副檔名 → 格式家族。同一家族接歌，播放器用同一個解碼器，沒有問題；
/// 不同家族要重新建解碼器，才是容易卡住的地方。不認識的副檔名回傳空字串（不介入）。
String audioFamily(String? ext) {
  final String e = (ext ?? '').toLowerCase().replaceAll('.', '').trim();
  switch (e) {
    case 'mp3':
    case 'mp2':
      return 'mp3';
    case 'm4a':
    case 'aac':
    case 'mp4':
    case 'm4b':
    case '3gp':
    case '3ga':
      return 'aac';
    case 'ogg':
    case 'oga':
    case 'opus':
      return 'ogg';
    case 'flac':
      return 'flac';
    case 'wav':
    case 'wave':
      return 'wav';
    case 'amr':
    case 'awb':
      return 'amr';
    case 'wma':
    case 'asf':
      return 'wma';
    case 'mid':
    case 'midi':
      return 'midi';
    default:
      return e;
  }
}

/// 兩首歌的格式家族不一樣嗎（任何一邊不認識就當作一樣，不介入）。
bool familyChanges(String? a, String? b) {
  final String x = audioFamily(a);
  final String y = audioFamily(b);
  if (x.isEmpty || y.isEmpty) return false;
  return x != y;
}

/// 離結尾多少毫秒就切（速度快的時候要早一點，因為「毫秒」是歌的時間，不是真的時間）。
int handoffWindowMs(double speed) {
  final double sp = speed < 1.0 ? 1.0 : (speed > 5.0 ? 5.0 : speed);
  return (kHandoffMs * sp).round();
}

/// 現在要不要由 App 自己切到下一首（還要另外確認下一首的格式不一樣）。
bool shouldHandOff({required int posMs, required int durMs, required double speed}) {
  if (durMs < kHandoffMinSongMs) return false;
  if (posMs < kHandoffMinPosMs) return false;
  final int remain = durMs - posMs;
  return remain > 0 && remain <= handoffWindowMs(speed);
}
