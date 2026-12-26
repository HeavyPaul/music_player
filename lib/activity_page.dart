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

import 'util.dart' show cleanText, prettyName;
import 'act_detail_ui.dart' show reminderSnapshot, showAlarmJobDetail;
import 'chg_detail_ui.dart' show kChgGo, showChangeDetail;
import 'trash_files.dart';
import 'acct_stats.dart';
import 'activity.dart';
import 'alarm.dart';
import 'alarm_ui.dart' show openAlarmEditor;
import 'bg_job.dart';
import 'controller.dart';
import 'list_pages.dart' show SongListPage;
import 'native_tools.dart' show RecordingFile, clockText, nativeTools;
import 'media_ui.dart' show PhotosPage, openPhotoViewer, photoExists;
import 'holidays.dart';
import 'storage_info.dart';
import 'online.dart';
import 'player_page.dart' show openPlayer;
import 'playback_fx.dart' show fx, sleepSongs;
import 'greeting.dart';
import 'update_notes_page.dart' show openUpdateNotes;
import 'record_ui.dart' show RecorderPage;
import 'reminder_ui.dart' show openReminderEditor;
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
              // 背景工作（做新歌、合併、剪影片、下載）進行中：鈴鐺正中間一圈轉圈的圓環，點進去看進度。
              if (working)
                const Positioned.fill(
                  child: Center(
                    child: SizedBox(
                      width: 31,
                      height: 31,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.amber),
                    ),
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

/// 歷史記錄裡合併成一列的一組（一樣的歌、電台、通知）。
class _Group {
  _Group(this.key, this.items);
  final String key;
  final List<Object> items;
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
  Future<StorageInfo?>? _storage;
  int? _hDay; // 歷史記錄選了哪一天（null＝全部）

  /// 歷史記錄：「隱藏相同頻道」開著時，同一個電台／節目只顯示最後一次。
  bool _hideSame = false;

  /// 歷史記錄清單的捲動，和「從播放次數小視窗跳到某一筆」要閃一下的那一筆。
  final ScrollController _hScroll = ScrollController();
  PlayRecord? _flash;
  Timer? _flashTimer;

  /// 歷史記錄裡已經點開的合併列（'分組|內容'）。
  final Set<String> _open = <String>{};
  int _dFilter = HistoryFilter.all;

  /// 打開這一頁的那一刻，「通知」和「歷史記錄」上次看是幾點：比這個晚的就是這次才新來的（列上有淡淡的顏色）。
  /// 先記下來再標成已讀，所以這一頁開著的時候高亮不會消失，離開再進來就沒有了。
  int _newSince = 0;
  int _hNewSince = 0;

  /// 這次打開之後點過的列（左上角的紅點就不見了，不用離開再進來）。
  final Set<int> _dotGone = <int>{};

  /// 剛按了「清除」：下面顯示「復原」的小條（幾秒後自己消失）。
  VoidCallback? _undoFn;
  Timer? _undoTimer;

  void _offerUndo(VoidCallback undo) {
    _undoTimer?.cancel();
    setState(() => _undoFn = undo);
    _undoTimer = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => _undoFn = null);
    });
  }

  void _dropUndo() {
    _undoTimer?.cancel();
    _undoFn = null;
  }

  Widget _undoBar(BuildContext context) {
    final VoidCallback? f = _undoFn;
    if (f == null) return const SizedBox.shrink();
    // 浮在畫面最下面（Positioned），不佔位置、不蓋住分頁，上面的東西不會被推開。
    return Positioned(
      left: 0,
      right: 0,
      bottom: 18,
      child: Center(
        child: Material(
          color: AppColors.violet,
          borderRadius: BorderRadius.circular(24),
          elevation: 4,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () {
              f();
              _undoTimer?.cancel();
              setState(() => _undoFn = null);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withAlpha(120)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.undo_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text(context.tr('act_undo'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 點一下這一列：左上角的紅點就不見了。
  VoidCallback _seen(int at, VoidCallback f) => () {
        if (!_dotGone.contains(at)) setState(() => _dotGone.add(at));
        f();
      };

  @override
  void initState() {
    super.initState();
    _newSince = ActivityLog.instance.seenAt; // 一定要在 markSeen 之前記下來
    _hNewSince = ActivityLog.instance.historySeenAt;
    ActivityLog.instance.markSeen(); // 一開始在「通知」分頁；「歷史記錄」要點進去才算看過
    ActivityLog.instance.addListener(_seenWhileOpen);
    ActivityLog.instance.purgeTrash();
    unawaited(notes.load());
    unawaited(holidays.load().then((_) => holidays.refresh()));
  }

  /// 這一頁開著的時候新來的通知，眼前就看到了，算已讀（鈴鐺的紅點不會在離開後又亮起來）。
  void _seenWhileOpen() {
    final ActivityLog log = ActivityLog.instance;
    if (_tab == 0 && log.unread > 0) log.markSeen();
    if (_tab == 3 && log.unreadHistory > 0) log.markHistorySeen();
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    _flashTimer?.cancel();
    _hScroll.dispose();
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
    // 四個分頁一樣寬、一樣高，剛好排滿螢幕寬度；字太長會自己縮小，小紅點都看得到。
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: on ? AppColors.violet : AppColors.glass,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: on ? AppColors.violet : AppColors.line),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            onTap: () {
              setState(() {
                _tab = i;
                _dropUndo();
              });
              if (i == 0) ActivityLog.instance.markSeen();
              if (i == 3) ActivityLog.instance.markHistorySeen();
            },
            child: SizedBox(
              height: 38,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: DefaultTextStyle(
                      style: TextStyle(
                        color: on ? Colors.white : AppColors.textMid,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                      child: text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 區塊標題：左邊一個淡色圓角底的小圖示，後面是名字和數量，再往右一條細線。
  Widget _head(String text, {IconData? icon, Color color = AppColors.violetSoft, int count = 0, Widget? action}) {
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
          if (action != null) ...<Widget>[const SizedBox(width: 6), action],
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
    int lines = 3,
    int badge = 0,
  }) {
    // isNew：這次打開之後才新來的，左上角一個小紅點（點了就不見；不靠顏色框，色盲也看得到）。
    final Widget body = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, color: color, size: 23),
                ),
                if (badge > 1)
                  Positioned(
                    right: -6,
                    bottom: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppColors.violet,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.base, width: 1.5),
                      ),
                      child: Text('×$badge', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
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
                    maxLines: lines,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textHi, fontSize: 14.5, height: 1.3),
                  )
                else
                  Text(
                    text,
                    maxLines: lines,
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
    if (!isNew) return body;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        body,
        const Positioned(
          left: 5,
          top: 5,
          child: SizedBox(
            width: 11,
            height: 11,
            child: DecoratedBox(decoration: BoxDecoration(color: _kNewRed, shape: BoxShape.circle)),
          ),
        ),
      ],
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
        a.name.isEmpty ? time : '$time · ${a.name}',
        sub: '${context.tr('act_in', <String, String>{'t': _hms(left)})} · $at\n♪ ${alarms.sourceLabel(context, a.source)}${a.note.isEmpty ? '' : '\n${a.note}'}',
        trailing: Switch(
          value: true,
          onChanged: (bool v) {
            if (v) return;
            a.on = false;
            unawaited(alarms.save());
            ActivityLog.instance.add(ActKind.job, context.tr('act_alarm_off', <String, String>{'t': time}), go: 'alarm', ref: a.id, steps: const <String>['off'], names: <String>[context.tr('act_by_you_off')]);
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
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(sc).pop();
                    unawaited(openReminderEditor(context, existing: a));
                  },
                  child: Text(sc.tr('rem_edit')),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () {
                    Navigator.of(sc).pop();
                    alarms.removeReminder(a);
                    ActivityLog.instance.add(ActKind.job, trNow('rem_deleted'), go: 'alarm', remind: true, steps: <String>[reminderSnapshot(a)], names: <String>[trNow('act_by_you_del')]);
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

  /// 節慶日：通知頁最上面一張祝福卡，加一個會「啵」一聲跳出來的勳章。
  Widget _greeting(BuildContext context) {
    return ListenableBuilder(
      listenable: holidays,
      builder: (BuildContext c, Widget? w) {
        final Greeting? g = todaysGreeting(holidays.namesOn(DateTime.now()), holidays.country);
        if (g == null) return const SizedBox.shrink();
        return _greetingCard(c, g);
      },
    );
  }

  Widget _greetingCard(BuildContext context, Greeting g) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: <Color>[g.color.withAlpha(120), AppColors.violet.withAlpha(70)],
          ),
          border: Border.all(color: g.color.withAlpha(160)),
        ),
        child: Row(
          children: <Widget>[
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (BuildContext c, double v, Widget? w) => Transform.scale(
                scale: v,
                child: Transform.rotate(angle: (1 - v) * -0.6, child: w),
              ),
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: <Color>[Colors.white.withAlpha(235), g.color]),
                  boxShadow: <BoxShadow>[BoxShadow(color: g.color.withAlpha(150), blurRadius: 18, spreadRadius: 1)],
                  border: Border.all(color: Colors.white.withAlpha(220), width: 2.5),
                ),
                child: Text(g.emoji, style: const TextStyle(fontSize: 32)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                g.key.isEmpty ? g.name : context.tr(g.key),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textHi, fontSize: 21, fontWeight: FontWeight.w800, height: 1.2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 睡眠定時開著的時候：什麼時候結束、還剩多久。點一下看開始、結束時間和這段時間聽了什麼歌。
  Widget _sleepRow(BuildContext context) {
    final int endMs = fx.sleepEndMs;
    final int left = ((endMs - DateTime.now().millisecondsSinceEpoch) + 999) ~/ 1000;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => unawaited(_sleepSheet(fx.sleepStartMs, endMs, sleepSongs(fx.sleepStartMs, DateTime.now().millisecondsSinceEpoch), live: true)),
      child: _row(
        Icons.bedtime_outlined,
        AppColors.cyan,
        context.tr('act_sleep_ends', <String, String>{'t': fmtClock(endMs)}),
        sub: context.tr('act_in', <String, String>{'t': _hms(left)}),
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textLow),
      ),
    );
  }

  /// 睡眠定時的明細：開始、結束的時間，和這段時間聽過的歌。
  Future<void> _sleepSheet(int startMs, int endMs, List<String> titles, {bool live = false}) async {
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      (BuildContext sc) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sc).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(sc.tr('act_sleep')),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${sc.tr('act_sleep_start', <String, String>{'t': fmtStamp(startMs)})}\n'
                  '${sc.tr(live ? 'act_sleep_plan_end' : 'act_sleep_end', <String, String>{'t': fmtStamp(endMs)})}',
                  style: const TextStyle(color: AppColors.textHi, fontSize: 15, height: 1.6),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  sc.tr('act_sleep_songs', <String, String>{'n': '${titles.length}'}),
                  style: const TextStyle(color: AppColors.textMid, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final String n in titles)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.music_note_rounded, color: AppColors.violetSoft, size: 20),
                      title: Text(n, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textHi)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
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
        if (fx.sleepActive) ...<Widget>[
          _head(context.tr('act_sleep'), icon: Icons.bedtime_outlined, color: AppColors.cyan),
          _sleepRow(context),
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

  /// 每一種通知用不同的圖示和顏色：鬧鐘（粉紅）、倒數（橘黃沙漏）、提醒（橘色日曆）、睡眠（紫色月亮）、碼錶（青色）。
  ({IconData icon, Color color}) _look(ActEvent e) {
    final String mark = e.steps.isNotEmpty ? e.steps.first : '';
    switch (e.kind) {
      case ActKind.rang:
        if (e.remind) return (icon: Icons.event_available_rounded, color: AppColors.orange);
        if (e.ref == null) return (icon: Icons.hourglass_bottom_rounded, color: AppColors.amber);
        return (icon: Icons.alarm_on_rounded, color: AppColors.pink);
      case ActKind.job:
        if (e.isFail) return (icon: Icons.warning_amber_rounded, color: AppColors.amber);
        if (e.go == 'missed') return (icon: Icons.alarm_off_rounded, color: AppColors.amber);
        if (e.go == 'space') return (icon: Icons.sd_storage_rounded, color: AppColors.amber);
        if (e.go == 'alarm') {
          if (e.remind) return (icon: Icons.event_busy_rounded, color: AppColors.orange);
          if (mark == 'on') return (icon: Icons.alarm_on_rounded, color: AppColors.pink);
          if (mark == 'off') return (icon: Icons.alarm_off_rounded, color: AppColors.pink);
          return (icon: Icons.hourglass_disabled_rounded, color: AppColors.amber);
        }
        if (e.go == 'acct') {
          return (icon: mark == 'out' ? Icons.logout_rounded : Icons.login_rounded, color: AppColors.cyan);
        }
        if (e.go == 'updates') return (icon: Icons.system_update_alt_rounded, color: AppColors.cyan);
        if (e.go == kChgGo) return (icon: Icons.tune_rounded, color: AppColors.violetSoft);
        return (icon: _icon(e.kind), color: AppColors.pink);
      case ActKind.sleep:
        return (icon: Icons.bedtime_rounded, color: AppColors.violetSoft);
      case ActKind.watch:
        return (icon: Icons.timer_outlined, color: AppColors.cyan);
      case ActKind.deleted:
        return (icon: _icon(e.kind), color: AppColors.rose);
      default:
        return (icon: _icon(e.kind), color: AppColors.pink);
    }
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
      case ActKind.backup:
        return Icons.cloud_done_outlined;
      case ActKind.sleep:
        return Icons.bedtime_outlined;
    }
  }

  /// 一則通知。新影片、新錄音、新相片都一樣：第一次點（有紅框）→ 改名字，存好紅框就不見；
  /// 之後點 → 看「什麼時候建立、從什麼名字改成什麼」，下面兩個按鈕：播放、去 App 裡放它的地方。
  /// 新歌：第一次點改名字、之後直接播；長按有選單。
  Widget _eventRow(BuildContext context, ActEvent e,
      {required Widget trailing, bool tappable = true, bool clockOnly = false}) {
    final bool ring = tappable && e.kind == ActKind.rang && e.ref != null;
    final bool watch = tappable && e.kind == ActKind.watch && e.steps.isNotEmpty;
    final bool countdown = tappable && e.kind == ActKind.rang && e.ref == null && e.steps.isNotEmpty;
    final bool toVideos = tappable && e.kind == ActKind.job && e.go == 'videos';
    final bool sleepInfo = tappable && e.kind == ActKind.sleep && e.steps.length >= 2;
    final bool toUpdates = tappable && e.kind == ActKind.job && e.go == 'updates';
    final bool jobInfo = tappable && e.kind == ActKind.job && e.go == 'alarm';
    final bool chgInfo = tappable && e.kind == ActKind.job && e.go == kChgGo && e.steps.length >= 3;
    final bool trashInfo = tappable && e.kind == ActKind.deleted && e.go == 'trash' && e.steps.length >= 3;
    // 失敗的通知：列表只留標題，點進去才看原因。
    final bool failInfo = tappable && e.isFail && e.go != 'videos' && e.names.isNotEmpty;
    // 加進歌單／最愛：點開看加了哪些歌
    final bool listInfo = tappable &&
        (e.kind == ActKind.plist || e.kind == ActKind.favOn || e.kind == ActKind.favOff || e.kind == ActKind.backup) &&
        e.names.isNotEmpty;
    final bool newFile = tappable && (e.rec != null || e.videoIds.isNotEmpty || e.photo != null);
    final bool dot = tappable && _isNewSince(e.at) && !_dotGone.contains(e.at);
    // 新歌那一列的名字，改名之後跟著換
    String title = cleanText(e.text);
    if (e.kind == ActKind.added && e.songIds.length == 1) {
      final int c = title.indexOf(': ');
      if (c > 0) {
        for (final SongModel s in app.songs) {
          if (s.id == e.songIds.first) {
            title = '${title.substring(0, c)}: ${s.title}';
            break;
          }
        }
      }
    }
    final ({IconData icon, Color color}) look = _look(e);
    final Widget row = _row(
      look.icon,
      look.color,
      title,
      sub: (e.kind == ActKind.job && e.go == 'alarm' && e.names.isNotEmpty ? '${e.names.first}\n' : '') +
          (clockOnly ? fmtDayClock(e.at) : fmtStamp(e.at)),
      isNew: dot,
      badge: e.count,
      lines: (newFile || ring || watch || countdown || sleepInfo || listInfo || jobInfo || chgInfo || failInfo || trashInfo) ? 1 : 2,
      trailing: (ring || watch || countdown || toVideos || listInfo || sleepInfo || toUpdates || jobInfo || chgInfo || failInfo || trashInfo)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[const Icon(Icons.chevron_right_rounded, color: AppColors.textLow), trailing],
            )
          : trailing,
      fresh: tappable && e.fresh,
    );
    VoidCallback? tap;
    VoidCallback? long;
    if (toVideos) {
      tap = _openVideos;
    } else if (jobInfo) {
      tap = () => unawaited(showAlarmJobDetail(context, e));
    } else if (chgInfo) {
      tap = () => unawaited(showChangeDetail(context, e));
    } else if (trashInfo) {
      tap = () => unawaited(_showGone(e.steps[0], e.steps[2], id: int.tryParse(e.steps[1]) ?? 0, recName: e.steps.length > 3 ? e.steps[3] : ''));
    } else if (failInfo) {
      tap = () => unawaited(_showFail(e));
    } else if (ring) {
      tap = () => unawaited(showRingDetail(context, e));
    } else if (countdown) {
      tap = () => unawaited(showCountdownDetail(context, e));
    } else if (watch) {
      tap = () => unawaited(showWatchDetail(context, e));
    } else if (e.kind == ActKind.sleep && e.steps.length >= 2) {
      tap = () => unawaited(_sleepSheet(int.tryParse(e.steps[0]) ?? e.at, int.tryParse(e.steps[1]) ?? e.at, e.names));
    } else if (e.kind == ActKind.job && e.go == 'updates') {
      tap = () => openUpdateNotes(context);
    } else if (listInfo) {
      tap = () => unawaited(_showAdded(e));
    } else if (newFile) {
      tap = () => unawaited(_tapNewFile(e));
    } else if (tappable && e.songIds.isNotEmpty) {
      tap = () => unawaited(_tapNewSong(e));
      long = () => unawaited(_tapNewSong(e, menu: true));
    }
    if (tap == null) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _seen(e.at, tap),
      onLongPress: long,
      child: row,
    );
  }

  /// 失敗的那一列點開：發生了什麼、原因（白話）、什麼時候。
  Future<void> _showFail(ActEvent e) async {
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      (BuildContext sc) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(cleanText(e.text)),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
              child: Text(fmtStamp(e.at), style: const TextStyle(color: AppColors.textLow, fontSize: 13)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.info_outline_rounded, color: AppColors.amber, size: 22),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      '${sc.tr('act_fail_why')}\n${e.names.first}',
                      style: const TextStyle(color: AppColors.textHi, fontSize: 15.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(onPressed: () => Navigator.of(sc).pop(), child: Text(sc.tr('act_back'))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 「已加入歌單／最愛」這一列：列出加進去的每一首歌；有歌單的話下面有按鈕可以直接去那個歌單。
  Future<void> _showAdded(ActEvent e) async {
    if (!mounted) return;
    UserPlaylist? target;
    final String? plName = e.pl;
    if (plName != null) {
      for (final UserPlaylist p in app.playlists) {
        if (p.name == plName) target = p;
      }
    }
    final UserPlaylist? goList = target;
    await showAppSheet<void>(
      context,
      (BuildContext sc) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sc).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(cleanText(e.text)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final String n in e.names)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        e.kind == ActKind.backup ? Icons.check_rounded : Icons.music_note_rounded,
                        color: AppColors.violetSoft,
                        size: 20,
                      ),
                      title: Text(n, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textHi)),
                    ),
                ],
              ),
            ),
            if (goList != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sc).pop();
                      _openPlaylist(goList);
                    },
                    icon: const Icon(Icons.queue_music_rounded),
                    label: Text(sc.tr('act_go_playlist', <String, String>{'pl': goList.name})),
                  ),
                ),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  void _openPlaylist(UserPlaylist list) {
    if (!mounted) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext c) => SongListPage(
            title: list.name,
            source: () => app.songsOfPlaylist(list),
            playlist: list,
            emptyText: c.tr('pl_user_empty'),
          ),
        ),
      ),
    );
  }

  String _baseName(String path) {
    final String n = path.split('/').last;
    final int dot = n.lastIndexOf('.');
    return dot > 0 ? n.substring(0, dot) : n;
  }

  /// 點開的影片、錄音、相片已經不在了：跳對話框說明；如果在「最近刪除」裡，問要不要回復。不再新增通知。
  Future<void> _showGone(String kind, String name, {int id = 0, String recName = ''}) async {
    await fileTrash.load();
    if (!mounted) return;
    final TrashedFile? t = fileTrash.find(kind, id: id, name: recName);
    final String msg = context.tr('gone_msg', <String, String>{'n': name});
    if (t == null) {
      // 不在「最近刪除」：可能已經復原回來了。先重新讀一次清單，找得到就直接打開。
      if (kind == 'video') {
        await videos.load(silent: true);
        for (final VideoItem v in videos.items) {
          if (v.id == id || v.title == name || prettyName(v.title) == name) {
            if (mounted) _playVideo(v);
            return;
          }
        }
      } else if (kind == 'rec' && recName.isNotEmpty) {
        for (final RecordingFile x in await nativeTools.recList()) {
          if (_baseName(x.path) == recName || _baseName(x.path) == _baseName(recName)) {
            unawaited(_playRecording(x.path));
            return;
          }
        }
      } else if (kind == 'photo' && await photoExists(id)) {
        if (mounted) openPhotoViewer(context, id, title: name);
        return;
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext dc) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(dc.tr('gone_title'), style: const TextStyle(color: AppColors.textHi, fontWeight: FontWeight.w800)),
          content: Text(msg, style: const TextStyle(color: AppColors.textMid, height: 1.4)),
          actions: <Widget>[TextButton(onPressed: () => Navigator.of(dc).pop(), child: Text(dc.tr('gone_ok')))],
        ),
      );
      return;
    }
    final bool yes = await askConfirm(
      context,
      title: context.tr('gone_title'),
      message: '$msg\n${context.tr('gone_in_trash')}',
      okLabel: context.tr('gone_restore'),
    );
    if (!yes || !mounted) return;
    final bool ok = await fileTrash.restore(t);
    if (!ok && mounted) noteFail(context.tr('del_failed'));
  }

  /// 新影片、新錄音、新相片被點了。
  Future<void> _tapNewFile(ActEvent e) async {
    if (e.videoIds.isNotEmpty) {
      final List<VideoItem> list = await _videosOf(e);
      if (!mounted) return;
      if (list.isEmpty) {
        await _showGone(
          'video',
          prettyName(e.names.isNotEmpty ? e.names.first : e.text, e.at),
          id: e.videoIds.first,
        );
        return;
      }
      final VideoItem? v = list.length == 1 ? list.first : await _pickVideo(list);
      if (v == null || !mounted) return;
      await _fileInfo(
        e,
        v.title,
        play: () => _playVideo(v),
        go: _openVideos,
        rename: () => _renameFirst(e, v.title, (String name) async {
          await videos.renameVideo(v, name);
          return true;
        }),
      );
      return;
    }
    final String? rp = e.rec;
    if (rp != null) {
      final List<RecordingFile> all = await nativeTools.recList();
      RecordingFile? f;
      for (final RecordingFile x in all) {
        if (x.path == rp) f = x;
      }
      if (!mounted) return;
      if (f == null) {
        await _showGone('rec', prettyName(_baseName(rp), e.at), recName: _baseName(rp));
        return;
      }
      final RecordingFile file = f;
      final String base = _baseName(file.path);
      await _fileInfo(
        e,
        base,
        play: () => unawaited(_playRecording(file.path)),
        go: _openRecordings,
        recPath: file.path,
        rename: () => _renameFirst(e, base, (String name) async {
          final bool ok = await nativeTools.recRename(file.path, name);
          if (!ok) return false;
          // 改名之後檔案換了位置：用大小和修改時間找回來
          for (final RecordingFile x in await nativeTools.recList()) {
            if (x.size == file.size && x.modified == file.modified) {
              ActivityLog.instance.renamedTo(e, e.text, recPath: x.path);
            }
          }
          return true;
        }),
      );
      return;
    }
    final String photoName = e.names.isEmpty ? '' : e.names.first;
    final int? id = int.tryParse(e.photo ?? '');
    if (id != null) {
      await fileTrash.ensureLoaded();
      if (fileTrash.find('photo', id: id) != null) {
        await _showGone('photo', prettyName(photoName, e.at), id: id);
        return;
      }
    }
    await _fileInfo(
      e,
      photoName,
      play: () {
        if (id != null && mounted) openPhotoViewer(context, id, title: photoName);
      },
      go: _openPhotos,
      playLabel: context.tr('act_view'),
      rename: () => _renameFirst(e, photoName, (String n) async {
        ActivityLog.instance.renamedTo(e, e.text, shown: n);
        return true;
      }),
    );
  }

  /// 第一次點：問新名字。按了「儲存」才算：紅框不見、記下原來的名字、通知上的字換成新名字。
  Future<void> _renameFirst(ActEvent e, String current, Future<bool> Function(String name) apply) async {
    final String? name = await askText(
      context,
      title: context.tr('rename'),
      initial: current,
      hint: context.tr('name_hint'),
      okLabel: context.tr('save'),
      maxLength: 80,
    );
    if (name == null || !mounted) return;
    final String n = name.trim();
    if (n.isNotEmpty && n != current) {
      final bool ok = await apply(n);
      if (!mounted) return;
      if (!ok) {
        noteFail(context.tr('rename_failed'));
        return;
      }
      ActivityLog.instance.noteRenamed(e, current);
      if (e.rec != null || e.photo != null) ActivityLog.instance.noteItemRename(current, n, key: e.rec != null ? 'r:$n' : '');
      final String key = e.photo != null ? 'act_new_photo' : (e.rec != null ? 'act_new_rec' : 'act_new_video');
      ActivityLog.instance.renamedTo(e, context.tr(key, <String, String>{'name': n}));
    }
    ActivityLog.instance.markRead(e);
  }

  /// 讀過之後再點：什麼時候建立、從什麼名字改成什麼，下面兩個按鈕。
  Future<void> _fileInfo(
    ActEvent e,
    String name, {
    required VoidCallback play,
    required VoidCallback go,
    String? playLabel,
    String? recPath,
    Future<void> Function()? rename,
  }) async {
    if (!mounted) return;
    ActivityLog.instance.markRead(e); // 點開就算看過：小紅點消失
    final String? old = e.oldName;
    final String created = context.tr('act_info_created', <String, String>{'t': fmtStamp(e.at)});
    final String renamed = (old != null && old != name)
        ? context.tr('act_info_renamed', <String, String>{'old': old, 'new': name})
        : '';
    await showAppSheet<void>(
      context,
      (BuildContext sc) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(name),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                renamed.isEmpty ? created : '$created\n$renamed',
                style: const TextStyle(color: AppColors.textMid, fontSize: 14, height: 1.5),
              ),
            ),
          ),
          // 跟歌曲的視窗一樣：一列一列，每列有圖示（播放、重新命名、打開資料夾）。
          MenuRow(
            icon: Icons.play_arrow_rounded,
            label: playLabel ?? sc.tr('play'),
            onTap: () {
              Navigator.of(sc).pop();
              play();
            },
          ),
          if (rename != null)
            MenuRow(
              icon: Icons.edit_outlined,
              label: sc.tr('rename'),
              onTap: () {
                Navigator.of(sc).pop();
                unawaited(rename());
              },
            ),
          MenuRow(
            icon: Icons.folder_open_rounded,
            label: sc.tr('act_open_folder'),
            onTap: () {
              Navigator.of(sc).pop();
              go();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// 播放一個錄音檔（用手機的播放，先把音樂暫停）。
  Future<void> _playRecording(String path) async {
    try {
      await app.player.pause();
    } catch (_) {
      // 暫停失敗就算了。
    }
    final bool ok = await nativeTools.recPlay(path);
    if (!ok && mounted) noteFail(context.tr('rec_error'));
  }

  void _openPhotos() {
    if (!mounted) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (BuildContext c) => const PhotosPage()),
      ),
    );
  }

  /// 這則通知裡的影片（影片清單裡還找得到的）。清單還沒讀過就先讀一次。
  Future<List<VideoItem>> _videosOf(ActEvent e) async {
    if (!videos.loaded) await videos.load(silent: true);
    final Set<int> want = e.videoIds.toSet();
    List<VideoItem> pick() => <VideoItem>[for (final VideoItem v in videos.items) if (want.contains(v.id)) v];
    // 找不到就重新讀一次（剛復原、剛做好的影片，清單可能還沒更新）。
    if (pick().isEmpty) await videos.load(silent: true);
    return pick();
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

  /// 錄音清單（單獨一頁，有返回鍵）。
  void _openRecordings() {
    if (!mounted) return;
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
      noteFail(context.tr('act_song_gone'));
      return;
    }
    final SongModel? song = songs.length == 1 ? songs.first : await _pickSong(songs);
    if (song == null || !mounted) return;
    // 點哪一首都一樣：跳出「播放／改名字／去資料夾」（跟新錄音一樣）。
    ActivityLog.instance.markRead(e);
    await _songSheet(song, e);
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
    if (!ok && mounted) noteFail(context.tr('act_song_gone'));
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

  /// 最上面：現在在聽的歌（沒有在聽就不顯示）。點一下開播放頁，右邊按鈕播放／暫停。
  Widget _nowPlaying(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext c, Widget? w) {
        final SongModel? s = app.current;
        if (s == null) return const SizedBox.shrink();
        final String who = s.artist ?? '';
        return StreamBuilder<bool>(
          stream: app.player.playingStream,
          initialData: app.player.playing,
          builder: (BuildContext c2, AsyncSnapshot<bool> snap) {
            final bool playing = snap.data ?? false;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _head(
                  c2.tr('now_playing'),
                  icon: Icons.graphic_eq_rounded,
                  color: AppColors.cyan,
                  action: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      side: const BorderSide(color: AppColors.pink),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => unawaited(app.forceStop()),
                    child: Text(c2.tr('act_clear_all'), style: const TextStyle(color: AppColors.pink, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => openPlayer(c2),
                  child: _row(
                    Icons.music_note_rounded,
                    AppColors.cyan,
                    app.currentTitle,
                    sub: (who.isEmpty || who == '<unknown>') ? null : who,
                    trailing: IconButton(
                      icon: Icon(
                        playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                        color: AppColors.violetSoft,
                        size: 34,
                      ),
                      onPressed: () {
                        if (playing) {
                          unawaited(app.player.pause());
                        } else {
                          unawaited(app.player.play());
                        }
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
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
        _greeting(context),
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
        _nowPlaying(context),
        _EverySecond(
          onTick: countdownCtl.checkEnd,
          builder: _liveSection,
        ),
        if (nothing)
          _emptyBlock(Icons.notifications_none_rounded, context.tr('act_empty'))
        else ...<Widget>[
          _head(
            context.tr('act_recent'),
            icon: Icons.notifications_rounded,
            color: AppColors.violetSoft,
            count: ev.length,
            action: ev.isEmpty
                ? null
                : OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      side: const BorderSide(color: AppColors.pink),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      final VoidCallback? undo = ActivityLog.instance.clearEvents();
                      if (undo != null) _offerUndo(undo);
                    },
                    child: Text(context.tr('act_clear_all'), style: const TextStyle(color: AppColors.pink, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
          ),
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

  /// 點歷史裡聽過的歌：什麼時候開始、什麼時候結束、一共聽了多久。
  Future<void> _showPlayInfo(PlayRecord r) async {
    if (!mounted) return;
    final List<Widget> lines = <Widget>[
      _infoLine(Icons.play_arrow_rounded, context.tr('play_info_start', <String, String>{'t': fmtStamp(r.at)})),
      if (r.endAt > r.at)
        _infoLine(Icons.stop_rounded, context.tr('play_info_end', <String, String>{'t': fmtStamp(r.endAt)})),
      _infoLine(Icons.timer_outlined, context.tr('play_info_listened', <String, String>{'d': _dur(r.listenedMs)})),
    ];
    await showAppSheet<void>(
      context,
      (BuildContext sc) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(r.title),
            if (r.artist.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                child: Text(r.artist, style: const TextStyle(color: AppColors.textLow, fontSize: 13)),
              ),
            ...lines,
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(onPressed: () => Navigator.of(sc).pop(), child: Text(sc.tr('act_back'))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoLine(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, color: AppColors.violetSoft, size: 22),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.textHi, fontSize: 15.5, height: 1.3))),
        ],
      ),
    );
  }

  Future<void> _playHistory(PlayRecord r) async {
    // 已經是正在播的這一個：再點一次就是暫停／繼續，不重新連線，也不多記一筆歷史。
    final SongModel? now = app.current;
    if (now != null && now.id == r.songId) {
      try {
        if (app.player.playing) {
          await app.player.pause();
        } else {
          unawaited(app.player.play());
        }
      } catch (_) {
        // 暫停／播放失敗就算了。
      }
      return;
    }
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
      noteFail(context.tr('online_play_failed'));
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
  Widget _filterBar(int current, ValueChanged<int> onPick, {int fresh = 0, int? unread}) {
    Widget chip(String label, int v, {int n = 0}) {
      final bool on = current == v;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(n > 0 ? '$label · $n' : label, maxLines: 1),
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
          side: BorderSide(color: on ? AppColors.violet : AppColors.line),
        ),
      );
    }

    // 一排可以往右滑的小格子（跟下面的日期格子一樣），字不會被擠小。
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
        children: <Widget>[
          chip(context.tr('act_f_all'), HistoryFilter.all),
          if (unread != null) chip(context.tr('act_f_unread'), HistoryFilter.unread, n: unread),
          chip(context.tr('act_f_new'), HistoryFilter.newMusic, n: fresh),
          chip(context.tr('act_f_songs'), HistoryFilter.songs),
          chip(context.tr('act_f_online'), HistoryFilter.podcastRadio),
          chip(context.tr('act_f_alarms'), HistoryFilter.alarmLog),
          chip(context.tr('act_f_lists'), HistoryFilter.lists),
        ],
      ),
    );
  }

  Widget _emptyNote(String text, {IconData icon = Icons.history_rounded}) {
    return Center(
      child: SingleChildScrollView(child: _emptyBlock(icon, text)),
    );
  }

  /// 同一個電台、節目的識別（統計和「之前播的」都用它分組）。
  String _playKey(PlayRecord p) => p.uri.isNotEmpty ? 'u${p.uri}' : 'i${p.songId}';

  /// 歷史記錄的內容：聽歌紀錄和新歌通知混在一起，照時間新到舊排。
  /// 電台、Podcast：預設每一次都各顯示一筆；「隱藏相同頻道」開著時，同一個只留最後一次。
  List<Object> _historyItems(int filter) {
    final ActivityLog log = ActivityLog.instance;
    final Set<String> seen = <String>{};
    final List<Object> out = <Object>[];
    for (final PlayRecord p in log.plays) {
      if (!HistoryFilter.playIn(filter, p)) continue;
      if (_hideSame && p.media != 0 && !seen.add('${p.media}|${_playKey(p)}')) continue;
      out.add(p);
    }
    for (final ActEvent e in log.events) {
      if (e.inHistoryView && HistoryFilter.eventIn(filter, e)) out.add(e);
    }
    int at(Object o) => o is PlayRecord ? o.at : (o as ActEvent).at;
    out.sort((Object x, Object y) => at(y).compareTo(at(x)));
    return out;
  }

  /// 這一筆屬於哪一組：0 今天、1 昨天起到 7 天、2 7～30 天、3 30 天以上。
  int _bucket(int nowMs, int ms) {
    final int n = dayDiff(nowMs, ms);
    if (n <= 0) return 0;
    if (n <= 7) return 1;
    if (n <= 30) return 2;
    return 3;
  }

  String _groupKey(Object o) {
    if (o is PlayRecord) return 'p${o.media}|${_playKey(o)}';
    final ActEvent e = o as ActEvent;
    return 'e${e.kind.index}|${e.text}';
  }

  /// 分成「今天／7 天內／7～30 天／30 天以上」四組，加上標題。
  /// 今天的每筆照舊；比較舊的三組，一樣的內容（同一首歌、同一個電台、同樣的通知）併成一列，圖示上寫有幾個，點一下展開。
  List<Object> _bucketed(BuildContext context, List<Object> items) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    int at(Object o) => o is PlayRecord ? o.at : (o as ActEvent).at;
    final List<Object> out = <Object>[];
    for (int b = 0; b < 4; b++) {
      final List<Object> mine = items.where((Object o) => _bucket(now, at(o)) == b).toList();
      if (mine.isEmpty) continue;
      out.add(context.tr(const <String>['act_today', 'act_b_week', 'act_b_month', 'act_b_older'][b]));
      if (b == 0) {
        out.addAll(mine);
        continue;
      }
      final Map<String, List<Object>> groups = <String, List<Object>>{};
      for (final Object o in mine) {
        groups.putIfAbsent(_groupKey(o), () => <Object>[]).add(o);
      }
      final Set<String> done = <String>{};
      for (final Object o in mine) {
        final String k = _groupKey(o);
        final List<Object> g = groups[k]!;
        if (g.length == 1) {
          out.add(o);
        } else if (done.add(k)) {
          out.add(_Group('$b|$k', g));
        }
      }
    }
    return out;
  }

  /// 合併的那一列（圖示上有 ×幾個）。點一下展開每一筆，再點收起。
  Widget _groupRow(BuildContext context, _Group g) {
    final Object first = g.items.first;
    final bool open = _open.contains(g.key);
    final String when = first is PlayRecord ? fmtStamp(first.at).substring(0, 11) : fmtStamp((first as ActEvent).at).substring(0, 11);
    final Widget head = InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() {
        if (!_open.remove(g.key)) _open.add(g.key);
      }),
      child: _row(
        first is PlayRecord
            ? (first.media == 0 ? Icons.music_note_rounded : (first.media == 1 ? Icons.podcasts_rounded : Icons.radio_rounded))
            : _look(first as ActEvent).icon,
        first is PlayRecord ? (first.media == 0 ? AppColors.violetSoft : AppColors.cyan) : _look(first as ActEvent).color,
        first is PlayRecord ? first.title : (first as ActEvent).text,
        sub: when,
        badge: g.items.length,
        trailing: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppColors.textMid),
      ),
    );
    if (!open) return head;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        head,
        for (final Object o in g.items)
          Padding(
            padding: const EdgeInsets.only(left: 18),
            child: _historyRow(context, o, stamp: true),
          ),
      ],
    );
  }

  Widget _historyRow(BuildContext context, Object o, {bool stamp = false}) {
    if (o is ActEvent) {
      return _eventRow(
        context,
        o,
        clockOnly: !stamp,
        trailing: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
          onPressed: () => ActivityLog.instance.removeFromHistory(o),
        ),
      );
    }
    final PlayRecord r = o as PlayRecord;
    return _playRow(
      context,
      r,
      canPlay: true,
      clockOnly: !stamp,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (r.media != 0)
            IconButton(
              tooltip: context.tr('act_play_info'),
              icon: const Icon(Icons.info_outline_rounded, color: AppColors.textMid),
              onPressed: () => unawaited(_playInfo(r)),
            ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
            onPressed: () => ActivityLog.instance.removePlay(r),
          ),
        ],
      ),
    );
  }

  /// 這個電台／節目的統計：播過幾次、總共幾分鐘、有播的天數；列出每一次，[current] 那一次特別醒目。
  Future<void> _playInfo(PlayRecord current) async {
    if (!mounted) return;
    final String key = _playKey(current);
    final List<PlayRecord> all =
        ActivityLog.instance.plays.where((PlayRecord p) => p.media == current.media && _playKey(p) == key).toList();
    int ms = 0;
    final Set<int> days = <int>{};
    for (final PlayRecord p in all) {
      ms += p.listenedMs;
      days.add(dayKeyOf(p.at));
    }
    await showAppSheet<void>(
      context,
      (BuildContext sc) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sc).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(current.title),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${sc.tr('act_play_times', <String, String>{'n': '${all.length}'})}\n'
                  '${sc.tr('act_play_total', <String, String>{'n': _dur(ms)})}\n'
                  '${sc.tr('act_play_days', <String, String>{'n': '${days.length}'})}',
                  style: const TextStyle(color: AppColors.textHi, fontSize: 15, height: 1.6),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: <Widget>[
                  for (final PlayRecord p in all)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Navigator.of(sc).pop();
                        _jumpTo(p);
                      },
                      child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: identical(p, current) ? AppColors.violet.withAlpha(60) : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: identical(p, current) ? AppColors.violetSoft : AppColors.line),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${fmtStamp(p.at)} · ${_dur(p.listenedMs)}',
                              style: TextStyle(
                                color: identical(p, current) ? Colors.white : AppColors.textMid,
                                fontWeight: identical(p, current) ? FontWeight.w800 : FontWeight.w500,
                                fontSize: identical(p, current) ? 15 : 14,
                              ),
                            ),
                          ),
                          if (identical(p, current))
                            Text(
                              sc.tr('act_play_this'),
                              style: const TextStyle(color: AppColors.violetSoft, fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                        ],
                      ),
                    ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _emptyIcon(int filter) {
    if (filter == HistoryFilter.newMusic) return Icons.library_music_outlined;
    if (filter == HistoryFilter.podcastRadio) return Icons.podcasts_rounded;
    if (filter == HistoryFilter.songs) return Icons.music_note_rounded;
    if (filter == HistoryFilter.lists) return Icons.favorite_border_rounded;
    if (filter == HistoryFilter.alarmLog) return Icons.alarm_rounded;
    if (filter == HistoryFilter.unread) return Icons.mark_email_unread_outlined;
    return Icons.history_rounded;
  }

  Widget _history(BuildContext context) {
    final List<Object> all = _historyItems(_hFilter);
    final List<int> days = <int>[];
    for (final Object o in all) {
      final int k = dayKeyOf(o is PlayRecord ? o.at : (o as ActEvent).at);
      if (!days.contains(k)) days.add(k);
    }
    if (_hDay != null && !days.contains(_hDay)) _hDay = null;
    final List<Object> list = _hDay == null
        ? _bucketed(context, all)
        : all.where((Object o) => dayKeyOf(o is PlayRecord ? o.at : (o as ActEvent).at) == _hDay).toList();
    final String empty = _hFilter == HistoryFilter.unread
        ? context.tr('act_empty_unread')
        : _hFilter == HistoryFilter.newMusic
        ? context.tr('act_empty_new')
        : (_hFilter == HistoryFilter.podcastRadio
            ? context.tr('act_empty_online')
            : _hFilter == HistoryFilter.songs
            ? context.tr('act_empty_songs')
            : (_hFilter == HistoryFilter.lists
                ? context.tr('act_empty_lists')
                : (_hFilter == HistoryFilter.alarmLog ? context.tr('act_empty_alarms') : context.tr('act_history_empty'))));
    final bool canHide = (_hFilter == HistoryFilter.all || _hFilter == HistoryFilter.podcastRadio) &&
        ActivityLog.instance.plays.any((PlayRecord p) => p.media != 0);
    return Column(
      children: <Widget>[
        _filterBar(
          _hFilter,
          (int v) => setState(() => _hFilter = v),
          fresh: ActivityLog.instance.freshCount,
          unread: ActivityLog.instance.events.where((ActEvent e) => e.fresh && e.inHistoryView).length,
        ),
        if (days.length > 1) _dayBar(context, days),
        if (_hFilter == HistoryFilter.lists) _statBar(context),
        if (canHide)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: _hideSame ? AppColors.cyan.withAlpha(36) : null,
                  side: BorderSide(color: _hideSame ? AppColors.cyan : AppColors.line),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => setState(() => _hideSame = !_hideSame),
                icon: Icon(_hideSame ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: AppColors.cyan, size: 18),
                label: Text(
                  context.tr('act_hide_same'),
                  style: const TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? _emptyNote(empty, icon: _emptyIcon(_hFilter))
              : ListView.builder(
                  controller: _hScroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                  itemCount: list.length,
                  itemBuilder: (BuildContext c, int i) {
                    final Object o = list[i];
                    if (o is String) return _dayHead(o);
                    if (o is _Group) return _groupRow(c, o);
                    return _historyRow(c, o);
                  },
                ),
        ),
      ],
    );
  }

  /// 歷史記錄的「哪一天」：一排可以往右滑的小格子（全部、今天、昨天、12/24…），一直往右排就不會滿。
  Widget _dayBar(BuildContext context, List<int> days) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int todayKey = dayKeyOf(now);
    final int yesterdayKey = dayKeyOf(now - 86400000);
    String label(int k) {
      if (k == todayKey) return context.tr('act_today');
      if (k == yesterdayKey) return context.tr('act_yesterday');
      return '${(k ~/ 100) % 100}/${k % 100}';
    }

    Widget chip(String text, int? v) {
      final bool on = _hDay == v;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(text, maxLines: 1),
          selected: on,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (bool x) => setState(() => _hDay = v),
          selectedColor: AppColors.violet,
          backgroundColor: AppColors.glass,
          labelStyle: TextStyle(color: on ? Colors.white : AppColors.textMid, fontWeight: FontWeight.w700, fontSize: 13),
          side: BorderSide(color: on ? AppColors.violet : AppColors.line),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
        children: <Widget>[
          chip(context.tr('act_f_all'), null),
          for (final int k in days) chip(label(k), k),
        ],
      ),
    );
  }

  /// 「時 分」：1 小時 5 分、23 分。
  String _hm(int ms) {
    final int m = ms ~/ 60000;
    return m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m';
  }

  /// 「系統」上面的資訊欄：四個小格子（登入多久、聽了幾首、聽了多久、手機剩多少空間），下面一行小字寫登入、登出時間。
  Widget _statBar(BuildContext context) {
    int songs = 0;
    int ms = 0;
    for (final PlayRecord p in ActivityLog.instance.plays) {
      if (p.media == 0) songs++;
      ms += p.listenedMs;
    }
    Widget tile(IconData icon, Color color, String value, String label) {
      return Expanded(
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: AppColors.glass,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: const TextStyle(color: AppColors.textHi, fontSize: 17, fontWeight: FontWeight.w800, height: 1.15),
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textLow, fontSize: 12, height: 1.25),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final List<String> small = <String>[];
    if (acctStats.loginAt > 0) small.add(context.tr('stat_in', <String, String>{'t': fmtDayClock(acctStats.loginAt)}));
    if (acctStats.logoutAt > 0) small.add(context.tr('stat_out', <String, String>{'t': fmtDayClock(acctStats.logoutAt)}));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              tile(Icons.music_note_rounded, AppColors.violetSoft, '$songs', context.tr('stat_l_songs')),
              tile(Icons.headphones_rounded, AppColors.pink, _hm(ms), context.tr('stat_l_time')),
            ],
          ),
          Row(
            children: <Widget>[
              tile(Icons.person_outline_rounded, AppColors.cyan, acctStats.hasData ? _hm(acctStats.totalLoginMs) : '–',
                  context.tr('stat_l_login')),
              FutureBuilder<StorageInfo?>(
                future: _storage ??= readStorage(),
                builder: (BuildContext c, AsyncSnapshot<StorageInfo?> snap) {
                  final StorageInfo? st = snap.data;
                  return tile(
                    Icons.sd_storage_rounded,
                    st != null && st.low ? AppColors.amber : AppColors.textMid,
                    st == null ? '–' : fmtSpace(st.free),
                    c.tr('stat_l_space'),
                  );
                },
              ),
            ],
          ),
          if (small.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
              child: Text(
                small.join('   ·   '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textLow, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  /// 一筆聽歌紀錄。Podcast／電台：幾點到幾點、聽了多久；[canPlay] 時點一下再播（Podcast 會跳回當時聽的位置）。
  Widget _playRow(BuildContext context, PlayRecord r,
      {required Widget trailing, required bool canPlay, bool clockOnly = false}) {
    if (r.media == 0) {
      final String when = clockOnly ? fmtDayClock(r.at) : fmtStamp(r.at);
      final Widget songRow = _row(
        Icons.music_note_rounded,
        AppColors.violetSoft,
        cleanText(r.title),
        sub: r.artist.isEmpty ? when : '${r.artist} · $when',
        trailing: trailing,
      );
      if (!canPlay) return songRow;
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(_showPlayInfo(r)),
        child: _flashWrap(r, songRow),
      );
    }
    final String from = fmtDayClock(r.at);
    final String span = '$from–${fmtStamp(r.endAt > 0 ? r.endAt : r.at).substring(6, 11)}'
        ' · ${_dur(r.listenedMs)}${r.media == 1 && r.startMs > 1000 ? ' · ▶ ${_dur(r.startMs)}' : ''}';
    final Widget row = _row(
      r.media == 1 ? Icons.podcasts_rounded : Icons.radio_rounded,
      AppColors.cyan,
      r.title,
      sub: r.artist.isEmpty ? span : '${r.artist.replaceAll('The United States Of America', 'USA')}\n$span',
      trailing: trailing,
    );
    if (!canPlay) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: r.uri.isEmpty ? null : () => unawaited(_playHistory(r)),
      child: _flashWrap(r, row),
    );
  }

  /// 被「跳到這一筆」選中的那一列，外面框一圈亮色。
  Widget _flashWrap(PlayRecord r, Widget child) {
    if (!identical(r, _flash)) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.violetSoft, width: 2),
      ),
      child: child,
    );
  }

  /// 從「播放次數」小視窗點一筆：關掉視窗，歷史記錄捲到那一筆，框一下。
  void _jumpTo(PlayRecord r) {
    if (!mounted) return;
    setState(() {
      _hideSame = false;
      _flash = r;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _flash = null);
    });
    final List<Object> list = _bucketed(context, _historyItems(_hFilter));
    int idx = -1;
    for (int i = 0; i < list.length; i++) {
      final Object o = list[i];
      if (identical(o, r) || (o is _Group && o.items.any((Object x) => identical(x, r)))) {
        idx = i;
        break;
      }
    }
    if (idx < 0) return;
    // 每一列大約這麼高；先捲到附近。
    final double want = (idx * 112.0).clamp(0.0, 1e9);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hScroll.hasClients) return;
      final double max = _hScroll.position.maxScrollExtent;
      unawaited(_hScroll.animateTo(want > max ? max : want, duration: const Duration(milliseconds: 450), curve: Curves.easeOut));
    });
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
              return Stack(
                children: <Widget>[
                  Column(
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
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                side: const BorderSide(color: AppColors.pink),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: () {
                                final VoidCallback? undo = ActivityLog.instance.clearHistory(_hFilter);
                                if (undo != null) _offerUndo(undo);
                              },
                              child: Text(
                                context.tr('act_clear'),
                                style: const TextStyle(color: AppColors.pink, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        if (_tab == 3)
                          IconButton(
                            tooltip: context.tr('act_tab_deleted'),
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textMid),
                            onPressed: () => setState(() => _tab = 4),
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
                    padding: const EdgeInsets.fromLTRB(13, 10, 13, 4),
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
                  ),
                  _undoBar(context),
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
