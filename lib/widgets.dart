// 這個檔案放「共用的小元件」：歌曲一列、按鈕、空白提示、愛心、播放鍵。

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'controller.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart' show prettyName;
import 'bg_job.dart' show noteFail;

/// 從 list 的第 index 首開始播放。
Future<void> playFrom(
  BuildContext context,
  List<SongModel> list,
  int index, {
  bool? shuffle,
}) async {
  final bool ok = await app.playQueue(list, index, shuffle: shuffle);
  if (!ok && context.mounted) {
    noteFail(context.tr('cant_play'));
  }
}

/// 歌曲清單裡的一列。
class SongRow extends StatelessWidget {
  const SongRow({
    super.key,
    required this.song,
    required this.onTap,
    this.onMore,
    this.onLongPress,
    this.playing = false,
    this.selecting = false,
    this.selected = false,
  });

  final SongModel song;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final VoidCallback? onLongPress;
  final bool playing;

  /// true＝正在多選模式（右邊顯示打勾圓圈，不顯示「⋮」）。
  final bool selecting;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final int ms = durationMs(song);
    String sub = artistOf(song);
    if (ms > 0) {
      sub = '$sub · ${fmtDuration(Duration(milliseconds: ms))}';
    }
    return SizedBox(
      height: 68,
      child: Material(
        color: selected ? AppColors.glass : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
            child: Row(
              children: <Widget>[
                CoverArt(id: song.id, size: 52, radius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        prettyName(song.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: playing ? AppColors.pink : AppColors.textHi,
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
                if (playing && !selecting)
                  const Padding(
                    padding: EdgeInsets.only(right: 2),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      color: AppColors.pink,
                      size: 22,
                    ),
                  ),
                if (selecting)
                  Padding(
                    padding: const EdgeInsets.only(right: 14, left: 8),
                    child: Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: selected ? AppColors.pink : AppColors.textLow,
                      size: 26,
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: AppColors.textLow,
                    ),
                    onPressed: onMore,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 「播放清單」分頁裡的一列（封面＋名稱＋歌曲數）。
class PlaylistRow extends StatelessWidget {
  const PlaylistRow({
    super.key,
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.titleColor = AppColors.textHi,
  });

  final Widget cover;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color titleColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 82,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
            child: Row(
              children: <Widget>[
                cover,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: titleColor,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textLow,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 漸層底色的方塊（或圓形）＋白色圖示。
class IconCover extends StatelessWidget {
  const IconCover({
    super.key,
    required this.size,
    required this.icon,
    required this.colors,
    this.radius = 16,
    this.circle = false,
  });

  final double size;
  final IconData icon;
  final List<Color> colors;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.46),
    );
  }
}

/// 圓角膠囊按鈕。filled = true 是漸層實心，false 是半透明外框。
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.filled = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final BorderRadius br = BorderRadius.circular(26);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: filled ? AppColors.accent : null,
        color: filled ? null : AppColors.glass,
        borderRadius: br,
        border: filled ? null : Border.all(color: AppColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        child: InkWell(
          borderRadius: br,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, color: Colors.white, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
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

/// 沒有內容、沒有權限、發生錯誤時顯示的畫面。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.primaryLabel,
    this.primaryIcon = Icons.refresh_rounded,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? primaryLabel;
  final IconData primaryIcon;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconCover(
              size: 84,
              icon: icon,
              colors: const <Color>[AppColors.violet, AppColors.pink],
              circle: true,
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textMid,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
            if (primaryLabel != null && onPrimary != null) ...<Widget>[
              const SizedBox(height: 24),
              SizedBox(
                width: 220,
                child: GradientButton(
                  label: primaryLabel!,
                  icon: primaryIcon,
                  onTap: onPrimary!,
                ),
              ),
            ],
            if (secondaryLabel != null && onSecondary != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton(
                  onPressed: onSecondary,
                  child: Text(
                    secondaryLabel!,
                    style: const TextStyle(color: AppColors.textMid),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 愛心按鈕（加入／移除我的最愛）。
class FavButton extends StatelessWidget {
  const FavButton({super.key, required this.song, this.size = 26});

  final SongModel song;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final bool fav = app.isFav(song.id);
        return IconButton(
          iconSize: size,
          tooltip: fav ? context.tr('menu_fav_remove') : context.tr('menu_fav_add'),
          icon: Icon(
            fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: fav ? AppColors.pink : AppColors.textMid,
          ),
          onPressed: () => app.toggleFav(song),
        );
      },
    );
  }
}

/// 播放／暫停的漸層圓形大按鈕。
class PlayPauseButton extends StatelessWidget {
  const PlayPauseButton({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlayerState>(
      stream: app.player.playerStateStream,
      builder: (BuildContext context, AsyncSnapshot<PlayerState> snap) {
        final PlayerState? st = snap.data;
        final bool playing = st?.playing ?? false;
        final bool loading = st?.processingState == ProcessingState.loading;
        return GestureDetector(
          onTap: app.togglePlay,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.accent,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color(0x66F472B6),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: loading
                ? SizedBox(
                    width: size * 0.4,
                    height: size * 0.4,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: size * 0.58,
                  ),
          ),
        );
      },
    );
  }
}
