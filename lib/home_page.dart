// 這個檔案管「首頁」：上面的標題列和分頁，以及五個分頁的內容
// （歌曲、播放清單、專輯、演出者、資料夾）。

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

import 'artwork.dart';
import 'controller.dart';
import 'list_pages.dart';
import 'player_page.dart';
import 'sheets.dart';
import 'theme.dart';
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

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 5, vsync: this);
    // 等第一個畫面出來之後才開始讀歌、跳權限視窗。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      app.init();
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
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
          ShaderMask(
            shaderCallback: (Rect bounds) => AppColors.accent.createShader(bounds),
            child: const Text(
              kAppName,
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: '搜尋',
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
          PopupMenuButton<String>(
            color: AppColors.surface,
            icon: const Icon(Icons.more_vert_rounded, color: AppColors.textHi),
            onSelected: (String v) {
              if (v == 'scan') {
                app.loadLibrary();
              } else if (v == 'about') {
                showAboutDialog(
                  context: context,
                  applicationName: kAppName,
                  applicationVersion: kAppVersion,
                  applicationLegalese: '本 App 只播放你手機裡的音樂檔，不會上傳或下載任何音樂。',
                );
              }
            },
            itemBuilder: (BuildContext c) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'scan', child: Text('重新掃描音樂')),
              PopupMenuItem<String>(value: 'about', child: Text('關於與開放原始碼授權')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tabBar() {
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
      tabs: const <Widget>[
        Tab(text: '歌曲'),
        Tab(text: '播放清單'),
        Tab(text: '專輯'),
        Tab(text: '演出者'),
        Tab(text: '資料夾'),
      ],
    );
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
              if (widget.startupNote != null) _note(widget.startupNote!),
              _topBar(context),
              _tabBar(),
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: const <Widget>[
                    SongsTab(),
                    PlaylistsTab(),
                    AlbumsTab(),
                    ArtistsTab(),
                    FoldersTab(),
                  ],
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
      title: '需要音樂權限',
      message: '請允許讀取音樂，才能顯示手機裡的歌。',
      primaryLabel: '開啟設定',
      primaryIcon: Icons.settings_rounded,
      onPrimary: openAppSettings,
      secondaryLabel: '我已經允許了，重新嘗試',
      onSecondary: app.loadLibrary,
    );
  }
  if (app.error != null && app.songs.isEmpty) {
    return EmptyState(
      icon: Icons.error_outline_rounded,
      title: '讀取音樂時發生錯誤',
      message: app.error,
      primaryLabel: '重試',
      onPrimary: app.loadLibrary,
    );
  }
  if (app.songs.isEmpty) {
    return EmptyState(
      icon: Icons.library_music_rounded,
      title: '找不到音樂檔',
      message: '把音樂檔放進手機的 Music 或 Download 資料夾，再按「重新掃描」。',
      primaryLabel: '重新掃描',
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
  const SongsTab({super.key});

  String _sortLabel(SongSort m) {
    if (m == SongSort.title) return '名稱';
    if (m == SongSort.artist) return '演出者';
    return '最近新增';
  }

  Widget _header(BuildContext context, List<SongModel> list) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '${list.length} 首歌',
                style: const TextStyle(
                  color: AppColors.textMid,
                  fontSize: 13.5,
                ),
              ),
              const Spacer(),
              PopupMenuButton<SongSort>(
                color: AppColors.surface,
                onSelected: app.setSort,
                itemBuilder: (BuildContext c) =>
                    const <PopupMenuEntry<SongSort>>[
                  PopupMenuItem<SongSort>(
                    value: SongSort.title,
                    child: Text('依名稱'),
                  ),
                  PopupMenuItem<SongSort>(
                    value: SongSort.artist,
                    child: Text('依演出者'),
                  ),
                  PopupMenuItem<SongSort>(
                    value: SongSort.added,
                    child: Text('依新增時間'),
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
                        _sortLabel(app.sortMode),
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
                    label: '播放全部',
                    icon: Icons.play_arrow_rounded,
                    onTap: () => playFrom(context, list, 0, shuffle: false),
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
      listenable: app,
      builder: (BuildContext context, Widget? child) {
        final Widget? gate = libraryGate(context);
        if (gate != null) return gate;
        final List<SongModel> list = app.sorted;
        final int? playingId = app.current?.id;
        return Column(
          children: <Widget>[
            _header(context, list),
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
                      onTap: () => playFrom(context, list, i),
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
// 播放清單（我的最愛、最近播放、最常播放、最近新增，加上自己建立的）
// =====================================================================

class PlaylistsTab extends StatelessWidget {
  const PlaylistsTab({super.key});

  Future<void> _create(BuildContext context) async {
    final String? name = await askText(
      context,
      title: '新播放清單',
      hint: '輸入名稱',
      okLabel: '建立',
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
      subtitle: '$count 首歌',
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
    return PlaylistRow(
      cover: CoverMosaic(songs: songs, size: 62, radius: 18),
      title: p.name,
      subtitle: '${songs.length} 首歌',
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
        itemBuilder: (BuildContext c) => const <PopupMenuEntry<String>>[
          PopupMenuItem<String>(value: 'rename', child: Text('重新命名')),
          PopupMenuItem<String>(value: 'delete', child: Text('刪除')),
        ],
      ),
      onTap: () {
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (BuildContext c) => SongListPage(
              title: p.name,
              source: () => app.songsOfPlaylist(p),
              playlist: p,
              emptyText: '還沒有歌曲，到歌曲清單點「⋮」就能加進來',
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
              title: '建立新播放清單',
              titleColor: AppColors.violetSoft,
              subtitle: null,
              onTap: () => _create(context),
            ),
            _smart(
              context,
              icon: Icons.favorite_rounded,
              colors: const <Color>[AppColors.pink, AppColors.rose],
              title: '我的最愛',
              count: app.favouriteSongs.length,
              source: () => app.favouriteSongs,
              emptyText: '還沒有最愛的歌，點歌曲旁的愛心就會出現在這裡',
            ),
            _smart(
              context,
              icon: Icons.history_rounded,
              colors: const <Color>[AppColors.cyan, AppColors.violet],
              title: '最近播放',
              count: app.recentSongs.length,
              source: () => app.recentSongs,
              emptyText: '還沒有播放紀錄',
            ),
            _smart(
              context,
              icon: Icons.trending_up_rounded,
              colors: const <Color>[AppColors.amber, AppColors.orange],
              title: '最常播放',
              count: app.mostPlayedSongs.length,
              source: () => app.mostPlayedSongs,
              emptyText: '聽幾首歌之後，這裡會列出你最常聽的',
            ),
            _smart(
              context,
              icon: Icons.auto_awesome_rounded,
              colors: const <Color>[AppColors.violet, AppColors.blue],
              title: '最近新增',
              count: app.recentlyAddedSongs.length,
              source: () => app.recentlyAddedSongs,
              emptyText: '沒有歌曲',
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
              '${group.songs.length} 首歌 · ${group.subtitle}',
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
              subtitle: '${g.songs.length} 首歌',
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
        return ListView.builder(
          key: const PageStorageKey<String>('folders'),
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          itemExtent: 82,
          itemCount: list.length,
          itemBuilder: (BuildContext context, int i) {
            final LibGroup g = list[i];
            final String where =
                g.subtitle.replaceFirst('/storage/emulated/0', '內部儲存空間');
            return PlaylistRow(
              cover: const IconCover(
                size: 58,
                icon: Icons.folder_rounded,
                colors: <Color>[AppColors.amber, AppColors.orange],
                radius: 16,
              ),
              title: g.name,
              subtitle: '${g.songs.length} 首歌 · $where',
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
