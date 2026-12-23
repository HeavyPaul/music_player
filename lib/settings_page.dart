// 這個檔案管「設定」頁：語言、自動找歌詞、重新掃描、關於。

import 'package:flutter/material.dart';

import 'config.dart';
import 'controller.dart';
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
