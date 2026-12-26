// 把「現在在播什麼」送給桌面小工具。

import 'dart:async';

import 'package:just_audio/just_audio.dart';

import 'activity.dart';
import 'alarm.dart';
import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';

/// 「下個鬧鐘 07:30」這行字；沒有開著的鬧鐘就回空字串。
String nextAlarmLabel() {
  final DateTime? t = alarms.nextAlarmAt();
  if (t == null) return '';
  final DateTime now = DateTime.now();
  final int daysAhead = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  final String clock = clockText(t.millisecondsSinceEpoch);
  if (daysAhead <= 0) return trNow('widget_next_alarm', <String, String>{'t': clock});
  if (daysAhead == 1) return trNow('widget_next_alarm_tmr', <String, String>{'t': clock});
  return trNow('widget_next_alarm_d', <String, String>{'d': '${t.month}/${t.day}', 't': clock});
}

class WidgetSync {
  Timer? _timer;
  String _last = '';
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    app.addListener(_soon);
    nativeTools.listenWidgetCommands(_command);
    alarms.addListener(_soon);
    ActivityLog.instance.addListener(_soon);
    Timer.periodic(const Duration(seconds: 60), (Timer t) => _push());
    app.player.playingStream.listen((_) => _soon());
    _soon();
  }

  /// 小工具上按了隨機、重複或愛心。
  void _command(String name) {
    final song = app.current;
    if (name == 'prev') {
      app.previous();
    } else if (name == 'next') {
      app.next();
    } else if (name == 'shuffle') {
      app.toggleShuffle();
    } else if (name == 'repeat') {
      unawaited(app.cycleRepeat());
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
    final int repeat = lm == LoopMode.off ? 0 : (lm == LoopMode.all ? 1 : 2);
    final bool fav = song != null && app.isFav(song.id);
    final int songId = song == null ? 0 : song.id;
    final String cover = song == null ? '' : (app.coverPathOf(song.id) ?? '');
    final DateTime? na = alarms.nextAlarmAt();
    final String nextAlarm = na == null ? '' : nextAlarmLabel();
    final bool unread = ActivityLog.instance.unread > 0 || ActivityLog.instance.unreadHistory > 0;
    final String key = '$title|$artist|$playing|$shuffle|$repeat|$fav|$songId|$cover|$nextAlarm|$unread|${AppStrings.currentCode}';
    if (key == _last) return;
    _last = key;
    unawaited(
      nativeTools.widgetUpdate(
        title: title,
        artist: artist,
        playing: playing,
        idleTitle: 'SoundLife',
        idleText: trNow('widget_idle'),
        shuffle: shuffle,
        repeat: repeat,
        fav: fav,
        songId: songId,
        coverPath: cover,
        nextAlarm: nextAlarm,
        unread: unread,
      ),
    );
  }
}

final WidgetSync widgetSync = WidgetSync();
