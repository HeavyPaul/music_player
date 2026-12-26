// 這個檔案管「歌詞的畫面」：播放頁裡的歌詞區、搜尋歌詞的面板、自己輸入歌詞的頁面。

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artist_guess.dart';
import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'guess_ui.dart';
import 'i18n.dart';
import 'lyric_card.dart';
import 'lyrics_logic.dart';
import 'lyrics_service.dart';
import 'settings.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';
import 'bg_job.dart' show noteFail;

// =====================================================================
// 播放頁裡的歌詞區
// =====================================================================

class LyricsPanel extends StatelessWidget {
  const LyricsPanel({super.key, required this.song});

  final SongModel song;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lyricsCtl,
      builder: (BuildContext context, Widget? child) {
        final bool ready = lyricsCtl.songId == song.id;
        Widget body;
        if (!ready || lyricsCtl.loading) {
          body = _Busy(text: context.tr('lyrics_searching'));
        } else if (lyricsCtl.hasLyrics) {
          body = _LyricsBody(
            key: ValueKey<String>('${song.id}-${lyricsCtl.text.hashCode}'),
            parsed: lyricsCtl.parsed!,
          );
        } else {
          body = _NoLyrics(song: song);
        }
        return Column(
          children: <Widget>[
            Expanded(child: body),
            _ActionsRow(song: song),
          ],
        );
      },
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.pink,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            text,
            style: const TextStyle(color: AppColors.textMid, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _NoLyrics extends StatelessWidget {
  const _NoLyrics({required this.song});

  final SongModel song;

  @override
  Widget build(BuildContext context) {
    String hint;
    if (!kOnlineLyrics) {
      hint = context.tr('lyrics_none_offline_build');
    } else if (!settings.lyricsAuto) {
      hint = context.tr('lyrics_none_auto_off');
    } else if (lyricsCtl.failed) {
      hint = context.tr('lyrics_none_failed');
    } else {
      hint = context.tr('lyrics_none_hint');
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.lyrics_outlined,
              color: AppColors.textLow,
              size: 46,
            ),
            const SizedBox(height: 14),
            Text(
              context.tr('lyrics_none_title'),
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMid,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            if (kOnlineLyrics && lyricsCtl.failed)
              TextButton(
                onPressed: lyricsCtl.retry,
                child: Text(
                  context.tr('lyrics_retry'),
                  style: const TextStyle(
                    color: AppColors.pink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionsRow extends StatelessWidget {
  const _ActionsRow({required this.song});

  final SongModel song;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 0,
        children: <Widget>[
          if (kOnlineLyrics)
            _SmallAction(
              icon: Icons.search_rounded,
              label: context.tr('lyrics_search'),
              onTap: () => showLyricsSearch(context, song),
            ),
          _SmallAction(
            icon: Icons.edit_note_rounded,
            label: lyricsCtl.hasLyrics
                ? context.tr('lyrics_edit')
                : context.tr('lyrics_write'),
            onTap: () => openLyricsEditor(context, song),
          ),
          _SmallAction(
            icon: Icons.text_fields_rounded,
            label: context.tr('lyrics_style'),
            onTap: () => showLyricStyleSheet(context),
          ),
          if (kNativeEnabled && lyricsCtl.hasLyrics)
            _SmallAction(
              icon: Icons.image_outlined,
              label: context.tr('lyrics_share'),
              onTap: () => openLyricCard(context, song),
            ),
          if (lyricsCtl.hasLyrics)
            _SmallAction(
              icon: Icons.delete_outline_rounded,
              label: context.tr('lyrics_remove'),
              onTap: () async {
                await lyricsCtl.clear(forSongId: song.id);
                if (context.mounted) {
                  showToast(context, context.tr('lyrics_removed'));
                }
              },
            ),
          if (song.id >= 0)
            _SmallAction(
              icon: Icons.call_split_rounded,
              label: context.tr('tool_split'),
              onTap: () => unawaited(_toolSplit(context, song)),
            ),
          if (song.id >= 0)
            _SmallAction(
              icon: Icons.travel_explore_rounded,
              label: context.tr('tool_guess'),
              onTap: () => unawaited(_toolGuess(context, song)),
            ),
        ],
      ),
    );
  }
}

/// 把「歌手 - 歌名」拆開，直接套用在這首歌（跟編輯畫面裡的按鈕一樣的規則，但不用打開編輯畫面）。
Future<void> _toolSplit(BuildContext context, SongModel song) async {
  final SplitParts? r = splitArtistTitle(song.title);
  if (r == null) {
    noteFail(
      context.tr('split_fail_t', <String, String>{'t': song.title}),
      why: context.tr('split_none_t', <String, String>{'t': song.title}),
    );
    return;
  }
  await app.editSong(song, title: r.title, artist: r.artist);
  if (context.mounted) showToast(context, context.tr('tool_saved'));
}

bool _toolGuessBusy = false;

/// 用歌名去查歌手，找到後讓你挑一位再套用（會員功能；沒網路或找不到會告訴你）。
Future<void> _toolGuess(BuildContext context, SongModel song) async {
  if (_toolGuessBusy) return;
  if (!requireVip(context, Feature.guess)) return;
  _toolGuessBusy = true;
  showToast(context, context.tr('tool_guess_working'));
  List<String> names = <String>[];
  bool offline = false;
  try {
    names = await ArtistGuesser.candidates(song.title, song.duration);
  } on GuessNetworkError {
    offline = true;
  } finally {
    _toolGuessBusy = false;
  }
  if (!context.mounted) return;
  if (offline) {
    noteFail(context.tr('guess_offline'), why: context.tr('guess_offline_why'));
  } else if (names.isEmpty) {
    noteFail(
      context.tr('guess_none_t', <String, String>{'t': song.title}),
      why: context.tr('guess_none_why'),
    );
  } else {
    final String? pick = await chooseGuessedArtist(context, names);
    if (pick == null) return;
    await app.editSong(song, artist: pick);
    if (context.mounted) showToast(context, context.tr('tool_saved'));
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: AppColors.textMid, size: 20),
      label: Text(
        label,
        style: const TextStyle(color: AppColors.textMid, fontSize: 13),
      ),
    );
  }
}

/// 歌詞本體：有時間標記就跟著歌曲捲動，沒有就是一整篇文字。
class _LyricsBody extends StatelessWidget {
  const _LyricsBody({super.key, required this.parsed});

  final ParsedLyrics parsed;

  @override
  Widget build(BuildContext context) {
    if (parsed.synced) {
      return _SyncedLyrics(lines: parsed.lines);
    }
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? child) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
          child: Center(
            child: Text(
              parsed.lines.map((LrcLine l) => l.text).join('\n'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: settings.lyricColor,
                fontSize: 17 * settings.lyricScale,
                height: 1.75,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SyncedLyrics extends StatefulWidget {
  const _SyncedLyrics({required this.lines});

  final List<LrcLine> lines;

  @override
  State<_SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<_SyncedLyrics> {
  final ScrollController _scroll = ScrollController();
  late final List<GlobalKey> _keys;
  StreamSubscription<int>? _sub;
  int _active = -1;

  int _indexFor(Duration d) {
    return lineIndexAt(widget.lines, d.inMilliseconds + app.positionOffsetMs);
  }

  @override
  void initState() {
    super.initState();
    _keys = List<GlobalKey>.generate(
      widget.lines.length,
      (int i) => GlobalKey(),
    );
    _active = _indexFor(app.player.position);
    _sub = app.player.positionStream.map(_indexFor).distinct().listen((int i) {
      if (!mounted) return;
      setState(() {
        _active = i;
      });
      _follow(i);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _follow(_active);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _follow(int i) {
    if (i < 0 || i >= _keys.length) return;
    final BuildContext? c = _keys[i].currentContext;
    if (c == null) return;
    Scrollable.ensureVisible(
      c,
      alignment: 0.4,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final double h = MediaQuery.of(context).size.height;
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? child) {
        return SingleChildScrollView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(24, h * 0.12, 24, h * 0.18),
          child: Column(
            children: <Widget>[
              for (int i = 0; i < widget.lines.length; i++) _line(i),
            ],
          ),
        );
      },
    );
  }

  Widget _line(int i) {
    final LrcLine l = widget.lines[i];
    final bool on = i == _active;
    if (l.text.isEmpty) {
      return SizedBox(key: _keys[i], height: 22);
    }
    return InkWell(
      key: _keys[i],
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        final int ms = max(0, l.ms - app.positionOffsetMs);
        unawaited(app.player.seek(Duration(milliseconds: ms)));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 220),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: on ? settings.lyricColor : AppColors.textLow,
            fontSize: (on ? 22 : 18) * settings.lyricScale,
            fontWeight: on ? FontWeight.w800 : FontWeight.w500,
            height: 1.35,
          ),
          child: Text(l.text, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

// =====================================================================
// 搜尋歌詞
// =====================================================================

Future<void> showLyricsSearch(BuildContext context, SongModel song) {
  return showAppSheet<void>(
    context,
    (BuildContext sheetContext) =>
        _LyricsSearchSheet(song: song, parent: context),
  );
}

class _LyricsSearchSheet extends StatefulWidget {
  const _LyricsSearchSheet({required this.song, required this.parent});

  final SongModel song;
  final BuildContext parent;

  @override
  State<_LyricsSearchSheet> createState() => _LyricsSearchSheetState();
}

class _LyricsSearchSheetState extends State<_LyricsSearchSheet> {
  late final TextEditingController _q;
  bool _busy = false;
  bool _failed = false;
  List<LyricHit>? _hits;

  @override
  void initState() {
    super.initState();
    final List<LyricQuery> guesses = buildQueries(
      widget.song.title,
      _knownArtist(widget.song),
    );
    final String first = guesses.isEmpty
        ? cleanTitle(widget.song.title)
        : guesses.first.asText;
    _q = TextEditingController(text: first);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  String _knownArtist(SongModel s) {
    final String? a = s.artist;
    if (a == null || a == '<unknown>') return '';
    return a;
  }

  Future<void> _run() async {
    final String q = _q.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failed = false;
    });
    final List<LyricHit>? hits = await LyricsApi.search(q: q);
    if (!mounted) return;
    if (hits == null) {
      setState(() {
        _busy = false;
        _failed = true;
        _hits = null;
      });
      return;
    }
    final List<LyricHit> ranked = LyricsApi.rank(
      hits,
      wantTrack: q,
      wantArtist: '',
      wantDurSec: (durationMs(widget.song) / 1000).round(),
    );
    setState(() {
      _busy = false;
      _hits = ranked.length > 30 ? ranked.sublist(0, 30) : ranked;
    });
  }

  bool _using = false;

  Future<void> _use(LyricHit h) async {
    if (_using) return;
    _using = true;
    await lyricsCtl.setManual(h.best, forSongId: widget.song.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (widget.parent.mounted) {
      showToast(widget.parent, widget.parent.tr('lyrics_applied'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final double h = mq.size.height * 0.78;
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: h,
        child: Column(
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(context.tr('lyrics_search_title')),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.glass,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: TextField(
                        controller: _q,
                        textInputAction: TextInputAction.search,
                        cursorColor: AppColors.pink,
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 15.5,
                        ),
                        decoration: InputDecoration(
                          hintText: context.tr('lyrics_search_hint'),
                          hintStyle: const TextStyle(color: AppColors.textLow),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                        onSubmitted: (String v) => _run(),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.pink,
                    ),
                    onPressed: _run,
                  ),
                ],
              ),
            ),
            Expanded(child: _results(context)),
          ],
        ),
      ),
    );
  }

  Widget _results(BuildContext context) {
    if (_busy) {
      return _Busy(text: context.tr('lyrics_searching'));
    }
    if (_failed) {
      return EmptyState(
        icon: Icons.wifi_off_rounded,
        title: context.tr('lyrics_net_error_title'),
        message: context.tr('lyrics_net_error_msg'),
        primaryLabel: context.tr('retry'),
        onPrimary: _run,
      );
    }
    final List<LyricHit>? hits = _hits;
    if (hits == null) return const SizedBox.shrink();
    if (hits.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: context.tr('lyrics_no_results_title'),
        message: context.tr('lyrics_no_results_msg'),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: hits.length,
      itemBuilder: (BuildContext c, int i) {
        final LyricHit h = hits[i];
        final String sub = <String>[
          if (h.artist.isNotEmpty) h.artist,
          if (h.album.isNotEmpty) h.album,
          if (h.durationSec > 0) fmtMs(h.durationSec * 1000),
        ].join(' · ');
        return InkWell(
          onTap: () => _use(h),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        h.track,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textLow,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: h.hasSynced
                        ? const Color(0x3322D3EE)
                        : AppColors.glass,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    h.hasSynced
                        ? context.tr('lyrics_badge_synced')
                        : context.tr('lyrics_badge_text'),
                    style: TextStyle(
                      color: h.hasSynced ? AppColors.cyan : AppColors.textMid,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// =====================================================================
// 自己輸入、貼上歌詞
// =====================================================================

void openLyricsEditor(BuildContext context, SongModel song) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext c) => LyricsEditorPage(
        song: song,
        initial: lyricsCtl.songId == song.id ? (lyricsCtl.text ?? '') : '',
      ),
    ),
  );
}

class LyricsEditorPage extends StatefulWidget {
  const LyricsEditorPage({super.key, required this.song, required this.initial});

  final SongModel song;
  final String initial;

  @override
  State<LyricsEditorPage> createState() => _LyricsEditorPageState();
}

class _LyricsEditorPageState extends State<LyricsEditorPage> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    await lyricsCtl.setManual(_c.text, forSongId: widget.song.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      resizeToAvoidBottomInset: true,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.textHi,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            context.tr('lyrics_editor_title'),
                            style: const TextStyle(
                              color: AppColors.textHi,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            widget.song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textLow,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _save,
                      child: Text(
                        context.tr('save'),
                        style: const TextStyle(
                          color: AppColors.pink,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                child: Text(
                  context.tr('lyrics_editor_hint'),
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.glass,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: TextField(
                      controller: _c,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      cursorColor: AppColors.pink,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 16,
                        height: 1.5,
                      ),
                      decoration: InputDecoration(
                        hintText: context.tr('lyrics_editor_placeholder'),
                        hintStyle: const TextStyle(color: AppColors.textLow),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(16),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


// =====================================================================
// 歌詞大小和顏色
// =====================================================================

Future<void> showLyricStyleSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    (BuildContext sheetContext) => const _LyricStyleSheet(),
  );
}

class _LyricStyleSheet extends StatelessWidget {
  const _LyricStyleSheet();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? child) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                context.tr('lyrics_style'),
                style: const TextStyle(
                  color: AppColors.textHi,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                context.tr('lyrics_size'),
                style: const TextStyle(color: AppColors.textMid, fontSize: 13),
              ),
              Row(
                children: <Widget>[
                  const Text('A', style: TextStyle(color: AppColors.textMid, fontSize: 14)),
                  Expanded(
                    child: Slider(
                      value: settings.lyricScale,
                      min: 0.8,
                      max: 1.6,
                      divisions: 8,
                      onChanged: (double v) => settings.setLyricStyle(scale: v),
                    ),
                  ),
                  const Text('A', style: TextStyle(color: AppColors.textMid, fontSize: 24)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('lyrics_color'),
                style: const TextStyle(color: AppColors.textMid, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 10,
                children: <Widget>[
                  for (int i = 0; i < kLyricColors.length; i++)
                    GestureDetector(
                      onTap: () => settings.setLyricStyle(colorIdx: i),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: kLyricColors[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == settings.lyricColorIdx
                                ? AppColors.textHi
                                : AppColors.line,
                            width: i == settings.lyricColorIdx ? 3 : 1,
                          ),
                        ),
                        child: i == settings.lyricColorIdx
                            ? const Icon(Icons.check_rounded, color: Colors.black87, size: 20)
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  context.tr('lyrics_preview'),
                  style: TextStyle(
                    color: settings.lyricColor,
                    fontSize: 22 * settings.lyricScale,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
