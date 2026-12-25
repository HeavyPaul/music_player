// 這個檔案管「設定」頁：語言、自動找歌詞、重新掃描、關於。

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'about_page.dart';
import 'alarm_ui.dart';
import 'account.dart';
import 'backup_ui.dart';
import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'eq_controller.dart';
import 'eq_ui.dart';
import 'fx_ui.dart';
import 'i18n.dart';
import 'playback_fx.dart';
import 'ringtone_ui.dart';
import 'settings.dart';
import 'sheets.dart';
import 'theme.dart';
import 'video_library.dart';
import 'vip_ui.dart';

void openSettings(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const SettingsPage()),
  );
}

Future<void> showLanguageSheet(BuildContext context) {
  return showAppSheet<void>(context, (BuildContext sheetContext) {
    final double maxH = MediaQuery.of(sheetContext).size.height * 0.78;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(sheetContext.tr('settings_language')),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: <Widget>[
                for (final AppLang l in kLanguages)
                  MenuRow(
                    icon: l.code == settings.langCode
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: l.code == settings.langCode ? AppColors.pink : null,
                    label: l.name,
                    onTap: () async {
                      await settings.setLang(l.code);
                      app.refresh();
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  });
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  /// 測試用：一個功能算不算「進階功能」的開關。
  Widget _section(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 6),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.violetSoft,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        child: Row(
          children: <Widget>[
            Icon(icon, color: AppColors.textHi, size: 24),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textHi,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textLow,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 10),
              trailing,
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: settings,
            builder: (BuildContext context, Widget? child) {
              return Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: AppColors.textHi,
                            size: 20,
                          ),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        Text(
                          context.tr('settings_title'),
                          style: const TextStyle(
                            color: AppColors.textHi,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: <Widget>[
                        _section(context.tr('vip_name')),
                        ListenableBuilder(
                          listenable: vip,
                          builder: (BuildContext c, Widget? _) {
                            return _tile(
                              icon: Icons.workspace_premium_rounded,
                              title: c.tr('vip_name'),
                              subtitle: vip.unlocked
                                  ? c.tr('vip_active')
                                  : c.tr('vip_tile_sub'),
                              onTap: () => showVipSheet(context),
                            );
                          },
                        ),
                        _section(context.tr('settings_general')),
                        _tile(
                          icon: Icons.language_rounded,
                          title: context.tr('settings_language'),
                          subtitle: settings.langName,
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textLow,
                          ),
                          onTap: () => showLanguageSheet(context),
                        ),
                        _section(context.tr('settings_playback')),
                        ListenableBuilder(
                          listenable: fx,
                          builder: (BuildContext c, Widget? child) {
                            return _tile(
                              icon: Icons.waves_rounded,
                              title: c.tr('fx_fade'),
                              subtitle: fadeSummary(c),
                              trailing: const Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.textLow,
                              ),
                              onTap: () => showFadeSheet(c),
                            );
                          },
                        ),
                        if (kNativeEnabled)
                          ListenableBuilder(
                            listenable: eq,
                            builder: (BuildContext c, Widget? child) {
                              return _tile(
                                icon: Icons.equalizer_rounded,
                                title: c.tr('eq_title'),
                                subtitle: eqSummary(c),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textLow,
                                ),
                                onTap: () => showEqSheet(c),
                              );
                            },
                          ),
                        if (kShowTestPanel) ...<Widget>[
                          _section('Tester'),
                          ListenableBuilder(
                            listenable: vip,
                            builder: (BuildContext c, Widget? child) {
                              return Column(
                                children: <Widget>[
                                  _tile(
                                    icon: Icons.lock_outline_rounded,
                                    title: 'Test as free user',
                                    subtitle: vip.lockOn
                                        ? 'On: premium features are greyed out and show a prompt when tapped'
                                        : 'Off: every feature works',
                                    trailing: Switch(
                                      value: vip.lockOn,
                                      onChanged: vip.setLockOn,
                                    ),
                                    onTap: () => vip.setLockOn(!vip.lockOn),
                                  ),
                                  _tile(
                                    icon: Icons.workspace_premium_rounded,
                                    title: 'Test as VIP',
                                    subtitle: vip.unlocked
                                        ? 'On: the Account page shows a plan and renewal date (resets when the app restarts)'
                                        : 'Off: use this to preview the VIP screens (nobody is charged)',
                                    trailing: Switch(
                                      value: vip.unlocked,
                                      onChanged: vip.simulateVip,
                                    ),
                                    onTap: () => vip.simulateVip(!vip.unlocked),
                                  ),
                                  ListenableBuilder(
                                    listenable: account,
                                    builder: (BuildContext c2, Widget? child2) {
                                      return _tile(
                                        icon: Icons.account_circle_outlined,
                                        title: 'Test as signed in with Google',
                                        subtitle: account.signedIn
                                            ? 'On: the home screen and Account page show a fake account'
                                            : 'Off: use this to preview the signed-in screens',
                                        trailing: Switch(
                                          value: account.signedIn,
                                          onChanged: account.simulate,
                                        ),
                                        onTap: () =>
                                            account.simulate(!account.signedIn),
                                      );
                                    },
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                        if (kOnlineLyrics) ...<Widget>[
                          _section(context.tr('settings_lyrics')),
                          _tile(
                            icon: Icons.lyrics_outlined,
                            title: context.tr('settings_lyrics_auto'),
                            subtitle: context.tr('settings_lyrics_auto_sub'),
                            trailing: Switch(
                              value: settings.lyricsAuto,
                              onChanged: settings.setLyricsAuto,
                            ),
                            onTap: () =>
                                settings.setLyricsAuto(!settings.lyricsAuto),
                          ),
                        ],
                        _section(context.tr('settings_playback')),
                        _tile(
                          icon: Icons.headphones_rounded,
                          title: context.tr('set_autoplay_bt'),
                          subtitle: context.tr('set_autoplay_bt_sub'),
                          trailing: Switch(
                            value: settings.autoPlayHeadset,
                            onChanged: settings.setAutoPlayHeadset,
                          ),
                          onTap: () => settings
                              .setAutoPlayHeadset(!settings.autoPlayHeadset),
                        ),
                        _tile(
                          icon: Icons.equalizer_rounded,
                          title: context.tr('set_bars'),
                          subtitle: context.tr('set_bars_sub'),
                          trailing: Switch(
                            value: settings.bars,
                            onChanged: settings.setBars,
                          ),
                          onTap: () => settings.setBars(!settings.bars),
                        ),
                        _section(context.tr('settings_library')),
                        _tile(
                          icon: Icons.refresh_rounded,
                          title: context.tr('settings_rescan'),
                          subtitle: context.tr('settings_rescan_sub'),
                          onTap: () {
                            app.loadLibrary();
                            if (kVideoEnabled) videos.load();
                            showToast(context, context.tr('settings_rescanning'));
                          },
                        ),
                        if (kNativeEnabled)
                          _tile(
                            icon: Icons.ring_volume_rounded,
                            title: context.tr('set_ringtone'),
                            subtitle: context.tr('set_ringtone_sub'),
                            onTap: () async {
                              final int? id = await pickOneSong(context);
                              if (id == null || !context.mounted) return;
                              for (final SongModel s in app.songs) {
                                if (s.id == id) {
                                  await ringtoneFlow(context, songId: s.id, title: s.title);
                                  return;
                                }
                              }
                            },
                          ),
                        if (kNativeEnabled && kVideoEnabled)
                          _tile(
                            icon: Icons.videocam_rounded,
                            title: context.tr('set_video_folder'),
                            subtitle: context.tr('set_video_folder_sub'),
                            trailing: Switch(
                              value: settings.videoOwnFolder,
                              onChanged: settings.setVideoOwnFolder,
                            ),
                            onTap: () =>
                                settings.setVideoOwnFolder(!settings.videoOwnFolder),
                          ),
                        _section(context.tr('settings_about')),
                        _tile(
                          icon: Icons.info_outline_rounded,
                          title: context.tr('settings_about_app'),
                          subtitle:
                              '$kAppFullName  v$kAppVersion',
                          onTap: () => openAbout(context),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
