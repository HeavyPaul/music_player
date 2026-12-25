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
  if (a.date > 0 && a.days == 0) return a.date == dayKey(d0); // 指定日期：只在那一天
  if (a.days == 0) {
    // 只響一次的鬧鐘：只在「下一次」那一天響。
    final DateTime todayAt = DateTime(today.year, today.month, today.day, a.hour, a.minute);
    final DateTime first = todayAt.isAfter(now) ? today : DateTime(today.year, today.month, today.day + 1);
    return d0 == first;
  }
  // 每天／每週的提醒可以指定從哪一天開始：開始的日子以前不響。
  if (a.date > 0 && dayKey(d0) < a.date) return false;
  return (a.days & (1 << (d0.weekday - 1))) != 0;
}

/// 行事曆只列「提醒」和「指定某一天的鬧鐘」。一般鬧鐘（沒有指定日期）到通知頁看就好，這裡不列。
bool listedInCalendar(AlarmItem a) => a.isReminder || a.date > 0;

/// [day] 這一天在行事曆上有沒有東西會響（小圓點用）。
bool anyRingOnDay(Iterable<AlarmItem> items, DateTime day, DateTime now) =>
    items.any((AlarmItem a) => listedInCalendar(a) && ringsOnDay(a, day, now));

/// [day] 這一天行事曆要列出的提醒和指定日期的鬧鐘，依時間排好。
List<AlarmItem> ringsForDay(Iterable<AlarmItem> items, DateTime day, DateTime now) {
  final List<AlarmItem> out = items.where((AlarmItem a) => listedInCalendar(a) && ringsOnDay(a, day, now)).toList();
  out.sort((AlarmItem x, AlarmItem y) => (x.hour * 60 + x.minute).compareTo(y.hour * 60 + y.minute));
  return out;
}

/// 這個月的第一天是星期幾（星期日 = 0）。
int sundayFirstOffset(DateTime firstOfMonth) => firstOfMonth.weekday % 7;

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;
