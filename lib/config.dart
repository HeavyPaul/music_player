// 發佈設定。上架前如果想關掉某個功能，改這裡就好。

/// 是否允許「上網找歌詞」。
/// 設成 false：App 完全不會連網，歌詞只能由使用者自己輸入或貼上。
const bool kOnlineLyrics = true;

/// 是否有「影片」功能（下方的「音樂／影片」切換）。
/// 精簡版（lite）會把它設成 false，同時不安裝影片外掛。
const bool kVideoEnabled = true;

/// 是否有自己寫的原生功能：等化器、刪除歌曲（最近刪除）、分享歌曲。
/// 精簡版（lite）會把它設成 false，這些功能就完全不會出現，也不會安裝原生程式。
/// 打包腳本（tools/patch_android.py）會讀下面這一行，所以請保持這個寫法。
const bool kNativeEnabled = true;

/// 是否是「上架到 Google Play 的正式版」。正式版的打包指令會加上 --dart-define=SOUNDLIGHT_STORE=true：
/// VIP 限制會預設開啟、設定裡的測試區塊會隱藏。自己用 GitHub 做的測試版不加這個，維持全部功能開放。
const bool kStoreBuild = bool.fromEnvironment('SOUNDLIGHT_STORE');

/// 上架後先給朋友測試的版本（打包時再加 --dart-define=SOUNDLIGHT_FRIENDS=true）：
/// 還是上架版（隱藏測試區塊），但 VIP 限制不開，全部功能都能用。開始收費時就不要加這個。
const bool kFriendsBuild = bool.fromEnvironment('SOUNDLIGHT_FRIENDS');

/// 是否有「VIP 訂閱」的購買功能（用 Google Play）。
/// 精簡版（lite）會把它設成 false，同時不安裝購買外掛。
const bool kBillingEnabled = true;

/// 是否在「設定」裡顯示「測試者身份」開關（讓你自己開關 VIP 鎖來測試）。
/// 上架的正式版（kStoreBuild）會自動隱藏：一般使用者不應該看到這個區塊。
const bool kShowTestPanel = !kStoreBuild;

/// Google 登入用的「Web 用戶端 ID」（在 Google Cloud 主控台建立，格式像 123-abc.apps.googleusercontent.com）。
/// 這個 ID 是公開資訊（不是密碼），可以放在程式裡。
/// 留空的話，「帳號」頁的登入按鈕會顯示「尚未設定」，其他功能完全不受影響。
const String kGoogleWebClientId = '113950948686-0hhu7329du6qifum0qvjai9igf8duuuu.apps.googleusercontent.com';

/// 使用者意見回饋寄到這個信箱（公開資訊，可以放在程式裡）。
const String kFeedbackEmail = 'ailumeapp@gmail.com';
