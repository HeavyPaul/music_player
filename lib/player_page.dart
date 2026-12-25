// 這個檔案管「播放器畫面」：底部的迷你播放器，和點開後的全螢幕播放頁。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'config.dart';
import 'controller.dart';
import 'eq_controller.dart';
import 'fx_ui.dart';
import 'i18n.dart';
import 'lyrics_service.dart';
import 'lyrics_ui.dart';
import 'playback_fx.dart';
import 'queue_page.dart';
import 'segment_ui.dart';
import 'sheets.dart';
import 'theme.dart';
import 'visual_bars.dart';
import 'util.dart';
import 'widgets.dart';

/// 從下方滑出全螢幕播放頁。
void openPlayer(BuildContext context, {bool lyrics = false}) {
  Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (
        BuildContext c,
        Animation<double> a,
        Animation<double> b,
      ) =>
          PlayerPage(showLyrics: lyrics),
      transitionsBuilder: (
        BuildContext c,
        Animation<double> animation,
        Animation<double> secondary,
        Widget child,
      ) {
        final Animation<double> curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    ),
  );
}

// =====================================================================
// 迷你播放器
// =====================================================================

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final double bottom = MediaQuery.of(context).padding.bottom;
        final SongModel? song = app.current;
        if (song == null) {
          return SizedBox(height: bottom);
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(12, 4, 12, 10 + bottom),
          child: _card(context, song),
        );
      },
    );
  }

  Widget _card(BuildContext context, SongModel song) {
    final BorderRadius br = BorderRadius.circular(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF21B1F3B),
        borderRadius: br,
        border: Border.all(color: AppColors.line),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openPlayer(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 6, 6),
                child: Row(
                  children: <Widget>[
                    CoverArt(id: song.id, size: 46, radius: 14),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            app.currentTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textHi,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            artistOf(song),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMid,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 找得到歌詞才顯示歌詞按鈕；找不到就不放。
                    ListenableBuilder(
                      listenable: lyricsCtl,
                      builder: (BuildContext c, Widget? w) {
                        if (!lyricsCtl.hasLyrics || lyricsCtl.songId != song.id) {
                          return const SizedBox.shrink();
                        }
                        return IconButton(
                          tooltip: c.tr('chip_lyrics'),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.lyrics_outlined,
                            color: AppColors.textMid,
                            size: 24,
                          ),
                          onPressed: () => openPlayer(c, lyrics: true),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: context.tr('mini_next'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.skip_next_rounded,
                        color: AppColors.textMid,
                        size: 26,
                      ),
                      onPressed: app.next,
                    ),
                    IconButton(
                      tooltip: context.tr('queue_title'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.queue_music_rounded,
                        color: AppColors.textMid,
                        size: 24,
                      ),
                      onPressed: () => openQueue(context),
                    ),
                    FavButton(song: song, size: 24),
                    const PlayPauseButton(size: 42),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
              const _MiniProgress(),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration>(
      stream: app.player.positionStream,
      builder: (BuildContext context, AsyncSnapshot<Duration> snap) {
        final int total = app.player.duration?.inMilliseconds ?? 0;
        final int pos = snap.data?.inMilliseconds ?? 0;
        final double v =
            total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0).toDouble();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 3,
              backgroundColor: AppColors.line,
              color: AppColors.pink,
            ),
          ),
        );
      },
    );
  }
}

