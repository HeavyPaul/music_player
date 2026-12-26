// 把歌詞做成一張漂亮的圖片，分享出去（VIP 功能）。

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'lyrics_logic.dart';
import 'lyrics_service.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'bg_job.dart' show noteFail;

/// 圖片上最多放幾行（太多的話圖片會長到手機放不下）。
const int kCardMaxLines = 80;

/// 依行數決定字體大小：行數越多，字越小，整張圖才裝得下。
double cardFontSize(int lines) {
  if (lines <= 4) return 24;
  if (lines <= 8) return 20;
  if (lines <= 16) return 17;
  if (lines <= 32) return 15;
  return 13;
}

/// 圖片的背景漸層（上到下）。
const List<List<Color>> kCardThemes = <List<Color>>[
  <Color>[Color(0xFF1B1B3A), Color(0xFF7B2D6B), Color(0xFFE8604C)],
  <Color>[Color(0xFF0F3D6E), Color(0xFF2E7CC7), Color(0xFF8EC9F0)],
  <Color>[Color(0xFF0B3B2E), Color(0xFF1F7A55), Color(0xFF8BC96B)],
  <Color>[Color(0xFF0B0B1A), Color(0xFF2B2160), Color(0xFF8B5CF6)],
];

/// 從歌詞頁打開。不是 VIP 會先跳出升級提醒。
Future<void> openLyricCard(BuildContext context, SongModel song) async {
  if (!requireVip(context, Feature.lyricImage)) return;
  final ParsedLyrics? p = lyricsCtl.parsed;
  if (p == null) return;
  final List<String> lines = <String>[
    for (final LrcLine l in p.lines)
      if (l.text.trim().isNotEmpty) l.text.trim(),
  ];
  if (lines.isEmpty) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext c) => LyricCardPage(song: song, lines: lines),
    ),
  );
}

class LyricCardPage extends StatefulWidget {
  const LyricCardPage({super.key, required this.song, required this.lines});

  final SongModel song;
  final List<String> lines;

  @override
  State<LyricCardPage> createState() => _LyricCardPageState();
}

class _LyricCardPageState extends State<LyricCardPage> {
  final GlobalKey _key = GlobalKey();
  late final Set<int> _picked;
  int _theme = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final int n = widget.lines.length < kCardMaxLines ? widget.lines.length : kCardMaxLines;
    _picked = <int>{for (int i = 0; i < n; i++) i};
  }

  List<String> get _chosen {
    final List<int> idx = _picked.toList()..sort();
    return <String>[for (final int i in idx) widget.lines[i]];
  }

  Future<void> _share() async {
    if (_picked.isEmpty) {
      noteFail(context.tr('lc_none'));
      return;
    }
    setState(() => _busy = true);
    bool ok = false;
    try {
      final RenderObject? ro = _key.currentContext?.findRenderObject();
      if (ro is RenderRepaintBoundary) {
        final ui.Image img = await ro.toImage(pixelRatio: 3);
        final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
        if (data != null) {
          ok = await nativeTools.shareImage(
            data.buffer.asUint8List(),
            widget.song.title,
          );
        }
      }
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) noteFail(context.tr('lc_failed'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(context.tr('lyrics_share')),
        actions: <Widget>[
          TextButton.icon(
            onPressed: _busy ? null : _share,
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(context.tr('lc_share')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: <Widget>[
          FittedBox(
            fit: BoxFit.fitWidth,
            child: RepaintBoundary(
              key: _key,
              child: _Card(
                title: widget.song.title,
                artist: artistOf(widget.song),
                lines: _chosen,
                colors: kCardThemes[_theme],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (int i = 0; i < kCardThemes.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _theme = i),
                  child: Container(
                    width: 44,
                    height: 44,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: kCardThemes[i],
                      ),
                      border: Border.all(
                        color: _theme == i ? AppColors.textHi : AppColors.line,
                        width: _theme == i ? 3 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('lc_pick'),
            style: const TextStyle(color: AppColors.textMid, fontSize: 13),
          ),
          Row(
            children: <Widget>[
              TextButton(
                onPressed: () => setState(() {
                  _picked
                    ..clear()
                    ..addAll(<int>[
                      for (int i = 0; i < widget.lines.length && i < kCardMaxLines; i++) i,
                    ]);
                }),
                child: Text(context.tr('lc_all')),
              ),
              TextButton(
                onPressed: () => setState(_picked.clear),
                child: Text(context.tr('lc_clear')),
              ),
            ],
          ),
          for (int i = 0; i < widget.lines.length; i++)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _picked.contains(i),
              title: Text(
                widget.lines[i],
                style: const TextStyle(color: AppColors.textHi, fontSize: 14.5),
              ),
              onChanged: (bool? v) => setState(() {
                if (v == true) {
                  if (_picked.length < kCardMaxLines) _picked.add(i);
                } else {
                  _picked.remove(i);
                }
              }),
            ),
        ],
      ),
    );
  }
}

/// 要拍成圖片的那張卡片。寬度固定 360，高度依歌詞行數自動變長；輸出時放大 3 倍。
class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.artist,
    required this.lines,
    required this.colors,
  });

  final String title;
  final String artist;
  final List<String> lines;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 450),
        child: IntrinsicHeight(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 36, 28, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '\u201C',
                  style: TextStyle(
                    color: Color(0x99FFFFFF),
                    fontSize: 56,
                    height: 0.8,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.none,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        lines.join('\n'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: cardFontSize(lines.length),
                          height: 1.5,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xCCFFFFFF),
                          fontSize: 13,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    const Text(
                      'SoundLife',
                      style: TextStyle(
                        color: Color(0x99FFFFFF),
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
