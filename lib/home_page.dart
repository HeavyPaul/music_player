// 這個檔案管「首頁」：上面的標題列和分頁、五個分頁的內容
// （歌曲、播放清單、專輯、演出者、資料夾），以及最下面的「音樂／影片」切換。

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

import 'artwork.dart';
import 'config.dart';
import 'controller.dart';
import 'i18n.dart';
import 'list_pages.dart';
import 'lyrics_service.dart';
import 'player_page.dart';
import 'segment_ui.dart';
import 'selection.dart';
import 'settings_page.dart';
import 'sheets.dart';
import 'theme.dart';
import 'trash_page.dart';
import 'video_ui.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.startupNote});

  final String? startupNote;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  final SongSelection _sel = SongSelection();

  /// 0 = 音樂，1 = 影片。
  int _section = 0;
  bool _videosOpened = false;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 5, vsync: this);
    // 等第一個畫面出來之後才開始讀歌、跳權限視窗。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      lyricsCtl.attach();
      app.init();
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    _sel.dispose();
    super.dispose();
  }

  void _setSection(int i) {
    if (i == _section) return;
    setState(() {
      _section = i;
      if (i == 1) _videosOpened = true;
    });
  }

  Widget _note(String text) {
    return Container(
      width: double.infinity,
      color: const Color(0x33FB7185),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.textHi, fontSize: 12.5),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 6, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ShaderMask(
                shaderCallback: (Rect bounds) =>
                    AppColors.accent.createShader(bounds),
                child: const Text(
                  kAppName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
          if (_section == 0)
            IconButton(
              tooltip: context.tr('search'),
              icon: const Icon(
                Icons.search_rounded,
                color: AppColors.textHi,
                size: 26,
              ),
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext c) => const SearchPage(),
                  ),
                );
              },
            ),
          IconButton(
            tooltip: context.tr('settings_title'),
            icon: const Icon(
              Icons.settings_rounded,
              color: AppColors.textHi,
              size: 25,
            ),
            onPressed: () => openSettings(context),
          ),
        ],
      ),
    );
  }

  Widget _tabBar(BuildContext context) {
    return TabBar(
      controller: _tab,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorPadding: const EdgeInsets.symmetric(vertical: 7),
      indicator: BoxDecoration(
        gradient: AppColors.accent,
        borderRadius: BorderRadius.circular(20),
      ),
      labelColor: Colors.white,
      unselectedLabelColor: AppColors.textMid,
      labelStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      tabs: <Widget>[
        Tab(text: context.tr('tab_songs')),
        Tab(text: context.tr('tab_playlists')),
        Tab(text: context.tr('tab_albums')),
        Tab(text: context.tr('tab_artists')),
        Tab(text: context.tr('tab_folders')),
      ],
    );
  }

  Widget _body(bool selecting) {
    final Widget music = TabBarView(
      controller: _tab,
      physics: selecting ? const NeverScrollableScrollPhysics() : null,
      children: <Widget>[
        SongsTab(selection: _sel),
        const PlaylistsTab(),
        const AlbumsTab(),
        const ArtistsTab(),
        const FoldersTab(),
      ],
    );
    if (!kVideoEnabled) return music;
    return IndexedStack(
      index: _section,
      sizing: StackFit.expand,
      children: <Widget>[
        music,
        _videosOpened ? const VideosSection() : const SizedBox.shrink(),
      ],
    );
  }

  List<Widget> _bottom(BuildContext context, bool selecting) {
    if (selecting) {
      return <Widget>[
        SelectionActionBar(selection: _sel, shown: () => app.sorted),
      ];
    }
    if (!kVideoEnabled) {
      return const <Widget>[MiniPlayer()];
    }
    return <Widget>[
      MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: const MiniPlayer(),
      ),
      _SectionNav(index: _section, onChanged: _setSection),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _sel,
      builder: (BuildContext context, Widget? child) {
        final bool selecting = _sel.mode && _section == 0;
        return PopScope(
          canPop: !selecting,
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
                    if (widget.startupNote != null) _note(widget.startupNote!),
                    if (selecting)
                      ListenableBuilder(
                        listenable: app,
                        builder: (BuildContext context, Widget? child) {
                          return SelectionHeader(
                            selection: _sel,
                            shown: app.sorted,
                          );
                        },
                      )
                    else ...<Widget>[
                      _topBar(context),
                      if (_section == 0) _tabBar(context),
                    ],
                    Expanded(
                      key: const ValueKey<String>('home-body'),
                      child: _body(selecting),
                    ),
                    ..._bottom(context, selecting),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// =====================================================================
// 最下面的「音樂／影片」切換
// =====================================================================

class _SectionNav extends StatelessWidget {
  const _SectionNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 6 + bottom),
      decoration: const BoxDecoration(
        color: Color(0xF2121428),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _NavItem(
              icon: Icons.music_note_rounded,
              label: context.tr('nav_music'),
              selected: index == 0,
              onTap: () => onChanged(0),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _NavItem(
              icon: Icons.video_library_rounded,
              label: context.tr('nav_videos'),
              selected: index == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final BorderRadius br = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: selected ? AppColors.accent : null,
        borderRadius: br,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        child: InkWell(
          borderRadius: br,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  icon,
                  size: 22,
                  color: selected ? Colors.white : AppColors.textMid,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.textMid,
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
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

/// 載入中／沒有權限／出錯／沒有歌時顯示的畫面。一切正常時回傳 null。
Widget? libraryGate(BuildContext context) {
  if (app.loading && app.songs.isEmpty) {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.pink),
    );
  }
  if (app.denied) {
    return EmptyState(
      icon: Icons.lock_outline_rounded,
      title: context.tr('perm_title'),
      message: context.tr('perm_msg'),
      primaryLabel: context.tr('perm_open_settings'),
      primaryIcon: Icons.settings_rounded,
      onPrimary: openAppSettings,
      secondaryLabel: context.tr('perm_retry'),
      onSecondary: app.loadLibrary,
    );
  }
  if (app.error != null && app.songs.isEmpty) {
    return EmptyState(
      icon: Icons.error_outline_rounded,
      title: context.tr('lib_error_title'),
      message: app.error,
      primaryLabel: context.tr('retry'),
      onPrimary: app.loadLibrary,
    );
  }
  if (app.songs.isEmpty) {
    return EmptyState(
      icon: Icons.library_music_rounded,
      title: context.tr('lib_none_title'),
      message: context.tr('lib_none_msg'),
      primaryLabel: context.tr('rescan'),
      onPrimary: app.loadLibrary,
    );
  }
  return null;
}

void _openGroup(
  BuildContext context,
  LibGroup g, {
  IconData? icon,
  List<Color>? colors,
  bool mosaic = true,
}) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext c) => SongListPage(
        title: g.name,
        source: () => g.songs,
        icon: icon,
        iconColors: colors,
        mosaic: mosaic,
      ),
    ),
  );
}

// =====================================================================
// 歌曲
// =====================================================================

class SongsTab extends StatelessWidget {
  const SongsTab({super.key, required this.selection});

  final SongSelection selection;

  String _sortLabel(BuildContext context, SongSort m) {
    if (m == SongSort.title) return context.tr('sort_title');
    if (m == SongSort.artist) return context.tr('sort_artist');
    return context.tr('sort_added');
  }

  Widget _header(BuildContext context, List<SongModel> list) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  context.trn('n_songs', list.length),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMid,
                    fontSize: 13.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('select'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.checklist_rounded,
                  color: AppColors.textMid,
                  size: 22,
                ),
                onPressed: selection.enter,
              ),
              PopupMenuButton<SongSort>(
                color: AppColors.surface,
                onSelected: app.setSort,
                itemBuilder: (BuildContext c) => <PopupMenuEntry<SongSort>>[
                  PopupMenuItem<SongSort>(
                    value: SongSort.title,
                    child: Text(c.tr('sort_title')),
                  ),
                  PopupMenuItem<SongSort>(
                    value: SongSort.artist,
                    child: Text(c.tr('sort_artist')),
                  ),
                  PopupMenuItem<SongSort>(
                    value: SongSort.added,
                    child: Text(c.tr('sort_added')),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.sort_rounded,
                        color: AppColors.textMid,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _sortLabel(context, app.sortMode),
                        style: const TextStyle(
                          color: AppColors.textMid,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 2, bottom: 6),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: GradientButton(
                    label: context.tr('play_all'),
                    icon: Icons.play_arrow_rounded,
                    onTap: () => playFrom(context, list, 0, shuffle: false),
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
                      list,
                      Random().nextInt(list.length),
                      shuffle: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[app, selection]),
      builder: (BuildContext context, Widget? child) {
        final Widget? gate = libraryGate(context);
        if (gate != null) return gate;
        final List<SongModel> list = app.sorted;
        final int? playingId = app.current?.id;
        final bool selecting = selection.mode;
        return Column(
          children: <Widget>[
            if (!selecting) _header(context, list),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.pink,
                backgroundColor: AppColors.surface,
                onRefresh: () => app.loadLibrary(silent: true),
                child: ListView.builder(
                  key: const PageStorageKey<String>('songs'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 8),
                  itemExtent: 68,
                  itemCount: list.length,
                  itemBuilder: (BuildContext context, int i) {
                    final SongModel s = list[i];
                    return SongRow(
                      song: s,
                      playing: playingId == s.id,
                      selecting: selecting,
                      selected: selection.isSelected(s.id),
                      onTap: () {
                        if (selection.mode) {
                          selection.toggle(s.id);
                        } else {
                          playFrom(context, list, i);
                        }
                      },
                      onLongPress: () {
                        if (!selection.mode) selection.begin(s.id);
                      },
                      onMore: () => showSongMenu(context, s),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// =====================================================================
// 播放清單（我的最愛、最近播放、最常播放、最近新增、片段，加上自己建立的）
// =====================================================================

class PlaylistsTab extends StatelessWidget {
  const PlaylistsTab({super.key});

  Future<void> _create(BuildContext context) async {
    final String? name = await askText(
      context,
      title: context.tr('new_playlist_title'),
      hint: context.tr('name_hint'),
      okLabel: context.tr('create'),
    );
    if (name == null || name.trim().isEmpty) return;
    app.createPlaylist(name);
  }

  Widget _smart(
    BuildContext context, {
    required IconData icon,
    required List<Color> colors,
    required String title,
    required int count,
    required List<SongModel> Function() source,
    required String emptyText,
  }) {
    return PlaylistRow(
      cover: IconCover(size: 62, icon: icon, colors: colors, radius: 18),
      title: title,
      subtitle: context.trn('n_songs', count),
      onTap: () {
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (BuildContext c) => SongListPage(
              title: title,
              source: source,
              icon: icon,
              iconColors: colors,
              emptyText: emptyText,
            ),
          ),
        );
      },
    );
  }

  Widget _userRow(BuildContext context, UserPlaylist p) {
    final List<SongModel> songs = app.songsOfPlaylist(p);
    final String emptyText = context.tr('pl_user_empty');
    return PlaylistRow(
      cover: CoverMosaic(songs: songs, size: 62, radius: 18),
      title: p.name,
      subtitle: context.trn('n_songs', songs.length),
      trailing: PopupMenuButton<String>(
        color: AppColors.surface,
        icon: const Icon(Icons.more_vert_rounded, color: AppColors.textLow),
        onSelected: (String v) {
          if (v == 'rename') {
            renamePlaylistFlow(context, p);
          } else if (v == 'delete') {
            confirmDeletePlaylist(context, p);
          }
        },
        itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(value: 'rename', child: Text(c.tr('rename'))),
          PopupMenuItem<String>(value: 'delete', child: Text(c.tr('delete'))),
        ],
      ),
      onTap: () {
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (BuildContext c) => SongListPage(
              title: p.name,
              source: () => app.songsOfPlaylist(p),
              playlist: p,
              emptyText: emptyText,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final Widget? gate = libraryGate(context);
        if (gate != null) return gate;
        return ListView(
          key: const PageStorageKey<String>('playlists'),
          padding: const EdgeInsets.only(top: 6, bottom: 16),
          children: <Widget>[
            PlaylistRow(
              cover: const IconCover(
                size: 62,
                icon: Icons.add_rounded,
                colors: <Color>[AppColors.violet, AppColors.blue],
                radius: 18,
              ),
              title: context.tr('pl_create_row'),
              titleColor: AppColors.violetSoft,
              subtitle: null,
              onTap: () => _create(context),
            ),
            _smart(
              context,
              icon: Icons.favorite_rounded,
              colors: const <Color>[AppColors.pink, AppColors.rose],
              title: context.tr('pl_favourites'),
              count: app.favouriteSongs.length,
              source: () => app.favouriteSongs,
              emptyText: context.tr('pl_favourites_empty'),
            ),
            _smart(
              context,
              icon: Icons.history_rounded,
              colors: const <Color>[AppColors.cyan, AppColors.violet],
              title: context.tr('pl_recent'),
              count: app.recentSongs.length,
              source: () => app.recentSongs,
              emptyText: context.tr('pl_recent_empty'),
            ),
            _smart(
              context,
              icon: Icons.trending_up_rounded,
              colors: const <Color>[AppColors.amber, AppColors.orange],
              title: context.tr('pl_most_played'),
              count: app.mostPlayedSongs.length,
              source: () => app.mostPlayedSongs,
              emptyText: context.tr('pl_most_played_empty'),
            ),
            _smart(
              context,
              icon: Icons.auto_awesome_rounded,
              colors: const <Color>[AppColors.violet, AppColors.blue],
              title: context.tr('pl_recently_added'),
              count: app.recentlyAddedSongs.length,
              source: () => app.recentlyAddedSongs,
              emptyText: context.tr('list_empty'),
            ),
            PlaylistRow(
              cover: const IconCover(
                size: 62,
                icon: Icons.content_cut_rounded,
                colors: <Color>[AppColors.cyan, AppColors.blue],
                radius: 18,
              ),
              title: context.tr('clips_title'),
              subtitle: context.trn('n_clips', app.clips.length),
              onTap: () => openClips(context),
            ),
            if (kNativeEnabled)
              PlaylistRow(
                cover: const IconCover(
                  size: 62,
                  icon: Icons.delete_outline_rounded,
                  colors: <Color>[AppColors.rose, AppColors.violet],
                  radius: 18,
                ),
                title: context.tr('trash_title'),
                subtitle: context.trn('n_songs', app.trashed.length),
                onTap: () => openTrash(context),
              ),
            for (final UserPlaylist p in app.playlists) _userRow(context, p),
          ],
        );
      },
    );
  }
}

// =====================================================================
// 專輯
// =====================================================================

class AlbumsTab extends StatelessWidget {
  const AlbumsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final Widget? gate = libraryGate(context);
        if (gate != null) return gate;
        final double width = MediaQuery.of(context).size.width;
        final double cell = (width - 32 - 14) / 2;
        final List<LibGroup> list = app.albums;
        return GridView.builder(
          key: const PageStorageKey<String>('albums'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 16,
            crossAxisSpacing: 14,
            mainAxisExtent: cell + 62,
          ),
          itemCount: list.length,
          itemBuilder: (BuildContext context, int i) =>
              _AlbumCard(group: list[i], size: cell),
        );
      },
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.group, required this.size});

  final LibGroup group;
  final double size;

  @override
  Widget build(BuildContext context) {
    final String count = context.trn('n_songs', group.songs.length);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openGroup(context, group, mosaic: false),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CoverArt(id: group.songs.first.id, size: size, radius: 20),
            const SizedBox(height: 8),
            Text(
              group.name,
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
              '$count · ${group.subtitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textLow, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// 演出者
// =====================================================================

class ArtistsTab extends StatelessWidget {
  const ArtistsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final Widget? gate = libraryGate(context);
        if (gate != null) return gate;
        final List<LibGroup> list = app.artists;
        return ListView.builder(
          key: const PageStorageKey<String>('artists'),
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          itemExtent: 82,
          itemCount: list.length,
          itemBuilder: (BuildContext context, int i) {
            final LibGroup g = list[i];
            return PlaylistRow(
              cover: CoverArt(id: g.songs.first.id, size: 58, circle: true),
              title: g.name,
              subtitle: context.trn('n_songs', g.songs.length),
              onTap: () => _openGroup(context, g, mosaic: false),
            );
          },
        );
      },
    );
  }
}

// =====================================================================
// 資料夾
// =====================================================================

class FoldersTab extends StatelessWidget {
  const FoldersTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final Widget? gate = libraryGate(context);
        if (gate != null) return gate;
        final List<LibGroup> list = app.folders;
        final String internal = context.tr('internal_storage');
        return ListView.builder(
          key: const PageStorageKey<String>('folders'),
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          itemExtent: 82,
          itemCount: list.length,
          itemBuilder: (BuildContext context, int i) {
            final LibGroup g = list[i];
            final String where =
                g.subtitle.replaceFirst('/storage/emulated/0', internal);
            final String count = context.trn('n_songs', g.songs.length);
            return PlaylistRow(
              cover: const IconCover(
                size: 58,
                icon: Icons.folder_rounded,
                colors: <Color>[AppColors.amber, AppColors.orange],
                radius: 16,
              ),
              title: g.name,
              subtitle: '$count · $where',
              onTap: () => _openGroup(
                context,
                g,
                icon: Icons.folder_rounded,
                colors: const <Color>[AppColors.amber, AppColors.orange],
              ),
            );
          },
        );
      },
    );
  }
}
