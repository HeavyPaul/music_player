// 這個檔案管「彈出的東西」：提示訊息、輸入文字的對話框、
// 歌曲選單、加入播放清單、歌曲資訊。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'fx_ui.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'queue_page.dart';
import 'segment_ui.dart';
import 'ringtone_ui.dart';
import 'song_edit_ui.dart';
import 'theme.dart';

void showToast(
  BuildContext context,
  String message, {
  bool queueLink = false,
  String? actionLabel,
  VoidCallback? onAction,
  double? aboveY,
  bool keep = false,
}) {
  // 浮出的提示框已經拿掉（結果都記在「活動」裡）；只有 keep: true 的（重複播放、隨機播放）才會顯示。
  if (!keep) return;
  if (!context.mounted) return;
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  // 要有「待播清單」捷徑時，先把 Navigator 和文字拿好（之後原本的頁面可能已經關了）。
  final NavigatorState? navigator =
      queueLink ? Navigator.maybeOf(context) : null;
  final String linkLabel = context.tr('queue_title');
  messenger.hideCurrentSnackBar();
  // 提示放在畫面上方（不會蓋住下面的按鈕），小小一條、半透明深色。
  final MediaQueryData mq = MediaQuery.of(context);
  messenger.showSnackBar(
    SnackBar(
      content: Align(
        alignment: Alignment.topCenter,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xE61E2140),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.line),
            boxShadow: const <BoxShadow>[
              BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 4)),
            ],
          ),
          child: Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textHi, fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: EdgeInsets.fromLTRB(
        28.0,
        0.0,
        28.0,
        // 鍵盤打開時，Scaffold 會把提示往上推一個鍵盤的高度，所以要先扣掉，不然會跑到畫面外。
        // aboveY：提示的下緣放在螢幕上這個高度的上面一點點（例如播放頁，剛好在播放按鈕那一排上面）。
        aboveY != null
            ? (mq.size.height - aboveY + 10.0).clamp(16.0, 4000.0).toDouble()
            : (mq.size.height - mq.padding.top - 230.0 - mq.padding.bottom - mq.viewInsets.bottom)
                .clamp(16.0, 4000.0)
                .toDouble(),
      ),
      duration: Duration(milliseconds: (navigator == null && onAction == null) ? 1800 : 4500),
      action: onAction != null
          ? SnackBarAction(
              label: actionLabel ?? '',
              textColor: AppColors.pink,
              onPressed: onAction,
            )
          : navigator == null
          ? null
          : SnackBarAction(
              label: linkLabel,
              textColor: AppColors.pink,
              onPressed: () {
                navigator.push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext c) => const QueuePage(),
                  ),
                );
              },
            ),
    ),
  );
}

