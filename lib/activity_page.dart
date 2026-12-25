// 「活動」頁（右上角鈴鐺）：上面的分頁——通知、行事曆、筆記、歷史記錄、已刪除。
//   通知：進行中的背景工作和倒數、已開的鬧鐘和接下來的提醒（每秒跳動的倒數）、最近發生的事（最多 1 天，之後只留在歷史記錄；點「鬧鐘響了」可以看貪睡明細）
//     每個區塊有圖示和數量；最近發生的事照「今天／昨天」分組；上次打開之後才新來的，會有一圈淡淡的顏色
//   歷史記錄：聽過的歌和時間，還有新放進來的歌（有小紅框；第一次點：改名字，存好就跳到那個資料夾、紅框消失；之後點：直接播那首歌），
//     新錄好的錄音（有小紅框；點一下跳到錄音清單，紅框消失），
//     新影片（有小紅框；第一次點：改名字，存好就跳到影片清單、紅框消失；之後點：跳到影片清單），
//     還有自己整理音樂的紀錄（加進或拿出我的最愛、加進哪個歌單）
//   已刪除：刪掉的通知和歷史記錄，30 天內可以復原
//   歷史記錄和已刪除上面都有四個標籤：全部、新的、Podcast 與電台、最愛與歌單（加進或拿出我的最愛、加進哪個歌單）

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'activity.dart';
import 'alarm.dart';
import 'alarm_ui.dart' show openAlarmEditor;
import 'bg_job.dart';
import 'controller.dart';
import 'list_pages.dart' show SongListPage;
import 'native_tools.dart' show clockText;
import 'online.dart';
import 'record_ui.dart' show RecorderPage;
import 'ring_detail_ui.dart' show showRingDetail;
import 'watch_detail_ui.dart' show showCountdownDetail, showWatchDetail;
import 'sheets.dart';
import 'i18n.dart';
import 'calendar_tab.dart';
import 'notes.dart';
import 'notes_ui.dart';
import 'song_edit_ui.dart' show showEditSong;
import 'theme.dart';
import 'timer_tools.dart' show countdownCtl, kCountdownAddOptions, stopwatchCtl;
import 'timer_ui.dart' show addCountdownTime, countdownLabel;
import 'video_library.dart' show VideoItem, videos;
import 'video_ui.dart' show VideosPage, openVideo;

/// 新歌的小紅框顏色。
const Color _kNewRed = Color(0xFFFF4D4D);

void openActivity(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const ActivityPage()),
  );
}

/// 鈴鐺按鈕：點一下打開「活動」頁。有新通知，或歷史記錄裡還有沒點的紅框時，右上角有一個小紅點。
/// 首頁上面那一排和鬧鐘頁的標題列都用它。
class ActivityBell extends StatelessWidget {
  const ActivityBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[ActivityLog.instance, BgJobs.instance]),
      builder: (BuildContext c, Widget? child) {
        // 紅點只說「有新的東西」，點進去看過一次就消失（歷史記錄裡還沒改名的紅框 NEW 還留在那一列上，但不會讓鈴鐺一直亮）。
        final bool dot = ActivityLog.instance.unread > 0 || ActivityLog.instance.unreadHistory > 0;
        final bool working = BgJobs.instance.any;
        return IconButton(
          tooltip: c.tr('act_title'),
          icon: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              const Icon(Icons.notifications_none_rounded, color: AppColors.textHi, size: 26),
              if (dot)
                Positioned(
                  right: 1,
                  top: 1,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(color: AppColors.pink, shape: BoxShape.circle),
                  ),
                ),
              // 背景工作（做新歌、合併、剪影片、下載）進行中：鈴鐺右下角一個轉圈的小圓環，點進去看進度。
              if (working)
                const Positioned(
                  right: -3,
                  bottom: -3,
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.amber),
                  ),
                ),
            ],
          ),
          onPressed: () => openActivity(c),
        );
      },
    );
  }
}

/// 這個鬧鐘下一次會響的時間（算不出來就是 null）。星期：bit0 = 星期一。
DateTime? nextRing(AlarmItem a, DateTime now) {
  if (a.date > 0 && a.days == 0) {
    // 指定了日期：只響那一天，時間過了就沒有「下一次」。
    final DateTime t = DateTime(a.date ~/ 10000, (a.date ~/ 100) % 100, a.date % 100, a.hour, a.minute);
    return t.isAfter(now) ? t : null;
  }
  // 每天／每週的提醒可以指定從哪一天開始：開始那天的 0 點以前都不算。
  DateTime from = now;
  if (a.date > 0) {
    final DateTime start = DateTime(a.date ~/ 10000, (a.date ~/ 100) % 100, a.date % 100);
    if (start.isAfter(now)) from = start.subtract(const Duration(milliseconds: 1));
  }
  for (int d = 0; d <= 8; d++) {
    final DateTime t = DateTime(from.year, from.month, from.day + d, a.hour, a.minute);
    if (!t.isAfter(from)) continue;
    if (a.days == 0 || (a.days & (1 << (t.weekday - 1))) != 0) return t;
  }
  return null;
}

/// 每秒重畫一次裡面的東西（倒數計時用）。[onTick] 在每次重畫之前呼叫。
class _EverySecond extends StatefulWidget {
  const _EverySecond({required this.builder, this.onTick});

  final WidgetBuilder builder;
  final VoidCallback? onTick;

  @override
  State<_EverySecond> createState() => _EverySecondState();
}

