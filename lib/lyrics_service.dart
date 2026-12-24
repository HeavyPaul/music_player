// 這個檔案管「歌詞」：上網找歌詞（LRCLIB 社群資料庫）、存在手機裡、
// 還有現在這首歌的歌詞狀態（LyricsController）。
// 純文字的解析和比對在 lyrics_logic.dart。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'controller.dart';
import 'lyrics_logic.dart';
import 'settings.dart';

/// 搜尋到的一筆歌詞。
class LyricHit {
  const LyricHit({
    required this.id,
    required this.track,
    required this.artist,
    required this.album,
    required this.durationSec,
    required this.synced,
    required this.plain,
    this.score = 0.0,
    this.instrumental = false,
  });

  final int id;
  final String track;
  final String artist;
  final String album;
  final int durationSec;

  /// 有時間標記的歌詞（LRC），沒有就是空字串。
  final String synced;

  /// 純文字歌詞，沒有就是空字串。
  final String plain;
  final double score;
  final bool instrumental;

  bool get hasSynced => synced.trim().isNotEmpty;

  bool get hasText => hasSynced || plain.trim().isNotEmpty;

  /// 優先用有時間標記的。
  String get best => hasSynced ? synced : plain;

  LyricHit withScore(double s) {
    return LyricHit(
      id: id,
      track: track,
      artist: artist,
      album: album,
      durationSec: durationSec,
      synced: synced,
      plain: plain,
      score: s,
      instrumental: instrumental,
    );
  }
}

/// 自動找歌詞的結果。
class LyricsLookup {
  const LyricsLookup(this.hit, this.failed);

  final LyricHit? hit;

  /// true＝連不上網路或伺服器忙碌（這種情況不要記成「這首沒有歌詞」）。
  final bool failed;
}

class _Http {
  const _Http(this.status, this.body);

  /// -1 代表根本連不上。
  final int status;
  final String body;
}

/// 跟 LRCLIB（lrclib.net）要歌詞。免費、不用註冊，內容是網友分享的。
class LyricsApi {
  LyricsApi._();

  static const String _host = 'lrclib.net';
  static const String _userAgent = 'Soundlight/1.2.0 (Android music player)';

  static Future<_Http> _get(Uri uri) async {
    final HttpClient client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    client.userAgent = _userAgent;
    try {
      final HttpClientRequest req =
          await client.getUrl(uri).timeout(const Duration(seconds: 10));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final HttpClientResponse res =
          await req.close().timeout(const Duration(seconds: 12));
      final String body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      return _Http(res.statusCode, body);
    } catch (_) {
      return const _Http(-1, '');
    } finally {
      client.close(force: true);
    }
  }

  /// 搜尋。q 是自由文字；或是給歌名（和演出者）會比較準。
  /// 回傳 null 代表連不上網路或伺服器忙碌；空清單代表真的沒有。
  static Future<List<LyricHit>?> search({
    String? q,
    String? track,
    String? artist,
  }) async {
    final Map<String, String> params = <String, String>{};
    final String qq = (q ?? '').trim();
    final String tt = (track ?? '').trim();
    final String aa = (artist ?? '').trim();
    if (tt.isNotEmpty) {
      params['track_name'] = tt;
      if (aa.isNotEmpty) params['artist_name'] = aa;
    } else if (qq.isNotEmpty) {
      params['q'] = qq;
    } else {
      return <LyricHit>[];
    }
    final _Http r = await _get(Uri.https(_host, '/api/search', params));
    if (r.status == 404) return <LyricHit>[];
    if (r.status != 200) return null;
    return _parseHits(r.body);
  }

  static List<LyricHit> _parseHits(String body) {
    final List<LyricHit> out = <LyricHit>[];
    try {
      final dynamic data = jsonDecode(body);
      if (data is! List) return out;
      for (final dynamic item in data) {
        if (item is! Map) continue;
        final dynamic id = item['id'];
        final dynamic dur = item['duration'];
        out.add(
          LyricHit(
            id: id is num ? id.toInt() : 0,
            track: (item['trackName'] ?? item['name'] ?? '').toString(),
            artist: (item['artistName'] ?? '').toString(),
            album: (item['albumName'] ?? '').toString(),
            durationSec: dur is num ? dur.round() : 0,
            synced: (item['syncedLyrics'] ?? '').toString(),
            plain: (item['plainLyrics'] ?? '').toString(),
            instrumental: item['instrumental'] == true,
          ),
        );
      }
    } catch (_) {
      // 資料格式怪怪的，就當作沒有結果。
    }
    return out;
  }

