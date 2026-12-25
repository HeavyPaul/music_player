// 這個檔案管「關於這個 App」頁面：很簡單，只放圖示、名稱、版本和版權。
// 開放原始碼的授權清單放在右上角「⋮」選單裡，不會一打開就看到。
// （那些開源套件的授權條款要求一定要附上授權文字，所以不能整個拿掉。）

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'guide_page.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'theme.dart';
import 'sheets.dart';

void openAbout(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const AboutPage()),
  );
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Future<void> _feedback(BuildContext context) async {
    final String subject = Uri.encodeComponent(context.tr('feedback_subject'));
    final String body = Uri.encodeComponent('\n\n---\n$kAppName v$kAppVersion');
    final bool ok = await nativeTools.openUrl(
      'mailto:$kFeedbackEmail?subject=$subject&body=$body',
    );
    if (!ok) {
      await Clipboard.setData(const ClipboardData(text: kFeedbackEmail));
      if (context.mounted) {
        showToast(
          context,
          context.tr('feedback_copied', <String, String>{'email': kFeedbackEmail}),
        );
      }
    }
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textHi,
        side: const BorderSide(color: AppColors.textLow),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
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
                    const Expanded(child: SizedBox.shrink()),
                    PopupMenuButton<String>(
                      color: AppColors.surface,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: AppColors.textMid,
                      ),
                      onSelected: (String v) {
                        if (v == 'licenses') {
                          showLicensePage(
                            context: context,
                            applicationName: kAppFullName,
                            applicationVersion: kAppVersion,
                          );
                        }
                      },
                      itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'licenses',
                          child: Text(
                            MaterialLocalizations.of(c).viewLicensesButtonLabel,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          gradient: AppColors.accent,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: const Icon(
                          Icons.graphic_eq_rounded,
                          color: Colors.white,
                          size: 62,
                        ),
                      ),
                      const SizedBox(height: 22),
                      ShaderMask(
                        shaderCallback: (Rect bounds) =>
                            AppColors.accent.createShader(bounds),
                        child: const Text(
                          kAppName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'v$kAppVersion',
                        style: TextStyle(color: AppColors.textLow, fontSize: 14),
                      ),
                      const SizedBox(height: 26),
                      const Text(
                        'Copyright © 2026 $kAppName',
                        style: TextStyle(color: AppColors.textMid, fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'All rights reserved',
                        style: TextStyle(color: AppColors.textMid, fontSize: 13),
                      ),
                      const SizedBox(height: 28),
                      _pill(
                        Icons.menu_book_outlined,
                        context.tr('about_guide'),
                        () => openGuide(context),
                      ),
                      const SizedBox(height: 12),
                      _pill(
                        Icons.mail_outline_rounded,
                        context.tr('about_feedback'),
                        () => _feedback(context),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        kFeedbackEmail,
                        style: const TextStyle(
                          color: AppColors.textLow,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