class _EverySecondState extends State<_EverySecond> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) return;
      widget.onTick?.call();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  int _tab = 0;

  /// 「歷史記錄」和「已刪除」各自選的標籤（見 [HistoryFilter]）。
  int _hFilter = HistoryFilter.all;
  int _dFilter = HistoryFilter.all;

  /// 打開這一頁的那一刻，「通知」和「歷史記錄」上次看是幾點：比這個晚的就是這次才新來的（列上有淡淡的顏色）。
  /// 先記下來再標成已讀，所以這一頁開著的時候高亮不會消失，離開再進來就沒有了。
  int _newSince = 0;
  int _hNewSince = 0;

  @override
  void initState() {
    super.initState();
    _newSince = ActivityLog.instance.seenAt; // 一定要在 markSeen 之前記下來
    _hNewSince = ActivityLog.instance.historySeenAt;
    ActivityLog.instance.markSeen(); // 一開始在「通知」分頁；「歷史記錄」要點進去才算看過
    ActivityLog.instance.addListener(_seenWhileOpen);
    ActivityLog.instance.purgeTrash();
    unawaited(notes.load());
  }

  /// 這一頁開著的時候新來的通知，眼前就看到了，算已讀（鈴鐺的紅點不會在離開後又亮起來）。
  void _seenWhileOpen() {
    final ActivityLog log = ActivityLog.instance;
    if (_tab == 0 && log.unread > 0) log.markSeen();
    if (_tab == 3 && log.unreadHistory > 0) log.markHistorySeen();
  }

  @override
  void dispose() {
    ActivityLog.instance.removeListener(_seenWhileOpen);
    scheduleMicrotask(_tab >= 3 ? ActivityLog.instance.markHistorySeen : ActivityLog.instance.markSeen);
    super.dispose();
  }

  /// 這個分頁有沒有還沒完成的東西（標籤上亮一個小紅點）：通知＝有工作、倒數、碼錶在跑；歷史記錄＝還有紅框沒處理。
  bool _pending(int i) {
    // 通知：Recent 有新的才亮，點進去就沒有，直到下一則；歷史記錄：有新放進去的才亮，點進去就沒有。
    if (i == 0) return ActivityLog.instance.unread > 0;
    if (i == 3) return ActivityLog.instance.unreadHistory > 0;
    return false;
  }

  Widget _chip(String label, int i) {
    // 「已刪除」是從歷史記錄裡面打開的（_tab == 4），這時候上面還是亮「歷史記錄」。
    final bool on = _tab == i || (i == 3 && _tab == 4);
    final Widget text = _pending(i)
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(child: Text(label, maxLines: 1)),
              const SizedBox(width: 5),
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(color: _kNewRed, shape: BoxShape.circle),
              ),
            ],
          )
        : Text(label);
    // 四個分頁剛好排滿螢幕寬度：字會自己縮小，不用左右滑，每個分頁的小紅點都看得到。
    return Expanded(
      child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: ChoiceChip(
        label: FittedBox(fit: BoxFit.scaleDown, child: text),
        labelPadding: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        visualDensity: VisualDensity.compact,
        selected: on,
        showCheckmark: false,
        onSelected: (bool v) {
          setState(() => _tab = i);
          if (i == 0) ActivityLog.instance.markSeen();
          if (i == 3) ActivityLog.instance.markHistorySeen();
        },
        selectedColor: AppColors.violet,
        backgroundColor: AppColors.glass,
        labelStyle: TextStyle(
          color: on ? Colors.white : AppColors.textMid,
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
        ),
        side: const BorderSide(color: AppColors.line),
      ),
      ),
    );
  }

  /// 區塊標題：左邊一個淡色圓角底的小圖示，後面是名字和數量，再往右一條細線。
  Widget _head(String text, {IconData? icon, Color color = AppColors.violetSoft, int count = 0}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 9),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: color.withAlpha(40), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, color: color, size: 16),
            ),
            const SizedBox(width: 9),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textHi,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
          if (count > 0) ...<Widget>[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: color.withAlpha(46), borderRadius: BorderRadius.circular(10)),
              child: Text('$count', style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
          ],
          const SizedBox(width: 12),
          Expanded(child: Container(height: 1, color: AppColors.line)),
        ],
      ),
    );
  }

  /// 「今天／昨天／月/日」的小標題（清單裡每換一天出現一次）。
  Widget _dayHead(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textLow,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  String _dayLabel(BuildContext context, int nowMs, int ms) {
    final int n = dayDiff(nowMs, ms);
    if (n == 0) return context.tr('act_today');
    if (n == 1) return context.tr('act_yesterday');
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.month)}/${two(d.day)}';
  }

  /// 清單裡每換一天就插一個日期標題（標題用 String 代表）。[onlyIfOlder]：全部都是今天的時候不插（沒必要）。
  List<Object> _withDays(BuildContext context, List<Object> items, {bool onlyIfOlder = false}) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    int at(Object o) => o is PlayRecord ? o.at : (o as ActEvent).at;
    if (onlyIfOlder && items.every((Object o) => dayDiff(now, at(o)) == 0)) return items;
    final List<Object> out = <Object>[];
    int last = -1;
    for (final Object o in items) {
      final int k = dayKeyOf(at(o));
      if (k != last) {
        out.add(_dayLabel(context, now, at(o)));
        last = k;
      }
      out.add(o);
    }
    return out;
  }

  /// 這個分頁這次打開之後才新來的？（用來給那一列淡淡的顏色）
  bool _isNewSince(int at) => at > (_tab >= 3 ? _hNewSince : _newSince);

  /// 沒有東西的時候：一個大圓圈圖示加一句話。
  Widget _emptyBlock(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.violet.withAlpha(34),
              border: Border.all(color: AppColors.violet.withAlpha(70)),
            ),
            child: Icon(icon, color: AppColors.violetSoft, size: 36),
          ),
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMid, fontSize: 14.5, height: 1.45),
          ),
        ],
      ),
    );
  }

  /// 新歌旁邊的小紅框「NEW」：還沒改過名字。
  Widget _newBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: _kNewRed, width: 1.5),
      ),
      child: Text(
        context.tr('act_new_badge'),
        style: const TextStyle(color: _kNewRed, fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.2),
      ),
    );
  }

  Widget _row(
    IconData icon,
    Color color,
    String text, {
    String? sub,
    Widget? extra,
    Widget? trailing,
    bool fresh = false,
    bool isNew = false,
  }) {
    // isNew：這次打開之後才新來的，整列淡淡地染上圖示的顏色。
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: isNew ? Color.alphaBlend(color.withAlpha(26), AppColors.glass) : AppColors.glass,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isNew ? color.withAlpha(140) : AppColors.line),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: color, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (fresh)
                  Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        WidgetSpan(alignment: PlaceholderAlignment.middle, child: _newBadge()),
                        TextSpan(text: '  $text'),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textHi, fontSize: 14.5, height: 1.3),
                  )
                else
                  Text(
                    text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textHi, fontSize: 14.5, height: 1.3),
                  ),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(sub, style: const TextStyle(color: AppColors.textLow, fontSize: 12.5)),
                  ),
                if (extra != null) extra,
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  /// 秒數 → 「時:分:秒」（超過一天會多一個「N天」），倒數用。
  String _hms(int totalSec) {
    final int s = totalSec < 0 ? 0 : totalSec;
    String two(int v) => v.toString().padLeft(2, '0');
    final int d = s ~/ 86400;
    final String core = '${two((s % 86400) ~/ 3600)}:${two((s % 3600) ~/ 60)}:${two(s % 60)}';
    return d > 0 ? '${d}d $core' : core;
  }

  /// 一個已開的鬧鐘：副標題是每秒跳動的倒數。點一下跟鬧鐘頁一樣打開編輯視窗（就在這一頁上面彈出來，不換頁）；
  /// 右邊的開關可以直接把它關掉。
  Widget _alarmRow(BuildContext context, AlarmItem a, DateTime next, DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    final String time = '${two(a.hour)}:${two(a.minute)}';
    final int left = (next.difference(now).inMilliseconds + 999) ~/ 1000;
    final String at = fmtStamp(next.millisecondsSinceEpoch).substring(0, 11);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => unawaited(openAlarmEditor(context, existing: a)),
      child: _row(
        Icons.alarm_rounded,
        AppColors.cyan,
        time,
        sub: '${context.tr('act_in', <String, String>{'t': _hms(left)})} · $at\n♪ ${alarms.sourceLabel(context, a.source)}',
        trailing: Switch(
          value: true,
          onChanged: (bool v) {
            if (v) return;
            a.on = false;
            unawaited(alarms.save());
            plainToast(context.tr('act_alarm_off', <String, String>{'t': time}));
          },
        ),
      ),
    );
  }

  /// 接下來要響的提醒（行事曆提醒）：副標題是每秒跳動的倒數。這裡只看；要刪在「行事曆」那一頁。
  Widget _reminderRow(BuildContext context, AlarmItem a, DateTime next, DateTime now) {
    final int left = (next.difference(now).inMilliseconds + 999) ~/ 1000;
    final String at = fmtStamp(next.millisecondsSinceEpoch).substring(0, 11);
    final String voice = a.isRec ? ' · ${context.tr('rem_voice')}' : '';
    final String repeat = a.days != 0 ? ' · ${alarms.daysText(context, a)}' : '';
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => unawaited(_reminderInfo(context, a, next)),
      child: _row(
        Icons.event_rounded,
        AppColors.amber,
        a.note.isEmpty ? context.tr('rem_default') : a.note,
        sub: '${context.tr('act_in', <String, String>{'t': _hms(left)})} · $at$voice$repeat',
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textLow),
      ),
    );
  }

  /// 點一個接下來的提醒：看備註、什麼時候響、怎麼重複，可以刪掉它。
  Future<void> _reminderInfo(BuildContext context, AlarmItem a, DateTime next) {
    final String title = a.note.isEmpty ? context.tr('rem_default') : a.note;
    final String voice = a.isRec ? '\n${context.tr('rem_voice')}' : '';
    final String repeat = a.days != 0 ? '\n${alarms.daysText(context, a)}' : '';
    return showAppSheet<void>(
      context,
      (BuildContext sc) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(title),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
            child: Text(
              '${fmtStamp(next.millisecondsSinceEpoch).substring(0, 11)}$voice$repeat',
              style: const TextStyle(color: AppColors.textMid, fontSize: 14.5, height: 1.4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                OutlinedButton(onPressed: () => Navigator.of(sc).pop(), child: Text(sc.tr('close'))),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () {
                    Navigator.of(sc).pop();
                    alarms.removeReminder(a);
                    plainToast(trNow('rem_deleted'));
                  },
                  child: Text(sc.tr('delete')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 正在跑的倒數計時：剩下的時間每秒跳動，右邊可以取消。
  Widget _countdownRow(BuildContext context) {
    final int left = (countdownCtl.remainingMs + 999) ~/ 1000;
    return _row(
      Icons.timer_rounded,
      AppColors.amber,
      _hms(left),
      sub: '${context.tr('alm_tab_countdown')} · ${context.tr('live_rings_at', <String, String>{'time': clockText(countdownCtl.endMs)})}',
      extra: _addTimeRow(context),
      trailing: IconButton(
        tooltip: context.tr('cancel'),
        icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
        onPressed: () => unawaited(countdownCtl.cancel()),
      ),
    );
  }

  /// 正在跑（或暫停中）的碼錶：時間每秒跳動，下面有「暫停／繼續」和「停止」兩個按鈕。
  Widget _stopwatchRow(BuildContext context) {
    final bool running = stopwatchCtl.running;
    return _row(
      Icons.timer_outlined,
      AppColors.cyan,
      _hms(stopwatchCtl.elapsedMs ~/ 1000),
      sub: '${context.tr('alm_tab_stopwatch')} · ${context.tr(running ? 'live_running' : 'live_paused')}',
      extra: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: <Widget>[
            _watchButton(
              running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              context.tr(running ? 'sw_pause' : 'sw_resume'),
              AppColors.cyan,
              running ? stopwatchCtl.pause : stopwatchCtl.start,
            ),
            const SizedBox(width: 8),
            _watchButton(Icons.stop_rounded, context.tr('sw_stop'), AppColors.pink, stopwatchCtl.stop),
          ],
        ),
      ),
    );
  }

  Widget _watchButton(IconData icon, String label, Color color, VoidCallback onTap) {
    return Material(
      color: color.withAlpha(36),
      shape: StadiumBorder(side: BorderSide(color: color.withAlpha(120))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }

  /// 倒數卡片裡的「加時間」按鈕（+1 秒 … +60 分）：點一下就把那麼多時間加到正在跑的倒數上。
  Widget _addTimeRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final int s in kCountdownAddOptions)
            Material(
              color: AppColors.amber.withAlpha(36),
              shape: StadiumBorder(side: BorderSide(color: AppColors.amber.withAlpha(120))),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => unawaited(addCountdownTime(context, s)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  child: Text(
                    '+${countdownLabel(context, s)}',
                    style: const TextStyle(color: AppColors.amber, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 「倒數」和「鬧鐘」兩區：每秒重畫一次，所以數字會一直跳。
  Widget _liveSection(BuildContext context) {
    final DateTime now = DateTime.now();
    final List<MapEntry<AlarmItem, DateTime>> ring = <MapEntry<AlarmItem, DateTime>>[];
    for (final AlarmItem a in alarms.items) {
      if (!a.on || a.isReminder) continue;
      final DateTime? t = nextRing(a, now);
      if (t != null) ring.add(MapEntry<AlarmItem, DateTime>(a, t));
    }
    ring.sort((MapEntry<AlarmItem, DateTime> a, MapEntry<AlarmItem, DateTime> b) => a.value.compareTo(b.value));
    final List<MapEntry<AlarmItem, DateTime>> rems = <MapEntry<AlarmItem, DateTime>>[];
    for (final AlarmItem a in alarms.items) {
      if (!a.on || !a.isReminder) continue;
      final DateTime? t = nextRing(a, now);
      if (t != null) rems.add(MapEntry<AlarmItem, DateTime>(a, t));
    }
    rems.sort((MapEntry<AlarmItem, DateTime> a, MapEntry<AlarmItem, DateTime> b) => a.value.compareTo(b.value));
    // 沒有東西的區塊整塊不顯示（標題和「沒有…」那一列都不出現）；有東西才出現。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (ring.isNotEmpty) ...<Widget>[
          _head(context.tr('act_alarms'), icon: Icons.alarm_rounded, color: AppColors.cyan, count: ring.length),
          for (final MapEntry<AlarmItem, DateTime> e in ring) _alarmRow(context, e.key, e.value, now),
        ],
        if (rems.isNotEmpty) ...<Widget>[
          _head(context.tr('act_reminders'), icon: Icons.event_rounded, color: AppColors.amber, count: rems.length),
          for (final MapEntry<AlarmItem, DateTime> e in rems) _reminderRow(context, e.key, e.value, now),
        ],
        if (stopwatchCtl.running || stopwatchCtl.paused) ...<Widget>[
          _head(context.tr('alm_tab_stopwatch'), icon: Icons.timer_outlined, color: AppColors.cyan),
          _stopwatchRow(context),
        ],
        if (countdownCtl.running) ...<Widget>[
          _head(context.tr('alm_tab_countdown'), icon: Icons.timer_rounded, color: AppColors.amber),
          _countdownRow(context),
        ],
      ],
    );
  }

  IconData _icon(ActKind k) {
    switch (k) {
      case ActKind.job:
        return Icons.check_circle_outline_rounded;
      case ActKind.added:
        return Icons.library_add_outlined;
      case ActKind.deleted:
        return Icons.delete_outline_rounded;
      case ActKind.rang:
        return Icons.alarm_on_rounded;
      case ActKind.favOn:
        return Icons.favorite_rounded;
      case ActKind.favOff:
        return Icons.heart_broken_outlined;
      case ActKind.plist:
        return Icons.playlist_add_rounded;
      case ActKind.watch:
        return Icons.timer_outlined;
    }
  }

  /// 一則通知。有歌的（「新歌」）：還有紅框（第一次點）→ 改名字，存好就跳到那個資料夾，紅框消失；
  /// 已經讀過 → 點一下直接播那首歌；長按有「播放、改名字、打開資料夾」。
  Widget _eventRow(BuildContext context, ActEvent e,
      {required Widget trailing, bool tappable = true, bool clockOnly = false}) {
    // 一般鬧鐘響的紀錄（有鬧鐘編號）：點一下看明細，右邊多一個小箭頭提示
    final bool ring = tappable && e.kind == ActKind.rang && e.ref != null;
    // 碼錶停止的紀錄：點一下看開始、暫停、繼續、停止的時間
    final bool watch = tappable && e.kind == ActKind.watch && e.steps.isNotEmpty;
    // 倒數結束的紀錄（沒有鬧鐘編號、有開始和結束的時間）：點一下看從幾點開始、設多久、加了多少
    final bool countdown = tappable && e.kind == ActKind.rang && e.ref == null && e.steps.isNotEmpty;
    // 影片做好了的通知：點一下跳到影片清單
    final bool toVideos = tappable && e.kind == ActKind.job && e.go == 'videos';
    final Widget row = _row(
      _icon(e.kind),
      e.kind == ActKind.deleted ? AppColors.rose : AppColors.pink,
      e.text,
      sub: clockOnly ? fmtClock(e.at) : fmtStamp(e.at),
      isNew: tappable && _isNewSince(e.at),
      trailing: (ring || watch || countdown || toVideos)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[const Icon(Icons.chevron_right_rounded, color: AppColors.textLow), trailing],
            )
          : trailing,
      fresh: tappable && e.fresh,
    );
    if (toVideos) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _openVideos,
        child: row,
      );
    }
    if (ring) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(showRingDetail(context, e)),
        child: row,
      );
    }
    if (countdown) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(showCountdownDetail(context, e)),
        child: row,
      );
    }
    if (watch) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(showWatchDetail(context, e)),
        child: row,
      );
    }
    if (tappable && e.rec != null) {
      // 新錄音：點一下（或長按）打開錄音清單，紅框拿掉
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openRecordings(e),
        onLongPress: () => _openRecordings(e),
        child: row,
      );
    }
    if (tappable && e.videoIds.isNotEmpty) {
      // 新影片：第一次（紅框還在）→ 改名字，存好就跳到影片清單；之後 → 直接跳到影片清單。長按有選單。
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(_tapNewVideo(e)),
        onLongPress: () => unawaited(_tapNewVideo(e, menu: true)),
        child: row,
      );
    }
    if (!tappable || e.songIds.isEmpty) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => unawaited(_tapNewSong(e)),
      onLongPress: () => unawaited(_tapNewSong(e, menu: true)),
      child: row,
    );
  }

  /// 這則通知裡的影片（影片清單裡還找得到的）。清單還沒讀過就先讀一次。
  Future<List<VideoItem>> _videosOf(ActEvent e) async {
    if (!videos.loaded) await videos.load(silent: true);
    final Set<int> want = e.videoIds.toSet();
    return <VideoItem>[for (final VideoItem v in videos.items) if (want.contains(v.id)) v];
  }

  /// 「新影片」這一列被點了：紅框還在 → 先問新名字（按了「儲存」才算讀過），再跳到影片清單；
  /// 讀過了 → 直接跳到影片清單。好幾部影片時先選一部。長按有「播放、改名字、打開資料夾」。
  Future<void> _tapNewVideo(ActEvent e, {bool menu = false}) async {
    final List<VideoItem> list = await _videosOf(e);
    if (!mounted) return;
    if (list.isEmpty) {
      showToast(context, context.tr('act_video_gone'));
      return;
    }
    if (!menu && !e.fresh) {
      _openVideos();
      return;
    }
    final VideoItem? v = list.length == 1 ? list.first : await _pickVideo(list);
    if (v == null || !mounted) return;
    if (menu) {
      await _videoSheet(v, e);
    } else {
      await _renameNewVideo(v, e, thenOpen: true);
    }
  }

  /// 改影片的名字（只改 App 裡顯示的名字）：按了「儲存」才算讀過（紅框拿掉）；[thenOpen] 時存好就跳到影片清單。
  Future<void> _renameNewVideo(VideoItem v, ActEvent e, {bool thenOpen = false}) async {
    final String? name = await askText(
      context,
      title: context.tr('rename'),
      initial: v.title,
      hint: context.tr('name_hint'),
      okLabel: context.tr('save'),
      maxLength: 80,
    );
    if (name == null) return;
    if (name.trim() != v.title) await videos.renameVideo(v, name);
    ActivityLog.instance.markRead(e);
    if (thenOpen && mounted) _openVideos();
  }

  /// 影片清單（單獨一頁，有返回鍵）。
  void _openVideos() {
    if (!mounted) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (BuildContext c) => const VideosPage()),
      ),
    );
  }

  void _playVideo(VideoItem v) {
    final int i = videos.items.indexWhere((VideoItem x) => x.id == v.id);
    if (i >= 0 && mounted) openVideo(context, videos.items, i);
  }

  Future<VideoItem?> _pickVideo(List<VideoItem> list) {
    return showAppSheet<VideoItem>(
      context,
      (BuildContext sc) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sc).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetHandle(),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final VideoItem v in list)
                    MenuRow(
                      icon: Icons.videocam_rounded,
                      label: v.title,
                      onTap: () => Navigator.of(sc).pop(v),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// 一部新影片的選項（長按）：播放、改名字、打開影片清單（打開就算讀過）。
  Future<void> _videoSheet(VideoItem v, ActEvent e) async {
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      (BuildContext sc) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(v.title),
          MenuRow(
            icon: Icons.play_arrow_rounded,
            label: sc.tr('play'),
            onTap: () {
              Navigator.of(sc).pop();
              _playVideo(v);
            },
          ),
          MenuRow(
            icon: Icons.edit_outlined,
            label: sc.tr('rename'),
            onTap: () {
              Navigator.of(sc).pop();
              if (mounted) unawaited(_renameNewVideo(v, e));
            },
          ),
          MenuRow(
            icon: Icons.folder_open_rounded,
            label: sc.tr('act_open_folder'),
            onTap: () {
              Navigator.of(sc).pop();
              ActivityLog.instance.markRead(e);
              _openVideos();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// 「新錄音」這一列被點了：紅框拿掉（讀過了），打開錄音清單。
  void _openRecordings(ActEvent e) {
    ActivityLog.instance.markRead(e);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (BuildContext c) => const RecorderPage()),
      ),
    );
  }

  List<SongModel> _songsOf(ActEvent e) {
    final List<SongModel> songs = <SongModel>[];
    for (final int id in e.songIds) {
      final SongModel? s = app.songById(id);
      if (s != null) songs.add(s);
    }
    return songs;
  }

  /// 「新歌」這一列被點了。只有一首就直接處理；好幾首就先列出來讓你選一首。
  Future<void> _tapNewSong(ActEvent e, {bool menu = false}) async {
    final List<SongModel> songs = _songsOf(e);
    if (!mounted) return;
    if (songs.isEmpty) {
      showToast(context, context.tr('act_song_gone'));
      return;
    }
    final SongModel? song = songs.length == 1 ? songs.first : await _pickSong(songs);
    if (song == null || !mounted) return;
    if (menu) {
      await _songSheet(song, e);
    } else if (e.fresh) {
      await _renameNew(song, e, thenFolder: true);
    } else {
      await _playNew(song);
    }
  }

  /// 改名字：真的按了「儲存」才算讀過，紅框才會拿掉；[thenFolder] 時存好就跳到那首歌的資料夾。
  Future<void> _renameNew(SongModel song, ActEvent e, {bool thenFolder = false}) async {
    final bool saved = await showEditSong(context, song);
    if (!saved) return;
    ActivityLog.instance.markRead(e);
    if (thenFolder && mounted) _openFolder(app.songById(song.id) ?? song);
  }

  /// 讀過的新歌：點一下直接播那首歌。
  Future<void> _playNew(SongModel song) async {
    final bool ok = await app.playQueue(<SongModel>[song], 0);
    if (!ok && mounted) showToast(context, context.tr('act_song_gone'));
  }

  Future<SongModel?> _pickSong(List<SongModel> songs) {
    return showAppSheet<SongModel>(
      context,
      (BuildContext sc) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sc).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetHandle(),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final SongModel s in songs)
                    MenuRow(
                      icon: Icons.music_note_rounded,
                      label: s.title,
                      onTap: () => Navigator.of(sc).pop(s),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// 一首新歌的選項（長按）：播放、改名字、打開所在的資料夾。
  Future<void> _songSheet(SongModel song, ActEvent e) async {
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      (BuildContext sc) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetSongHeader(song: song),
          MenuRow(
            icon: Icons.play_arrow_rounded,
            label: sc.tr('play'),
            onTap: () {
              Navigator.of(sc).pop();
              unawaited(_playNew(song));
            },
          ),
          MenuRow(
            icon: Icons.edit_outlined,
            label: sc.tr('rename'),
            onTap: () {
              Navigator.of(sc).pop();
              if (mounted) unawaited(_renameNew(song, e));
            },
          ),
          MenuRow(
            icon: Icons.folder_open_rounded,
            label: sc.tr('act_open_folder'),
            onTap: () {
              Navigator.of(sc).pop();
              ActivityLog.instance.markRead(e);
              _openFolder(song);
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// 這首歌的資料夾：剪出來、合併出來的歌在「Clip & Merge」歌單，直接打開那個歌單；別的歌顯示歌曲資訊（有檔案位置）。
  void _openFolder(SongModel song) {
    if (!mounted) return;
    UserPlaylist? cuts;
    for (final UserPlaylist p in app.playlists) {
      if (p.name == AppController.kCutsPlaylistName && p.songIds.contains(song.id)) {
        cuts = p;
        break;
      }
    }
    if (cuts == null) {
      showSongInfo(context, song);
      return;
    }
    final UserPlaylist list = cuts;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext c) => SongListPage(
          title: list.name,
          source: () => app.songsOfPlaylist(list),
          playlist: list,
          emptyText: c.tr('pl_user_empty'),
        ),
      ),
    );
  }

  /// 有沒有已開的鬧鐘、接下來的提醒、在跑的碼錶或倒數（跟 [_liveSection] 一樣的條件）。
  bool _anyLive() {
    final DateTime now = DateTime.now();
    for (final AlarmItem a in alarms.items) {
      if (a.on && nextRing(a, now) != null) return true;
    }
    return stopwatchCtl.running || stopwatchCtl.paused || countdownCtl.running;
  }

  /// 「最近」那一串：每換一天插一個日期標題（全部都是今天就不插）。
  List<Widget> _recentRows(BuildContext context, List<ActEvent> ev) {
    final List<Widget> out = <Widget>[];
    for (final Object o in _withDays(context, ev, onlyIfOlder: true)) {
      if (o is String) {
        out.add(_dayHead(o));
      } else if (o is ActEvent) {
        out.add(
          _eventRow(
            context,
            o,
            clockOnly: true,
            trailing: IconButton(
              icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
              onPressed: () => ActivityLog.instance.removeFromRecent(o),
            ),
          ),
        );
      }
    }
    return out;
  }

  Widget _notes(BuildContext context) {
    final List<BgJob> jobs = BgJobs.instance.all;
    // 新歌的通知放在「歷史記錄」，這裡不列。
    final List<ActEvent> ev = ActivityLog.instance.events.where((ActEvent e) => e.inRecent).toList();
    // 什麼都沒有的時候整頁只放一個大圖示和一句話（不要再多一個空的「最近」標題）。
    final bool nothing = ev.isEmpty && jobs.isEmpty && !_anyLive();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: <Widget>[
        if (jobs.isNotEmpty) ...<Widget>[
          _head(context.tr('act_in_progress'), icon: Icons.hourglass_top_rounded, color: AppColors.amber, count: jobs.length),
          for (final BgJob j in jobs)
            _row(
              Icons.hourglass_top_rounded,
              AppColors.amber,
              j.label,
              sub: fmtStamp(j.startedAt.millisecondsSinceEpoch),
              extra: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(
                  value: j.percent < 0 ? null : j.percent / 100,
                  color: AppColors.pink,
                  backgroundColor: AppColors.line,
                ),
              ),
            ),
        ],
        _EverySecond(
          onTick: countdownCtl.checkEnd,
          builder: _liveSection,
        ),
        if (nothing)
          _emptyBlock(Icons.notifications_none_rounded, context.tr('act_empty'))
        else ...<Widget>[
          _head(context.tr('act_recent'), icon: Icons.notifications_rounded, color: AppColors.violetSoft, count: ev.length),
          if (ev.isEmpty)
            _row(Icons.notifications_none_rounded, AppColors.textLow, context.tr('act_empty'))
          else
            ..._recentRows(context, ev),
        ],
      ],
    );
  }

  /// 毫秒 → 「分:秒」或「時:分:秒」（不分語言都看得懂）。
  String _dur(int ms) {
    final int s = ms ~/ 1000;
    String two(int v) => v.toString().padLeft(2, '0');
    final int h = s ~/ 3600;
    final int m = (s % 3600) ~/ 60;
    return h > 0 ? '$h:${two(m)}:${two(s % 60)}' : '${two(m)}:${two(s % 60)}';
  }

  Future<void> _playHistory(PlayRecord r) async {
    showToast(context, context.tr('online_connecting'));
    final SongModel s = songOfHistory(
      id: r.songId,
      title: r.title,
      artist: r.artist,
      uri: r.uri,
      podcast: r.media == 1,
    );
    final bool ok = await app.playQueue(<SongModel>[s], 0);
    if (!mounted) return;
    if (!ok) {
      showToast(context, context.tr('online_play_failed'));
      return;
    }
    if (r.media == 1 && r.startMs > 1000) {
      try {
        await app.player.seek(Duration(milliseconds: r.startMs));
      } catch (_) {
        // 跳不過去就從頭聽。
      }
    }
  }

  /// 「歷史記錄」和「已刪除」上面的三個小標籤：全部、新音樂、Podcast 與電台。[fresh] > 0 時在「新音樂」後面標出還沒改名字的有幾首。
  Widget _filterBar(int current, ValueChanged<int> onPick, {int fresh = 0}) {
    Widget chip(String label, int v) {
      final bool on = current == v;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: on,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (bool x) => onPick(v),
          selectedColor: AppColors.violet,
          backgroundColor: AppColors.glass,
          labelStyle: TextStyle(
            color: on ? Colors.white : AppColors.textMid,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          side: const BorderSide(color: AppColors.line),
        ),
      );
    }

    final String newLabel = fresh > 0 ? '${context.tr('act_f_new')} · $fresh' : context.tr('act_f_new');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            chip(context.tr('act_f_all'), HistoryFilter.all),
            chip(newLabel, HistoryFilter.newMusic),
            chip(context.tr('act_f_online'), HistoryFilter.podcastRadio),
            chip(context.tr('act_f_lists'), HistoryFilter.lists),
            chip(context.tr('act_f_alarms'), HistoryFilter.alarmLog),
          ],
        ),
      ),
    );
  }

  Widget _emptyNote(String text, {IconData icon = Icons.history_rounded}) {
    return Center(
      child: SingleChildScrollView(child: _emptyBlock(icon, text)),
    );
  }

  /// 歷史記錄的內容：聽歌紀錄和新歌通知混在一起，照時間新到舊排。
  List<Object> _historyItems(int filter) {
    final ActivityLog log = ActivityLog.instance;
    final List<Object> out = <Object>[
      for (final PlayRecord p in log.plays)
        if (HistoryFilter.playIn(filter, p)) p,
      for (final ActEvent e in log.events)
        if (e.inHistoryView && HistoryFilter.eventIn(filter, e)) e,
    ];
    int at(Object o) => o is PlayRecord ? o.at : (o as ActEvent).at;
    out.sort((Object x, Object y) => at(y).compareTo(at(x)));
    return out;
  }

  IconData _emptyIcon(int filter) {
    if (filter == HistoryFilter.newMusic) return Icons.library_music_outlined;
    if (filter == HistoryFilter.podcastRadio) return Icons.podcasts_rounded;
    if (filter == HistoryFilter.lists) return Icons.favorite_border_rounded;
    if (filter == HistoryFilter.alarmLog) return Icons.alarm_rounded;
    return Icons.history_rounded;
  }

  Widget _history(BuildContext context) {
    final List<Object> list = _withDays(context, _historyItems(_hFilter));
    final String empty = _hFilter == HistoryFilter.newMusic
        ? context.tr('act_empty_new')
        : (_hFilter == HistoryFilter.podcastRadio
            ? context.tr('act_empty_online')
            : (_hFilter == HistoryFilter.lists
                ? context.tr('act_empty_lists')
                : (_hFilter == HistoryFilter.alarmLog ? context.tr('act_empty_alarms') : context.tr('act_history_empty'))));
    return Column(
      children: <Widget>[
        _filterBar(_hFilter, (int v) => setState(() => _hFilter = v), fresh: ActivityLog.instance.freshCount),
        Expanded(
          child: list.isEmpty
              ? _emptyNote(empty, icon: _emptyIcon(_hFilter))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: list.length,
                  itemBuilder: (BuildContext c, int i) {
                    final Object o = list[i];
                    if (o is String) return _dayHead(o);
                    if (o is ActEvent) {
                      return _eventRow(
                        c,
                        o,
                        clockOnly: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
                          onPressed: () => ActivityLog.instance.removeFromHistory(o),
                        ),
                      );
                    }
                    final PlayRecord r = o as PlayRecord;
                    return _playRow(
                      c,
                      r,
                      canPlay: true,
                      clockOnly: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
                        onPressed: () => ActivityLog.instance.removePlay(r),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// 一筆聽歌紀錄。Podcast／電台：幾點到幾點、聽了多久；[canPlay] 時點一下再播（Podcast 會跳回當時聽的位置）。
  Widget _playRow(BuildContext context, PlayRecord r,
      {required Widget trailing, required bool canPlay, bool clockOnly = false}) {
    if (r.media == 0) {
      final String when = clockOnly ? fmtClock(r.at) : fmtStamp(r.at);
      return _row(
        Icons.music_note_rounded,
        AppColors.violetSoft,
        r.title,
        sub: r.artist.isEmpty ? when : '${r.artist} · $when',
        trailing: trailing,
      );
    }
    final String from = clockOnly ? fmtClock(r.at) : fmtStamp(r.at).substring(0, 11);
    final String span = '$from–${fmtStamp(r.endAt > 0 ? r.endAt : r.at).substring(6, 11)}'
        ' · ${_dur(r.listenedMs)}${r.media == 1 && r.startMs > 1000 ? ' · ▶ ${_dur(r.startMs)}' : ''}';
    final Widget row = _row(
      r.media == 1 ? Icons.podcasts_rounded : Icons.radio_rounded,
      AppColors.cyan,
      r.title,
      sub: r.artist.isEmpty ? span : '${r.artist}\n$span',
      trailing: trailing,
    );
    if (!canPlay) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: r.uri.isEmpty ? null : () => unawaited(_playHistory(r)),
      child: row,
    );
  }

  /// 「已刪除」：刪掉的通知和聽歌紀錄，30 天內可以一筆一筆復原，或全部復原。上面一樣有四個標籤。
  Widget _deleted(BuildContext context) {
    final List<TrashItem> list =
        ActivityLog.instance.trash.where((TrashItem t) => HistoryFilter.trashIn(_dFilter, t)).toList();
    final Widget note = Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
      child: Text(
        context.tr('act_trash_note'),
        style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.35),
      ),
    );
    return Column(
      children: <Widget>[
        _filterBar(_dFilter, (int v) => setState(() => _dFilter = v)),
        Expanded(
          child: list.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: <Widget>[
                    note,
                    _row(Icons.delete_outline_rounded, AppColors.textLow, context.tr('act_trash_empty')),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: list.length + 1,
                  itemBuilder: (BuildContext c, int i) {
                    if (i == 0) return note;
                    final TrashItem t = list[i - 1];
                    final Widget back = IconButton(
                      tooltip: c.tr('act_restore'),
                      icon: const Icon(Icons.restore_rounded, color: AppColors.cyan),
                      onPressed: () {
                        ActivityLog.instance.restore(t);
                        showToast(c, c.tr('act_restored'));
                      },
                    );
                    final ActEvent? e = t.event;
                    if (e != null) return _eventRow(c, e, trailing: back, tappable: false);
                    final PlayRecord? p = t.play;
                    if (p == null) return const SizedBox.shrink();
                    return _playRow(c, p, trailing: back, canPlay: false);
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // 手機的返回鍵：在「已刪除」裡先回到歷史記錄，不是直接離開這一頁。
    return WillPopScope(
      onWillPop: () async {
        if (_tab == 4) {
          setState(() => _tab = 3);
          return false;
        }
        return true;
      },
      child: Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[ActivityLog.instance, BgJobs.instance, alarms, countdownCtl, stopwatchCtl]),
            builder: (BuildContext context, Widget? child) {
              return Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textHi, size: 20),
                          onPressed: () {
                            if (_tab == 4) {
                              setState(() => _tab = 3); // 已刪除 → 回到歷史記錄
                            } else {
                              Navigator.of(context).maybePop();
                            }
                          },
                        ),
                        Expanded(
                          child: Text(
                            _tab == 4 ? context.tr('act_tab_deleted') : context.tr('act_title'),
                            style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (_tab == 3)
                          IconButton(
                            tooltip: context.tr('act_tab_deleted'),
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textMid),
                            onPressed: () => setState(() => _tab = 4),
                          ),
                        if (_tab == 0 || _tab == 3)
                          TextButton(
                            onPressed: () {
                              final VoidCallback? undo = _tab == 0
                                  ? ActivityLog.instance.clearEvents()
                                  : ActivityLog.instance.clearHistory(_hFilter);
                              if (undo == null) return;
                              showToast(
                                context,
                                context.tr('act_cleared'),
                                actionLabel: context.tr('act_undo'),
                                onAction: undo,
                              );
                            },
                            child: Text(context.tr('act_clear'), style: const TextStyle(color: AppColors.pink)),
                          ),
                        if (_tab == 4 &&
                            ActivityLog.instance.trash.any((TrashItem t) => HistoryFilter.trashIn(_dFilter, t)))
                          TextButton(
                            onPressed: () {
                              ActivityLog.instance.restoreAll(filter: _dFilter);
                              showToast(context, context.tr('act_restored'));
                            },
                            child: Text(context.tr('act_restore_all'), style: const TextStyle(color: AppColors.cyan)),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(13, 8, 13, 0),
                    child: Row(
                      children: <Widget>[
                        _chip(context.tr('act_tab_notes'), 0),
                        _chip(context.tr('act_tab_cal'), 1),
                        _chip(context.tr('act_tab_memo'), 2),
                        _chip(context.tr('act_tab_history'), 3),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _tab == 0
                        ? _notes(context)
                        : (_tab == 1
                            ? const CalendarTab()
                            : (_tab == 2 ? const NotesTab() : (_tab == 3 ? _history(context) : _deleted(context)))),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
    );
  }
}
