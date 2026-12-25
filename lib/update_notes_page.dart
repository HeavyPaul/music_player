// 「更新紀錄」頁：從設定進來，列出每個版本改了什麼（最新的在最上面）。
// 有兩個版本：「給使用者看」（口語、簡短，之後可以開放給使用者）和「給開發者看」（技術細節）。
// 內容放在 update_notes_data.dart（自動產生，不要直接改）。
// 要改內容：改 v4dev/update_notes_src.py，再執行 gen_notes.py。每次發新版都要加一筆。

import 'package:flutter/material.dart';

import 'i18n.dart';
import 'theme.dart';
import 'update_notes_data.dart';

void openUpdateNotes(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const UpdateNotesPage()),
  );
}

class UpdateNotesPage extends StatefulWidget {
  const UpdateNotesPage({super.key});

  @override
  State<UpdateNotesPage> createState() => _UpdateNotesPageState();
}

class _UpdateNotesPageState extends State<UpdateNotesPage> {
  /// false = 給使用者看；true = 給開發者看。
  bool _dev = false;

  Widget _tab(String label, bool dev) {
    final bool on = _dev == dev;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ChoiceChip(
          label: SizedBox(width: double.infinity, child: Text(label, textAlign: TextAlign.center)),
          selected: on,
          showCheckmark: false,
          onSelected: (bool v) => setState(() => _dev = dev),
          selectedColor: AppColors.violet,
          backgroundColor: AppColors.glass,
          labelStyle: TextStyle(
            color: on ? Colors.white : AppColors.textMid,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
    );
  }

  Widget _card(UpdateNote n, List<String> lines, bool current) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: current ? AppColors.pink : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'v${n.version}',
                style: const TextStyle(color: AppColors.textHi, fontSize: 18, fontWeight: FontWeight.w800),
              ),
              if (current) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.pink.withAlpha(40),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.pink),
                  ),
                  child: Text(
                    context.tr('upd_current'),
                    style: const TextStyle(color: AppColors.pink, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              const Spacer(),
              if (n.date.isNotEmpty) Text(n.date, style: const TextStyle(color: AppColors.textLow, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 10),
          for (final String l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 10),
                    child: Icon(Icons.circle, size: 6, color: AppColors.violetSoft),
                  ),
                  Expanded(
                    child: Text(
                      l,
                      style: TextStyle(
                        color: AppColors.textHi,
                        fontSize: _dev ? 13.5 : 15,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String code = AppStrings.of(context).code;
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
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textHi, size: 20),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Text(
                        context.tr('settings_updates'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textHi, fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: <Widget>[
                    _tab(context.tr('upd_tab_users'), false),
                    _tab(context.tr('upd_tab_dev'), true),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: <Widget>[
                    if (_dev)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(
                          context.tr('upd_dev_note'),
                          style: const TextStyle(color: AppColors.textLow, fontSize: 13, height: 1.4),
                        ),
                      ),
                    for (int i = 0; i < kUpdateNotes.length; i++)
                      _card(
                        kUpdateNotes[i],
                        _dev
                            ? kUpdateNotes[i].dev
                            : (kUpdateNotes[i].users[code] ?? kUpdateNotes[i].users['en'] ?? const <String>[]),
                        i == 0,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
