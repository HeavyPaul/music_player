// 用歌名猜歌手：把歌名送到 Apple 的公開音樂搜尋（不用帳號），找到「歌名一樣、長度也差不多」的歌才採用。
// 猜不到、或有好幾個不同歌手又對不上長度時，寧可不猜。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'i18n.dart';
import 'theme.dart';

/// 網路連不上或被擋（太頻繁）。
class GuessNetworkError implements Exception {
  const GuessNetworkError();
}

String _stripBrackets(String s) => s.replaceAll(RegExp(r'[\(\[].*?[\)\]]'), ' ').trim();

String _norm(String s) =>
    _stripBrackets(s).toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

class ArtistGuesser {
  /// 回傳猜到的歌手；沒有把握就回傳 null；網路問題丟 [GuessNetworkError]。
  static Future<String?> guess(String title, int? lengthMs) async {
    // 依歌名的文字挑 Apple 的商店地區，才拿得到原本語言的歌手名（不然中文歌手會變成英文名）。
    final List<String> stores = <String>[];
    if (RegExp(r'[\u3040-\u30ff]').hasMatch(title)) {
      stores.add('JP');
    } else if (RegExp(r'[\uac00-\ud7af]').hasMatch(title)) {
      stores.add('KR');
    } else if (RegExp(r'[\u4e00-\u9fff]').hasMatch(title)) {
      stores.add(AppStrings.currentCode == 'zh_CN' ? 'CN' : 'TW');
      stores.add(AppStrings.currentCode == 'zh_CN' ? 'TW' : 'CN');
    }
    stores.add('US');
    for (final String c in stores) {
      final String? a = await _lookup(title, lengthMs, c);
      if (a != null) return a;
    }
    return null;
  }

  static Future<String?> _lookup(String title, int? lengthMs, String country) async {
    final String key = _norm(title);
    if (key.length < 2) return null;
    final Uri uri = Uri.https('itunes.apple.com', '/search', <String, String>{
      'term': _stripBrackets(title),
      'media': 'music',
      'entity': 'song',
      'limit': '15',
      'country': country,
    });
    final HttpClient client = HttpClient();
    client.userAgent = 'Soundlight/$kAppVersion (Android music player)';
    try {
      final HttpClientRequest req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      final HttpClientResponse res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw const GuessNetworkError();
      }
      final String body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      final Object? j = jsonDecode(body);
      if (j is! Map<String, dynamic>) return null;
      final Object? r = j['results'];
      if (r is! List<dynamic>) return null;
      final int len = lengthMs ?? 0;
      final bool hasLen = len > 0;
      final List<Map<String, dynamic>> same = <Map<String, dynamic>>[];
      for (final Object? e in r) {
        if (e is Map<String, dynamic> && e['trackName'] is String && e['artistName'] is String) {
          final String tn = _norm(e['trackName'] as String);
          // 歌名一樣；或（知道長度時）一個是另一個的開頭，例如「on one」和「on one by tonight」，再靠長度把關。
          final bool loose = hasLen &&
              tn.length >= 4 &&
              key.length >= 4 &&
              (key.startsWith(tn) || tn.startsWith(key));
          if (tn == key || loose) same.add(e);
        }
      }
      if (same.isEmpty) return null;
      if (hasLen) {
        // 長度相近（差 8 秒內）的結果，採用排最前面（最相關）的那個。
        for (final Map<String, dynamic> e in same) {
          final Object? t = e['trackTimeMillis'];
          if (t is num && (t.toInt() - len).abs() <= 8000) return e['artistName'] as String;
        }
        // 沒有長度相近的：只有一位歌手時才採用。
      }
      final Set<String> artists = <String>{
        for (final Map<String, dynamic> e in same) (e['artistName'] as String).toLowerCase(),
      };
      return artists.length == 1 ? same.first['artistName'] as String : null;
    } on GuessNetworkError {
      rethrow;
    } on TimeoutException {
      throw const GuessNetworkError();
    } on SocketException {
      throw const GuessNetworkError();
    } on HandshakeException {
      throw const GuessNetworkError();
    } on HttpException {
      throw const GuessNetworkError();
    } on FormatException {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