/// 跳出一個輸入文字的對話框。按取消會回傳 null。
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  String? okLabel,
  TextInputType? keyboard,
  int maxLength = 40,
}) {
  final TextEditingController controller = TextEditingController(text: initial);
  final String ok = okLabel ?? context.tr('ok');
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
          maxLength: maxLength,
          keyboardType: keyboard,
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
            child: Text(
              ctx.tr('cancel'),
              style: const TextStyle(color: AppColors.textMid),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(
              ok,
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
    title: context.tr('rename'),
    initial: p.name,
    hint: context.tr('name_hint'),
    okLabel: context.tr('save'),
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
        title: Text(
          ctx.tr('delete_playlist_title'),
          style: const TextStyle(
            color: AppColors.textHi,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          ctx.tr('delete_playlist_msg', <String, String>{'name': p.name}),
          style: const TextStyle(color: AppColors.textMid),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              ctx.tr('cancel'),
              style: const TextStyle(color: AppColors.textMid),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              ctx.tr('delete'),
              style: const TextStyle(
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

/// 通用的確認視窗。按下確定回傳 true。
Future<bool> askConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String okLabel,
}) async {
  final bool? yes = await showDialog<bool>(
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
        content: Text(
          message,
          style: const TextStyle(color: AppColors.textMid),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              ctx.tr('cancel'),
              style: const TextStyle(color: AppColors.textMid),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              okLabel,
              style: const TextStyle(
                color: AppColors.rose,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    },
  );
  return yes == true;
}

/// 把一首歌分享給別的 App（LINE、藍牙、雲端硬碟…）。
Future<void> shareSongFlow(BuildContext context, SongModel song) async {
  final bool ok = await nativeTools.share(song.id, song.title);
  if (!ok && context.mounted) {
    showToast(context, context.tr('share_failed'));
  }
}

/// 確認之後，把歌移到「最近刪除」。回傳有沒有真的刪掉。
Future<bool> deleteSongsFlow(BuildContext context, List<SongModel> songs) async {
  if (songs.isEmpty) return false;
  final bool yes = await askConfirm(
    context,
    title: context.tr('del_title'),
    message: songs.length == 1
        ? context.tr('del_msg_1', <String, String>{'name': songs.first.title})
        : context.trn('del_msg', songs.length),
    okLabel: context.tr('delete'),
  );
  if (!yes) return false;
  final MediaOutcome r = await app.trashSongs(songs);
  if (!context.mounted) return r == MediaOutcome.ok;
  switch (r) {
    case MediaOutcome.ok:
      showToast(context, context.trn('del_done', songs.length));
      return true;
    case MediaOutcome.cancel:
      return false;
    case MediaOutcome.unsupported:
      showToast(context, context.tr('del_unsupported'));
      return false;
    case MediaOutcome.error:
      showToast(context, context.tr('del_failed'));
      return false;
  }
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

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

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

/// 底部選單的標題。
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 2, 22, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.textHi,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class SheetSongHeader extends StatelessWidget {
  const SheetSongHeader({super.key, required this.song});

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

class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final Widget? trailing;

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
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// 「播放下一首」和「加到佇列」
// ---------------------------------------------------------------------

/// 接在現在這首後面播。連按好幾次會依序排成下一首、下下一首…
Future<void> queueNextFlow(BuildContext context, List<SongModel> songs) async {
  if (songs.isEmpty) return;
  final bool wasEmpty = !app.hasQueue;
  List<SongModel> list = songs;
  bool cut = false;
  if (!wasEmpty) {
    // 免費版同時最多排 kFreeQueueMax 首；放不下的部分要 VIP，這時才跳出提醒。
    final int slots = vip.queueSlotsLeft(app.queuedUp.length);
    if (slots <= 0) {
      requireVip(context, Feature.queue);
      return;
    }
    if (songs.length > slots) {
      list = songs.sublist(0, slots);
      cut = true;
    }
  }
  final int n = await app.playNext(list);
  if (!context.mounted) return;
  if (n == 0) {
    showToast(context, context.tr('cant_play'));
    return;
  }
  if (cut) {
    requireVip(context, Feature.queue);
    return;
  }
  if (wasEmpty) return;
  showToast(context, context.trn('toast_play_next', n), queueLink: true);
}

// ---------------------------------------------------------------------
// 歌曲選單（點歌曲右邊的「⋮」）
// ---------------------------------------------------------------------

Future<void> showSongMenu(
  BuildContext context,
  SongModel song, {
  UserPlaylist? inPlaylist,
  bool fromPlayer = false,
}) {
  final bool fav = app.isFav(song.id);
  // 電台、Podcast（編號是負的）不是手機裡的檔案：只留播放和佇列相關的項目。
  final bool net = song.id <= -1000;
  // 要 VIP 才能用的項目：變灰色並加上小鎖頭，但還是可以點，點了才會提醒。
  final bool queueLocked =
      app.hasQueue && vip.queueSlotsLeft(app.queuedUp.length) <= 0;
  const Widget lockIcon = Icon(
    Icons.lock_outline_rounded,
    color: AppColors.textLow,
    size: 18,
  );
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetSongHeader(song: song),
          const Divider(height: 1, color: AppColors.line),
          const SizedBox(height: 4),
          if (fromPlayer) ...<Widget>[
            ...playbackMenuRows(context, sheetContext),
            const Divider(height: 8, color: AppColors.line),
          ],
          MenuRow(
            icon: Icons.playlist_play_rounded,
            color: queueLocked ? AppColors.textLow : null,
            trailing: queueLocked ? lockIcon : null,
            label: sheetContext.tr('menu_play_next'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              queueNextFlow(context, <SongModel>[song]);
            },
          ),
          MenuRow(
            icon: Icons.queue_music_rounded,
            label: sheetContext.tr('queue_title'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              openQueue(context);
            },
          ),
          if (!net)
            MenuRow(
              icon: Icons.playlist_add_rounded,
            label: sheetContext.tr('menu_add_playlist'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              showAddToPlaylist(context, <SongModel>[song]);
            },
          ),
          if (!net)
            MenuRow(
              icon: Icons.content_cut_rounded,
            label: sheetContext.tr('seg_title'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              segmentForSong(context, song);
            },
          ),
          if (!net)
            MenuRow(
              icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: fav ? AppColors.pink : null,
            label: fav
                ? sheetContext.tr('menu_fav_remove')
                : sheetContext.tr('menu_fav_add'),
            onTap: () {
              app.toggleFav(song);
              Navigator.of(sheetContext).pop();
            },
          ),
          if (inPlaylist != null)
            MenuRow(
              icon: Icons.playlist_remove_rounded,
              label: sheetContext.tr('menu_remove_from_playlist'),
              onTap: () {
                app.removeFromPlaylist(inPlaylist, song);
                Navigator.of(sheetContext).pop();
              },
            ),
          if (kNativeEnabled && !net)
            MenuRow(
              icon: Icons.share_outlined,
              label: sheetContext.tr('menu_share'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                shareSongFlow(context, song);
              },
            ),
          if (kNativeEnabled)
            MenuRow(
              icon: Icons.smart_display_rounded,
              label: sheetContext.tr('menu_youtube'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(openSongOnYoutube(context, song));
              },
            ),
          if (kNativeEnabled && !net)
            MenuRow(
              icon: Icons.ring_volume_rounded,
              label: sheetContext.tr('menu_ringtone'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                ringtoneFlow(context, songId: song.id, title: song.title);
              },
            ),
          if (!net)
            MenuRow(
              icon: Icons.edit_outlined,
            label: sheetContext.tr('edit_info_title'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              unawaited(showEditSong(context, song));
            },
          ),
          if (!net)
            MenuRow(
              icon: Icons.info_outline_rounded,
            label: sheetContext.tr('menu_song_info'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              showSongInfo(context, song);
            },
          ),
          if (kNativeEnabled && !net)
            MenuRow(
              icon: Icons.delete_outline_rounded,
              color: AppColors.rose,
              label: sheetContext.tr('delete'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                deleteSongsFlow(context, <SongModel>[song]);
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  });
}

// ---------------------------------------------------------------------
// 加入播放清單（可以一次加很多首）
// ---------------------------------------------------------------------

Future<void> showAddToPlaylist(
  BuildContext context,
  List<SongModel> songs, {
  VoidCallback? onDone,
}) {
  if (songs.isEmpty) return Future<void>.value();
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
              const SheetHandle(),
              SheetTitle(
                songs.length > 1
                    ? ctx.trn('add_n_to_playlist', songs.length)
                    : ctx.tr('menu_add_playlist'),
              ),
              MenuRow(
                icon: Icons.add_rounded,
                color: AppColors.violetSoft,
                label: ctx.tr('new_playlist_menu'),
                onTap: () async {
                  final String? name = await askText(
                    context,
                    title: ctx.tr('new_playlist_title'),
                    hint: ctx.tr('name_hint'),
                    okLabel: ctx.tr('create'),
                  );
                  if (name == null || name.trim().isEmpty) return;
                  final UserPlaylist created = app.createPlaylist(name);
                  app.addSongsToPlaylist(created, songs);
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  if (context.mounted) {
                    showToast(
                      context,
                      context.tr(
                        'toast_added_to',
                        <String, String>{'name': created.name},
                      ),
                    );
                  }
                  if (onDone != null) onDone();
                },
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: lists.length,
                  itemBuilder: (BuildContext c, int i) {
                    final UserPlaylist p = lists[i];
                    return MenuRow(
                      icon: Icons.queue_music_rounded,
                      label: '${p.name} (${p.songIds.length})',
                      onTap: () {
                        final int added = app.addSongsToPlaylist(p, songs);
                        Navigator.of(sheetContext).pop();
                        final Map<String, String> args = <String, String>{
                          'name': p.name,
                          'n': added.toString(),
                        };
                        String msg;
                        if (added == 0) {
                          msg = context.tr('toast_already_in', args);
                        } else if (added == 1) {
                          msg = context.tr('toast_added_to', args);
                        } else {
                          msg = context.tr('toast_added_n_to', args);
                        }
                        showToast(context, msg);
                        if (onDone != null) onDone();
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
        title: Text(
          ctx.tr('menu_song_info'),
          style: const TextStyle(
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
              _infoLine(ctx.tr('info_title'), song.title),
              _infoLine(ctx.tr('info_artist'), artistOf(song)),
              _infoLine(ctx.tr('info_album'), albumOf(song)),
              _infoLine(
                ctx.tr('info_length'),
                fmtDuration(Duration(milliseconds: durationMs(song))),
              ),
              _infoLine(ctx.tr('info_path'), song.data),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              ctx.tr('close'),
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


/// 用歌名＋歌手去 YouTube 搜「official video」，直接開 YouTube。不下載、不在 App 內播放。
Future<void> openSongOnYoutube(BuildContext context, SongModel song) async {
  final String artist = (song.artist ?? '').trim();
  final String q = <String>[
    song.title,
    if (artist.isNotEmpty && !artist.startsWith('<')) artist,
    'official video',
  ].join(' ');
  final bool ok = await nativeTools.openUrl(
    'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(q)}',
  );
  if (!ok && context.mounted) showToast(context, context.tr('youtube_failed'));
}
