// 這個檔案管「歌曲清單頁」：點進播放清單、專輯、演出者、資料夾後看到的畫面，
// 以及搜尋頁。

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'controller.dart';
import 'player_page.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

class SongListPage extends StatelessWidget {
  const SongListPage({
    super.key,
    required this.title,
    required this.source,
    this.icon,
    this.iconColors,
    this.playlist,
    this.mosaic = true,
    this.emptyText = '這裡還沒有歌曲',
  });

  final String title;

  /// 每次畫面更新都會重新呼叫，所以愛心、播放清單的變動會馬上反映出來。
  final List<SongModel> Function() source;
  final IconData? icon;
  final List<Color>? iconColors;
  final UserPlaylist? playlist;
  final bool mosaic;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              _topBar(context),
              Expanded(
                child: ListenableBuilder(
                  listenable: app,
                  builder: (BuildContext context, Widget? child) {
                    final List<SongModel> songs = source();
                    return _list(context, songs);
                  },
                ),
              ),
              const MiniPlayer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: AppColors.textHi,
              size: 20,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(),
          if (playlist != null)
            PopupMenuButton<String>(
              color: AppColors.surface,
              icon: const Icon(
                Icons.more_vert_rounded,
                color: AppColors.textHi,
              ),
              onSelected: (String v) async {
                final UserPlaylist p = playlist!;
                if (v == 'rename') {
                  await renamePlaylistFlow(context, p);
                } else if (v == 'delete') {
                  final bool gone = await confirmDeletePlaylist(context, p);
                  if (gone && context.mounted) {
                    Navigator.of(context).pop();
                  }
                }
              },
              itemBuilder: (BuildContext c) => const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(value: 'rename', child: Text('重新命名')),
                PopupMenuItem<String>(value: 'delete', child: Text('刪除播放清單')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<SongModel> songs) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: songs.length + 1,
      itemBuilder: (BuildContext context, int i) {
        if (i == 0) return _header(context, songs);
        final int index = i - 1;
        final SongModel s = songs[index];
        return SongRow(
          song: s,
          playing: app.current?.id == s.id,
          onTap: () => playFrom(context, songs, index),
          onMore: () => showSongMenu(context, s, inPlaylist: playlist),
        );
      },
    );
  }

  Widget _header(BuildContext context, List<SongModel> songs) {
    int ms = 0;
    for (final SongModel s in songs) {
      ms += durationMs(s);
    }
    final int minutes = (ms / 60000).round();
    final String info = minutes > 0
        ? '${songs.length} 首歌 · $minutes 分鐘'
        : '${songs.length} 首歌';
    final String shownTitle = playlist != null ? playlist!.name : title;

    Widget cover;
    if (icon != null) {
      cover = IconCover(
        size: 128,
        icon: icon!,
        colors: iconColors ?? const <Color>[AppColors.violet, AppColors.pink],
        radius: 26,
      );
    } else if (!mosaic && songs.isNotEmpty) {
      cover = CoverArt(id: songs.first.id, size: 128, radius: 26);
    } else {
      cover = CoverMosaic(songs: songs, size: 128, radius: 26);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              cover,
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      shownTitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      info,
                      style: const TextStyle(
                        color: AppColors.textMid,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (songs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  emptyText,
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 14,
                  ),
                ),
              ),
            )
          else
            Row(
              children: <Widget>[
                Expanded(
                  child: GradientButton(
                    label: '播放',
                    icon: Icons.play_arrow_rounded,
                    onTap: () => playFrom(context, songs, 0, shuffle: false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GradientButton(
                    label: '隨機播放',
                    icon: Icons.shuffle_rounded,
                    filled: false,
                    onTap: () => playFrom(
                      context,
                      songs,
                      Random().nextInt(songs.length),
                      shuffle: true,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// =====================================================================
// 搜尋
// =====================================================================

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<SongModel> _results() {
    if (_q.isEmpty) return <SongModel>[];
    return app.songs.where((SongModel s) {
      return s.title.toLowerCase().contains(_q) ||
          artistOf(s).toLowerCase().contains(_q) ||
          albumOf(s).toLowerCase().contains(_q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: AppColors.textHi,
                        size: 20,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.glass,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: TextField(
                          controller: _controller,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          cursorColor: AppColors.pink,
                          style: const TextStyle(
                            color: AppColors.textHi,
                            fontSize: 16,
                          ),
                          decoration: InputDecoration(
                            hintText: '搜尋歌曲、演出者、專輯',
                            hintStyle: const TextStyle(color: AppColors.textLow),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 13,
                            ),
                            suffixIcon: _q.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: AppColors.textMid,
                                    ),
                                    onPressed: () {
                                      _controller.clear();
                                      setState(() {
                                        _q = '';
                                      });
                                    },
                                  ),
                          ),
                          onChanged: (String v) {
                            setState(() {
                              _q = v.trim().toLowerCase();
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: app,
                  builder: (BuildContext context, Widget? child) {
                    if (_q.isEmpty) {
                      return const EmptyState(
                        icon: Icons.search_rounded,
                        title: '搜尋你的音樂',
                        message: '輸入歌名、演出者或專輯名稱',
                      );
                    }
                    final List<SongModel> results = _results();
                    if (results.isEmpty) {
                      return const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: '找不到符合的歌曲',
                        message: '換個關鍵字試試看',
                      );
                    }
                    return ListView.builder(
                      itemExtent: 68,
                      itemCount: results.length,
                      itemBuilder: (BuildContext context, int i) {
                        final SongModel s = results[i];
                        return SongRow(
                          song: s,
                          playing: app.current?.id == s.id,
                          onTap: () => playFrom(context, results, i),
                          onMore: () => showSongMenu(context, s),
                        );
                      },
                    );
                  },
                ),
              ),
              const MiniPlayer(),
            ],
          ),
        ),
      ),
    );
  }
}
