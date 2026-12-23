// 這個檔案管「彈出的東西」：提示訊息、輸入名稱的對話框、
// 歌曲選單、加入播放清單、播放佇列、歌曲資訊。

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'controller.dart';
import 'theme.dart';

void showToast(BuildContext context, String message) {
  if (!context.mounted) return;
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(
        16.0,
        0.0,
        16.0,
        app.current == null ? 16.0 : 104.0,
      ),
      duration: const Duration(seconds: 2),
    ),
  );
}

/// 跳出一個輸入文字的對話框。按取消會回傳 null。
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  String okLabel = '確定',
}) {
  final TextEditingController controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (BuildContext ctx) {
      return AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.textHi,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          style: const TextStyle(color: AppColors.textHi),
          cursorColor: AppColors.pink,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: AppColors.textLow),
            counterStyle: const TextStyle(color: AppColors.textLow),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: AppColors.line),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: AppColors.pink),
            ),
          ),
          onSubmitted: (String v) => Navigator.of(ctx).pop(v),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              '取消',
              style: TextStyle(color: AppColors.textMid),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(
              okLabel,
              style: const TextStyle(
                color: AppColors.pink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    },
  );
}

Future<void> renamePlaylistFlow(BuildContext context, UserPlaylist p) async {
  final String? name = await askText(
    context,
    title: '重新命名',
    initial: p.name,
    hint: '輸入名稱',
    okLabel: '儲存',
  );
  if (name == null || name.trim().isEmpty) return;
  app.renamePlaylist(p, name);
}

/// 回傳 true 代表已經刪除。
Future<bool> confirmDeletePlaylist(BuildContext context, UserPlaylist p) async {
  final bool? yes = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) {
      return AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          '刪除播放清單？',
          style: TextStyle(
            color: AppColors.textHi,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          '「${p.name}」會被刪除，裡面的歌曲檔案不會受到影響。',
          style: const TextStyle(color: AppColors.textMid),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              '取消',
              style: TextStyle(color: AppColors.textMid),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              '刪除',
              style: TextStyle(
                color: AppColors.rose,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    },
  );
  if (yes == true) {
    app.deletePlaylist(p);
    return true;
  }
  return false;
}

