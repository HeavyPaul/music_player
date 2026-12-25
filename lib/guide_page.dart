// 這個檔案管「使用說明」頁：從「關於」進來，每個主題點一下就展開。
// 說明書的文字放在 guide_data.dart（自動產生，不要直接改）。
// 要改內容：改 v4dev/guide_src.py，再執行 gen_guide.py。每次新增或改變功能，都要一起更新
// （英文、繁體中文、簡體中文各一份；其他語言暫時顯示英文，並在最上面說明）。

import 'package:flutter/material.dart';

import 'guide_data.dart';
import 'i18n.dart';
import 'theme.dart';

void openGuide(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const GuidePage()),
  );
}

class GuidePage extends StatelessWidget {
  const GuidePage({super.key});

  // 說明書每一行是「圖示名稱|說明」；圖示名稱對照在這裡。
  static const Map<String, IconData> _icons = <String, IconData>{
    'play': Icons.play_arrow_rounded,
    'more': Icons.more_vert_rounded,
    'select': Icons.checklist_rounded,
    'search': Icons.search_rounded,
    'bell': Icons.notifications_none_rounded,
    'event': Icons.event_rounded,
    'timer': Icons.timer_outlined,
    'note': Icons.edit_note_rounded,
    'account': Icons.account_circle_outlined,
    'heart': Icons.favorite_rounded,
    'shuffle': Icons.shuffle_rounded,
    'repeat': Icons.repeat_rounded,
    'next': Icons.skip_next_rounded,
    'speed': Icons.speed_rounded,
    'cut': Icons.content_cut_rounded,
    'queue': Icons.playlist_play_rounded,
    'lyrics': Icons.lyrics_outlined,
    'edit': Icons.edit_outlined,
    'share': Icons.share_outlined,
    'split': Icons.call_split_rounded,
    'guess': Icons.travel_explore_rounded,
    'ringtone': Icons.ring_volume_rounded,
    'delete': Icons.delete_outline_rounded,
    'merge': Icons.merge_type_rounded,
    'alarm': Icons.alarm_rounded,
    'timer': Icons.timer_rounded,
    'radio': Icons.radio_rounded,
    'video': Icons.videocam_rounded,
    'backup': Icons.cloud_upload_outlined,
    'vip': Icons.workspace_premium_rounded,
  };

  Widget _line(String raw) {
    final int bar = raw.indexOf('|');
    final String name = bar < 0 ? '' : raw.substring(0, bar);
    final String text = bar < 0 ? raw : raw.substring(bar + 1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.glass,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_icons[name] ?? Icons.circle, color: AppColors.pink, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(GuideSection s) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                s.title,
                style: const TextStyle(
                  color: AppColors.textHi,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final String l in s.lines) _line(l),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String code = AppStrings.of(context).code;
    final List<GuideSection> sections = guideFor(code);
    // 這個語言還沒有自己的說明書：顯示英文，並用使用者的語言說明一下。
    final String intro = guideHas(code)
        ? context.tr('guide_intro')
        : '${context.tr('guide_english_note')} ${context.tr('guide_intro')}';
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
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
                    Expanded(
                      child: Text(
                        context.tr('guide_title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(
                          intro,
                          style: const TextStyle(
                            color: AppColors.textLow,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                      for (int i = 0; i < sections.length; i++)
                        _section(sections[i]),
                      const SizedBox(height: 6),
                      const Center(
                        child: Text(
                          'v$kAppVersion',
                          style: TextStyle(color: AppColors.textLow, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
