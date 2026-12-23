// 這個檔案管「播放器畫面」：底部的迷你播放器，和點開後的全螢幕播放頁。

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'controller.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

/// 從下方滑出全螢幕播放頁。
void openPlayer(BuildContext context) {
  Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (
        BuildContext c,
        Animation<double> a,
        Animation<double> b,
      ) =>
          const PlayerPage(),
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
                            song.title,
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

class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key});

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
        const Expanded(
          child: EmptyState(
            icon: Icons.music_note_rounded,
            title: '還沒有播放任何歌曲',
            message: '回到清單，點一首歌就會開始播放。',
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
                const Text(
                  '正在播放',
                  style: TextStyle(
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
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: AppColors.textHi),
            onPressed: () => showSongMenu(context, song),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, SongModel song) {
    return Column(
      children: <Widget>[
        _topBar(context, song),
        Expanded(
          child: LayoutBuilder(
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
                  child: CoverArt(id: song.id, size: side, radius: 32),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 12, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      song.title,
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
                      artistOf(song),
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
              FavButton(song: song, size: 30),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: SeekBar(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              StreamBuilder<bool>(
                stream: app.player.shuffleModeEnabledStream,
                builder: (BuildContext context, AsyncSnapshot<bool> snap) {
                  final bool on = snap.data ?? false;
                  return IconButton(
                    iconSize: 26,
                    icon: Icon(
                      Icons.shuffle_rounded,
                      color: on ? AppColors.pink : AppColors.textLow,
                    ),
                    onPressed: app.toggleShuffle,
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
                    icon: Icon(
                      mode == LoopMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      color: mode == LoopMode.off
                          ? AppColors.textLow
                          : AppColors.pink,
                    ),
                    onPressed: app.cycleRepeat,
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            _ActionChip(
              icon: Icons.playlist_add_rounded,
              label: '加入清單',
              onTap: () => showAddToPlaylist(context, song),
            ),
            const SizedBox(width: 12),
            _ActionChip(
              icon: Icons.queue_music_rounded,
              label: '播放佇列',
              onTap: () => showQueueSheet(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final BorderRadius br = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: br,
        border: Border.all(color: AppColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        child: InkWell(
          borderRadius: br,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, color: AppColors.textHi, size: 20),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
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
            const SizedBox(height: 10),
          ],
        );
      },
    );
  }
}
