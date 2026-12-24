// 耳機或藍牙連上時自動開始播放（設定裡的開關，預設關閉）。
// 只在已經有歌排在播放器裡、而且目前沒在播的時候才會動作。

import 'dart:async';

import 'package:audio_session/audio_session.dart';

import 'controller.dart';
import 'settings.dart';

class HeadsetWatcher {
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final AudioSession session = await AudioSession.instance;
      session.devicesChangedEventStream.listen(_onChange);
    } catch (_) {
      // 讀不到裝置變化就算了，不影響播放。
    }
  }

  void _onChange(dynamic event) {
    try {
      if (!settings.autoPlayHeadset) return;
      bool plugged = false;
      for (final dynamic d in event.devicesAdded) {
        final String t = d.type.toString().toLowerCase();
        if (d.isOutput == true &&
            (t.contains('bluetooth') ||
                t.contains('wired') ||
                t.contains('usb') ||
                t.contains('headphone') ||
                t.contains('headset'))) {
          plugged = true;
        }
      }
      if (!plugged) return;
      if (app.player.playing || app.player.audioSource == null) return;
      unawaited(app.player.play());
    } catch (_) {
      // 任何狀況都不要讓 App 出錯。
    }
  }
}

final HeadsetWatcher headset = HeadsetWatcher();
