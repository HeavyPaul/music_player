// 把「現在在播什麼」送給桌面小工具。

import 'dart:async';

import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';

class WidgetSync {
  Timer? _timer;
  String _last = '';
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    app.addListener(_soon);
    app.player.playingStream.listen((_) => _soon());
    _soon();
  }

  void _soon() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _push);
  }

  void _push() {
    final song = app.current;
    final String title = song == null ? '' : song.title;
    final String artist = song == null ? '' : artistOf(song);
    final bool playing = app.player.playing;
    final String key = '$title|$artist|$playing|${AppStrings.currentCode}';
    if (key == _last) return;
    _last = key;
    unawaited(
      nativeTools.widgetUpdate(
        title: title,
        artist: artist,
        playing: playing,
        idleTitle: 'Soundlight',
        idleText: trNow('widget_idle'),
      ),
    );
  }
}

final WidgetSync widgetSync = WidgetSync();
