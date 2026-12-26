// 國定假日：用手機的地區設定判斷國家（不用定位），從免費的公開假日資料下載「今年、明年、後年」三年，
// 存在手機裡（下載過一次，沒網路也看得到），行事曆上有假日的那天會有標記，點那一天看名字。
// 假日資料另外存，跟自己的提醒、筆記、鬧鐘分開，不會混在一起，也不會響。右上角的開關可以隨時關掉。
//
// 資料來源：nagerholidays.com（先用）、date.nager.at（舊網址，備用）；台灣另外用 TaiwanCalendar（有農曆假日的中文名字）。
// 有些國家／地區的資料可能不齊（特別是依農曆算的假日），這時行事曆會顯示「這個國家沒有假日資料」。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// 資料多久更新一次（臨時公布的補假或調整，過一陣子才會進資料）。
const int kHolidayRefreshDays = 21;

/// 往後抓幾年（今年算第一年）。
const int kHolidayYears = 3;

int _key(int y, int m, int d) => y * 10000 + m * 100 + d;

/// 把一年的假日資料文字讀成「日期 → 名字」。三種格式都認得：
/// 新版（date、name）、舊版（date、localName、name、types）、台灣（date 20260101、isHoliday、description）。
/// 讀不懂（不是清單、壞掉）就回傳 null；讀得懂但是一天都沒有就回傳空的。
Map<int, List<String>>? parseHolidays(String body, int year) {
  final Object? raw;
  try {
    raw = jsonDecode(body);
  } catch (_) {
    return null;
  }
  if (raw is! List) return null;
  final Map<int, List<String>> strict = <int, List<String>>{};
  final Map<int, List<String>> loose = <int, List<String>>{};
  void put(Map<int, List<String>> m, int k, String name) {
    final List<String> l = m.putIfAbsent(k, () => <String>[]);
    if (!l.contains(name)) l.add(name);
  }

  for (final Object? e in raw) {
    if (e is! Map) continue;
    final Object? d = e['date'];
    if (d is! String) continue;
    int? y;
    int? m;
    int? day;
    if (d.length == 10 && d[4] == '-' && d[7] == '-') {
      y = int.tryParse(d.substring(0, 4));
      m = int.tryParse(d.substring(5, 7));
      day = int.tryParse(d.substring(8, 10));
    } else if (d.length == 8) {
      y = int.tryParse(d.substring(0, 4));
      m = int.tryParse(d.substring(4, 6));
      day = int.tryParse(d.substring(6, 8));
    }
    if (y == null || m == null || day == null || y != year || m < 1 || m > 12 || day < 1 || day > 31) continue;
    final int k = _key(y, m, day);
    if (e.containsKey('isHoliday')) {
      // 台灣的格式：週末也是 isHoliday，但沒有名字；有名字的才是國定假日
      final Object? desc = e['description'];
      if (e['isHoliday'] == true && desc is String && desc.trim().isNotEmpty) put(strict, k, desc.trim());
      continue;
    }
    final Object? n = e['name'] ?? e['localName'];
    if (n is! String || n.trim().isEmpty) continue;
    final String name = n.trim();
    final Object? types = e['holidayTypes'] ?? e['types'];
    final bool isPublic = types is List ? types.contains('Public') : (e['nationalHoliday'] == true || e['global'] == true);
    put(loose, k, name);
    if (isPublic) put(strict, k, name);
  }
  return strict.isNotEmpty ? strict : loose;
}

class HolidayStore extends ChangeNotifier {
  HolidayStore._();

  static final HolidayStore instance = HolidayStore._();

  bool _loaded = false;
  bool _on = true; // 節日一律開著（沒有開關了），國家自動用手機的地區

  /// 手動指定的國家（兩個英文字母，例如 US、TW）。空的就是自動用手機的地區。
  String _manual = '';

  /// 存著的資料是哪個國家、哪幾年的、什麼時候抓的。
  String _dataCc = '';
  final Set<int> _dataYears = <int>{};
  int _fetchedAt = 0;
  final Map<int, List<String>> _days = <int, List<String>>{};

  /// '' = 沒事；'loading' 下載中；'none' 這個國家抓不到資料；'offline' 連不上網路。
  String _status = '';
  bool _busy = false;

  bool get on => _on;
  String get status => _status;
  bool get manual => _manual.isNotEmpty;

  /// 現在用哪個國家：手動指定的，沒有就用手機的地區；都沒有就是空的。
  String get country {
    if (_manual.length == 2) return _manual;
    final String cc = WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '';
    return cc.length == 2 ? cc.toUpperCase() : '';
  }

  /// 這一天的假日名字（沒有就是空的）。開關關著一律是空的。
  List<String> namesOn(DateTime day) {
    if (!_on || _dataCc != country) return const <String>[];
    return _days[_key(day.year, day.month, day.day)] ?? const <String>[];
  }

  bool isHoliday(DateTime day) => namesOn(day).isNotEmpty;

