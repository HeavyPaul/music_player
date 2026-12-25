// 把「現在在播什麼」送給桌面小工具。

import 'dart:async';

import 'package:just_audio/just_audio.dart';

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
    nativeTools.listenWidgetCommands(_command);
    app.player.playingStream.listen((_) => _soon());
    _soon();
  }

  /// 小工具上按了隨機、重複或愛心。
  void _command(String name) {
    final song = app.current;
    if (name == 'shuffle') {
      app.toggleShuffle();
    } else if (name == 'repeat') {
      final LoopMode m = app.player.loopMode;
      unawaited(app.setRepeat(m == LoopMode.off ? 'all' : (m == LoopMode.all ? 'one' : 'off')));
    } else if (name == 'fav' && song != null) {
      app.toggleFav(song);
    }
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
    final bool shuffle = app.shuffleOn;
    final LoopMode lm = app.player.loopMode;
    final int repeat = (lm == LoopMode.off && app.repeatLeft == 0) ? 0 : (lm == LoopMode.all ? 1 : 2);
    final bool fav = song != null && app.isFav(song.id);
    final int songId = song == null ? 0 : song.id;
    final String cover = song == null ? '' : (app.coverPathOf(song.id) ?? '');
    final String key = '$title|$artist|$playing|$shuffle|$repeat|$fav|$songId|$cover|${AppStrings.currentCode}';
    if (key == _last) return;
    _last = key;
    unawaited(
      nativeTools.widgetUpdate(
        title: title,
        artist: artist,
        playing: playing,
        idleTitle: 'Soundlight',
        idleText: trNow('widget_idle'),
        shuffle: shuffle,
        repeat: repeat,
        fav: fav,
        songId: songId,
        coverPath: cover,
      ),
    );
  }
}

final WidgetSync widgetSync = WidgetSync();
