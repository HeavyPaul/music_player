// 節慶日的祝福：通知頁最上面顯示一句話和一個勳章。只用日期算，不用上網。

import 'package:flutter/material.dart';

class Greeting {
  const Greeting(this.key, this.emoji, this.color);

  /// 多國語言文字的鍵名。
  final String key;
  final String emoji;
  final Color color;
}

/// 第 [nth] 個星期 [weekday]（1 = 星期一）是幾號。
int _nthWeekday(int year, int month, int weekday, int nth) {
  final int first = DateTime(year, month, 1).weekday;
  return 1 + ((weekday - first) % 7 + 7) % 7 + (nth - 1) * 7;
}

/// 今天有沒有要祝福的節日（[country] 是兩個字母的國家代碼，可以是空字串）。
Greeting? todaysGreeting(DateTime d, String country) {
  final int m = d.month;
  final int day = d.day;
  final bool us = country.toUpperCase() == 'US';
  if ((m == 12 && day >= 24 && day <= 25)) {
    return const Greeting('gr_xmas', '🎄', Color(0xFFE5484D));
  }
  if ((m == 12 && day == 31) || (m == 1 && day == 1)) {
    return const Greeting('gr_newyear', '🎆', Color(0xFFF5B63D));
  }
  if (m == 2 && day == 14) return const Greeting('gr_valentine', '💝', Color(0xFFEC4899));
  if (m == 10 && day == 31) return const Greeting('gr_halloween', '🎃', Color(0xFFF97316));
  if (us && m == 7 && day == 4) return const Greeting('gr_july4', '🎇', Color(0xFF3B82F6));
  if (us && m == 11 && day == _nthWeekday(d.year, 11, DateTime.thursday, 4)) {
    return const Greeting('gr_thanks', '🦃', Color(0xFFB45309));
  }
  return null;
}
