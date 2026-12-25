// 這個檔案管「封面圖」：向系統要封面、記在記憶體裡（捲動清單時才不會一直閃）、
// 沒有封面時畫一個漸層底色。

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'controller.dart';
import 'theme.dart';
import 'wave_art.dart';

class ArtCache {
  ArtCache._();

  static final OnAudioQuery _query = OnAudioQuery();
  static final Map<String, Uint8List?> _done = <String, Uint8List?>{};
  static final Map<String, Future<Uint8List?>> _pending =
      <String, Future<Uint8List?>>{};

  static String keyOf(ArtworkType type, int id, int px) =>
      '${type.index}_${id}_$px';

  static bool has(String key) => _done.containsKey(key);

  static Uint8List? peek(String key) => _done[key];

  static Future<Uint8List?> fetch(ArtworkType type, int id, int px) {
    final String key = keyOf(type, id, px);
    final Future<Uint8List?>? running = _pending[key];
    if (running != null) return running;
    final Future<Uint8List?> job = _load(key, type, id, px);
    _pending[key] = job;
    return job;
  }

  static Future<Uint8List?> _load(
    String key,
    ArtworkType type,
    int id,
    int px,
  ) async {
    Uint8List? bytes;
    try {
      bytes = await _query.queryArtwork(id, type, size: px, quality: 80);
      if (bytes != null && bytes.isEmpty) bytes = null;
    } catch (_) {
      bytes = null;
    }
    if (_done.length > 320) _done.clear();
    _done[key] = bytes;
    _pending.remove(key);
    return bytes;
  }
}

/// 一張封面（正方形或圓形）。沒有封面就顯示漸層＋音符。
class CoverArt extends StatefulWidget {
  const CoverArt({
    super.key,
    required this.id,
    required this.size,
    this.radius = 14,
    this.circle = false,
    this.type = ArtworkType.AUDIO,
  });

  final int id;
  final double size;
  final double radius;
  final bool circle;
  final ArtworkType type;

  @override
  State<CoverArt> createState() => _CoverArtState();
}

class _CoverArtState extends State<CoverArt> {
  Uint8List? _bytes;
  int _token = 0;

  int _pixels() {
    final double need = widget.size * 2.75;
    if (need <= 192) return 192;
    if (need <= 512) return 512;
    return 800;
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(CoverArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.type != widget.type ||
        oldWidget.size != widget.size) {
      _resolve();
    }
  }

  void _resolve() {
    final int px = _pixels();
    final String key = ArtCache.keyOf(widget.type, widget.id, px);
    final int token = ++_token;
    if (ArtCache.has(key)) {
      _bytes = ArtCache.peek(key);
      return;
    }
    _bytes = null;
    ArtCache.fetch(widget.type, widget.id, px).then((Uint8List? bytes) {
      if (!mounted || token != _token) return;
      setState(() {
        _bytes = bytes;
      });
    });
  }

  Widget _placeholder(double size) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        CustomPaint(painter: WavePainter(waveBucket(widget.id))),
        Center(
          child: Icon(
            Icons.music_note_rounded,
            color: const Color(0xB3FFFFFF),
            size: size * 0.38,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final double size = widget.size;
    final BorderRadius br =
        BorderRadius.circular(widget.circle ? size / 2 : widget.radius);
    final Uint8List? bytes = _bytes;
    final String? own = widget.type == ArtworkType.AUDIO ? app.coverPathOf(widget.id) : null;
    Widget content;
    if (own != null) {
      final double dpr = MediaQuery.of(context).devicePixelRatio;
      content = Image.file(
        File(own),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: (size * dpr).round(),
        errorBuilder: (BuildContext c, Object e, StackTrace? st) => _placeholder(size),
      );
    } else if (bytes == null) {
      content = _placeholder(size);
    } else {
      final double dpr = MediaQuery.of(context).devicePixelRatio;
      content = Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: (size * dpr).round(),
        errorBuilder: (BuildContext c, Object e, StackTrace? s) =>
            _placeholder(size),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(borderRadius: br, child: content),
    );
  }
}

/// 播放清單的封面：4 首以上用 2x2 拼貼，1～3 首用第一首，空的就顯示圖示。
class CoverMosaic extends StatelessWidget {
  const CoverMosaic({
    super.key,
    required this.songs,
    required this.size,
    this.radius = 16,
  });

  final List<SongModel> songs;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[Color(0xFF2B2F5E), Color(0xFF171A2E)],
          ),
        ),
        child: Icon(
          Icons.queue_music_rounded,
          color: AppColors.textLow,
          size: size * 0.44,
        ),
      );
    }
    if (songs.length < 4) {
      return CoverArt(id: songs.first.id, size: size, radius: radius);
    }
    final double half = size / 2;
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                CoverArt(id: songs[0].id, size: half, radius: 0),
                CoverArt(id: songs[1].id, size: half, radius: 0),
              ],
            ),
            Row(
              children: <Widget>[
                CoverArt(id: songs[2].id, size: half, radius: 0),
                CoverArt(id: songs[3].id, size: half, radius: 0),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
