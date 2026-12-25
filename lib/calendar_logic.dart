// 行事曆的判斷：某一天有沒有鬧鐘或提醒會響。（純計算，沒有畫面，方便測試。）

import 'alarm.dart';

int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

/// 這個鬧鐘或提醒，在 [day] 這一天會不會響（過去的日子、已經響過的時間都不算）。
bool ringsOnDay(AlarmItem a, DateTime day, DateTime now) {
  if (!a.on) return false;
  final DateTime d0 = DateTime(day.year, day.month, day.day);
  final DateTime today = DateTime(now.year, now.month, now.day);
  if (d0.isBefore(today)) return false;
  final DateTime at = DateTime(d0.year, d0.month, d0.day, a.hour, a.minute);
  if (!at.isAfter(now)) return false;
  if (a.isReminder) return a.date == dayKey(d0);
  if (a.days == 0) {
    // 只響一次的鬧鐘：只在「下一次」那一天響。
    final DateTime todayAt = DateTime(today.year, today.month, today.day, a.hour, a.minute);
    final DateTime first = todayAt.isAfter(now) ? today : DateTime(today.year, today.month, today.day + 1);
    return d0 == first;
  }
  return (a.days & (1 << (d0.weekday - 1))) != 0;
}

/// [day] 這一天會響的鬧鐘和提醒，依時間排好。
List<AlarmItem> ringsForDay(Iterable<AlarmItem> items, DateTime day, DateTime now) {
  final List<AlarmItem> out = items.where((AlarmItem a) => ringsOnDay(a, day, now)).toList();
  out.sort((AlarmItem x, AlarmItem y) => (x.hour * 60 + x.minute).compareTo(y.hour * 60 + y.minute));
  return out;
}

/// 這個月的第一天是星期幾（星期日 = 0）。
int sundayFirstOffset(DateTime firstOfMonth) => firstOfMonth.weekday % 7;

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;
