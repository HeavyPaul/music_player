// 這個檔案管「設定」頁：語言、自動找歌詞、重新掃描、關於。

import 'dart:async';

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

  /// 把所有「沒有歌手、標題是『歌手 - 歌名』」的歌一次拆開（先給你看範例，確定才改）。
  Future<void> _splitAll(BuildContext context) async {
    final List<SplitItem> list = app.splitCandidates();
    if (list.isEmpty) {
      showToast(context, context.tr('split_none_all'));
      return;
    }
    final bool? ok = await showAppSheet<bool>(
      context,
      (BuildContext c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
                child: Text(
                  c.tr('split_confirm', <String, String>{'n': '${list.length}'}),
                  style: const TextStyle(color: AppColors.textHi, fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final SplitItem e in list.take(8))
                      ListTile(
                        dense: true,
                        title: Text(
                          e.song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textLow),
                        ),
                        subtitle: Text(
                          '${e.artist}  ·  ${e.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textHi, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton(onPressed: () => Navigator.of(c).pop(false), child: Text(c.tr('cancel'))),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: () => Navigator.of(c).pop(true), child: Text(c.tr('split_apply'))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    await app.applySplit(list);
    if (context.mounted) showToast(context, context.tr('split_done', <String, String>{'n': '${list.length}'}));
  }

  /// 選哪些資料夾裡的音檔不要出現在歌曲列表。
  Future<void> _pickHiddenFolders(BuildContext context) async {
    final Set<String> hidden = settings.hiddenFolders.toSet();
    final bool? ok = await showAppSheet<bool>(
      context,
      (BuildContext c) => StatefulBuilder(
        builder: (BuildContext c2, StateSetter set) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(c2).size.height * 0.7,
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      c2.tr('set_hide_folders'),
                      style: const TextStyle(color: AppColors.textHi, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: <Widget>[
                      for (final MapEntry<String, int> e in app.folderChoices)
                        CheckboxListTile(
                          value: hidden.contains(e.key),
                          onChanged: (bool? v) => set(() {
                            if (v == true) {
                              hidden.add(e.key);
                            } else {
                              hidden.remove(e.key);
                            }
                          }),
                          title: Text(
                            e.key.split('/').where((String x) => x.isNotEmpty).lastOrNull ?? e.key,
                            style: const TextStyle(color: AppColors.textHi),
                          ),
                          subtitle: Text(
                            '${e.key}  ·  ${c2.trn('n_songs', e.value)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textLow, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 12),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: () => Navigator.of(c2).pop(true),
                      child: Text(c2.tr('save')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    await settings.setHiddenFolders(hidden.toList());
    await app.loadLibrary(silent: true);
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
                        _tile(
                          icon: Icons.timer_off_outlined,
                          title: context.tr('set_min_len'),
                          subtitle: settings.minSongSec == 0
                              ? context.tr('set_min_len_off')
                              : context.tr('set_min_len_on', <String, String>{'n': '${settings.minSongSec}'}),
                          onTap: () async {
                            final int? v = await showAppSheet<int>(
                              context,
                              (BuildContext c) => SafeArea(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    for (final int n in <int>[0, 15, 30, 60])
                                      ListTile(
                                        title: Text(
                                          n == 0
                                              ? c.tr('set_min_len_off')
                                              : c.tr('set_min_len_on', <String, String>{'n': '$n'}),
                                          style: TextStyle(
                                            color: settings.minSongSec == n ? AppColors.pink : AppColors.textHi,
                                            fontWeight: settings.minSongSec == n ? FontWeight.w800 : FontWeight.w500,
                                          ),
                                        ),
                                        onTap: () => Navigator.of(c).pop(n),
                                      ),
                                  ],
                                ),
                              ),
                            );
                            if (v == null) return;
                            await settings.setMinSongSec(v);
                            await app.loadLibrary(silent: true);
                          },
                        ),
                        _tile(
                          icon: Icons.call_split_rounded,
                          title: context.tr('split_all'),
                          subtitle: context.tr('split_all_sub'),
                          onTap: () => unawaited(_splitAll(context)),
                        ),
                        _tile(
                          icon: Icons.folder_off_outlined,
                          title: context.tr('set_hide_folders'),
                          subtitle: settings.hiddenFolders.isEmpty
                              ? context.tr('set_hide_folders_sub')
                              : context.tr('set_hide_folders_n', <String, String>{'n': '${settings.hiddenFolders.length}'}),
                          onTap: () => unawaited(_pickHiddenFolders(context)),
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
