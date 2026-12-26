// 這個檔案管「最近刪除」頁面：看刪掉的歌、還原、或永久刪除。
// 刪掉的歌會放在手機的系統垃圾桶，大約 30 天後手機會自己清掉。

import 'package:flutter/material.dart';

import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';
import 'bg_job.dart' show noteFail;

void openTrash(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const TrashPage()),
  );
}

class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  Future<void> _restore(BuildContext context, List<TrashedSong> list) async {
    final MediaOutcome r = await app.restoreTrashed(list);
    if (!context.mounted) return;
    _report(context, r, context.trn('trash_restored', list.length));
  }

  Future<void> _forever(BuildContext context, List<TrashedSong> list) async {
    if (list.isEmpty) return;
    final bool yes = await askConfirm(
      context,
      title: context.tr('trash_forever_title'),
      message: list.length == 1
          ? context.tr('trash_forever_msg_1')
          : context.trn('trash_forever_msg', list.length),
      okLabel: context.tr('trash_forever'),
    );
    if (!yes || !context.mounted) return;
    final MediaOutcome r = await app.deleteTrashedForever(list);
    if (!context.mounted) return;
    _report(context, r, null);
  }

  void _report(BuildContext context, MediaOutcome r, String? okText) {
    switch (r) {
      case MediaOutcome.ok:
        if (okText != null) showToast(context, okText);
        break;
      case MediaOutcome.cancel:
        break;
      case MediaOutcome.unsupported:
        noteFail(context.tr('del_unsupported'));
        break;
      case MediaOutcome.error:
        noteFail(context.tr('del_failed'));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: app,
            builder: (BuildContext context, Widget? child) {
              final List<TrashedSong> list =
                  List<TrashedSong>.of(app.trashed);
              return Column(
                children: <Widget>[
                  _bar(context, list),
                  Expanded(
                    child: list.isEmpty
                        ? EmptyState(
                            icon: Icons.delete_outline_rounded,
                            title: context.tr('trash_title'),
                            message: context.tr('trash_empty'),
                          )
                        : _list(context, list),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, List<TrashedSong> list) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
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
            child: Text(
              context.tr('trash_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (list.isNotEmpty)
            PopupMenuButton<String>(
              color: AppColors.surface,
              icon: const Icon(Icons.more_vert_rounded, color: AppColors.textMid),
              onSelected: (String v) {
                if (v == 'restore') {
                  _restore(context, list);
                } else if (v == 'forever') {
                  _forever(context, list);
                }
              },
              itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'restore',
                  child: Text(c.tr('trash_restore_all')),
                ),
                PopupMenuItem<String>(
                  value: 'forever',
                  child: Text(c.tr('trash_forever_all')),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<TrashedSong> list) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: <Widget>[
        for (final TrashedSong t in list) _row(context, t, now),
      ],
    );
  }

  Widget _row(BuildContext context, TrashedSong t, int now) {
    final int days = t.daysLeft(now) < 1 ? 1 : t.daysLeft(now);
    final String artist =
        t.artist.isEmpty ? context.tr('unknown_artist') : t.artist;
    final String left = context.trn('trash_left', days);
    return PlaylistRow(
      cover: const IconCover(
        size: 52,
        icon: Icons.music_note_rounded,
        colors: <Color>[AppColors.violet, AppColors.blue],
        radius: 14,
      ),
      title: t.title,
      subtitle: '$artist · $left',
      onTap: () {},
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            tooltip: context.tr('trash_restore'),
            icon: const Icon(Icons.restore_rounded, color: AppColors.cyan),
            onPressed: () => _restore(context, <TrashedSong>[t]),
          ),
          IconButton(
            tooltip: context.tr('trash_forever'),
            icon: const Icon(Icons.delete_forever_rounded, color: AppColors.rose),
            onPressed: () => _forever(context, <TrashedSong>[t]),
          ),
        ],
      ),
    );
  }
}
