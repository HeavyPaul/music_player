// 網路電台和 Podcast 的資料與邏輯：搜尋、讀 RSS、「我的電台／追蹤的節目」，以及把它們變成可以放進播放佇列的「歌」。
// 全部都是「串流」：不下載、不轉存、不重新散布。
//   電台目錄：radio-browser.info（公開、免註冊）。
//   Podcast 目錄：Apple 的公開搜尋；節目本身是製作人自己公開的 RSS 和音檔網址（也可以自己貼 RSS 連結）。

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

// ---------------------------------------------------------------
// 小工具
// ---------------------------------------------------------------

String _str(Object? v) => v == null ? '' : '$v'.trim();

int _int(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

bool _isHttp(String u) {
  final String l = u.toLowerCase();
  return l.startsWith('http://') || l.startsWith('https://');
}

String _oneLine(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

// ---------------------------------------------------------------
// 資料
// ---------------------------------------------------------------

class RadioStation {
  const RadioStation({
    required this.id,
    required this.name,
    required this.url,
    this.favicon = '',
    this.country = '',
    this.tags = '',
    this.codec = '',
    this.bitrate = 0,
  });

  final String id;
  final String name;

  /// 直接可以播的串流網址。
  final String url;
  final String favicon;
  final String country;
  final String tags;
  final String codec;
  final int bitrate;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'url': url,
        'favicon': favicon,
        'country': country,
        'tags': tags,
        'codec': codec,
        'bitrate': bitrate,
      };

  static RadioStation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String name = _oneLine(_str(raw['name']));
    final String url = _str(raw['url']);
    if (name.isEmpty || !_isHttp(url)) return null;
    final String id = _str(raw['id']);
    return RadioStation(
      id: id.isEmpty ? url : id,
      name: name,
      url: url,
      favicon: _str(raw['favicon']),
      country: _str(raw['country']),
      tags: _str(raw['tags']),
      codec: _str(raw['codec']),
      bitrate: _int(raw['bitrate']),
    );
  }

  /// 清單上第二行的小字：國家、音質。
  String get subtitle {
    final List<String> parts = <String>[];
    if (country.isNotEmpty) parts.add(country);
    if (bitrate > 0) parts.add('${bitrate}k');
    if (codec.isNotEmpty) parts.add(codec);
    return parts.join(' · ');
  }
}

class PodcastShow {
  const PodcastShow({
    required this.feedUrl,
    required this.title,
    this.author = '',
    this.art = '',
  });

  /// 節目的 RSS 網址（也是它的身分）。
  final String feedUrl;
  final String title;
  final String author;
  final String art;

  Map<String, Object?> toJson() => <String, Object?>{
        'feed': feedUrl,
        'title': title,
        'author': author,
        'art': art,
      };

  static PodcastShow? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String feed = _str(raw['feed']);
    if (!_isHttp(feed)) return null;
    final String title = _oneLine(_str(raw['title']));
    return PodcastShow(
      feedUrl: feed,
      title: title.isEmpty ? feed : title,
      author: _str(raw['author']),
      art: _str(raw['art']),
    );
  }
}

class PodcastEpisode {
  const PodcastEpisode({
    required this.title,
    required this.url,
    this.date = '',
    this.durationSec = 0,
  });

  final String title;

  /// 單集的音檔網址（直接串流，不下載）。
  final String url;
  final String date;
  final int durationSec;
}

class PodcastFeed {
  const PodcastFeed({
    required this.title,
    required this.author,
    required this.art,
    required this.episodes,
  });

  final String title;
  final String author;
  final String art;
  final List<PodcastEpisode> episodes;
}

// ---------------------------------------------------------------
// 讀懂網路上拿到的資料（全部都只做文字處理，壞掉的資料就略過，不會丟例外）
// ---------------------------------------------------------------

/// radio-browser 的電台清單（JSON）。
List<RadioStation> parseStations(String body) {
  final List<RadioStation> out = <RadioStation>[];
  try {
    final dynamic data = jsonDecode(body);
    if (data is! List) return out;
    final Set<String> seen = <String>{};
    for (final dynamic item in data) {
      if (item is! Map) continue;
      final String name = _oneLine(_str(item['name']));
      String url = _str(item['url_resolved']);
      if (url.isEmpty) url = _str(item['url']);
      if (name.isEmpty || !_isHttp(url)) continue;
      if (item['lastcheckok'] == 0) continue;
      if (!seen.add(url)) continue;
      final String uuid = _str(item['stationuuid']);
      out.add(
        RadioStation(
          id: uuid.isEmpty ? url : uuid,
          name: name,
          url: url,
          favicon: _str(item['favicon']),
          country: _str(item['country']),
          tags: _str(item['tags']),
          codec: _str(item['codec']),
          bitrate: _int(item['bitrate']),
        ),
      );
    }
  } catch (_) {
    // 讀不懂就當作沒有。
  }
  return out;
}

