// 這個檔案管「猜歌手」找到之後的選單：列出找到的歌手，讓你挑一個，或選「不改」。

import 'package:flutter/material.dart';

import 'i18n.dart';
import 'sheets.dart';
import 'theme.dart';

/// 回傳你點的歌手；選「不改」或點外面就回傳 null。
Future<String?> chooseGuessedArtist(BuildContext context, List<String> names) {
  return showAppSheet<String>(context, (BuildContext c) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(c.tr('guess_pick_title')),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.5),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: <Widget>[
                  for (final String n in names)
                    ListTile(
                      leading: const Icon(Icons.person_outline_rounded, color: AppColors.pink),
                      title: Text(
                        n,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textHi, fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      onTap: () => Navigator.of(c).pop(n),
                    ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.close_rounded, color: AppColors.textMid),
            title: Text(
              c.tr('guess_keep'),
              style: const TextStyle(color: AppColors.textMid, fontSize: 15),
            ),
            onTap: () => Navigator.of(c).pop(),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  });
}