  /// 依照「跟你要找的有多像」排序（歌名、演出者、長度）。
  static List<LyricHit> rank(
    List<LyricHit> hits, {
    required String wantTrack,
    required String wantArtist,
    required int wantDurSec,
  }) {
    final List<LyricHit> out = <LyricHit>[];
    for (final LyricHit h in hits) {
      if (!h.hasText) continue;
      final HitScore s = scoreHit(
        wantTrack: wantTrack,
        wantArtist: wantArtist,
        wantDurSec: wantDurSec,
        hitTrack: h.track,
        hitArtist: h.artist,
        hitDurSec: h.durationSec,
      );
      final double bonus = h.hasSynced ? 0.03 : 0.0;
      out.add(h.withScore(s.total + bonus));
    }
    // List.sort 不保證順序穩定，所以分數一樣時用原本的順序當第二條件。
    final Map<int, int> order = <int, int>{};
    for (int i = 0; i < out.length; i++) {
      order[out[i].id] = i;
    }
    out.sort((LyricHit a, LyricHit b) {
      final int c = b.score.compareTo(a.score);
      if (c != 0) return c;
      return (order[a.id] ?? 0).compareTo(order[b.id] ?? 0);
    });
    return out;
  }

  /// 自動找：用歌名、演出者、長度，試幾種可能的組合，挑最像的。
  static Future<LyricsLookup> findBest({
    required String title,
    required String artist,
    required int durationSec,
  }) async {
    final List<LyricQuery> queries = buildQueries(title, artist);
    LyricHit? best;
    int tries = 0;
    for (final LyricQuery q in queries) {
      if (tries >= 4) break;
      tries += 1;
      final List<LyricHit>? hits = await search(
        track: q.track,
        artist: q.artist,
        q: q.track,
      );
      if (hits == null) {
        // 連不上網路：如果前面已經找到夠像的就用它，否則回報「連線失敗」。
        final LyricHit? soFar = best;
        if (soFar != null && soFar.score >= 0.62) {
          return LyricsLookup(soFar, false);
        }
        return const LyricsLookup(null, true);
      }
      final List<LyricHit> ranked = rank(
        hits,
        wantTrack: q.track,
        wantArtist: q.artist,
        wantDurSec: durationSec,
      );
      if (ranked.isNotEmpty && (best == null || ranked.first.score > best.score)) {
        best = ranked.first;
      }
      if (best != null && best.score >= 0.88) break;
    }
    if (best != null && best.score >= 0.62) {
      return LyricsLookup(best, false);
    }
    return const LyricsLookup(null, false);
  }
}

/// 存在手機裡的歌詞。
class StoredLyrics {
  const StoredLyrics({required this.text, required this.manual});

  final String text;

  /// true＝使用者自己輸入或選的；false＝自動找到的。
  final bool manual;
}

class LyricsStore {
  LyricsStore._();

  static Future<StoredLyrics?> read(int songId) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? raw = p.getString('ly.$songId');
      if (raw == null || raw.isEmpty) return null;
      final dynamic j = jsonDecode(raw);
      if (j is! Map) return null;
      final String t = (j['t'] ?? '').toString();
      if (t.trim().isEmpty) return null;
      return StoredLyrics(text: t, manual: j['m'] == 1);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(
    int songId,
    String text, {
    required bool manual,
  }) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        'ly.$songId',
        jsonEncode(<String, dynamic>{'t': text, 'm': manual ? 1 : 0}),
      );
      await p.remove('lyn.$songId');
      // 自動找到的歌詞最多留 300 首，太多就從最舊的開始刪。使用者自己輸入的永遠保留。
      final List<String> idx = List<String>.of(
        p.getStringList('ly_idx') ?? <String>[],
      );
      idx.remove('$songId');
      if (!manual) {
        idx.add('$songId');
        while (idx.length > 300) {
          final String old = idx.removeAt(0);
          await p.remove('ly.$old');
        }
      }
      await p.setStringList('ly_idx', idx);
    } catch (_) {
      // 存不到就算了。
    }
  }

  static Future<void> remove(int songId) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.remove('ly.$songId');
      final List<String> idx = List<String>.of(
        p.getStringList('ly_idx') ?? <String>[],
      );
      if (idx.remove('$songId')) {
        await p.setStringList('ly_idx', idx);
      }
    } catch (_) {
      // 忽略。
    }
  }

  /// 使用者自己輸入的歌詞（備份用）。自動找到的歌詞不用備份，到時候可以再找。
  static Future<Map<int, String>> allManual() async {
    final Map<int, String> out = <int, String>{};
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      for (final String key in p.getKeys()) {
        if (!key.startsWith('ly.')) continue;
        final int? id = int.tryParse(key.substring(3));
        final String? raw = p.getString(key);
        if (id == null || raw == null || raw.isEmpty) continue;
        final dynamic j = jsonDecode(raw);
        if (j is Map && j['m'] == 1) {
          final String t = (j['t'] ?? '').toString();
          if (t.trim().isNotEmpty) out[id] = t;
        }
      }
    } catch (_) {
      // 讀不到就當作沒有。
    }
    return out;
  }

  /// 最近 7 天找過、而且沒找到的，就先不要再找了。
  static Future<bool> recentlyMissed(int songId) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final int? t = p.getInt('lyn.$songId');
      if (t == null) return false;
      final int age = DateTime.now().millisecondsSinceEpoch - t;
      return age >= 0 && age < 7 * 24 * 3600 * 1000;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markMissed(int songId) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setInt('lyn.$songId', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // 忽略。
    }
  }
}

