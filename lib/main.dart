import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'account.dart';
import 'activity.dart';
import 'alarm.dart';
import 'billing.dart';
import 'entitlements.dart';
import 'home_page.dart';
import 'i18n.dart';
import 'wave_art.dart';
import 'widget_sync.dart';
import 'settings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 先讀出使用者選的語言（預設英文），這樣第一個畫面就是正確的語言。
  await settings.load();
  await vip.load();
  await account.load();
  await alarms.load();
  await ActivityLog.instance.load();
  unawaited(ActivityLog.instance.noteAppUpdated(kAppVersion));
  // 向 Google Play 確認訂閱（不會擋住啟動，出錯也只是不能購買）。
  unawaited(billing.init());
  widgetSync.start();
  String? startupNote;
  await WaveArt.init();
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.yourname.musicplayer.channel.audio',
      androidNotificationChannelName: 'Music playback',
      androidNotificationOngoing: true,
      notificationColor: const Color(0xFF8B5CF6),
      androidNotificationIcon: 'drawable/sl_notif_icon',
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    );
  } catch (e) {
    // 就算這一步失敗，App 還是可以正常播放，只是沒有通知列的控制鍵。
    startupNote = trNow('startup_bg_error', <String, String>{'error': '$e'});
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
  alarms.startWatching();
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key, this.startupNote});

  final String? startupNote;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? child) {
        return MaterialApp(
          navigatorKey: rootNavKey,
          title: kAppFullName,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: settings.locale,
          supportedLocales: <Locale>[
            for (final AppLang l in kLanguages) l.locale,
          ],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: HomePage(startupNote: startupNote),
        );
      },
    );
  }
}
