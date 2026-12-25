// 這個檔案管「影片分頁」：手機裡的影片清單（縮圖、片名、長度、大小）。
// 點一部影片就會開啟全螢幕播放頁（video_player_page.dart）。

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'bg_job.dart';
import 'config.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'video_merge_ui.dart';
import 'util.dart';
import 'video_library.dart';
import 'video_player_page.dart';
import 'widgets.dart';

void openVideo(BuildContext context, List<VideoItem> list, int index) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext c) => VideoPlayerPage(items: list, index: index),
    ),
  );
}

/// 影片清單單獨一頁：上面有返回鍵，下面就是影片清單（從「活動」點新影片會跳到這裡）。
class VideosPage extends StatelessWidget {
  const VideosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textHi, size: 20),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Text(
                      context.tr('media_videos'),
                      style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const Expanded(child: VideosSection()),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「影片」整個區塊（標題列下面的內容）。
class VideosSection extends StatefulWidget {
  const VideosSection({super.key});

  @override
  State<VideosSection> createState() => _VideosSectionState();
}

class _VideosSectionState extends State<VideosSection> with WidgetsBindingObserver {
  /// 長按影片後的多選：選了哪些。
  bool _selecting = false;
  final Set<int> _picked = <int>{};

  /// 多選時，和已選的影片格式不一樣（不能合併）的影片會變灰、點不了。
  /// 想一次刪掉不同格式的影片時，可以按「全部顯示」先關掉。
  bool _sameOnly = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!videos.loaded && !videos.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        videos.load();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 從手機設定改完權限回來，影片清單自己重新讀一次，不用再按「再試一次」。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && (videos.denied || videos.limited)) {
      unawaited(videos.load(silent: true));
    }
  }

  void _toggle(int id) {
    setState(() {
      if (!_picked.remove(id)) _picked.add(id);
    });
    _probeMerge();
  }

  void _startSelect(int id) {
    setState(() {
      _selecting = true;
      _picked.add(id);
    });
    _probeMerge();
  }

  void _exitSelect() {
    videoFormats.stop();
    setState(() {
      _selecting = false;
      _sameOnly = true;
      _picked.clear();
    });
  }

  /// 已經選了影片：到背景讀所有影片的格式（已選的先讀），讀到的才知道誰要變灰。
  void _probeMerge() {
    if (!kNativeEnabled || !_selecting || !_sameOnly || _picked.isEmpty) return;
    final List<VideoItem> picked = _pickedList();
    final List<VideoItem> rest = <VideoItem>[
      for (final VideoItem v in videos.items)
        if (!_picked.contains(v.id)) v,
    ];
    unawaited(videoFormats.probe(<VideoItem>[...picked, ...rest]));
  }

  /// 第一支選的影片：其他影片要跟它的格式一樣才能一起合併。
  VideoItem? _firstPicked() {
    if (_picked.isEmpty) return null;
    final int id = _picked.first;
    for (final VideoItem v in videos.items) {
      if (v.id == id) return v;
    }
    return null;
  }

  /// 這支影片要不要變灰（和已選的影片格式不同，合不起來，所以點不了）。
  /// 還沒讀到格式的影片先讓它可以點；真的合併前，原生那邊還會再檢查一次。
  bool _greyed(VideoItem v) {
    if (!_selecting || !_sameOnly || _picked.isEmpty || _picked.contains(v.id)) return false;
    final VideoItem? first = _firstPicked();
    if (first == null) return false;
    final String? want = videoFormats.keyOf(first);
    final String? mine = videoFormats.keyOf(v);
    if (want == null || want.isEmpty || mine == null) return false;
    return mine != want;
  }

  /// 已選的影片裡，有沒有「確定」格式不同的（還沒讀到的不算）。
  bool _pickedMixed() {
    String? want;
    for (final VideoItem v in _pickedList()) {
      final String? k = videoFormats.keyOf(v);
      if (k == null) continue;
      if (want == null) {
        want = k;
      } else if (k != want) {
        return true;
      }
    }
    return false;
  }

  List<VideoItem> _pickedList() =>
      <VideoItem>[for (final VideoItem v in videos.items) if (_picked.contains(v.id)) v];

  Future<void> _deletePicked() async {
    final List<VideoItem> list = _pickedList();
    if (list.isEmpty) return;
    final bool yes = await askConfirm(
      context,
      title: context.tr('video_del_title'),
      message: list.length == 1
          ? context.tr('video_del_msg', <String, String>{'name': list.first.title})
          : context.trn('n_selected', list.length),
      okLabel: context.tr('delete'),
    );
    if (!yes || !mounted) return;
    final MediaOutcome r = await nativeTools.deleteVideos(<int>[for (final VideoItem v in list) v.id]);
    if (!mounted) return;
    if (r == MediaOutcome.ok) {
      for (final VideoItem v in list) {
        await videos.forgetVideo(v);
      }
      if (mounted) {
        _exitSelect();
        showToast(context, context.tr('video_deleted'));
      }
    } else if (r == MediaOutcome.unsupported) {
      showToast(context, context.tr('video_del_unsupported'));
    } else if (r == MediaOutcome.error) {
      showToast(context, context.tr('del_failed'));
    }
  }

  Future<void> _mergePicked() async {
    if (_pickedMixed()) {
      showToast(context, context.tr('vmerge_mixed'));
      return;
    }
    final bool started = await mergeVideosFlow(context, _pickedList());
    if (started && mounted) _exitSelect();
  }

  Widget _selectHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textHi),
            onPressed: _exitSelect,
          ),
          Text(
            context.trn('n_selected', _picked.length),
            style: const TextStyle(color: AppColors.textHi, fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  /// 選取的時候，標題下面的一行說明：不能合併的影片為什麼變灰，以及怎麼全部顯示。
  Widget _sameBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              context.tr(_sameOnly ? 'vmerge_grey_hint' : 'vmerge_all_hint'),
              style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.3),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() => _sameOnly = !_sameOnly);
              _probeMerge();
            },
            child: Text(context.tr(_sameOnly ? 'vmerge_show_all' : 'vmerge_grey_on')),
          ),
        ],
      ),
    );
  }

  Widget _selectBar(BuildContext context) {
    final bool on = _picked.isNotEmpty;
    Widget button(IconData icon, String label, bool enabled, VoidCallback tap) {
      return Expanded(
        child: InkWell(
          onTap: enabled ? tap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Opacity(
              opacity: enabled ? 1.0 : 0.35,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, color: AppColors.textHi),
                  const SizedBox(height: 4),
                  Text(label, style: const TextStyle(color: AppColors.textMid, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            button(Icons.merge_type_rounded, context.tr('sel_merge'), _picked.length >= 2, _mergePicked),
            button(Icons.delete_outline_rounded, context.tr('delete'), on, _deletePicked),
          ],
        ),
      ),
    );
  }

  Widget _limitedBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(color: AppColors.glass, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: <Widget>[
          const Icon(Icons.info_outline_rounded, color: AppColors.amber, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.tr('video_limited_msg'),
              style: const TextStyle(color: AppColors.textMid, fontSize: 12.5, height: 1.35),
            ),
          ),
          TextButton(
            onPressed: () => unawaited(openAppSettings()),
            child: Text(context.tr('video_perm_allow')),
          ),
        ],
      ),
    );
  }

  String _sortLabel(BuildContext context, VideoSort m) {
    switch (m) {
      case VideoSort.added:
        return context.tr('video_sort_added');
      case VideoSort.title:
        return context.tr('video_sort_title');
      case VideoSort.duration:
        return context.tr('video_sort_duration');
      case VideoSort.size:
        return context.tr('video_sort_size');
    }
  }

  Widget _header(BuildContext context, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
      child: Row(
        children: <Widget>[
          Text(
            context.trn('n_videos', count),
            style: const TextStyle(color: AppColors.textMid, fontSize: 13.5),
          ),
          const Spacer(),
          PopupMenuButton<VideoSort>(
            color: AppColors.surface,
            onSelected: videos.setSort,
            itemBuilder: (BuildContext c) => <PopupMenuEntry<VideoSort>>[
              for (final VideoSort m in VideoSort.values)
                PopupMenuItem<VideoSort>(
                  value: m,
                  child: Text(_sortLabel(c, m)),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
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
                    _sortLabel(context, videos.sortMode),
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
    );
  }

  Future<void> _videoMenu(BuildContext context, VideoItem v) {
    return showAppSheet<void>(
      context,
      (BuildContext c) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
            child: Text(
              v.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          MenuRow(
            icon: Icons.share_outlined,
            label: c.tr('menu_share'),
            onTap: () async {
              Navigator.of(c).pop();
              final bool ok = await nativeTools.shareVideo(v.id, v.title);
              if (!ok && context.mounted) {
                showToast(context, context.tr('video_share_failed'));
              }
            },
          ),
          MenuRow(
            icon: Icons.checklist_rounded,
            label: c.tr('select'),
            onTap: () {
              Navigator.of(c).pop();
              _startSelect(v.id);
            },
          ),
          MenuRow(
            icon: Icons.merge_type_rounded,
            label: c.tr('sel_merge'),
            onTap: () {
              Navigator.of(c).pop();
              _startSelect(v.id);
              if (context.mounted) showToast(context, context.tr('vmerge_need_two'));
            },
          ),
          MenuRow(
            icon: Icons.info_outline_rounded,
            label: c.tr('menu_video_info'),
            onTap: () {
              Navigator.of(c).pop();
              unawaited(_showVideoInfo(v));
            },
          ),
          MenuRow(
            icon: Icons.edit_outlined,
            label: c.tr('rename'),
            onTap: () async {
              Navigator.of(c).pop();
              final String? name = await askText(
                context,
                title: context.tr('rename'),
                initial: v.title,
                hint: context.tr('name_hint'),
                okLabel: context.tr('save'),
                maxLength: 80,
              );
              if (name != null) await videos.renameVideo(v, name);
            },
          ),
          MenuRow(
            icon: Icons.delete_outline_rounded,
            label: c.tr('delete'),
            onTap: () async {
              Navigator.of(c).pop();
              final bool yes = await askConfirm(
                context,
                title: context.tr('video_del_title'),
                message: context.tr('video_del_msg', <String, String>{'name': v.title}),
                okLabel: context.tr('delete'),
              );
              if (!yes || !context.mounted) return;
              final MediaOutcome r = await nativeTools.deleteVideos(<int>[v.id]);
              if (!context.mounted) return;
              if (r == MediaOutcome.ok) {
                await videos.forgetVideo(v);
                if (context.mounted) showToast(context, context.tr('video_deleted'));
              } else if (r == MediaOutcome.unsupported) {
                showToast(context, context.tr('video_del_unsupported'));
              } else if (r == MediaOutcome.error) {
                showToast(context, context.tr('del_failed'));
              }
            },
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _infoLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: const TextStyle(color: AppColors.textLow, fontSize: 12)),
          const SizedBox(height: 2),
          SelectableText(value, style: const TextStyle(color: AppColors.textHi, fontSize: 14.5)),
        ],
      ),
    );
  }

  Future<void> _showVideoInfo(VideoItem v) {
    final String size = v.width > 0 && v.height > 0 ? '${v.width} × ${v.height}' : '-';
    return showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          ctx.tr('menu_video_info'),
          style: const TextStyle(color: AppColors.textHi, fontSize: 18, fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _infoLine(ctx.tr('info_title'), v.title),
              _infoLine(ctx.tr('info_length'), fmtMs(v.durationMs)),
              _infoLine(ctx.tr('info_size'), fmtBytes(v.sizeBytes)),
              _infoLine(ctx.tr('info_resolution'), size),
              _infoLine(ctx.tr('info_path'), v.path),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              ctx.tr('close'),
              style: const TextStyle(color: AppColors.pink, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _record() async {
    final String r = await nativeTools.recordVideo();
    if (!mounted) return;
    if (r == 'ok' || r == 'ok_cam') {
      showToast(context, context.tr(r == 'ok' ? 'video_saved' : 'video_saved_cam'));
      await videos.load(silent: true);
      // 手機通常要再過一下子才讀完新影片的長度和縮圖，所以稍後再看一次。
      Timer(const Duration(seconds: 3), () => unawaited(videos.load(silent: true)));
    } else if (r == 'error') {
      showToast(context, context.tr('video_rec_failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _exitSelect();
      },
      child: _stack(context),
    );
  }

  Widget _stack(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(child: _content(context)),
        if (_selecting) Positioned(left: 0, right: 0, bottom: 0, child: _selectBar(context)),
        if (kNativeEnabled && !_selecting)
          Positioned(
            right: 16,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: _record,
                  backgroundColor: AppColors.pink,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.videocam_rounded),
                  label: Text(context.tr('video_record')),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _content(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[videos, videoFormats]),
      builder: (BuildContext context, Widget? child) {
        if (videos.items.isEmpty &&
            !videos.denied &&
            videos.error == null &&
            (videos.loading || !videos.loaded)) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.pink),
          );
        }
        if (videos.denied) {
          return EmptyState(
            icon: Icons.video_library_outlined,
            title: context.tr('video_perm_title'),
            message: context.tr('video_perm_msg'),
            primaryLabel: context.tr('video_perm_allow'),
            primaryIcon: Icons.settings_rounded,
            onPrimary: openAppSettings,
            secondaryLabel: context.tr('perm_retry'),
            onSecondary: videos.load,
          );
        }
        if (videos.error != null && videos.items.isEmpty) {
          return EmptyState(
            icon: Icons.error_outline_rounded,
            title: context.tr('video_error_title'),
            message: videos.error,
            primaryLabel: context.tr('retry'),
            onPrimary: videos.load,
          );
        }
        if (videos.items.isEmpty) {
          return EmptyState(
            icon: Icons.movie_outlined,
            title: context.tr('video_none_title'),
            message: context.tr('video_none_msg'),
            primaryLabel: context.tr('rescan'),
            onPrimary: videos.load,
          );
        }
        final List<VideoItem> list = videos.items;
        return Column(
          children: <Widget>[
            if (_selecting) _selectHeader(context) else _header(context, list.length),
            if (_selecting && kNativeEnabled) _sameBar(context),
            if (videos.limited && !_selecting) _limitedBanner(context),
            if (!_selecting) const BgJobBanner(kind: BgJobKind.video),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.pink,
                backgroundColor: AppColors.surface,
                onRefresh: () => videos.load(silent: true),
                child: ListView.builder(
                  key: const PageStorageKey<String>('videos'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(bottom: _selecting ? 84 : (kNativeEnabled ? 150 : 8)),
                  itemExtent: 84,
                  itemCount: list.length,
                  itemBuilder: (BuildContext context, int i) {
                    final VideoItem v = list[i];
                    return VideoRow(
                      item: v,
                      selecting: _selecting,
                      selected: _picked.contains(v.id),
                      greyed: _greyed(v),
                      onTap: _selecting ? () => _toggle(v.id) : () => openVideo(context, list, i),
                      onLongPress: kNativeEnabled ? () => _startSelect(v.id) : null,
                      onMore: kNativeEnabled && !_selecting ? () => _videoMenu(context, v) : null,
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

String _resolutionLabel(VideoItem v) {
  final int s = min(v.width, v.height);
  if (s <= 0) return '';
  if (s >= 2000) return '4K';
  if (s >= 1400) return '2K';
  if (s >= 1000) return '1080p';
  if (s >= 700) return '720p';
  return '${s}p';
}

class VideoRow extends StatelessWidget {
  const VideoRow({
    super.key,
    required this.item,
    required this.onTap,
    this.onMore,
    this.onLongPress,
    this.selecting = false,
    this.selected = false,
    this.greyed = false,
  });

  final VideoItem item;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final VoidCallback? onLongPress;
  final bool selecting;
  final bool selected;

  /// 不能和已選的影片合併：整列變淡，而且點不了。
  final bool greyed;

  @override
  Widget build(BuildContext context) {
    final List<String> bits = <String>[
      if (item.folder.isNotEmpty) item.folder,
      if (item.sizeBytes > 0) fmtBytes(item.sizeBytes),
      if (_resolutionLabel(item).isNotEmpty) _resolutionLabel(item),
    ];
    return SizedBox(
      height: 84,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: greyed ? null : onTap,
          onLongPress: greyed ? null : onLongPress,
          child: Opacity(
            opacity: greyed ? 0.32 : 1.0,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
              child: Row(
                children: <Widget>[
                  if (selecting)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Icon(
                        selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        color: selected ? AppColors.pink : AppColors.textLow,
                      ),
                    ),
                  VideoThumb(item: item),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textHi,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          bits.join(' · '),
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
                  if (onMore != null)
                    IconButton(
                      icon: const Icon(Icons.more_vert_rounded, color: AppColors.textMid),
                      onPressed: onMore,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VideoThumb extends StatefulWidget {
  const VideoThumb({super.key, required this.item});

  final VideoItem item;

  @override
  State<VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<VideoThumb> {
  static const int _w = 320;
  static const int _h = 180;
  Uint8List? _bytes;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _bytes = videos.peekThumb(widget.item.id, _w, _h);
    if (_bytes == null) _load();
  }

  @override
  void didUpdateWidget(VideoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _token += 1; // 舊影片還在載入的縮圖作廢，不要蓋到新的
      _bytes = videos.peekThumb(widget.item.id, _w, _h);
      if (_bytes == null) _load();
    }
  }

  Future<void> _load() async {
    _token += 1;
    final int token = _token;
    final Uint8List? b = await videos.thumb(widget.item.id, _w, _h);
    if (!mounted || token != _token) return;
    setState(() {
      _bytes = b;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Uint8List? b = _bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 112,
        height: 63,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (b != null)
              Image.memory(b, fit: BoxFit.cover, gaplessPlayback: true)
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      hueColor(widget.item.id, lightness: 0.30),
                      hueColor(widget.item.id + 90, lightness: 0.22),
                    ],
                  ),
                ),
                child: const Center(
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: Color(0xAAFFFFFF),
                    size: 28,
                  ),
                ),
              ),
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xB3000000),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  fmtMs(widget.item.durationMs),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
