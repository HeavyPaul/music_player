// 節慶日的祝福：通知頁最上面顯示一句話和一個勳章。
// 規則：只有「日曆」自動偵測到今天是國定假日才出現（用手機地區的國定假日資料），不用寫死的日期。
// 認得的節日用專屬的祝福語和圖案；不認得的國定假日就直接顯示假日的名字。

import 'package:flutter/material.dart';

class Greeting {
  const Greeting(this.key, this.emoji, this.color, {this.name = ''});

  /// 多國語言文字的鍵名。空字串＝直接顯示 [name]（假日本來的名字）。
  final String key;
  final String emoji;
  final Color color;
  final String name;
}

/// 今天有沒有要祝福的節日。[names] 是日曆偵測到今天的國定假日名字（沒有就是空的）。
Greeting? todaysGreeting(List<String> names, [String country = '']) {
  if (names.isEmpty) return null;
  final String all = names.join(' ').toLowerCase();
  bool has(List<String> words) => words.any((String w) => all.contains(w));
  if (has(const <String>['christmas', 'xmas', 'navidad', 'noël', 'noel', 'weihnacht', 'natal', '聖誕', '圣诞', 'クリスマス'])) {
    return const Greeting('gr_xmas', '🎄', Color(0xFFE5484D));
  }
  if (has(const <String>['new year', 'año nuevo', 'neujahr', 'nouvel an', 'ano novo', '元旦', '開國紀念', '元日', '新年'])) {
    return const Greeting('gr_newyear', '🎆', Color(0xFFF5B63D));
  }
  if (has(const <String>['valentine'])) return const Greeting('gr_valentine', '💝', Color(0xFFEC4899));
  if (has(const <String>['halloween'])) return const Greeting('gr_halloween', '🎃', Color(0xFFF97316));
  if (country.toUpperCase() == 'US' && has(const <String>['independence day'])) return const Greeting('gr_july4', '🎇', Color(0xFF3B82F6));
  if (has(const <String>['thanksgiving'])) return const Greeting('gr_thanks', '🦃', Color(0xFFB45309));
  return Greeting('', '🎉', const Color(0xFF8B5CF6), name: names.first);
}
