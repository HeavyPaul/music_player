// 「活動」頁（右上角鈴鐺）：上面的分頁——通知、行事曆、筆記、歷史記錄、已刪除。
//   通知：進行中的背景工作和倒數、已開的鬧鐘（每秒跳動的倒數，點一下可以改）、最近發生的事
//   歷史記錄：聽過的歌和時間
//   已刪除：刪掉的通知和歷史記錄，7 天內可以復原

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
import 'sheets.dart';
import 'i18n.dart';
import 'calendar_tab.dart';
import 'notes.dart';
import 'notes_ui.dart';
import 'song_edit_ui.dart' show showEditSong;
import 'theme.dart';
import 'timer_tools.dart' show countdownCtl;

void openActivity(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const ActivityPage()),
  );
}

/// 鈴鐺按鈕：點一下打開「活動」頁。有新通知或有背景工作在跑的時候，右上角有一個小紅點。
/// 首頁上面那一排和鬧鐘頁的標題列都用它。
class ActivityBell extends StatelessWidget {
  const ActivityBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[ActivityLog.instance, BgJobs.instance]),
      builder: (BuildContext c, Widget? child) {
        final bool dot = ActivityLog.instance.unread > 0 || BgJobs.instance.any;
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
  for (int d = 0; d <= 7; d++) {
    final DateTime t = DateTime(now.year, now.month, now.day + d, a.hour, a.minute);
    if (!t.isAfter(now)) continue;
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

  @override
  void initState() {
    super.initState();
    ActivityLog.instance.markSeen();
    ActivityLog.instance.purgeTrash();
    unawaited(notes.load());
  }

  Widget _chip(String label, int i) {
    final bool on = _tab == i;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        onSelected: (bool v) => setState(() => _tab = i),
        selectedColor: AppColors.violet,
        backgroundColor: AppColors.glass,
        labelStyle: TextStyle(
          color: on ? Colors.white : AppColors.textMid,
          fontWeight: FontWeight.w700,
        ),
        side: const BorderSide(color: AppColors.line),
      ),
    );
  }

  Widget _head(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.violetSoft,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _row(IconData icon, Color color, String text, {String? sub, Widget? extra, Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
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
        sub: '${context.tr('act_in', <String, String>{'t': _hms(left)})} · $at',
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

  /// 正在跑的倒數計時：剩下的時間每秒跳動，右邊可以取消。
  Widget _countdownRow(BuildContext context) {
    final int left = (countdownCtl.remainingMs + 999) ~/ 1000;
    return _row(
      Icons.timer_rounded,
      AppColors.amber,
      _hms(left),
      sub: '${context.tr('alm_tab_countdown')} · ${context.tr('live_rings_at', <String, String>{'time': clockText(countdownCtl.endMs)})}',
      trailing: IconButton(
        tooltip: context.tr('cancel'),
        icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
        onPressed: () => unawaited(countdownCtl.cancel()),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (countdownCtl.running) ...<Widget>[
          _head(context.tr('alm_tab_countdown')),
          _countdownRow(context),
        ],
        _head(context.tr('act_alarms')),
        if (ring.isEmpty)
          _row(Icons.alarm_off_rounded, AppColors.textLow, context.tr('act_no_alarms'))
        else
          for (final MapEntry<AlarmItem, DateTime> e in ring) _alarmRow(context, e.key, e.value, now),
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
    }
  }

  /// 一則通知。有歌的（「新歌」）點一下可以改名字、打開資料夾。
  Widget _eventRow(BuildContext context, ActEvent e, {required Widget trailing, bool tappable = true}) {
    final Widget row = _row(
      _icon(e.kind),
      e.kind == ActKind.deleted ? AppColors.rose : AppColors.pink,
      e.text,
      sub: fmtStamp(e.at),
      trailing: trailing,
    );
    if (!tappable || e.songIds.isEmpty) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => unawaited(_openNewSongs(e)),
      child: row,
    );
  }

  /// 「新歌」通知：只有一首就直接給選項；有好幾首就先列出來讓你點。
  Future<void> _openNewSongs(ActEvent e) async {
    final List<SongModel> songs = <SongModel>[];
    for (final int id in e.songIds) {
      final SongModel? s = app.songById(id);
      if (s != null) songs.add(s);
    }
    if (!mounted) return;
    if (songs.isEmpty) {
      showToast(context, context.tr('act_song_gone'));
      return;
    }
    if (songs.length == 1) {
      await _songSheet(songs.first);
      return;
    }
    await showAppSheet<void>(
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
                      onTap: () {
                        Navigator.of(sc).pop();
                        unawaited(_songSheet(s));
                      },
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

  /// 一首新歌的選項：改名字、打開所在的資料夾。
  Future<void> _songSheet(SongModel song) async {
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      (BuildContext sc) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetSongHeader(song: song),
          MenuRow(
            icon: Icons.edit_outlined,
            label: sc.tr('rename'),
            onTap: () {
              Navigator.of(sc).pop();
              if (mounted) unawaited(showEditSong(context, song));
            },
          ),
          MenuRow(
            icon: Icons.folder_open_rounded,
            label: sc.tr('act_open_folder'),
            onTap: () {
              Navigator.of(sc).pop();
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

  Widget _notes(BuildContext context) {
    final List<BgJob> jobs = BgJobs.instance.all;
    final List<ActEvent> ev = ActivityLog.instance.events;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: <Widget>[
        if (jobs.isNotEmpty) ...<Widget>[
          _head(context.tr('act_in_progress')),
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
        _head(context.tr('act_recent')),
        if (ev.isEmpty)
          _row(Icons.notifications_none_rounded, AppColors.textLow, context.tr('act_empty'))
        else
          for (final ActEvent e in ev)
            _eventRow(
              context,
              e,
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
                onPressed: () => ActivityLog.instance.removeEvent(e),
              ),
            ),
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

  Widget _history(BuildContext context) {
    final List<PlayRecord> list = ActivityLog.instance.plays;
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            context.tr('act_history_empty'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textLow, fontSize: 14, height: 1.4),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: list.length,
      itemBuilder: (BuildContext c, int i) {
        final PlayRecord r = list[i];
        return _playRow(
          c,
          r,
          canPlay: true,
          trailing: IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
            onPressed: () => ActivityLog.instance.removePlay(r),
          ),
        );
      },
    );
  }

  /// 一筆聽歌紀錄。Podcast／電台：幾點到幾點、聽了多久；[canPlay] 時點一下再播（Podcast 會跳回當時聽的位置）。
  Widget _playRow(BuildContext context, PlayRecord r, {required Widget trailing, required bool canPlay}) {
    if (r.media == 0) {
      return _row(
        Icons.music_note_rounded,
        AppColors.violetSoft,
        r.title,
        sub: r.artist.isEmpty ? fmtStamp(r.at) : '${r.artist} · ${fmtStamp(r.at)}',
        trailing: trailing,
      );
    }
    final String span = '${fmtStamp(r.at).substring(0, 11)}–${fmtStamp(r.endAt > 0 ? r.endAt : r.at).substring(6, 11)}'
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

  /// 「已刪除」：刪掉的通知和聽歌紀錄，7 天內可以一筆一筆復原，或全部復原。
  Widget _deleted(BuildContext context) {
    final List<TrashItem> list = ActivityLog.instance.trash;
    final Widget note = Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
      child: Text(
        context.tr('act_trash_note'),
        style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.35),
      ),
    );
    if (list.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          note,
          _row(Icons.delete_outline_rounded, AppColors.textLow, context.tr('act_trash_empty')),
        ],
      );
    }
    return ListView.builder(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[ActivityLog.instance, BgJobs.instance, alarms, countdownCtl]),
            builder: (BuildContext context, Widget? child) {
              return Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textHi, size: 20),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Text(
                            context.tr('act_title'),
                            style: const TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (_tab == 0 || _tab == 3)
                          TextButton(
                            onPressed: () {
                              if (_tab == 0) {
                                ActivityLog.instance.clearEvents();
                              } else {
                                ActivityLog.instance.clearPlays();
                              }
                            },
                            child: Text(context.tr('act_clear'), style: const TextStyle(color: AppColors.pink)),
                          ),
                        if (_tab == 4 && ActivityLog.instance.trash.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              ActivityLog.instance.restoreAll();
                              showToast(context, context.tr('act_restored'));
                            },
                            child: Text(context.tr('act_restore_all'), style: const TextStyle(color: AppColors.cyan)),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          _chip(context.tr('act_tab_notes'), 0),
                          _chip(context.tr('act_tab_cal'), 1),
                          _chip(context.tr('act_tab_memo'), 2),
                          _chip(context.tr('act_tab_history'), 3),
                          _chip(context.tr('act_tab_deleted'), 4),
                        ],
                      ),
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
    );
  }
}
