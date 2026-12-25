// 用歌名猜歌手：把歌名送到 Apple 的公開音樂搜尋（不用帳號），找到「歌名一樣、長度也差不多」的歌才採用。
// 猜不到、或有好幾個不同歌手又對不上長度時，寧可不猜。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'controller.dart';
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
  static Future<String?> guess(String title, int? durationMs) async {
    final String key = _norm(title);
    if (key.length < 2) return null;
    final Uri uri = Uri.https('itunes.apple.com', '/search', <String, String>{
      'term': _stripBrackets(title),
      'media': 'music',
      'entity': 'song',
      'limit': '15',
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
      final List<Map<String, dynamic>> same = <Map<String, dynamic>>[];
      for (final Object? e in r) {
        if (e is Map<String, dynamic> &&
            e['trackName'] is String &&
            e['artistName'] is String &&
            _norm(e['trackName'] as String) == key) {
          same.add(e);
        }
      }
      if (same.isEmpty) return null;
      if (durationMs != null && durationMs > 0) {
        // 長度相近的結果裡，如果有不同的歌手（例如很常見的歌名），寧可不猜，也不要猜錯。
        final Set<String> near = <String>{};
        String? first;
        for (final Map<String, dynamic> e in same) {
          final Object? t = e['trackTimeMillis'];
          if (t is num && (t.toInt() - durationMs).abs() <= 8000) {
            final String a = e['artistName'] as String;
            near.add(a.toLowerCase());
            first ??= a;
          }
        }
        return near.length == 1 ? first : null;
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

/// 設定裡的「找出沒有歌手的歌」：一次最多 30 首，慢慢查（Apple 一分鐘大約只讓查 20 次），查完給你看再決定。
class GuessAllSheet extends StatefulWidget {
  const GuessAllSheet({super.key});

  @override
  State<GuessAllSheet> createState() => _GuessAllSheetState();
}

class _GuessAllSheetState extends State<GuessAllSheet> {
  static const int _max = 30;
  // 這次執行 App 已經查過的歌（沒查到的也算）。下一次按的時候跳過，才會輪到後面的歌。
  static final Set<int> _tried = <int>{};
  late final List<SongModel> _todo = app
      .songsMissingArtist()
      .where((SongModel s) => !_tried.contains(s.id))
      .take(_max)
      .toList();
  final List<SplitItem> _found = <SplitItem>[];
  int _done = 0;
  bool _running = false;
  bool _finished = false;
  bool _netFail = false;
  bool _stop = false;

  @override
  void initState() {
    super.initState();
    if (_todo.isNotEmpty) {
      _running = true;
      unawaited(_run());
    }
  }

  @override
  void dispose() {
    _stop = true;
    super.dispose();
  }

  Future<void> _run() async {
    for (final SongModel s in _todo) {
      if (_stop) return;
      try {
        final String? a = await ArtistGuesser.guess(s.title, s.duration);
        _tried.add(s.id);
        if (a != null) _found.add(SplitItem(s, a, s.title));
      } on GuessNetworkError {
        _netFail = true;
        break;
      }
      _done++;
      if (!mounted) return;
      setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 3200));
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _finished = true;
    });
  }

  Future<void> _apply() async {
    final NavigatorState nav = Navigator.of(context);
    await app.applySplit(_found);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    const TextStyle mid = TextStyle(color: AppColors.textMid, fontSize: 13.5, height: 1.4);
    final List<Widget> body = <Widget>[
      Text(
        context.tr('guess_all'),
        style: const TextStyle(color: AppColors.textHi, fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
    ];
    if (_todo.isEmpty) {
      body.add(Text(context.tr('guess_none_all'), style: mid));
    } else {
      body.add(Text(context.tr('guess_privacy'), style: mid));
      body.add(const SizedBox(height: 14));
      if (_running) {
        body.add(LinearProgressIndicator(value: _todo.isEmpty ? 0 : _done / _todo.length));
        body.add(const SizedBox(height: 8));
        body.add(Text(
          context.tr('guess_running', <String, String>{'i': '$_done', 'n': '${_todo.length}', 'f': '${_found.length}'}),
          style: mid,
        ));
      }
      if (_finished) {
        if (_netFail) {
          body.add(Text(context.tr('guess_offline'), style: const TextStyle(color: AppColors.pink, fontSize: 13.5)));
          body.add(const SizedBox(height: 8));
        }
        if (_found.isEmpty) {
          body.add(Text(context.tr('guess_found_none'), style: mid));
        } else {
          body.add(Text(
            context.tr('guess_found', <String, String>{'n': '${_found.length}'}),
            style: const TextStyle(color: AppColors.textHi, fontSize: 14.5, fontWeight: FontWeight.w700),
          ));
          body.add(const SizedBox(height: 6));
          for (final SplitItem e in _found.take(8)) {
            body.add(Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('${e.title}  →  ${e.artist}', maxLines: 1, overflow: TextOverflow.ellipsis, style: mid),
            ));
          }
          if (_found.length > 8) {
            body.add(Text('…', style: mid));
          }
        }
      }
    }
    body.add(const SizedBox(height: 14));
    body.add(Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr(_running ? 'cancel' : 'close')),
        ),
        if (_finished && _found.isNotEmpty) ...<Widget>[
          const SizedBox(width: 8),
          FilledButton(onPressed: () => unawaited(_apply()), child: Text(context.tr('guess_apply'))),
        ],
      ],
    ));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: body),
      ),
    );
  }
}