/// Apple 的 Podcast 搜尋結果（JSON）。
List<PodcastShow> parsePodcastSearch(String body) {
  final List<PodcastShow> out = <PodcastShow>[];
  try {
    final dynamic data = jsonDecode(body);
    if (data is! Map) return out;
    final dynamic results = data['results'];
    if (results is! List) return out;
    final Set<String> seen = <String>{};
    for (final dynamic item in results) {
      if (item is! Map) continue;
      final String feed = _str(item['feedUrl']);
      String title = _oneLine(_str(item['collectionName']));
      if (title.isEmpty) title = _oneLine(_str(item['trackName']));
      if (!_isHttp(feed) || title.isEmpty) continue;
      if (!seen.add(feed)) continue;
      out.add(
        PodcastShow(
          feedUrl: feed,
          title: title,
          author: _str(item['artistName']),
          art: _str(item['artworkUrl100']),
        ),
      );
    }
  } catch (_) {
    // 讀不懂就當作沒有。
  }
  return out;
}

final RegExp _cdataRe = RegExp(r'<!\[CDATA\[(.*?)\]\]>', dotAll: true);
final RegExp _numEntityRe = RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);');
final RegExp _itemRe = RegExp(r'<item[\s>].*?</item>', dotAll: true, caseSensitive: false);
final RegExp _itemStartRe = RegExp(r'<item[\s>]', caseSensitive: false);
final RegExp _enclosureRe = RegExp(r'<enclosure\b[^>]*>', caseSensitive: false);
final RegExp _itunesImageRe = RegExp(r'<itunes:image\b[^>]*>', caseSensitive: false);
final RegExp _imageUrlRe = RegExp(r'<image>.*?<url>(.*?)</url>', dotAll: true, caseSensitive: false);
final RegExp _dateRe = RegExp(r'(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})');

/// XML 裡的文字：拿掉 CDATA 外框、換回 &amp; 之類的符號、合併空白。
String xmlText(String raw) {
  String t = raw;
  final RegExpMatch? c = _cdataRe.firstMatch(t);
  if (c != null) t = c.group(1) ?? '';
  t = t.replaceAllMapped(_numEntityRe, (Match m) {
    final String g = m.group(1) ?? '';
    final int? n = g.startsWith('x') ? int.tryParse(g.substring(1), radix: 16) : int.tryParse(g);
    if (n == null || n <= 0 || n > 0x10FFFF) return m.group(0) ?? '';
    return String.fromCharCode(n);
  });
  t = t
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
  return _oneLine(t);
}

/// <name ...>內容</name> 的內容（找不到就是空字串）。
String xmlTag(String src, String name) {
  final RegExpMatch? m =
      RegExp('<$name(?:\\s[^>]*)?>(.*?)</$name>', dotAll: true, caseSensitive: false).firstMatch(src);
  if (m == null) return '';
  return xmlText(m.group(1) ?? '');
}

/// 一個標籤裡某個屬性的值，例如 <enclosure url="..."> 的 url。
String xmlAttr(String tag, String name) {
  final RegExpMatch? m =
      RegExp(r'\b' + name + r'''\s*=\s*(?:"([^"]*)"|'([^']*)')''', caseSensitive: false).firstMatch(tag);
  if (m == null) return '';
  return xmlText(m.group(1) ?? m.group(2) ?? '');
}

/// 「3600」「59:30」「01:02:03」都換成秒；看不懂就是 0。
int parseDurationSec(String raw) {
  final String t = raw.trim();
  if (t.isEmpty) return 0;
  final List<String> parts = t.split(':');
  if (parts.length > 3) return 0;
  double total = 0;
  for (final String p in parts) {
    final double? v = double.tryParse(p.trim());
    if (v == null || v < 0) return 0;
    total = total * 60 + v;
  }
  return total.round();
}

