Soundlight 2.0.6 (full)  -  music & video player with alarm clock, lyrics, clips and VIP
=========================================================================================
繁體中文：這是完整版原始碼。解壓縮後覆蓋 GitHub 專案、commit，GitHub Actions 就會自動打包 APK。

Build (GitHub Actions, already set up in the repository)
  flutter create  ->  python3 tools/patch_android.py  ->  flutter pub get  ->  flutter build apk
  tools/patch_android.py adds the Android permissions, the native helper classes (tools/android_native/*.tmpl),
  the widget resources (tools/android_res/*) and the alarm tunes. Never edit the generated android/ folder by hand.

Test build vs store build
  Plain build            : every feature is unlocked, a "Tester" section appears at the bottom of Settings.
  Store build (Google Play): build with  --dart-define=SOUNDLIGHT_STORE=true  so the free-plan limits are on and the
                             Tester section is hidden. For the final package name and the upload key, patch_android.py reads
                             these environment variables (set them as GitHub Secrets, never commit them):
                             SOUNDLIGHT_APP_ID, SOUNDLIGHT_KEYSTORE, SOUNDLIGHT_KEYSTORE_PASSWORD,
                             SOUNDLIGHT_KEY_ALIAS, SOUNDLIGHT_KEY_PASSWORD
  tools/dev.keystore is a public test key. It must never be used for Google Play.

Google Play products (IDs must match exactly)
  soundlight_vip_monthly   subscription
  soundlight_vip_yearly    subscription
  soundlight_vip_lifetime  one-time product

Free plan: alarms, countdown, stopwatch, playback, lyrics, radio, podcasts and backup are free.
  Free limits: queue 2, speed up to 2x, clips up to 30 s (2 saved), 2 clip songs, 1 merge a day.
  VIP: no limits, plus equalizer, fade, ringtones, own covers/profile picture, artist lookup, lyric pictures, audio export.

In-app guide (Settings > About > How to use): the text is in lib/guide_data.dart (English, Traditional Chinese,
  Simplified Chinese; other languages show English). Whenever a feature or a button name changes, update it in the same release.

Support tip: long-press the "Alarm" title on the alarm page to open "Test alarm" and "Alarm log".

Do not commit: real AdMob ids, keystores, API keys, OAuth client secrets, passwords.
Privacy policy: docs/privacy.html (publish with GitHub Pages).