  Future<void> load() async {
    if (_loaded) return;
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      _on = true;
      final String m = (p.getString('hol_cc') ?? '').trim().toUpperCase();
      _manual = m.length == 2 ? m : '';
      final Object? j = jsonDecode(p.getString('hol_data') ?? '{}');
      if (j is Map) {
        _dataCc = j['cc'] is String ? j['cc'] as String : '';
        _fetchedAt = j['at'] is num ? (j['at'] as num).toInt() : 0;
        final Object? ys = j['years'];
        if (ys is List) {
          for (final Object? y in ys) {
            if (y is num) _dataYears.add(y.toInt());
          }
        }
        final Object? ds = j['days'];
        if (ds is Map) {
          ds.forEach((Object? k, Object? v) {
            final int? kk = int.tryParse('$k');
            if (kk != null && v is List) _days[kk] = <String>[for (final Object? s in v) if (s is String) s];
          });
        }
      }
    } catch (_) {
      // 讀不到就當作沒有資料。
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setOn(bool v) async {
    await load();
    _on = v;
    notifyListeners();
    unawaited(_saveFlags());
    if (v) await refresh(force: false);
  }

  /// 手動指定國家（兩個英文字母）；空字串 = 回到自動。
  Future<void> setCountry(String cc) async {
    await load();
    final String c = cc.trim().toUpperCase();
    _manual = c.length == 2 ? c : '';
    notifyListeners();
    unawaited(_saveFlags());
    if (_on) await refresh(force: true);
  }

  Future<void> _saveFlags() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setBool('hol_on', _on);
      await p.setString('hol_cc', _manual);
    } catch (_) {
      // 存不到就算了。
    }
  }

  /// 資料夠不夠：同一個國家、今年到後年都有、還沒過期。
  bool _fresh(String cc, List<int> years) {
    if (_dataCc != cc) return false;
    if (!years.every(_dataYears.contains)) return false;
    final int age = DateTime.now().millisecondsSinceEpoch - _fetchedAt;
    return age >= 0 && age < kHolidayRefreshDays * 24 * 3600 * 1000;
  }

  /// 開著的時候把今年、明年、後年的假日抓下來存好。已經夠新就不抓；[force] 一定重抓。
  Future<void> refresh({bool force = false}) async {
    await load();
    if (!_on || _busy) return;
    final String cc = country;
    if (cc.isEmpty) {
      _status = 'none';
      notifyListeners();
      return;
    }
    final int y0 = DateTime.now().year;
    final List<int> years = <int>[for (int i = 0; i < kHolidayYears; i++) y0 + i];
    if (!force && _fresh(cc, years)) {
      if (_status.isNotEmpty) {
        _status = '';
        notifyListeners();
      }
      return;
    }
    _busy = true;
    _status = 'loading';
    notifyListeners();
    try {
      final Map<int, List<String>> got = <int, List<String>>{};
      final Set<int> okYears = <int>{};
      bool reached = false;
      for (final int y in years) {
        final _Fetched f = await _fetchYear(cc, y);
        if (f.reached) reached = true;
        final Map<int, List<String>>? m = f.days;
        if (m != null && m.isNotEmpty) {
          got.addAll(m);
          okYears.add(y);
        }
      }
      if (okYears.isEmpty) {
        _status = reached ? 'none' : 'offline';
      } else {
        // 國家換了就整個換掉；同一個國家只補上新抓到的年份，抓不到的年份留著舊的
        if (_dataCc != cc) {
          _days.clear();
          _dataYears.clear();
        }
        for (final int y in okYears) {
          _days.removeWhere((int k, List<String> v) => k ~/ 10000 == y);
        }
        _days.addAll(got);
        _dataYears.addAll(okYears);
        _dataCc = cc;
        _fetchedAt = DateTime.now().millisecondsSinceEpoch;
        _status = okYears.length == years.length ? '' : 'offline';
        await _saveData();
      }
    } catch (_) {
      _status = 'offline';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _saveData() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'hol_data',
        jsonEncode(<String, Object>{
          'cc': _dataCc,
          'at': _fetchedAt,
          'years': _dataYears.toList(),
          'days': _days.map((int k, List<String> v) => MapEntry<String, List<String>>('$k', v)),
        }),
      );
    } catch (_) {
      // 存不到就算了（下次打開再抓）。
    }
  }

  Future<_Fetched> _fetchYear(String cc, int year) async {
    final List<String> urls = <String>[
      if (cc == 'TW') 'https://cdn.jsdelivr.net/gh/ruyut/TaiwanCalendar/data/$year.json',
      'https://nagerholidays.com/api/v4/Holidays/$cc/$year',
      'https://date.nager.at/api/v3/PublicHolidays/$year/$cc',
    ];
    bool reached = false;
    for (final String u in urls) {
      final _Reply r = await _get(Uri.parse(u));
      if (r.reached) reached = true;
      final String? body = r.body;
      if (body == null) continue;
      final Map<int, List<String>>? m = parseHolidays(body, year);
      if (m != null && m.isNotEmpty) return _Fetched(m, true);
    }
    return _Fetched(null, reached);
  }
}

class _Fetched {
  const _Fetched(this.days, this.reached);

  final Map<int, List<String>>? days;

  /// 有連到伺服器（就算沒有這個國家的資料）。完全連不上才是「沒網路」。
  final bool reached;
}

class _Reply {
  const _Reply(this.body, this.reached);

  final String? body;
  final bool reached;
}

Future<_Reply> _get(Uri uri) async {
  final HttpClient client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 8);
  client.userAgent = 'SoundLife/$kAppVersion (Android music player)';
  try {
    final HttpClientRequest req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final HttpClientResponse res = await req.close().timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return const _Reply(null, true);
    }
    final StringBuffer sb = StringBuffer();
    int n = 0;
    await for (final String chunk in res.transform(const Utf8Decoder(allowMalformed: true)).timeout(const Duration(seconds: 30))) {
      sb.write(chunk);
      n += chunk.length;
      if (n > 600000) break;
    }
    return _Reply(sb.toString(), true);
  } catch (_) {
    return const _Reply(null, false);
  } finally {
    client.close(force: true);
  }
}

final HolidayStore holidays = HolidayStore.instance;