String _shortDate(String raw) {
  final RegExpMatch? m = _dateRe.firstMatch(raw);
  if (m == null) return '';
  return '${m.group(1)} ${m.group(2)} ${m.group(3)}';
}

/// Podcast 的 RSS：節目名稱、作者、封面，和每一集（標題、音檔網址、日期、長度）。只留音訊，不要影片。
PodcastFeed parseFeed(String xml) {
  final RegExpMatch? first = _itemStartRe.firstMatch(xml);
  final String head = first == null ? xml : xml.substring(0, first.start);
  final String title = xmlTag(head, 'title');
  String author = xmlTag(head, 'itunes:author');
  if (author.isEmpty) author = xmlTag(head, 'author');
  String art = '';
  final RegExpMatch? im = _itunesImageRe.firstMatch(head);
  if (im != null) art = xmlAttr(im.group(0) ?? '', 'href');
  if (art.isEmpty) {
    final RegExpMatch? um = _imageUrlRe.firstMatch(head);
    if (um != null) art = xmlText(um.group(1) ?? '');
  }
  final List<PodcastEpisode> eps = <PodcastEpisode>[];
  for (final RegExpMatch m in _itemRe.allMatches(xml)) {
    final String item = m.group(0) ?? '';
    final RegExpMatch? en = _enclosureRe.firstMatch(item);
    if (en == null) continue;
    final String tag = en.group(0) ?? '';
    final String url = xmlAttr(tag, 'url');
    final String type = xmlAttr(tag, 'type').toLowerCase();
    if (!_isHttp(url) || type.startsWith('video/')) continue;
    final String t = xmlTag(item, 'title');
    eps.add(
      PodcastEpisode(
        title: t.isEmpty ? url : t,
        url: url,
        date: _shortDate(xmlTag(item, 'pubDate')),
        durationSec: parseDurationSec(xmlTag(item, 'itunes:duration')),
      ),
    );
    if (eps.length >= 300) break;
  }
  return PodcastFeed(title: title, author: author, art: art, episodes: eps);
}

// ---------------------------------------------------------------
// 上網
// ---------------------------------------------------------------

class OnlineApi {
  OnlineApi._();

  /// radio-browser 的伺服器（官方建議先問清單；這裡直接用三個固定的，一個連不上就換下一個）。
  static const List<String> _radioHosts = <String>[
    'de1.api.radio-browser.info',
    'de2.api.radio-browser.info',
    'nl1.api.radio-browser.info',
  ];

  static Future<String> _readBody(HttpClientResponse res, int maxChars) async {
    final StringBuffer sb = StringBuffer();
    int n = 0;
    await for (final String chunk in res.transform(const Utf8Decoder(allowMalformed: true))) {
      sb.write(chunk);
      n += chunk.length;
      if (n >= maxChars) break;
    }
    return sb.toString();
  }

