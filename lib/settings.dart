// 這個檔案管「設定」：語言、是否自動找歌詞。存在手機裡，下次開啟還會記得。

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';

/// 歌詞可以選的顏色（第一個是預設）。
const List<Color> kLyricColors = <Color>[
  Color(0xFFFFFFFF),
  Color(0xFFF472B6),
  Color(0xFF22D3EE),
  Color(0xFFFBBF24),
  Color(0xFFA78BFA),
  Color(0xFF4ADE80),
];

/// 整個 App 共用同一份設定。
final AppSettings settings = AppSettings();

class AppSettings extends ChangeNotifier {
  /// 預設語言是英文。
  String langCode = 'en';

  /// 打開播放頁的歌詞時，是否自動上網找歌詞。
  bool lyricsAuto = true;

  /// 耳機或藍牙連上時自動播放（預設關閉）。
  bool autoPlayHeadset = false;

  /// 播放頁的跳動音柱（預設開啟）。
  bool bars = true;

  /// 錄影直接存進 Movies/Soundlight Clips（預設開啟）。關掉就讓相機放在它自己的資料夾。
  bool videoOwnFolder = true;

  /// 不顯示比這個秒數還短的音檔（0 = 全部顯示）。語音訊息、錄音常常很短。
  int minSongSec = 0;

  /// 不要出現在歌曲列表的資料夾。
  List<String> hiddenFolders = <String>[];

  /// 自己選的頭像圖檔路徑（空白 = 用預設的貓咪）。
  String avatarPath = '';

  /// 倒數時間到要響的聲音來源（跟鬧鐘一樣：'tune:…'、'sys'、歌、歌單…）。空白 = App 內建的聲音。
  String countdownSource = '';

  /// 歌詞文字大小倍率（0.8 到 1.6）和目前這句的顏色編號（0 是預設白色）。
  double lyricScale = 1.0;
  int lyricColorIdx = 0;

  Locale get locale {
    for (final AppLang a in kLanguages) {
      if (a.code == langCode) return a.locale;
    }
    return const Locale('en');
  }

  String get langName {
    for (final AppLang a in kLanguages) {
      if (a.code == langCode) return a.name;
    }
    return 'English';
  }

  Future<void> load() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? lang = p.getString('lang');
      if (lang != null && isKnownLang(lang)) {
        langCode = lang;
      }
      lyricsAuto = p.getBool('lyrics_auto') ?? true;
      autoPlayHeadset = p.getBool('auto_headset') ?? false;
      bars = p.getBool('bars') ?? true;
      videoOwnFolder = p.getBool('video_own_folder') ?? true;
      countdownSource = p.getString('countdown_source') ?? '';
      avatarPath = p.getString('avatar_path') ?? '';
      minSongSec = p.getInt('min_song_sec') ?? 0;
      hiddenFolders = p.getStringList('hidden_folders') ?? <String>[];
      final int? oldSong = p.getInt('countdown_song');
      if (countdownSource.isEmpty && oldSong != null && oldSong > 0) {
        countdownSource = 'song:$oldSong';
      }
      final double? sc = p.getDouble('lyric_scale');
      if (sc != null && sc >= 0.8 && sc <= 1.6) lyricScale = sc;
      final int? ci = p.getInt('lyric_color');
      if (ci != null && ci >= 0 && ci < kLyricColors.length) lyricColorIdx = ci;
    } catch (_) {
      // 讀不到就用預設值（英文）。
    }
    AppStrings.currentCode = langCode;
  }

  Future<void> setLang(String code) async {
    if (!isKnownLang(code) || code == langCode) return;
    langCode = code;
    AppStrings.currentCode = code;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('lang', code);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setLyricsAuto(bool value) async {
    lyricsAuto = value;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('lyrics_auto', value);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setMinSongSec(int sec) async {
    minSongSec = sec;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('min_song_sec', sec);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setHiddenFolders(List<String> folders) async {
    hiddenFolders = List<String>.of(folders);
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setStringList('hidden_folders', hiddenFolders);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setAvatarPath(String path) async {
    avatarPath = path;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      if (path.isEmpty) {
        await p.remove('avatar_path');
      } else {
        await p.setString('avatar_path', path);
      }
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setCountdownSource(String source) async {
    countdownSource = source;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString('countdown_source', source);
      await p.remove('countdown_song');
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setVideoOwnFolder(bool value) async {
    videoOwnFolder = value;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('video_own_folder', value);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setAutoPlayHeadset(bool value) async {
    autoPlayHeadset = value;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('auto_headset', value);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Future<void> setBars(bool value) async {
    bars = value;
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('bars', value);
    } catch (_) {
      // 存不到就算了。
    }
  }

  Color get lyricColor => kLyricColors[lyricColorIdx];

  Future<void> setLyricStyle({double? scale, int? colorIdx}) async {
    if (scale != null) lyricScale = scale.clamp(0.8, 1.6);
    if (colorIdx != null && colorIdx >= 0 && colorIdx < kLyricColors.length) {
      lyricColorIdx = colorIdx;
    }
    notifyListeners();
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setDouble('lyric_scale', lyricScale);
      await p.setInt('lyric_color', lyricColorIdx);
    } catch (_) {
      // 存不到就算了。
    }
  }
}
