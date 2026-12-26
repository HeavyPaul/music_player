// 這個檔案管「歌曲清單頁」：點進播放清單、專輯、演出者、資料夾後看到的畫面，
// 以及搜尋頁。兩個頁面都可以一次選很多首歌。

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'activity_page.dart' show ActivityBell;
import 'artwork.dart';
import 'controller.dart';
import 'i18n.dart';
import 'player_page.dart';
import 'selection.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

class SongListPage extends StatefulWidget {
  const SongListPage({
    super.key,
    required this.title,
    required this.source,
    this.icon,
    this.iconColors,
    this.playlist,
    this.mosaic = true,
    this.emptyText,
  });

  final String title;

  /// 每次畫面更新都會重新呼叫，所以愛心、播放清單的變動會馬上反映出來。
  final List<SongModel> Function() source;
  final IconData? icon;
  final List<Color>? iconColors;
  final UserPlaylist? playlist;
  final bool mosaic;
  final String? emptyText;

  @override
  State<SongListPage> createState() => _SongListPageState();
}

class _SongListPageState extends State<SongListPage> {
  final SongSelection _sel = SongSelection();

  @override
  void dispose() {
    _sel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _sel,
      builder: (BuildContext context, Widget? child) {
        return PopScope(
          canPop: !_sel.mode,
          onPopInvokedWithResult: (bool didPop, Object? result) {
            if (!didPop) _sel.exit();
          },
          child: Scaffold(
            backgroundColor: AppColors.base,
            body: AuroraBackground(
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: <Widget>[
                    if (_sel.mode)
                      SelectionHeader(
                        selection: _sel,
                        shown: widget.source(),
                      )
                    else
                      _topBar(context),
                    Expanded(
                      key: const ValueKey<String>('list-body'),
                      child: ListenableBuilder(
                        listenable: app,
                        builder: (BuildContext context, Widget? child) {
                          final List<SongModel> songs = widget.source();
                          return _list(context, songs);
                        },
                      ),
                    ),
                    if (_sel.mode)
                      SelectionActionBar(
                        selection: _sel,
                        shown: widget.source,
                        playlist: widget.playlist,
                      )
                    else
                      const MiniPlayer(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 在歌單裡直接挑歌加進來（已經在歌單裡的不會再出現）。
  Future<void> _addSongs(BuildContext context) async {
    final UserPlaylist p = widget.playlist!;
    final List<SongModel> pool =
        (p.name == AppController.kCutsPlaylistName ? app.songs : app.libraryOnly)
            .where((SongModel s) => !p.songIds.contains(s.id))
            .toList();
    final List<SongModel>? picked = await showAppSheet<List<SongModel>>(
      context,
      (BuildContext c) => _AddSongsSheet(songs: pool),
    );
    if (picked == null || picked.isEmpty || !context.mounted) return;
    final int n = app.addSongsToPlaylist(p, picked);
    if (n > 0) {
      showToast(
        context,
        context.tr('toast_added_n_to', <String, String>{'n': '$n', 'name': p.name}),
      );
    }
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
          IconButton(
            tooltip: context.tr('select'),
            icon: const Icon(Icons.checklist_rounded, color: AppColors.textHi),
            onPressed: _sel.enter,
          ),
          if (widget.playlist != null)
            IconButton(
              tooltip: context.tr('pl_add_songs'),
              icon: const Icon(Icons.playlist_add_rounded, color: AppColors.textHi),
              onPressed: () => _addSongs(context),
            ),
          const ActivityBell(),
          if (widget.playlist != null)
            PopupMenuButton<String>(
              color: AppColors.surface,
              icon: const Icon(
                Icons.more_vert_rounded,
                color: AppColors.textHi,
              ),
              onSelected: (String v) async {
                final UserPlaylist p = widget.playlist!;
                if (v == 'rename') {
                  await renamePlaylistFlow(context, p);
                } else if (v == 'delete') {
                  final bool gone = await confirmDeletePlaylist(context, p);
                  if (gone && context.mounted) {
                    Navigator.of(context).pop();
                  }
                }
              },
              itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'rename',
                  child: Text(c.tr('rename')),
                ),
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Text(c.tr('delete_playlist_menu')),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<SongModel> songs) {
    final int? playingId = app.current?.id;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: songs.length + 1,
      itemBuilder: (BuildContext context, int i) {
        if (i == 0) return _header(context, songs);
        final int index = i - 1;
        final SongModel s = songs[index];
        return SongRow(
          song: s,
          playing: playingId == s.id,
          selecting: _sel.mode,
          selected: _sel.isSelected(s.id),
          onTap: () {
            if (_sel.mode) {
              _sel.toggle(s.id);
            } else {
              playFrom(context, songs, index);
            }
          },
          onLongPress: () {
            if (!_sel.mode) _sel.begin(s.id);
          },
          onMore: () => showSongMenu(context, s, inPlaylist: widget.playlist),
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
    String info = context.trn('n_songs', songs.length);
    if (minutes > 0) {
      final String mins = context.tr(
        'n_minutes',
        <String, String>{'m': minutes.toString()},
      );
      info = '$info · $mins';
    }
    final String shownTitle =
        widget.playlist != null ? widget.playlist!.name : widget.title;

    Widget cover;
    if (widget.icon != null) {
      cover = IconCover(
        size: 128,
        icon: widget.icon!,
        colors: widget.iconColors ??
            const <Color>[AppColors.violet, AppColors.pink],
        radius: 26,
      );
    } else if (!widget.mosaic && songs.isNotEmpty) {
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
                  widget.emptyText ?? context.tr('list_empty'),
                  textAlign: TextAlign.center,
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
                    label: context.tr('play'),
                    icon: Icons.play_arrow_rounded,
                    onTap: () => playFrom(context, songs, 0, shuffle: false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GradientButton(
                    label: context.tr('shuffle'),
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
  final SongSelection _sel = SongSelection();
  String _q = '';

  @override
  void dispose() {
    _controller.dispose();
    _sel.dispose();
    super.dispose();
  }

  List<SongModel> _results() {
    if (_q.isEmpty) return <SongModel>[];
    return app.libraryOnly.where((SongModel s) {
      return s.title.toLowerCase().contains(_q) ||
          artistOf(s).toLowerCase().contains(_q) ||
          albumOf(s).toLowerCase().contains(_q);
    }).toList();
  }

  Widget _searchBar(BuildContext context) {
    return Padding(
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
                autofocus: _q.isEmpty,
                textInputAction: TextInputAction.search,
                cursorColor: AppColors.pink,
                style: const TextStyle(
                  color: AppColors.textHi,
                  fontSize: 16,
                ),
                decoration: InputDecoration(
                  hintText: context.tr('search_hint'),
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
                            _sel.exit();
                            setState(() {
                              _q = '';
                            });
                          },
                        ),
                ),
                onChanged: (String v) {
                  _sel.exit();
                  setState(() {
                    _q = v.trim().toLowerCase();
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _sel,
      builder: (BuildContext context, Widget? child) {
        return PopScope(
          canPop: !_sel.mode,
          onPopInvokedWithResult: (bool didPop, Object? result) {
            if (!didPop) _sel.exit();
          },
          child: Scaffold(
            backgroundColor: AppColors.base,
            body: AuroraBackground(
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: <Widget>[
                    if (_sel.mode)
                      SelectionHeader(selection: _sel, shown: _results())
                    else
                      _searchBar(context),
                    Expanded(
                      key: const ValueKey<String>('search-body'),
                      child: ListenableBuilder(
                        listenable: app,
                        builder: (BuildContext context, Widget? child) {
                          return _body(context);
                        },
                      ),
                    ),
                    if (_sel.mode)
                      SelectionActionBar(selection: _sel, shown: _results)
                    else
                      const MiniPlayer(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    if (_q.isEmpty) {
      return EmptyState(
        icon: Icons.search_rounded,
        title: context.tr('search_empty_title'),
        message: context.tr('search_empty_msg'),
      );
    }
    final List<SongModel> results = _results();
    if (results.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: context.tr('search_none_title'),
        message: context.tr('search_none_msg'),
      );
    }
    final int? playingId = app.current?.id;
    return ListView.builder(
      itemExtent: 68,
      itemCount: results.length,
      itemBuilder: (BuildContext context, int i) {
        final SongModel s = results[i];
        return SongRow(
          song: s,
          playing: playingId == s.id,
          selecting: _sel.mode,
          selected: _sel.isSelected(s.id),
          onTap: () {
            if (_sel.mode) {
              _sel.toggle(s.id);
            } else {
              playFrom(context, results, i);
            }
          },
          onLongPress: () {
            if (!_sel.mode) _sel.begin(s.id);
          },
          onMore: () => showSongMenu(context, s),
        );
      },
    );
  }
}


/// 選歌的底部視窗：可以搜尋、勾選很多首，按下面的按鈕一次加進歌單。
class _AddSongsSheet extends StatefulWidget {
  const _AddSongsSheet({required this.songs});

  final List<SongModel> songs;

  @override
  State<_AddSongsSheet> createState() => _AddSongsSheetState();
}

class _AddSongsSheetState extends State<_AddSongsSheet> {
  String _q = '';
  final Set<int> _chosen = <int>{};

  @override
  Widget build(BuildContext context) {
    final String q = _q.trim().toLowerCase();
    final List<SongModel> list = q.isEmpty
        ? widget.songs
        : widget.songs
            .where(
              (SongModel s) =>
                  s.title.toLowerCase().contains(q) ||
                  (s.artist ?? '').toLowerCase().contains(q),
            )
            .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('pl_add_songs'),
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        if (_chosen.length == list.length) {
                          _chosen.clear();
                        } else {
                          _chosen.addAll(list.map((SongModel s) => s.id));
                        }
                      }),
                      child: Text(context.tr('select_all')),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: TextField(
                  onChanged: (String v) => setState(() => _q = v),
                  style: const TextStyle(color: AppColors.textHi),
                  decoration: InputDecoration(
                    hintText: context.tr('search_hint'),
                    hintStyle: const TextStyle(color: AppColors.textLow),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textLow),
                    isDense: true,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (BuildContext c, int i) {
                    final SongModel s = list[i];
                    final bool on = _chosen.contains(s.id);
                    return CheckboxListTile(
                      value: on,
                      activeColor: AppColors.violet,
                      controlAffinity: ListTileControlAffinity.trailing,
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textHi),
                      ),
                      subtitle: Text(
                        (s.artist == null || s.artist == '<unknown>') ? '' : s.artist!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textLow),
                      ),
                      onChanged: (bool? v) => setState(() {
                        if (v == true) {
                          _chosen.add(s.id);
                        } else {
                          _chosen.remove(s.id);
                        }
                      }),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: GradientButton(
                  label: context.tr('pl_add_n', <String, String>{'n': '${_chosen.length}'}),
                  icon: Icons.playlist_add_rounded,
                  onTap: _chosen.isEmpty
                      ? () {}
                      : () => Navigator.of(context).pop(
                            widget.songs.where((SongModel s) => _chosen.contains(s.id)).toList(),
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
