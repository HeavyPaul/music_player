// 這個檔案管「播放影片的畫面」：全螢幕、拖曳進度、快轉倒轉、倍速、旋轉、上一部下一部。
// 播放本身交給 video_player 外掛。

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart';
import 'video_cut_ui.dart';
import 'video_library.dart';

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.items, required this.index});

  final List<VideoItem> items;
  final int index;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage>
    with WidgetsBindingObserver {
  VideoPlayerController? _c;
  late int _index;
  bool _failed = false;
  bool _showControls = true;
  bool _landscape = false;

  /// 重複播放現在這支影片（開著的時候不會跳下一支）。
  bool _loop = false;
  double _speed = 1.0;
  double? _drag;
  Timer? _hideTimer;
  Timer? _flashTimer;
  bool _finishedHandled = false;
  double _lastTapX = 0.0;
  int _flash = 0;
  int _openToken = 0;

  VideoItem get _item => widget.items[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _index = widget.index;
    final ui.Size phone = WidgetsBinding.instance.platformDispatcher.views.first.physicalSize;
    _enteredPortrait = phone.height >= phone.width;
    // 看影片時先把音樂暫停。
    unawaited(app.player.pause());
    unawaited(videos.keepScreenOn(true));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_open(_index));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _flashTimer?.cancel();
    _openToken += 1;
    final VideoPlayerController? c = _c;
    if (c != null) {
      c.removeListener(_onTick);
      c.dispose();
    }
    unawaited(videos.keepScreenOn(false));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(_resetOrientation());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final VideoPlayerController? c = _c;
      if (c != null) unawaited(c.pause());
    }
  }

  /// 進來之前手機是直的還是橫的（退出時要回到這個方向）。
  bool _enteredPortrait = true;

  Future<void> _resetOrientation() async {
    try {
      // 先鎖回進來時的方向，等它轉好再放開，不然會卡在橫的。
      await SystemChrome.setPreferredOrientations(
        _enteredPortrait
            ? <DeviceOrientation>[DeviceOrientation.portraitUp]
            : <DeviceOrientation>[
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ],
      );
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
    } catch (_) {
      try {
        await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      } catch (_) {
        // 無法還原方向就算了。
      }
    }
  }

  // ---------------------------------------------------------------
  // 開啟影片
  // ---------------------------------------------------------------

  Future<void> _open(int index) async {
    _openToken += 1;
    final int token = _openToken;
    final VideoPlayerController? old = _c;
    if (old != null) {
      old.removeListener(_onTick);
    }
    setState(() {
      _c = null;
      _failed = false;
      _index = index;
      _finishedHandled = false;
      _drag = null;
    });
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old.dispose();
      });
    }
    final VideoItem item = widget.items[index];
    VideoPlayerController? ready;
    final VideoPlayerController first =
        VideoPlayerController.contentUri(Uri.parse(item.uri));
    try {
      await first.initialize();
      ready = first;
    } catch (_) {
      // 不用等它關完（有些失敗的情況下，關閉動作可能永遠不會結束）。
      unawaited(first.dispose());
    }
    if (ready == null && item.path.isNotEmpty) {
      final VideoPlayerController second =
          VideoPlayerController.file(File(item.path));
      try {
        await second.initialize();
        ready = second;
      } catch (_) {
        unawaited(second.dispose());
      }
    }
    if (!mounted || token != _openToken) {
      if (ready != null) await ready.dispose();
      return;
    }
    if (ready == null) {
      setState(() {
        _failed = true;
      });
      return;
    }
    final VideoPlayerController c = ready;
    c.addListener(_onTick);
    try {
      await c.setPlaybackSpeed(_speed);
    } catch (_) {
      // 倍速設定失敗就用正常速度。
    }
    try {
      await c.setLooping(_loop);
    } catch (_) {
      // 設定失敗就不重複。
    }
    await c.play();
    if (!mounted || token != _openToken) {
      c.removeListener(_onTick);
      await c.dispose();
      return;
    }
    // 橫的影片自動把畫面翻成橫的，直的影片翻回直的（右上角的按鈕還是可以手動轉）。
    final bool wide = c.value.aspectRatio > 1.0;
    if (wide != _landscape) await _setLandscape(wide);
    if (!mounted || token != _openToken) return;
    setState(() {
      _c = c;
    });
    _scheduleHide();
  }

  void _onTick() {
    final VideoPlayerController? c = _c;
    if (c == null || !mounted) return;
    final VideoPlayerValue v = c.value;
    if (v.hasError && !_failed) {
      setState(() {
        _failed = true;
      });
      return;
    }
    final int dur = v.duration.inMilliseconds;
    if (v.isInitialized &&
        dur > 0 &&
        v.position.inMilliseconds >= dur - 200 &&
        !_loop &&
        !_finishedHandled) {
      _finishedHandled = true;
      if (_index < widget.items.length - 1) {
        unawaited(_open(_index + 1));
      } else {
        setState(() {
          _showControls = true;
        });
      }
    }
  }

  // ---------------------------------------------------------------
  // 操作
  // ---------------------------------------------------------------

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      final VideoPlayerController? c = _c;
      // 手指還按在進度條上的時候，不要把控制列收起來。
      if (!mounted || c == null || _drag != null) return;
      if (c.value.isPlaying) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final VideoPlayerController? c = _c;
    if (c == null) return;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      final int dur = c.value.duration.inMilliseconds;
      if (dur > 0 && c.value.position.inMilliseconds >= dur - 200) {
        _finishedHandled = false;
        await c.seekTo(Duration.zero);
      }
      await c.play();
    }
    _scheduleHide();
  }

  Future<void> _seekBy(int seconds) async {
    final VideoPlayerController? c = _c;
    if (c == null) return;
    final int dur = c.value.duration.inMilliseconds;
    int t = c.value.position.inMilliseconds + seconds * 1000;
    if (t < 0) t = 0;
    if (dur > 0 && t > dur) t = dur;
    await c.seekTo(Duration(milliseconds: t));
    _scheduleHide();
  }

  void _showFlash(int direction) {
    _flashTimer?.cancel();
    setState(() {
      _flash = direction;
    });
    _flashTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() {
          _flash = 0;
        });
      }
    });
  }

  void _onDoubleTap() {
    final double w = MediaQuery.of(context).size.width;
    if (_lastTapX < w / 3) {
      _showFlash(-1);
      unawaited(_seekBy(-10));
    } else if (_lastTapX > w * 2 / 3) {
      _showFlash(1);
      unawaited(_seekBy(10));
    } else {
      unawaited(_togglePlay());
    }
  }

  Future<void> _toggleRotate() async {
    await _setLandscape(!_landscape);
    if (mounted) setState(() {});
    _scheduleHide();
  }

  Future<void> _setLandscape(bool land) async {
    _landscape = land;
    try {
      await SystemChrome.setPreferredOrientations(
        _landscape
            ? <DeviceOrientation>[
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : <DeviceOrientation>[DeviceOrientation.portraitUp],
      );
    } catch (_) {
      // 轉不了就算了。
    }
  }

  String _speedLabel(double s) {
    if (s == s.roundToDouble()) return '${s.toInt()}x';
    return '${s}x';
  }

  // ---------------------------------------------------------------
  // 畫面
  // ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? c = _c;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        onDoubleTapDown: (TapDownDetails d) {
          _lastTapX = d.globalPosition.dx;
        },
        onDoubleTap: _onDoubleTap,
        child: Stack(
          children: <Widget>[
            Positioned.fill(child: _videoLayer(c)),
            if (_flash != 0) _flashOverlay(),
            if (_failed)
              _errorLayer(context)
            else if (_showControls || c == null)
              _controlsLayer(context, c),
          ],
        ),
      ),
    );
  }

  Widget _videoLayer(VideoPlayerController? c) {
    if (_failed) return const SizedBox.shrink();
    if (c == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.pink),
      );
    }
    double ratio = c.value.aspectRatio;
    if (ratio <= 0) ratio = 16 / 9;
    return Center(
      child: AspectRatio(aspectRatio: ratio, child: VideoPlayer(c)),
    );
  }

  Widget _flashOverlay() {
    final bool right = _flash > 0;
    return Positioned.fill(
      child: IgnorePointer(
        child: Align(
          alignment: right ? const Alignment(0.7, 0) : const Alignment(-0.7, 0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0x88000000),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  right ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
                  color: Colors.white,
                  size: 26,
                ),
                const SizedBox(width: 6),
                Text(
                  right ? '+10s' : '-10s',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorLayer(BuildContext context) {
    return Positioned.fill(
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.rose,
                        size: 54,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        context.tr('video_cannot_play'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr('video_cannot_play_msg'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textMid,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: () => unawaited(_open(_index)),
                        child: Text(
                          context.tr('retry'),
                          style: const TextStyle(
                            color: AppColors.pink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controlsLayer(BuildContext context, VideoPlayerController? c) {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0xAA000000),
              Color(0x00000000),
              Color(0x00000000),
              Color(0xAA000000),
            ],
            stops: <double>[0.0, 0.25, 0.7, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: <Widget>[
              _topBar(context),
              Expanded(
                child: c == null
                    ? const SizedBox.shrink()
                    : _centerRow(c),
              ),
              if (c != null) _bottomBar(c),
            ],
          ),
        ),
      ),
    );
  }

  /// 暫停影片，打開「剪影片」面板（開始時間預設是現在播到的位置）。
  Future<void> _openCut() async {
    final VideoPlayerController? c = _c;
    if (c == null) return;
    _hideTimer?.cancel();
    final int pos = c.value.position.inMilliseconds;
    int total = c.value.duration.inMilliseconds;
    if (total <= 0) total = _item.durationMs;
    try {
      await c.pause();
    } catch (_) {
      // 暫停失敗也沒關係。
    }
    if (!mounted) return;
    await showVideoCutSheet(context, _item, pos, total);
  }

  Widget _topBar(BuildContext context) {
    return Row(
      children: <Widget>[
        IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Text(
            _item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        PopupMenuButton<double>(
          color: AppColors.surface,
          tooltip: context.tr('video_speed'),
          onSelected: (double s) async {
            // 免費 0.75～2 倍，會員 0.1～5 倍（和音樂一樣）；還不能用的速度，帶去會員頁。
            if (s > vip.maxSpeed + 0.0001 || s < vip.minSpeed - 0.0001) {
              requireVip(context, Feature.fastSpeed);
              return;
            }
            final VideoPlayerController? c = _c;
            setState(() {
              _speed = s;
            });
            if (c != null) {
              try {
                await c.setPlaybackSpeed(s);
              } catch (_) {
                // 設定失敗就維持原本的速度。
              }
            }
            _scheduleHide();
          },
          itemBuilder: (BuildContext c) {
            return <double>[0.1, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0, 4.0, 5.0]
                .map<PopupMenuEntry<double>>((double s) {
              final bool locked = s > vip.maxSpeed + 0.0001 || s < vip.minSpeed - 0.0001;
              return PopupMenuItem<double>(
                value: s,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      _speedLabel(s),
                      style: TextStyle(
                        color: locked
                            ? AppColors.textLow
                            : (s == _speed ? AppColors.pink : AppColors.textHi),
                        fontWeight:
                            s == _speed ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                    if (locked) ...<Widget>[
                      const SizedBox(width: 8),
                      const Icon(Icons.lock_rounded, size: 14, color: AppColors.textLow),
                    ],
                  ],
                ),
              );
            }).toList();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(
              _speedLabel(_speed),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        if (kNativeEnabled)
          IconButton(
            tooltip: context.tr('vcut_title'),
            icon: const Icon(Icons.content_cut_rounded, color: Colors.white),
            onPressed: () => unawaited(_openCut()),
          ),
        IconButton(
          tooltip: context.tr('video_repeat'),
          icon: Icon(
            Icons.repeat_one_rounded,
            color: _loop ? AppColors.pink : Colors.white,
          ),
          onPressed: () {
            final VideoPlayerController? vc = _c;
            setState(() => _loop = !_loop);
            if (vc != null) unawaited(vc.setLooping(_loop));
            showToast(context, context.tr(_loop ? 'video_repeat_on' : 'video_repeat_off'), keep: true);
            _scheduleHide();
          },
        ),
        IconButton(
          tooltip: context.tr('video_rotate'),
          icon: Icon(
            _landscape
                ? Icons.stay_current_portrait_rounded
                : Icons.screen_rotation_rounded,
            color: Colors.white,
          ),
          onPressed: _toggleRotate,
        ),
      ],
    );
  }

  Widget _centerRow(VideoPlayerController c) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (BuildContext context, VideoPlayerValue v, Widget? child) {
        final bool hasPrev = _index > 0;
        final bool hasNext = _index < widget.items.length - 1;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            IconButton(
              iconSize: 40,
              icon: Icon(
                Icons.skip_previous_rounded,
                color: hasPrev ? Colors.white : const Color(0x55FFFFFF),
              ),
              onPressed: hasPrev ? () => unawaited(_open(_index - 1)) : null,
            ),
            const SizedBox(width: 6),
            IconButton(
              iconSize: 38,
              icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
              onPressed: () => unawaited(_seekBy(-10)),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => unawaited(_togglePlay()),
              child: Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.accent,
                ),
                child: Icon(
                  v.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 44,
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              iconSize: 38,
              icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
              onPressed: () => unawaited(_seekBy(10)),
            ),
            const SizedBox(width: 6),
            IconButton(
              iconSize: 40,
              icon: Icon(
                Icons.skip_next_rounded,
                color: hasNext ? Colors.white : const Color(0x55FFFFFF),
              ),
              onPressed: hasNext ? () => unawaited(_open(_index + 1)) : null,
            ),
          ],
        );
      },
    );
  }

  Widget _bottomBar(VideoPlayerController c) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (BuildContext context, VideoPlayerValue v, Widget? child) {
        final int dur = v.duration.inMilliseconds;
        final int pos = v.position.inMilliseconds;
        final double top = dur > 0 ? dur.toDouble() : 1.0;
        final double value = (_drag ?? pos.toDouble()).clamp(0.0, top).toDouble();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 52,
                child: Text(
                  fmtMs(value.round()),
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor: AppColors.pink,
                    inactiveTrackColor: const Color(0x44FFFFFF),
                    thumbColor: Colors.white,
                    overlayColor: const Color(0x33F472B6),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 7),
                  ),
                  child: Slider(
                    min: 0,
                    max: top,
                    value: value,
                    onChangeStart: (double x) {
                      _hideTimer?.cancel();
                    },
                    onChanged: dur > 0
                        ? (double x) {
                            setState(() {
                              _drag = x;
                            });
                          }
                        : null,
                    onChangeEnd: (double x) async {
                      await c.seekTo(Duration(milliseconds: x.round()));
                      if (mounted) {
                        setState(() {
                          _drag = null;
                        });
                      }
                      _scheduleHide();
                    },
                  ),
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  fmtMs(dur),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
