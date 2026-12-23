// 這個檔案管「待播清單」頁面：看得到現在這首，以及你按「播放下一首」排進來的歌。
// 可以拖曳排序、移除、點一下直接跳去播。
// 原本正在播的那份清單（例如「全部歌曲」）不會混進待播清單，
// 而是收在最下面一個可以展開的區塊，待播清單播完之後就接著播它。

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'artwork.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'queue_model.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

void openQueue(BuildContext context) {
  if (!requireVip(context, Feature.queue)) return;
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
              final List<QEntry> queued = app.queuedUp;
              final List<QEntry> rest = app.restUp;
              return Column(
                children: <Widget>[
                  _bar(context, queued.length),
                  _nowPlaying(context),
                  _label(context, queued.length),
                  Expanded(
                    child: (queued.isEmpty && rest.isEmpty)
                        ? _empty(context)
                        : _list(context, queued, rest),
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
                final int n = app.clearQueued();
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

  Widget _list(BuildContext context, List<QEntry> queued, List<QEntry> rest) {
    final double bottom = MediaQuery.of(context).padding.bottom;
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: EdgeInsets.only(bottom: 24.0 + bottom),
      itemCount: queued.length,
      onReorder: (int oldIndex, int newIndex) {
        int target = newIndex;
        if (target > oldIndex) target -= 1;
        app.moveQueued(oldIndex, target);
      },
      footer: _RestSection(queuedEmpty: queued.isEmpty, rest: rest),
      itemBuilder: (BuildContext c, int i) {
        return _QueueRow(
          key: ValueKey<int>(queued[i].uid),
          entry: queued[i],
          index: i,
          reorderable: true,
        );
      },
    );
  }
}

/// 待播清單最多顯示幾首「接著播放的原本清單」，太多就只寫「還有幾首」。
const int _kRestMax = 40;

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    super.key,
    required this.entry,
    required this.index,
    required this.reorderable,
  });

  final QEntry entry;
  final int index;

  /// true＝待播清單裡的歌（有編號、可以拖曳）；false＝接著播放的原本清單。
  final bool reorderable;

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
                    reorderable ? '${index + 1}' : '',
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
                IconButton(
                  tooltip: context.tr('queue_remove'),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.textLow,
                    size: 22,
                  ),
                  onPressed: () => app.removeEntry(entry.uid),
                ),
                if (reorderable)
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
                  )
                else
                  const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 待播清單下面那一塊：沒有排任何歌時的提示，加上可以展開的「接著播放原本的清單」。
class _RestSection extends StatefulWidget {
  const _RestSection({required this.queuedEmpty, required this.rest});

  final bool queuedEmpty;
  final List<QEntry> rest;

  @override
  State<_RestSection> createState() => _RestSectionState();
}

class _RestSectionState extends State<_RestSection> {
  bool _open = false;

  Widget _hint(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.queue_music_rounded,
            color: AppColors.textLow,
            size: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  context.tr('queue_empty_title'),
                  style: const TextStyle(
                    color: AppColors.textHi,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr('queue_empty_msg'),
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, int n) {
    return InkWell(
      onTap: () {
        setState(() {
          _open = !_open;
        });
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 12, 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                context.tr('queue_rest'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textMid,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.trn('n_songs', n),
              style: const TextStyle(color: AppColors.textLow, fontSize: 13),
            ),
            const SizedBox(width: 4),
            Icon(
              _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              color: AppColors.textMid,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<QEntry> rest = widget.rest;
    final int shown = rest.length > _kRestMax ? _kRestMax : rest.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.queuedEmpty) _hint(context),
        if (rest.isNotEmpty) ...<Widget>[
          const Divider(height: 1, color: AppColors.line),
          _header(context, rest.length),
          if (_open) ...<Widget>[
            for (int i = 0; i < shown; i++)
              _QueueRow(
                key: ValueKey<int>(rest[i].uid),
                entry: rest[i],
                index: i,
                reorderable: false,
              ),
            if (rest.length > shown)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
                child: Text(
                  context.tr(
                    'queue_rest_more',
                    <String, String>{'n': '${rest.length - shown}'},
                  ),
                  style: const TextStyle(
                    color: AppColors.textLow,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }
}
