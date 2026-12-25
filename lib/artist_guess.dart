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
  /// 回傳找到的歌手（最多 3 位，最可能的排最前面）；找不到就是空的；網路問題丟 [GuessNetworkError]。
  static Future<List<String>> candidates(String title, int? lengthMs) async {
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
      final List<String> a = await _lookup(title, lengthMs, c);
      if (a.isNotEmpty) return a;
    }
    return <String>[];
  }

  static Future<List<String>> _lookup(String title, int? lengthMs, String country) async {
    final String key = _norm(title);
    if (key.length < 2) return <String>[];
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
      if (j is! Map<String, dynamic>) return <String>[];
      final Object? r = j['results'];
      if (r is! List<dynamic>) return <String>[];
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
      if (same.isEmpty) return <String>[];
      // 不同歌手各留一個（保留 Apple 的排序），最多 3 位。
      List<String> distinct(Iterable<Map<String, dynamic>> list) {
        final List<String> out = <String>[];
        final Set<String> seen = <String>{};
        for (final Map<String, dynamic> e in list) {
          final String a = e['artistName'] as String;
          if (seen.add(a.toLowerCase())) out.add(a);
        }
        return out.take(3).toList();
      }

      if (hasLen) {
        // 長度相近（差 8 秒內）的結果優先。
        final List<Map<String, dynamic>> near = <Map<String, dynamic>>[
          for (final Map<String, dynamic> e in same)
            if (e['trackTimeMillis'] is num && ((e['trackTimeMillis'] as num).toInt() - len).abs() <= 8000) e,
        ];
        if (near.isNotEmpty) return distinct(near);
        // 沒有長度相近的：只有一位歌手時才列出來。
        final List<String> all = distinct(same);
        return all.length == 1 ? all : <String>[];
      }
      return distinct(same);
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
      return <String>[];
    } finally {
      client.close(force: true);
    }
  }
}
