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

/// 是否在「設定」裡顯示「進階功能測試開關」（讓你自己開關 VIP 鎖來測試）。
/// 正式上架前請改成 false：一般使用者不應該看到這個區塊。
const bool kShowTestPanel = true;