// ---------------------------------------------------------------------
// 底部選單的共用外框
// ---------------------------------------------------------------------

Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      final double bottom = MediaQuery.of(sheetContext).padding.bottom;
      return Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: builder(sheetContext),
        ),
      );
    },
  );
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 10, bottom: 12),
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0x4DFFFFFF),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.song});

  final SongModel song;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Row(
        children: <Widget>[
          CoverArt(id: song.id, size: 54, radius: 14),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  artistOf(song),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color c = color ?? AppColors.textHi;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
        child: Row(
          children: <Widget>[
            Icon(icon, color: c, size: 24),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// 歌曲選單（點歌曲右邊的「⋮」）
// ---------------------------------------------------------------------

Future<void> showSongMenu(
  BuildContext context,
  SongModel song, {
  UserPlaylist? inPlaylist,
}) {
  final bool fav = app.isFav(song.id);
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const _SheetHandle(),
        _SheetHeader(song: song),
        const Divider(height: 1, color: AppColors.line),
        const SizedBox(height: 4),
        _MenuRow(
          icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: fav ? AppColors.pink : null,
          label: fav ? '從我的最愛移除' : '加入我的最愛',
          onTap: () {
            app.toggleFav(song);
            Navigator.of(sheetContext).pop();
          },
        ),
        _MenuRow(
          icon: Icons.playlist_add_rounded,
          label: '加入播放清單',
          onTap: () {
            Navigator.of(sheetContext).pop();
            showAddToPlaylist(context, song);
          },
        ),
        if (inPlaylist != null)
          _MenuRow(
            icon: Icons.playlist_remove_rounded,
            label: '從這個播放清單移除',
            onTap: () {
              app.removeFromPlaylist(inPlaylist, song);
              Navigator.of(sheetContext).pop();
            },
          ),
        _MenuRow(
          icon: Icons.info_outline_rounded,
          label: '歌曲資訊',
          onTap: () {
            Navigator.of(sheetContext).pop();
            showSongInfo(context, song);
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  });
}

// ---------------------------------------------------------------------
// 加入播放清單
// ---------------------------------------------------------------------

Future<void> showAddToPlaylist(BuildContext context, SongModel song) {
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext ctx, Widget? child) {
        final List<UserPlaylist> lists = app.playlists;
        final double maxH = MediaQuery.of(ctx).size.height * 0.7;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _SheetHandle(),
              const Padding(
                padding: EdgeInsets.fromLTRB(22, 2, 22, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '加入播放清單',
                    style: TextStyle(
                      color: AppColors.textHi,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              _MenuRow(
                icon: Icons.add_rounded,
                color: AppColors.violetSoft,
                label: '建立新播放清單',
                onTap: () async {
                  final String? name = await askText(
                    context,
                    title: '新播放清單',
                    hint: '輸入名稱',
                    okLabel: '建立',
                  );
                  if (name == null || name.trim().isEmpty) return;
                  final UserPlaylist created = app.createPlaylist(name);
                  app.addToPlaylist(created, song);
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  showToast(context, '已加入「${created.name}」');
                },
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: lists.length,
                  itemBuilder: (BuildContext c, int i) {
                    final UserPlaylist p = lists[i];
                    return _MenuRow(
                      icon: Icons.queue_music_rounded,
                      label: '${p.name}（${p.songIds.length}）',
                      onTap: () {
                        final bool added = app.addToPlaylist(p, song);
                        Navigator.of(sheetContext).pop();
                        showToast(
                          context,
                          added
                              ? '已加入「${p.name}」'
                              : '這首歌已經在「${p.name}」裡了',
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  });
}

// ---------------------------------------------------------------------
// 播放佇列
// ---------------------------------------------------------------------

Future<void> showQueueSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    (BuildContext sheetContext) => const _QueueSheet(),
  );
}

class _QueueSheet extends StatefulWidget {
  const _QueueSheet();

  @override
  State<_QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends State<_QueueSheet> {
  static const double _row = 64;
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    final List<SongModel> q = app.queue;
    final SongModel? cur = app.current;
    int index = 0;
    if (cur != null) {
      index = q.indexWhere((SongModel s) => s.id == cur.id);
      if (index < 0) index = 0;
    }
    _scroll = ScrollController(
      initialScrollOffset: max(0.0, index * _row - _row * 2),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double h = MediaQuery.of(context).size.height * 0.68;
    return SizedBox(
      height: h,
      child: Column(
        children: <Widget>[
          const _SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 2, 22, 8),
            child: Row(
              children: <Widget>[
                const Text(
                  '播放佇列',
                  style: TextStyle(
                    color: AppColors.textHi,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${app.queue.length} 首',
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: app,
              builder: (BuildContext ctx, Widget? child) {
                final List<SongModel> q = app.queue;
                final SongModel? cur = app.current;
                return ListView.builder(
                  controller: _scroll,
                  itemExtent: _row,
                  itemCount: q.length,
                  itemBuilder: (BuildContext c, int i) {
                    final SongModel s = q[i];
                    final bool playing = cur != null && cur.id == s.id;
                    return InkWell(
                      onTap: () {
                        app.jumpTo(i);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          children: <Widget>[
                            CoverArt(id: s.id, size: 46, radius: 12),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: playing
                                          ? AppColors.pink
                                          : AppColors.textHi,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    artistOf(s),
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
                            if (playing)
                              const Icon(
                                Icons.graphic_eq_rounded,
                                color: AppColors.pink,
                                size: 22,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// 歌曲資訊
// ---------------------------------------------------------------------

Widget _infoLine(String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(color: AppColors.textLow, fontSize: 12),
        ),
        const SizedBox(height: 2),
        SelectableText(
          value,
          style: const TextStyle(color: AppColors.textHi, fontSize: 14.5),
        ),
      ],
    ),
  );
}

Future<void> showSongInfo(BuildContext context, SongModel song) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) {
      return AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          '歌曲資訊',
          style: TextStyle(
            color: AppColors.textHi,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _infoLine('標題', song.title),
              _infoLine('演出者', artistOf(song)),
              _infoLine('專輯', albumOf(song)),
              _infoLine(
                '長度',
                fmtDuration(Duration(milliseconds: durationMs(song))),
              ),
              _infoLine('檔案位置', song.data),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              '關閉',
              style: TextStyle(
                color: AppColors.pink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    },
  );
}
