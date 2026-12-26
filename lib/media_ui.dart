// 影片頁上面的標籤：影片｜照片｜錄音。照片放在自己的資料夾（Pictures/Soundlight），和影片分開。
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'activity.dart';
import 'config.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'record_ui.dart';
import 'sheets.dart';
import 'trash_files.dart';
import 'theme.dart';
import 'video_ui.dart';
import 'widgets.dart';
import 'bg_job.dart' show noteFail;
import 'util.dart' show prettyName;

/// 影片分頁：最上面三個標籤，下面各放各的內容（用到才建出來）。
class MediaSection extends StatefulWidget {
  const MediaSection({super.key});

  @override
  State<MediaSection> createState() => _MediaSectionState();
}

class _MediaSectionState extends State<MediaSection> {
  int _tab = 0;
  final Set<int> _opened = <int>{0};

  Widget _chip(BuildContext context, int i, IconData icon, String label) {
    final bool on = _tab == i;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: on ? AppColors.violet : AppColors.glass,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() {
            _tab = i;
            _opened.add(i);
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 17, color: on ? Colors.white : AppColors.textLow),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: on ? Colors.white : AppColors.textLow,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Row(
            children: <Widget>[
              _chip(context, 0, Icons.videocam_rounded, context.tr('media_videos')),
              if (kNativeEnabled) ...<Widget>[
                _chip(context, 1, Icons.photo_library_rounded, context.tr('media_photos')),
                _chip(context, 2, Icons.mic_rounded, context.tr('media_recordings')),
              ],
            ],
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _tab,
            sizing: StackFit.expand,
            children: <Widget>[
              const VideosSection(),
              _opened.contains(1) ? const PhotosSection() : const SizedBox.shrink(),
              _tab == 2 ? const RecorderPage(embedded: true) : const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }
}

/// 單獨一頁的「相片」（有返回鍵）：從「活動」的歷史記錄跳過來用。
class PhotosPage extends StatelessWidget {
  const PhotosPage({super.key});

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
                      context.tr('media_photos'),
                      style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const Expanded(child: PhotosSection()),
            ],
          ),
        ),
      ),
    );
  }
}

/// 在 App 裡打開一張照片的大圖。
void openPhotoViewer(BuildContext context, int id, {String title = ''}) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext c) => _PhotoViewer(
        ids: <int>[id],
        index: 0,
        titles: title.isEmpty ? const <int, String>{} : <int, String>{id: title},
      ),
    ),
  );
}

class _Photo {
  _Photo(this.id, this.title, this.size);
  final int id;
  final String title;
  final int size;
}

/// 這張相片還在不在手機裡。
Future<bool> photoExists(int id) async {
  try {
    final List<dynamic>? raw = await const MethodChannel('soundlight/media').invokeMethod<List<dynamic>>('listPhotos');
    return (raw ?? <dynamic>[]).any((dynamic e) => e is Map && (e['id'] as num?)?.toInt() == id);
  } catch (_) {
    return false;
  }
}

/// 照片：App 自己拍的照片（Pictures/Soundlight），點一下用手機的相簿打開。
class PhotosSection extends StatefulWidget {
  const PhotosSection({super.key});

  @override
  State<PhotosSection> createState() => _PhotosSectionState();
}

class _PhotosSectionState extends State<PhotosSection> with WidgetsBindingObserver {
  static const MethodChannel _ch = MethodChannel('soundlight/media');
  static final Map<String, Uint8List?> _cache = <String, Uint8List?>{};

