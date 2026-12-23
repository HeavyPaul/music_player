// 這個檔案管「多國語言」。
// 文字都放在 i18n_xx.dart（每個語言一個檔案）；畫面裡用 context.tr('鍵名') 取得目前語言的文字。
// 預設語言是英文；找不到翻譯時，會自動改用英文，所以不會出現空白。

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'i18n_de.dart';
import 'i18n_en.dart';
import 'i18n_es.dart';
import 'i18n_fr.dart';
import 'i18n_id.dart';
import 'i18n_ja.dart';
import 'i18n_ko.dart';
import 'i18n_pt.dart';
import 'i18n_ru.dart';
import 'i18n_zh_cn.dart';
import 'i18n_zh_tw.dart';

/// 一個可以選的語言。
class AppLang {
  const AppLang(this.code, this.name, this.locale);

  /// 存在手機裡的代號，也是下面 kAllStrings 的鍵。
  final String code;

  /// 用這個語言自己的名字顯示（讓使用者找得到自己的語言）。
  final String name;
  final Locale locale;
}

/// 選單裡的順序＝這裡的順序。第一個（英文）是預設語言。
const List<AppLang> kLanguages = <AppLang>[
  AppLang('en', 'English', Locale('en')),
  AppLang('zh_TW', '繁體中文', Locale('zh', 'TW')),
  AppLang('zh_CN', '简体中文', Locale('zh', 'CN')),
  AppLang('es', 'Español', Locale('es')),
  AppLang('pt', 'Português (Brasil)', Locale('pt', 'BR')),
  AppLang('fr', 'Français', Locale('fr')),
  AppLang('de', 'Deutsch', Locale('de')),
  AppLang('ru', 'Русский', Locale('ru')),
  AppLang('ja', '日本語', Locale('ja')),
  AppLang('ko', '한국어', Locale('ko')),
  AppLang('id', 'Bahasa Indonesia', Locale('id')),
];

const Map<String, Map<String, String>> kAllStrings =
    <String, Map<String, String>>{
  'en': kStringsEn,
  'zh_TW': kStringsZhTw,
  'zh_CN': kStringsZhCn,
  'es': kStringsEs,
  'pt': kStringsPt,
  'fr': kStringsFr,
  'de': kStringsDe,
  'ru': kStringsRu,
  'ja': kStringsJa,
  'ko': kStringsKo,
  'id': kStringsId,
};

bool isKnownLang(String code) {
  for (final AppLang a in kLanguages) {
    if (a.code == code) return true;
  }
  return false;
}

String langCodeForLocale(Locale l) {
  for (final AppLang a in kLanguages) {
    if (a.locale.languageCode == l.languageCode &&
        a.locale.countryCode == l.countryCode) {
      return a.code;
    }
  }
  for (final AppLang a in kLanguages) {
    if (a.locale.languageCode == l.languageCode) return a.code;
  }
  return 'en';
}

class AppStrings {
  AppStrings(this.code);

  final String code;

  /// 目前使用中的語言。給沒有 context 的程式碼（例如通知列的文字）用。
  static String currentCode = 'en';

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  static AppStrings of(BuildContext context) {
    final AppStrings? s = Localizations.of<AppStrings>(context, AppStrings);
    return s ?? AppStrings('en');
  }

  Map<String, String> get _table => kAllStrings[code] ?? kStringsEn;

  /// 取得文字。args 裡的 {名稱} 會被換成對應的值。
  String get(String key, [Map<String, String>? args]) {
    String s = _table[key] ?? kStringsEn[key] ?? key;
    if (args != null) {
      args.forEach((String k, String v) {
        s = s.replaceAll('{$k}', v);
      });
    }
    return s;
  }

  /// 有單數、複數的文字：n 等於 1 而且有「鍵名_1」就用它，否則用「鍵名」。{n} 會換成數字。
  String plural(String key, int n, [Map<String, String>? args]) {
    String k = key;
    if (n == 1 && _table.containsKey('${key}_1')) {
      k = '${key}_1';
    }
    final Map<String, String> a = <String, String>{'n': n.toString()};
    if (args != null) {
      a.addAll(args);
    }
    return get(k, a);
  }
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppStrings> load(Locale locale) {
    final String code = langCodeForLocale(locale);
    AppStrings.currentCode = code;
    return SynchronousFuture<AppStrings>(AppStrings(code));
  }

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

extension AppTr on BuildContext {
  /// 目前語言的文字。畫面裡一律用這個，語言切換時才會跟著更新。
  String tr(String key, [Map<String, String>? args]) =>
      AppStrings.of(this).get(key, args);

  /// 單複數版本，例如 context.trn('n_songs', 3)。
  String trn(String key, int n, [Map<String, String>? args]) =>
      AppStrings.of(this).plural(key, n, args);
}

/// 沒有 context 的地方用（例如通知列要顯示的「未知演出者」）。
String trNow(String key, [Map<String, String>? args]) {
  return AppStrings(AppStrings.currentCode).get(key, args);
}
