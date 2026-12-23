// 這個檔案管「設定」：語言、是否自動找歌詞。存在手機裡，下次開啟還會記得。

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';

/// 整個 App 共用同一份設定。
final AppSettings settings = AppSettings();

class AppSettings extends ChangeNotifier {
  /// 預設語言是英文。
  String langCode = 'en';

  /// 打開播放頁的歌詞時，是否自動上網找歌詞。
  bool lyricsAuto = true;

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
}
