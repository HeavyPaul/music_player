// 「活動」頁（右上角鈴鐺）：上面兩個分頁——「通知」和「歷史記錄」。
//   通知：進行中的背景工作、已開的鬧鐘、最近發生的事（做好的片段／合併、新音樂、刪除的音樂）
//   歷史記錄：聽過的歌和時間

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'activity.dart';
import 'alarm.dart';
import 'bg_job.dart';
import 'controller.dart';
import 'online.dart';
import 'sheets.dart';
import 'i18n.dart';
import 'calendar_tab.dart';
import 'notes.dart';
import 'notes_ui.dart';
import 'theme.dart';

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
  for (int d = 0; d <= 7; d++) {
    final DateTime t = DateTime(now.year, now.month, now.day + d, a.hour, a.minute);
    if (!t.isAfter(now)) continue;
    if (a.days == 0 || (a.days & (1 << (t.weekday - 1))) != 0) return t;
  }
  return null;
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

  /// 一個已開的鬧鐘：右邊的開關可以直接把它關掉（跟鬧鐘頁的開關一樣，關掉之後它就不在這裡了）。
  Widget _alarmRow(BuildContext context, AlarmItem a, DateTime next) {
    String two(int n) => n.toString().padLeft(2, '0');
    final String time = '${two(a.hour)}:${two(a.minute)}';
    return _row(
      Icons.alarm_rounded,
      AppColors.cyan,
      time,
      sub: context.tr('act_next', <String, String>{'t': fmtStamp(next.millisecondsSinceEpoch).substring(0, 11)}),
      trailing: Switch(
        value: true,
        onChanged: (bool v) {
          if (v) return;
          a.on = false;
          unawaited(alarms.save());
          plainToast(context.tr('act_alarm_off', <String, String>{'t': time}));
        },
      ),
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

  Widget _notes(BuildContext context) {
    final List<BgJob> jobs = BgJobs.instance.all;
    final DateTime now = DateTime.now();
    final List<MapEntry<AlarmItem, DateTime>> ring = <MapEntry<AlarmItem, DateTime>>[];
    for (final AlarmItem a in alarms.items) {
      if (!a.on || a.isReminder) continue;
      final DateTime? t = nextRing(a, now);
      if (t != null) ring.add(MapEntry<AlarmItem, DateTime>(a, t));
    }
    ring.sort((MapEntry<AlarmItem, DateTime> a, MapEntry<AlarmItem, DateTime> b) => a.value.compareTo(b.value));
    final List<ActEvent> ev = ActivityLog.instance.events;
    String two(int n) => n.toString().padLeft(2, '0');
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
        _head(context.tr('act_alarms')),
        if (ring.isEmpty)
          _row(Icons.alarm_off_rounded, AppColors.textLow, context.tr('act_no_alarms'))
        else
          for (final MapEntry<AlarmItem, DateTime> e in ring) _alarmRow(context, e.key, e.value),
        _head(context.tr('act_recent')),
        if (ev.isEmpty)
          _row(Icons.notifications_none_rounded, AppColors.textLow, context.tr('act_empty'))
        else
          for (final ActEvent e in ev)
            _row(_icon(e.kind), e.kind == ActKind.deleted ? AppColors.rose : AppColors.pink, e.text, sub: fmtStamp(e.at)),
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
        final Widget close = IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textMid),
          onPressed: () => ActivityLog.instance.removePlay(r),
        );
        if (r.media == 0) {
          return _row(
            Icons.music_note_rounded,
            AppColors.violetSoft,
            r.title,
            sub: r.artist.isEmpty ? fmtStamp(r.at) : '${r.artist} · ${fmtStamp(r.at)}',
            trailing: close,
          );
        }
        // Podcast／電台：幾點到幾點、聽了多久；點一下再播（Podcast 會跳回當時聽的位置）。
        final String span = '${fmtStamp(r.at).substring(0, 11)}–${fmtStamp(r.endAt > 0 ? r.endAt : r.at).substring(6, 11)}'
            ' · ${_dur(r.listenedMs)}${r.media == 1 && r.startMs > 1000 ? ' · ▶ ${_dur(r.startMs)}' : ''}';
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: r.uri.isEmpty ? null : () => unawaited(_playHistory(r)),
          child: _row(
            r.media == 1 ? Icons.podcasts_rounded : Icons.radio_rounded,
            AppColors.cyan,
            r.title,
            sub: r.artist.isEmpty ? span : '${r.artist}\n$span',
            trailing: close,
          ),
        );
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
            listenable: Listenable.merge(<Listenable>[ActivityLog.instance, BgJobs.instance, alarms]),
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
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: _tab == 0
                        ? _notes(context)
                        : (_tab == 1
                            ? const CalendarTab()
                            : (_tab == 2 ? const NotesTab() : _history(context))),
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
