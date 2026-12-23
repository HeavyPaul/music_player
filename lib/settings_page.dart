// 這個檔案管「設定」頁：語言、自動找歌詞、重新掃描、關於。

import 'package:flutter/material.dart';

import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'eq_controller.dart';
import 'eq_ui.dart';
import 'fx_ui.dart';
import 'i18n.dart';
import 'playback_fx.dart';
import 'settings.dart';
import 'sheets.dart';
import 'theme.dart';
import 'video_library.dart';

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
  Widget _premiumTile(Feature f, IconData icon, String title) {
    final bool on = vip.premium.contains(f);
    return _tile(
      icon: icon,
      title: title,
      subtitle: on ? '算進階功能（VIP）' : '免費',
      trailing: Switch(
        value: on,
        onChanged: (bool v) => vip.setPremium(f, v),
      ),
      onTap: () => vip.setPremium(f, !on),
    );
  }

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
                          _section('測試用 · 進階功能開關 (Premium test)'),
                          ListenableBuilder(
                            listenable: vip,
                            builder: (BuildContext c, Widget? child) {
                              return Column(
                                children: <Widget>[
                                  _tile(
                                    icon: Icons.lock_outline_rounded,
                                    title: '假裝是免費使用者 (Test as free user)',
                                    subtitle: vip.lockOn
                                        ? '開啟中：標成進階的功能會被鎖住'
                                        : '關閉中：所有功能都能用',
                                    trailing: Switch(
                                      value: vip.lockOn,
                                      onChanged: vip.setLockOn,
                                    ),
                                    onTap: () => vip.setLockOn(!vip.lockOn),
                                  ),
                                  _premiumTile(
                                    Feature.clips,
                                    Icons.content_cut_rounded,
                                    '片段（只聽一段、儲存片段）',
                                  ),
                                  _premiumTile(
                                    Feature.queue,
                                    Icons.queue_music_rounded,
                                    '待播清單（前 2 首免費，第 3 首起要 VIP）',
                                  ),
                                  _premiumTile(
                                    Feature.fastSpeed,
                                    Icons.speed_rounded,
                                    '播放速度超過 2 倍',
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
                        _section(context.tr('settings_about')),
                        _tile(
                          icon: Icons.info_outline_rounded,
                          title: context.tr('settings_about_app'),
                          subtitle:
                              '$kAppFullName  v$kAppVersion',
                          onTap: () {
                            showAboutDialog(
                              context: context,
                              applicationName: kAppFullName,
                              applicationVersion: kAppVersion,
                              applicationLegalese:
                                  context.tr('about_legal'),
                              children: <Widget>[
                                const SizedBox(height: 14),
                                Text(context.tr('about_body')),
                              ],
                            );
                          },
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