// =====================================================================
// 全螢幕播放頁
// =====================================================================

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, this.showLyrics = false});

  /// 一打開就顯示歌詞（從小播放器的歌詞按鈕進來）。
  final bool showLyrics;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late bool _showLyrics = widget.showLyrics;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final SongModel? song = app.current;
        final Color top = song == null
            ? AppColors.surface
            : hueColor(song.id, saturation: 0.55, lightness: 0.24);
        return Scaffold(
          backgroundColor: AppColors.base,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragEnd: (DragEndDetails d) {
              if ((d.primaryVelocity ?? 0) > 400) {
                Navigator.of(context).maybePop();
              }
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[top, AppColors.base],
                ),
              ),
              child: SafeArea(
                child: song == null
                    ? _empty(context)
                    : _content(context, song),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _empty(BuildContext context) {
    return Column(
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            iconSize: 34,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppColors.textHi,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        Expanded(
          child: EmptyState(
            icon: Icons.music_note_rounded,
            title: context.tr('player_empty_title'),
            message: context.tr('player_empty_msg'),
          ),
        ),
      ],
    );
  }

  double _fit(double a, double b) {
    double v = a < b ? a : b;
    if (v > 420) v = 420;
    if (v < 120) v = 120;
    return v;
  }

  Widget _topBar(BuildContext context, SongModel song) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Row(
        children: <Widget>[
          IconButton(
            iconSize: 34,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppColors.textHi,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  context.tr('now_playing'),
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 12,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  albumOf(song),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          // 睡眠、速度、淡入淡出、等化器都收在這個「⋮」選單裡；有任何一個開著，三個點就會變粉紅色。
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[fx, eq]),
            builder: (BuildContext c, Widget? child) {
              return IconButton(
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: (fx.anyActive || eq.enabled)
                      ? AppColors.pink
                      : AppColors.textHi,
                ),
                onPressed: () => showSongMenu(context, song, fromPlayer: true),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _cover(SongModel song) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double side = _fit(c.maxWidth - 56, c.maxHeight - 8);
        return Center(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 40,
                  offset: Offset(0, 18),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: <Widget>[
                CoverArt(id: song.id, size: side, radius: 32),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: PlayingBars(width: side * 0.8),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _segmentBadge(BuildContext context) {
    final AbSegment? seg = app.segment;
    if (seg == null) return const SizedBox.shrink();
    final String range = '${fmtMs(seg.startMs)} - ${fmtMs(seg.endMs)}';
    final String mode =
        seg.loop ? context.tr('seg_badge_loop') : context.tr('seg_badge_once');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x33F472B6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Row(
            children: <Widget>[
              const Icon(
                Icons.content_cut_rounded,
                color: AppColors.pink,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$range · $mode',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: app.stopSegment,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.close_rounded,
                    color: AppColors.textHi,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, SongModel song) {
    String artistLine = artistOf(song);
    if (app.currentIsClip) {
      artistLine = '$artistLine · ${context.tr('clip_label')}';
    }
    return Column(
      children: <Widget>[
        _topBar(context, song),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            child: KeyedSubtree(
              key: ValueKey<bool>(_showLyrics),
              child: _showLyrics ? LyricsPanel(song: song) : _cover(song),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 14, 12, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      app.currentTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      artistLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMid,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              if (kNativeEnabled && song.id > -1000)
                IconButton(
                  tooltip: context.tr('menu_youtube'),
                  icon: const Icon(Icons.smart_display_rounded, color: AppColors.textMid, size: 30),
                  onPressed: () => unawaited(openSongOnYoutube(context, song)),
                ),
              FavButton(song: song, size: 30),
            ],
          ),
        ),
        const SizedBox(height: 4),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: SeekBar(),
        ),
        _segmentBadge(context),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              IconButton(
                iconSize: 26,
                tooltip: context.tr('shuffle'),
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: app.shuffleOn ? AppColors.pink : AppColors.textLow,
                ),
                onPressed: () {
                  app.toggleShuffle();
                  showToast(
                    context,
                    context.tr(app.shuffleOn ? 'shuffle_on_msg' : 'shuffle_off_msg'),
                  );
                },
              ),
              IconButton(
                iconSize: 42,
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  color: AppColors.textHi,
                ),
                onPressed: app.previous,
              ),
              const PlayPauseButton(size: 76),
              IconButton(
                iconSize: 42,
                icon: const Icon(
                  Icons.skip_next_rounded,
                  color: AppColors.textHi,
                ),
                onPressed: app.next,
              ),
              StreamBuilder<LoopMode>(
                stream: app.player.loopModeStream,
                builder: (BuildContext context, AsyncSnapshot<LoopMode> snap) {
                  final LoopMode mode = snap.data ?? LoopMode.off;
                  return IconButton(
                    iconSize: 26,
                    tooltip: context.tr('repeat'),
                    // repeatLeft 在 app 裡；這裡跟著 loopMode 一起重畫
                    icon: Icon(
                      mode == LoopMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      color: mode == LoopMode.off
                          ? AppColors.textLow
                          : AppColors.pink,
                    ),
                    onPressed: () => unawaited(showRepeatSheet(context)),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: <Widget>[
              _ChipButton(
                icon: _showLyrics
                    ? Icons.album_rounded
                    : Icons.lyrics_outlined,
                label: _showLyrics
                    ? context.tr('chip_cover')
                    : context.tr('chip_lyrics'),
                highlighted: _showLyrics,
                onTap: () {
                  setState(() {
                    _showLyrics = !_showLyrics;
                  });
                },
              ),
              const _PlaybackChip(),
              // 電台、Podcast（編號是負的）不是手機裡的檔案：不能剪片段、不能放進播放清單。
              if (song.id > -1000)
                _ChipButton(
                  icon: Icons.content_cut_rounded,
                  label: context.tr('chip_segment'),
                  highlighted: app.segment != null,
                  onTap: () => showSegmentSheet(context),
                ),
              _ChipButton(
                icon: Icons.queue_music_rounded,
                label: context.tr('chip_up_next'),
                onTap: () => openQueue(context),
              ),
              // 跟歌曲選單裡的「Play next」是同一個功能：把現在這首排成下一首（連按會依序往後排）。
              _ChipButton(
                icon: Icons.playlist_play_rounded,
                label: context.tr('chip_play_next'),
                onTap: () {
                  queueNextFlow(context, <SongModel>[song]);
                },
              ),
              if (song.id > -1000)
                _ChipButton(
                  icon: Icons.playlist_add_rounded,
                  label: context.tr('chip_playlist'),
                  onTap: () => showAddToPlaylist(context, <SongModel>[song]),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// 「播放設定」按鈕：點下去就是睡眠定時、速度（0.5–5 倍）、淡入淡出、等化器。
/// 任何一個開著的時候，按鈕會變粉紅色，一眼就知道現在有沒有改過。
class _PlaybackChip extends StatelessWidget {
  const _PlaybackChip();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[fx, eq]),
      builder: (BuildContext c, Widget? child) {
        return _ChipButton(
          icon: Icons.tune_rounded,
          label: c.tr('chip_playback'),
          highlighted: fx.anyActive || eq.enabled,
          onTap: () => showPlaybackOptions(c),
        );
      },
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.locked = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  /// 要 VIP 才能用：變灰色，但還是可以點，點了才會提醒。
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final bool dim = locked && !highlighted;
    final Color c = highlighted
        ? AppColors.pink
        : (dim ? AppColors.textLow : AppColors.textHi);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: c, size: 24),
              const SizedBox(height: 4),
              // 六顆按鈕擠在一排：字太長就整個縮小一點，不要被切掉。
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: highlighted
                        ? AppColors.pink
                        : (dim ? AppColors.textLow : AppColors.textMid),
                    fontSize: 11.5,
                    fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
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
// 進度條
// =====================================================================

class SeekBar extends StatefulWidget {
  const SeekBar({super.key});

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration>(
      stream: app.player.positionStream,
      builder: (BuildContext context, AsyncSnapshot<Duration> snap) {
        final Duration total = app.player.duration ?? Duration.zero;
        final double totalMs = total.inMilliseconds.toDouble();
        final double posMs =
            (snap.data ?? Duration.zero).inMilliseconds.toDouble();
        final double top = totalMs > 0 ? totalMs : 1.0;
        final double value = (_drag ?? posMs).clamp(0.0, top).toDouble();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: AppColors.pink,
                inactiveTrackColor: AppColors.line,
                thumbColor: Colors.white,
                overlayColor: const Color(0x33F472B6),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                min: 0,
                max: top,
                value: value,
                onChanged: totalMs > 0
                    ? (double v) {
                        setState(() {
                          _drag = v;
                        });
                      }
                    : null,
                onChangeEnd: (double v) {
                  app.player.seek(Duration(milliseconds: v.round()));
                  setState(() {
                    _drag = null;
                  });
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    fmtDuration(Duration(milliseconds: value.round())),
                    style: const TextStyle(
                      color: AppColors.textLow,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    fmtDuration(total),
                    style: const TextStyle(
                      color: AppColors.textLow,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
        );
      },
    );
  }
}


/// 點「重複」：選不重複、整份清單重複、這首再聽 1～5 次、或這首一直重複到取消。
Future<void> showRepeatSheet(BuildContext context) async {
  final LoopMode mode = app.player.loopMode;
  final int left = app.repeatLeft;
  Widget row(IconData icon, String label, bool on, String m, {int times = 0, String? toast}) {
    return Builder(
      builder: (BuildContext c) => ListTile(
        leading: Icon(icon, color: on ? AppColors.pink : AppColors.textMid),
        title: Text(
          label,
          style: TextStyle(
            color: on ? AppColors.pink : AppColors.textHi,
            fontWeight: on ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
        trailing: on ? const Icon(Icons.check_rounded, color: AppColors.pink) : null,
        onTap: () {
          Navigator.of(c).pop();
          unawaited(app.setRepeat(m, times: times));
          showToast(context, toast ?? label);
        },
      ),
    );
  }

  await showAppSheet<void>(context, (BuildContext c) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                c.tr('repeat'),
                style: const TextStyle(
                  color: AppColors.textHi,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          row(Icons.repeat_rounded, c.tr('rep_off'), mode == LoopMode.off && left == 0, 'off'),
          row(Icons.repeat_rounded, c.tr('rep_all'), mode == LoopMode.all, 'all'),
          for (int n = 1; n <= 5; n++)
            row(
              Icons.repeat_one_rounded,
              c.tr('rep_times', <String, String>{'n': '$n'}),
              left == n,
              'times',
              times: n,
              toast: c.tr('rep_times_msg', <String, String>{'n': '$n'}),
            ),
          row(
            Icons.repeat_one_rounded,
            c.tr('rep_forever'),
            mode == LoopMode.one && left == 0,
            'one',
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  });
}
