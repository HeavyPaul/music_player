import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'home_page.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupNote;
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.yourname.musicplayer.channel.audio',
      androidNotificationChannelName: 'Music playback',
      androidNotificationOngoing: true,
    );
  } catch (e) {
    // 就算這一步失敗，App 還是可以正常播放，只是沒有通知列的控制鍵。
    startupNote = '背景播放無法啟動：$e';
  }
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.base,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(MusicApp(startupNote: startupNote));
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key, this.startupNote});

  final String? startupNote;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: HomePage(startupNote: startupNote),
    );
  }
}