  /// 讀一個網址的文字。失敗（沒網路、逾時、不是 200）就回傳 null。太長的只讀前面一段。
  static Future<String?> _get(Uri uri, {int maxChars = 1500000}) async {
    final HttpClient client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    client.userAgent = 'Soundlight/$kAppVersion (Android music player)';
    try {
      final HttpClientRequest req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      req.headers.set(HttpHeaders.acceptHeader, '*/*');
      final HttpClientResponse res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      return await _readBody(res, maxChars).timeout(const Duration(seconds: 30));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<RadioStation>?> _radio(Map<String, String> params) async {
    for (final String host in _radioHosts) {
      final String? body = await _get(Uri.https(host, '/json/stations/search', params));
      if (body != null) return parseStations(body);
    }
    return null;
  }

  static Map<String, String> _radioBase() => <String, String>{
        'limit': '40',
        'hidebroken': 'true',
        'order': 'clickcount',
        'reverse': 'true',
      };

  /// 最多人聽的電台（有國家代碼就先看那個國家）。null = 連不上；空清單 = 沒有。
  static Future<List<RadioStation>?> popularStations({String countryCode = ''}) {
    final Map<String, String> p = _radioBase();
    if (countryCode.length == 2) p['countrycode'] = countryCode.toUpperCase();
    return _radio(p);
  }

  /// 用名字或風格（例如 jazz）找電台。null = 連不上；空清單 = 沒有。
  static Future<List<RadioStation>?> searchStations(String q) async {
    final String t = q.trim();
    if (t.isEmpty) return <RadioStation>[];
    final Map<String, String> byName = _radioBase();
    byName['name'] = t;
    final Map<String, String> byTag = _radioBase();
    byTag['tag'] = t;
    final List<List<RadioStation>?> r = await Future.wait(<Future<List<RadioStation>?>>[
      _radio(byName),
      _radio(byTag),
    ]);
    if (r[0] == null && r[1] == null) return null;
    final List<RadioStation> out = <RadioStation>[];
    final Set<String> seen = <String>{};
    for (final List<RadioStation>? list in r) {
      if (list == null) continue;
      for (final RadioStation s in list) {
        if (seen.add(s.url)) out.add(s);
      }
    }
    return out;
  }

  /// 分類瀏覽：[tags] 是同一類的幾個標籤（各查一次再合併，同一個網址只留一個），[language] 是語言（英文小寫，如 spanish）。
  /// 兩個都沒給就回空清單。null = 連不上；空清單 = 沒有。
  static Future<List<RadioStation>?> browseStations({List<String> tags = const <String>[], String language = ''}) async {
    final String lang = language.trim().toLowerCase();
    final List<Map<String, String>> reqs = <Map<String, String>>[];
    if (tags.isEmpty) {
      if (lang.isEmpty) return <RadioStation>[];
      final Map<String, String> p = _radioBase();
      p['language'] = lang;
      reqs.add(p);
    } else {
      for (final String t in tags) {
        final Map<String, String> p = _radioBase();
        p['tag'] = t;
        p['limit'] = '30';
        if (lang.isNotEmpty) p['language'] = lang;
        reqs.add(p);
      }
    }
    final List<List<RadioStation>?> r = await Future.wait(reqs.map(_radio));
    if (r.every((List<RadioStation>? l) => l == null)) return null;
    final List<RadioStation> out = <RadioStation>[];
    final Set<String> seen = <String>{};
    for (final List<RadioStation>? list in r) {
      if (list == null) continue;
      for (final RadioStation s in list) {
        if (seen.add(s.url)) out.add(s);
      }
    }
    return out;
  }

  /// 告訴 radio-browser「有人聽了這個電台」（它們靠這個排名；失敗了沒關係）。
  static Future<void> countClick(String stationId) async {
    if (stationId.isEmpty || _isHttp(stationId)) return;
    await _get(Uri.https(_radioHosts.first, '/json/url/${Uri.encodeComponent(stationId)}'), maxChars: 2000);
  }

  /// 找 Podcast。null = 連不上；空清單 = 沒有。
  /// Apple 的目錄一次只查一個國家（沒指定就是美國），所以先查手機所在國家，再補查美國，兩邊的結果合在一起，
  /// 同一個節目只留一個（國家的排前面）。其中一邊連不上也沒關係，只要有一邊有結果就用。
  static Future<List<PodcastShow>?> searchPodcasts(String q, {String countryCode = ''}) async {
    final String t = q.trim();
    if (t.isEmpty) return <PodcastShow>[];
    final String cc = countryCode.trim().toUpperCase();
    final List<String> stores = <String>[];
    if (cc.length == 2 && cc != 'US') stores.add(cc);
    stores.add('US');
    final List<Future<String?>> calls = <Future<String?>>[];
    for (final String store in stores) {
      calls.add(_get(
        Uri.https('itunes.apple.com', '/search', <String, String>{
          'media': 'podcast',
          'entity': 'podcast',
          'term': t,
          'limit': '30',
          'country': store,
        }),
      ));
    }
    final List<String?> bodies = await Future.wait(calls);
    final List<PodcastShow> out = <PodcastShow>[];
    final Set<String> seen = <String>{};
    bool any = false;
    for (final String? body in bodies) {
      if (body == null) continue;
      any = true;
      for (final PodcastShow item in parsePodcastSearch(body)) {
        if (seen.add(item.feedUrl)) out.add(item);
      }
    }
    return any ? out : null;
  }

  /// 讀一個 Podcast 的 RSS。讀不到、或裡面沒有節目，就是 null。
  static Future<PodcastFeed?> loadFeed(String feedUrl) async {
    final Uri? uri = Uri.tryParse(feedUrl.trim());
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) return null;
    final String? xml = await _get(uri, maxChars: 2500000);
    if (xml == null) return null;
    final PodcastFeed f = parseFeed(xml);
    if (f.episodes.isEmpty && f.title.isEmpty) return null;
    return f;
  }
}

// ---------------------------------------------------------------
// 我的電台、追蹤的節目
// ---------------------------------------------------------------

class OnlineController extends ChangeNotifier {
  final List<RadioStation> stations = <RadioStation>[];
  final List<PodcastShow> shows = <PodcastShow>[];
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? s1 = p.getString('online_stations');
      if (s1 != null && s1.isNotEmpty) {
        final Object? d = jsonDecode(s1);
        if (d is List) {
          for (final Object? e in d) {
            final RadioStation? st = RadioStation.fromJson(e);
            if (st != null) stations.add(st);
          }
        }
      }
      final String? s2 = p.getString('online_shows');
      if (s2 != null && s2.isNotEmpty) {
        final Object? d = jsonDecode(s2);
        if (d is List) {
          for (final Object? e in d) {
            final PodcastShow? sh = PodcastShow.fromJson(e);
            if (sh != null) shows.add(sh);
          }
        }
      }
    } catch (_) {
      // 讀不到就當作還沒存過。
    }
    notifyListeners();
  }

  bool hasStation(String id) => stations.any((RadioStation s) => s.id == id);

  bool hasShow(String feedUrl) => shows.any((PodcastShow s) => s.feedUrl == feedUrl);

  Future<void> toggleStation(RadioStation s) async {
    if (hasStation(s.id)) {
      stations.removeWhere((RadioStation e) => e.id == s.id);
    } else {
      stations.insert(0, s);
    }
    notifyListeners();
    await _save();
  }

  Future<void> toggleShow(PodcastShow s) async {
    if (hasShow(s.feedUrl)) {
      shows.removeWhere((PodcastShow e) => e.feedUrl == s.feedUrl);
    } else {
      shows.insert(0, s);
    }
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'online_stations',
        jsonEncode(stations.map((RadioStation s) => s.toJson()).toList()),
      );
      await p.setString(
        'online_shows',
        jsonEncode(shows.map((PodcastShow s) => s.toJson()).toList()),
      );
    } catch (_) {
      // 存不到就算了。
    }
  }
}