  List<_Photo> _items = <_Photo>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    List<_Photo> list = <_Photo>[];
    try {
      final List<dynamic>? raw = await _ch.invokeMethod<List<dynamic>>('listPhotos');
      for (final dynamic e in raw ?? <dynamic>[]) {
        if (e is Map) {
          final Object? id = e['id'];
          if (id is num) {
            list.add(_Photo(id.toInt(), '${e['title'] ?? ''}', (e['size'] as num?)?.toInt() ?? 0));
          }
        }
      }
    } catch (_) {
      list = <_Photo>[];
    }
    if (!mounted) return;
    setState(() {
      _items = list;
      _loaded = true;
    });
  }

  Future<void> _take() async {
    final Set<int> before = <int>{for (final _Photo p in _items) p.id};
    final String r = await nativeTools.takePhoto();
    if (!mounted) return;
    if (r == 'ok') {
      await _load();
      // 新拍的相片：「活動」的歷史記錄記一筆（有紅框，第一次點可以改名字）
      for (final _Photo p in _items) {
        if (!before.contains(p.id)) {
          ActivityLog.instance.add(
            ActKind.added,
            trNow('act_new_photo', <String, String>{'name': prettyName(p.title)}),
            photo: '${p.id}',
            names: <String>[p.title],
          );
          break;
        }
      }
    } else if (r == 'old') {
      noteFail(context.tr('photo_old'));
    } else if (r == 'error') {
      noteFail(context.tr('video_rec_failed'));
    }
  }

  Future<Uint8List?> _thumb(int id) async {
    final String key = '$id';
    if (_cache.containsKey(key)) return _cache[key];
    Uint8List? bytes;
    try {
      bytes = await _ch.invokeMethod<Uint8List>('photoThumb', <String, dynamic>{'id': id, 'w': 360});
    } catch (_) {
      bytes = null;
    }
    if (_cache.length > 300) _cache.clear();
    _cache[key] = bytes;
    return bytes;
  }

  /// 點照片：在 App 裡直接開大圖（左右滑看下一張），不再問要用哪個 App 開。
  void _open(_Photo p) {
    final int at = _items.indexOf(p);
    unawaited(
      Navigator.of(context)
          .push<void>(
            MaterialPageRoute<void>(
              builder: (BuildContext c) => _PhotoViewer(
                ids: <int>[for (final _Photo e in _items) e.id],
                index: at < 0 ? 0 : at,
                titles: <int, String>{for (final _Photo e in _items) e.id: prettyName(e.title)},
              ),
            ),
          )
          .then((_) {
        if (mounted) unawaited(_load());
      }),
    );
  }

  Widget _grid(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: _items.length,
      itemBuilder: (BuildContext c, int i) {
        final _Photo p = _items[i];
        return GestureDetector(
          onTap: () => _open(p),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: FutureBuilder<Uint8List?>(
              future: _thumb(p.id),
              builder: (BuildContext c2, AsyncSnapshot<Uint8List?> s) {
                final Uint8List? b = s.data;
                if (b == null) {
                  return const ColoredBox(
                    color: AppColors.glass,
                    child: Center(child: Icon(Icons.image_rounded, color: AppColors.textLow)),
                  );
                }
                return Image.memory(b, fit: BoxFit.cover, gaplessPlayback: true);
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (!_loaded) {
      body = const Center(child: CircularProgressIndicator(color: AppColors.pink));
    } else if (_items.isEmpty) {
      body = EmptyState(
        icon: Icons.photo_library_rounded,
        title: context.tr('photos_empty'),
        message: context.tr('photos_empty_sub'),
      );
    } else {
      body = _grid(context);
    }
    return Stack(
      children: <Widget>[
        Positioned.fill(child: body),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: null,
            onPressed: () => unawaited(_take()),
            backgroundColor: AppColors.violet,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.photo_camera_rounded),
            label: Text(context.tr('video_photo')),
          ),
        ),
      ],
    );
  }
}


/// 全螢幕看照片：左右滑換下一張，兩指放大，右上角可以用別的 App 開。
class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.ids, required this.index, this.titles = const <int, String>{}});

  final List<int> ids;
  final int index;

  /// 相片編號 → 名字（刪除時記在「最近刪除」用）。
  final Map<int, String> titles;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  static const MethodChannel _ch = MethodChannel('soundlight/media');
  late final List<int> _ids = List<int>.of(widget.ids);
  late final PageController _pc = PageController(initialPage: widget.index);
  late int _at = widget.index;
  final Map<int, Future<Uint8List?>> _full = <int, Future<Uint8List?>>{};

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Future<Uint8List?> _bytes(int id) {
    return _full.putIfAbsent(id, () async {
      try {
        return await _ch.invokeMethod<Uint8List>('photoThumb', <String, dynamic>{'id': id, 'w': 2048});
      } catch (_) {
        return null;
      }
    });
  }

  Future<void> _delete() async {
    if (_ids.isEmpty) return;
    final int id = _ids[_at];
    final String name = widget.titles[id] ?? context.tr('trash_kind_photo');
    final bool yes = await askConfirm(
      context,
      title: context.tr('photo_delete_title'),
      message: '$name\n${context.tr('photo_delete_msg')}',
      okLabel: context.tr('delete'),
    );
    if (!yes || !mounted) return;
    final MediaOutcome r = await nativeTools.trashImages(<int>[id]);
    if (!mounted) return;
    if (r == MediaOutcome.ok) {
      await fileTrash.addMedia('photo', id, name);
      if (!mounted) return;
      if (_ids.length <= 1) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _ids.removeAt(_at);
        if (_at >= _ids.length) _at = _ids.length - 1;
      });
    } else if (r == MediaOutcome.unsupported) {
      noteFail(context.tr('video_del_unsupported'));
    } else if (r == MediaOutcome.error) {
      noteFail(context.tr('del_failed'));
    }
  }

  Future<void> _external() async {
    bool ok = false;
    try {
      ok = (await _ch.invokeMethod<bool>('viewPhoto', <String, dynamic>{'id': _ids[_at]})) ?? false;
    } catch (_) {
      ok = false;
    }
    if (!ok && mounted) noteFail(context.tr('video_rec_failed'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_at + 1} / ${_ids.length}', style: const TextStyle(fontSize: 16)),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('delete'),
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => unawaited(_delete()),
          ),
          IconButton(
            tooltip: context.tr('photo_open_other'),
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => unawaited(_external()),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pc,
        itemCount: _ids.length,
        onPageChanged: (int i) => setState(() => _at = i),
        itemBuilder: (BuildContext c, int i) {
          return FutureBuilder<Uint8List?>(
            future: _bytes(_ids[i]),
            builder: (BuildContext c2, AsyncSnapshot<Uint8List?> snap) {
              final Uint8List? b = snap.data;
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator(color: AppColors.pink));
              }
              if (b == null) {
                return const Center(child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48));
              }
              return InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(child: Image.memory(b, fit: BoxFit.contain, gaplessPlayback: true)),
              );
            },
          );
        },
      ),
    );
  }
}
