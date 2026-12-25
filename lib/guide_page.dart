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

  Widget _line(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(right: 9),
            child: Text(
              '•',
              style: TextStyle(
                color: AppColors.pink,
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.textMid,
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(GuideSection s, bool open) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ExpansionTile(
            key: PageStorageKey<String>('guide_${s.id}'),
            initiallyExpanded: open,
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: AppColors.pink,
            collapsedIconColor: AppColors.textMid,
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(
              s.title,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            children: <Widget>[
              for (final String l in s.lines) _line(l),
            ],
          ),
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
                        _section(sections[i], i == 0),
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