final OnlineController online = OnlineController();

// ---------------------------------------------------------------
// 變成「歌」：這樣就能用手機裡一般的播放器、佇列、迷你播放器和通知來播
// ---------------------------------------------------------------

/// 同一個網址永遠得到同一個（負的）編號。
int onlineSongId(String key) {
  int h = 0x811c9dc5;
  for (final int c in key.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0x7fffffff;
  }
  return -(1000 + h % 1000000000);
}

SongModel _synthetic({
  required int id,
  required String title,
  required String artist,
  required String album,
  required String uri,
  required int lengthMs,
  bool podcast = false,
}) {
  return SongModel(<dynamic, dynamic>{
    '_id': id,
    '_data': '',
    '_uri': uri,
    '_display_name': title,
    '_display_name_wo_ext': title,
    '_size': 0,
    'album': album,
    'album_id': 0,
    'artist': artist,
    'artist_id': 0,
    'genre': '',
    'genre_id': 0,
    'bookmark': 0,
    'composer': '',
    'date_added': 0,
    'date_modified': 0,
    'duration': lengthMs,
    'title': title,
    'track': 0,
    'file_extension': 'stream',
    'is_alarm': false,
    'is_audiobook': false,
    'is_music': true,
    'is_notification': false,
    'is_podcast': podcast,
    'is_ringtone': false,
  });
}

SongModel songOfStation(RadioStation s) => _synthetic(
      id: onlineSongId('radio:${s.id}'),
      title: s.name,
      artist: s.country.isEmpty ? 'Radio' : 'Radio · ${s.country}',
      album: 'Radio',
      uri: s.url,
      lengthMs: 0,
    );

/// 從歷史記錄重建一首網路節目（點歷史記錄要再播它）。
SongModel songOfHistory({required int id, required String title, required String artist, required String uri, required bool podcast}) =>
    _synthetic(id: id, title: title, artist: artist, album: podcast ? artist : 'Radio', uri: uri, lengthMs: 0, podcast: podcast);

SongModel songOfEpisode(PodcastShow show, PodcastEpisode e) => _synthetic(
      id: onlineSongId('pod:${e.url}'),
      title: e.title,
      artist: show.title,
      album: show.title,
      uri: e.url,
      lengthMs: e.durationSec * 1000,
      podcast: true,
    );