/// 整個 App 共用一個，負責「現在這首歌」的歌詞。
final LyricsController lyricsCtl = LyricsController();

class LyricsController extends ChangeNotifier {
  /// 目前載入的是哪一首歌的歌詞（-1＝沒有）。
  int songId = -1;
  String? text;
  bool manual = false;
  ParsedLyrics? parsed;
  bool loading = false;

  /// 上一次自動找歌詞時，連不上網路。
  bool failed = false;

  int _gen = 0;
  bool _attached = false;
  bool _lastAuto = true;

  bool get hasLyrics {
    final ParsedLyrics? p = parsed;
    return p != null && !p.isEmpty;
  }

  /// 開始跟著「現在播放的歌」走。只需要呼叫一次。
  void attach() {
    if (_attached) return;
    _attached = true;
    _lastAuto = settings.lyricsAuto;
    app.addListener(_onApp);
    settings.addListener(_onSettings);
    _onApp();
  }

  void _onApp() {
    final SongModel? s = app.current;
    final int id = s == null ? -1 : s.id;
    if (id == songId) return;
    unawaited(_load(s));
  }

  void _onSettings() {
    final bool now = settings.lyricsAuto;
    final bool turnedOn = now && !_lastAuto;
    _lastAuto = now;
    if (turnedOn && !hasLyrics && !loading && songId >= 0) {
      unawaited(retry());
    }
  }

  Future<void> _load(SongModel? s) async {
    _gen += 1;
    final int gen = _gen;
    songId = s == null ? -1 : s.id;
    text = null;
    parsed = null;
    manual = false;
    loading = false;
    failed = false;
    notifyListeners();
    if (s == null) return;
    if (s.id <= -1000) return; // 電台、Podcast：不去找歌詞
    final StoredLyrics? st = await LyricsStore.read(s.id);
    if (gen != _gen) return;
    if (st != null) {
      _apply(st.text, st.manual);
      notifyListeners();
      return;
    }
    await _autoFetch(s, gen, false);
  }

  void _apply(String raw, bool isManual) {
    final ParsedLyrics p = parseLyrics(raw);
    if (p.isEmpty) {
      text = null;
      parsed = null;
      manual = false;
      return;
    }
    text = raw;
    parsed = p;
    manual = isManual;
  }

  Future<void> _autoFetch(SongModel s, int gen, bool force) async {
    if (!kOnlineLyrics) return;
    // 使用者自己按「再試一次」時（force），就算關掉了自動找歌詞也照樣去找。
    if (!force && !settings.lyricsAuto) return;
    if (!force && await LyricsStore.recentlyMissed(s.id)) return;
    if (gen != _gen) return;
    loading = true;
    failed = false;
    notifyListeners();
    final String? a = s.artist;
    final String artist = (a == null || a == '<unknown>') ? '' : a;
    final LyricsLookup r = await LyricsApi.findBest(
      title: s.title,
      artist: artist,
      durationSec: (durationMs(s) / 1000).round(),
    );
    if (gen != _gen) return;
    loading = false;
    final LyricHit? hit = r.hit;
    if (hit != null) {
      await LyricsStore.write(s.id, hit.best, manual: false);
      if (gen != _gen) return;
      _apply(hit.best, false);
    } else if (r.failed) {
      failed = true;
    } else {
      await LyricsStore.markMissed(s.id);
    }
    if (gen != _gen) return;
    notifyListeners();
  }

  /// 再找一次（忽略「最近找過沒有」的紀錄）。
  Future<void> retry() async {
    final SongModel? s = app.current;
    if (s == null) return;
    _gen += 1;
    final int gen = _gen;
    songId = s.id;
    await _autoFetch(s, gen, true);
  }

  /// 使用者自己輸入、貼上，或在搜尋結果裡選了一筆。
  /// forSongId：這份歌詞是為哪一首歌寫的（輸入的過程中歌可能已經換了，所以要指定）。
  Future<void> setManual(String raw, {int? forSongId}) async {
    final int id = forSongId ?? songId;
    if (id < 0) return;
    if (raw.trim().isEmpty) {
      await clear(forSongId: id);
      return;
    }
    if (id == songId) {
      // 還在跑的自動找歌詞作廢，免得它回來把使用者自己輸入的蓋掉。
      _gen += 1;
      loading = false;
    }
    await LyricsStore.write(id, raw, manual: true);
    if (songId != id) return;
    failed = false;
    _apply(raw, true);
    notifyListeners();
  }

  /// 移除這首歌的歌詞（之後也不會再自動找）。
  Future<void> clear({int? forSongId}) async {
    final int id = forSongId ?? songId;
    if (id < 0) return;
    if (id == songId) {
      _gen += 1;
      loading = false;
    }
    await LyricsStore.remove(id);
    await LyricsStore.markMissed(id);
    if (songId != id) return;
    text = null;
    parsed = null;
    manual = false;
    failed = false;
    notifyListeners();
  }
}
