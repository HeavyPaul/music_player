// 這個檔案管「接下來播放」頁面：看得到現在這首，以及接下來會依序播哪些歌。
// 可以拖曳排序、移除、點一下直接跳去播。

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'controller.dart';
import 'i18n.dart';
import 'queue_model.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

void openQueue(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const QueuePage()),
  );
}

class QueuePage extends StatelessWidget {
  const QueuePage({super.key});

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
              final List<QEntry> up = app.upcoming;
              return Column(
                children: <Widget>[
                  _bar(context, up.length),
                  _nowPlaying(context),
                  _label(context, up.length),
                  Expanded(
                    child: up.isEmpty ? _empty(context) : _list(context, up),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, int upCount) {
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
              context.tr('queue_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (upCount > 0)
            TextButton.icon(
              onPressed: () {
                final int n = app.clearUpcoming();
                showToast(context, context.trn('toast_queue_cleared', n));
              },
              icon: const Icon(
                Icons.clear_all_rounded,
                color: AppColors.pink,
                size: 22,
              ),
              label: Text(
                context.tr('queue_clear'),
                style: const TextStyle(
                  color: AppColors.pink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _nowPlaying(BuildContext context) {
    final QEntry? e = app.currentEntry;
    final SongModel? s = app.current;
    if (e == null || s == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.line),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: <Widget>[
              CoverArt(id: s.id, size: 56, radius: 14),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      context.tr('now_playing'),
                      style: const TextStyle(
                        color: AppColors.pink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      app.entryTitle(e),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      artistOf(s),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMid,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const PlayPauseButton(size: 46),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context, int n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
      child: Row(
        children: <Widget>[
          Text(
            context.tr('queue_next_up'),
            style: const TextStyle(
              color: AppColors.textHi,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 8),
          if (n > 0)
            Text(
              context.trn('n_songs', n),
              style: const TextStyle(color: AppColors.textLow, fontSize: 13),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: n > 1
                ? Text(
                    context.tr('queue_drag_hint'),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textLow,
                      fontSize: 12,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) {
    return EmptyState(
      icon: Icons.queue_music_rounded,
      title: context.tr('queue_empty_title'),
      message: context.tr('queue_empty_msg'),
    );
  }

  Widget _list(BuildContext context, List<QEntry> up) {
    final double bottom = MediaQuery.of(context).padding.bottom;
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: EdgeInsets.only(bottom: 24.0 + bottom),
      itemCount: up.length,
      onReorder: (int oldIndex, int newIndex) {
        int target = newIndex;
        if (target > oldIndex) target -= 1;
        app.moveUpcoming(oldIndex, target);
      },
      itemBuilder: (BuildContext c, int i) {
        return _QueueRow(key: ValueKey<int>(up[i].uid), entry: up[i], index: i);
      },
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({super.key, required this.entry, required this.index});

  final QEntry entry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final SongModel? s = app.songById(entry.songId);
    if (s == null) return const SizedBox(height: 0);
    String sub = artistOf(s);
    if (entry.isClip) {
      sub = '${context.tr('clip_label')} · ${s.title}';
    }
    return SizedBox(
      height: 66,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => app.jumpToEntry(entry.uid),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 0, 0),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 24,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      color: AppColors.textLow,
                      fontSize: 13,
                    ),
                  ),
                ),
                CoverArt(id: s.id, size: 46, radius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        app.entryTitle(entry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: <Widget>[
                          if (entry.isUser)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x33F472B6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                context.tr('badge_queued'),
                                style: const TextStyle(
                                  color: AppColors.pink,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textLow,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.tr('queue_remove'),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.textLow,
                    size: 22,
                  ),
                  onPressed: () => app.removeUpcoming(index),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(4, 12, 16, 12),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: AppColors.textMid,
                      size: 26,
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
