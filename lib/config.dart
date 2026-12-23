// 發佈設定。上架前如果想關掉某個功能，改這裡就好。

/// 是否允許「上網找歌詞」。
/// 設成 false：App 完全不會連網，歌詞只能由使用者自己輸入或貼上。
const bool kOnlineLyrics = true;

/// 是否有「影片」功能（下方的「音樂／影片」切換）。
/// 精簡版（lite）會把它設成 false，同時不安裝影片外掛。
const bool kVideoEnabled = true;
