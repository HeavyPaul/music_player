// 這個檔案管「只聽這一段」和「片段」：
// 在播放頁選出幾分幾秒到幾分幾秒，可以重複播、播一次，也可以存成片段，之後隨時再聽。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'activity.dart';
import 'config.dart';
import 'controller.dart';
import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'player_page.dart';
import 'queue_model.dart';
import 'ringtone_ui.dart';
import 'queue_page.dart';
import 'sheets.dart';
import 'bg_job.dart';
import 'theme.dart';
import 'util.dart';
import 'vip_ui.dart';
import 'widgets.dart';

// =====================================================================
// 選一段來聽
// =====================================================================

/// 從歌曲的「⋮」選單進來：先播這首（如果現在播的不是它），再打開「只播放其中一段」。
Future<void> segmentForSong(BuildContext context, SongModel song) async {
  if (app.current?.id != song.id || app.currentIsClip) {
    final bool ok = await app.playQueue(<SongModel>[song], 0);
    if (!context.mounted) return;
    if (!ok) {
      noteFail(context.tr('cant_play'));
      return;
    }
    // 只是要選一段，不要一打開就開始放音樂：先暫停，要聽再按播放。
    await app.player.pause();
  }
  if (!context.mounted) return;
  await showSegmentSheet(context);
}

Future<void> showSegmentSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    (BuildContext sheetContext) => _SegmentSheet(parent: context),
  );
}

/// 把一段歌存成音檔並分享（VIP）。分享時畫面會先擋住，等轉好再跳出分享選單；存成新歌則在背景做。
/// 回傳 true：已經開始做（存成新歌）或已經做好（分享）；沒有 VIP、做不了就是 false。
Future<bool> exportClipFlow(
  BuildContext context, {
  required int songId,
  required int startMs,
  required int endMs,
  required String title,
  String? clipId,
  bool asSong = false,
}) async {
  if (!kNativeEnabled) return false;
  if (asSong) {
    // 剪成新歌：免費版可以做 [kFreeClipSongs] 首（長度已經限 30 秒），再多要 VIP。
    if (!vip.clipLengthOk(endMs - startMs)) {
      if (context.mounted) {
        unawaited(showVipSheet(context, fromLock: true, message: context.tr('clip_vip_msg')));
      }
      return false;
    }
    if (!vip.clipsUnlimited &&
        app.clipSongCount + app.clipSongsInProgress >= kFreeClipSongs) {
      if (context.mounted) {
        unawaited(showVipSheet(context, fromLock: true, message: context.tr('clip_song_vip_msg')));
      }
      return false;
    }
    // 存成新歌：在背景做，不擋住畫面；做完原生端會發通知。
    showToast(context, context.tr('clip_started'));
    unawaited(_saveClipSong(songId: songId, startMs: startMs, endMs: endMs, title: title, clipId: clipId));
    return true;
  }
  if (!requireVip(context, Feature.clipExport)) return false;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (BuildContext c) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        content: Row(
          children: <Widget>[
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.pink),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                c.tr('clip_exporting'),
                style: const TextStyle(color: AppColors.textHi),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  final int made = await nativeTools.exportClip(
    songId: songId,
    startMs: startMs,
    endMs: endMs,
    title: title,
    clipId: clipId,
    asSong: asSong,
  );
  final bool ok = made > 0;
  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
    if (!ok) unawaited(bgFail(context.tr('clip_export_failed')));
  }
  return ok;
}

Future<void> _saveClipSong({
  required int songId,
  required int startMs,
  required int endMs,
  required String title,
  String? clipId,
}) async {
  // 在「Clip & Merge」歌單最上面顯示處理中的進度列，直到新歌放進歌單。
  final BgJob job = BgJobs.instance.start(
    BgJobKind.song,
    trNow('clip_making', <String, String>{'name': title}),
  );
  app.cutsPlaylist(); // 歌單先建好，使用者才點得進去看進度
  bool ok = false;
  app.clipJobBegan(); // 還沒做完之前就先算進免費名額
  try {
    final int made = await nativeTools.exportClip(
      songId: songId,
      startMs: startMs,
      endMs: endMs,
      title: title,
      clipId: clipId,
      asSong: true,
      jobRun: job.label,
      jobOk: trNow('clip_song_saved'),
      jobFail: trNow('clip_export_failed'),
      jobKey: job.id,
    );
    ok = made > 0;
    if (ok) {
      ActivityLog.instance.markMade('act_made_clip', video: false);
      try {
        // 新的音檔進了手機的音樂庫：重新讀一次，歌曲清單就會多一首，並放進「Clip & Merge」歌單。
        await app.loadLibrary(silent: true);
        final SongModel? fresh = app.songById(made);
        if (fresh != null) app.addToCutsPlaylist(fresh);
        app.noteClipSong(made);
      } catch (_) {
        // 畫面已經不在了也沒關係：新歌已經存好，下次打開 App 就會在音樂庫裡。
      }
    }
  } finally {
    BgJobs.instance.finish(job);
    app.clipJobEnded();
  }
  if (ok) {
    // 做好的新歌會自己出現在「歷史記錄」（有紅框的新歌），這裡只跳提示，不再多記一則通知。
    plainToast(trNow('clip_song_saved'));
  } else {
    unawaited(bgFail(trNow('clip_export_failed')));
  }
}

class _SegmentSheet extends StatefulWidget {
  const _SegmentSheet({required this.parent});

  final BuildContext parent;

  @override
  State<_SegmentSheet> createState() => _SegmentSheetState();
}

class _SegmentSheetState extends State<_SegmentSheet> {
  int _start = 0;
  int _end = 0;
  int _total = 0;

  /// 輸入的時間格式不對時，顯示在輸入欄下面的提醒。
  String? _timeErr;

  void _onVip() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    vip.removeListener(_onVip);
    super.dispose();
  }

  /// 這一段的長度現在能不能用（免費版最長 30 秒）。不行的話跳出 VIP 頁面並回傳 false。
  bool _lengthOk() {
    if (vip.clipLengthOk(_end - _start)) return true;
    unawaited(
      showVipSheet(
        context,
        fromLock: true,
        message: context.tr('clip_vip_msg'),
      ),
    );
    return false;
  }

  @override
  void initState() {
    super.initState();
    vip.addListener(_onVip);
    final SongModel? s = app.current;
    int total = app.player.duration?.inMilliseconds ?? 0;
    if (total <= 0 && s != null) total = durationMs(s);
    _total = total;
    final AbSegment? seg = app.segment;
    if (_total >= 2000) {
      if (seg != null) {
        _start = seg.startMs;
        _end = seg.endMs;
      } else {
        final int pos = app.player.position.inMilliseconds;
        _start = pos;
        _end = pos + 30000;
      }
      _fix();
    }
  }

  /// 讓開始、結束都落在歌曲裡面，而且至少相隔一秒。
  void _fix() {
    int a = _start;
    int b = _end;
    if (a < 0) a = 0;
    if (b > _total) b = _total;
    if (b - a < 1000) {
      if (a + 1000 <= _total) {
        b = a + 1000;
      } else {
        b = _total;
        a = _total - 1000;
      }
    }
    if (a < 0) a = 0;
    _start = a;
    _end = b;
  }

  void _setStart(int ms) {
    setState(() {
      _timeErr = null;
      _start = ms.clamp(0, _end - 1000).toInt();
    });
  }

  void _setEnd(int ms) {
    setState(() {
      _timeErr = null;
      _end = ms.clamp(_start + 1000, _total).toInt();
    });
  }

  Future<void> _typeTime(
    String title,
    int current,
    void Function(int) apply,
  ) async {
    final String? t = await askText(
      context,
      title: title,
      initial: fmtMsTenth(current),
      hint: 'm:ss',
    );
    if (t == null) return;
    final int? v = parseTimeInput(t);
    if (!mounted) return;
    // 提醒直接顯示在面板裡（面板上方的提示會被面板擋住看不到）。
    setState(() {
      _timeErr = v == null ? context.tr('seg_bad_time') : null;
    });
    if (v != null) apply(v);
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.glass,
          border: Border.all(color: AppColors.line),
        ),
        child: Icon(icon, color: AppColors.textHi, size: 20),
      ),
    );
  }

  Widget _timeRow(
    String label,
    int value,
    void Function(int) apply,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 60,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMid, fontSize: 14),
            ),
          ),
          _roundBtn(Icons.remove_rounded, () => apply(value - 1000)),
          Expanded(
            child: InkWell(
              onTap: () => _typeTime(label, value, apply),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Text(
                    fmtMsTenth(value),
                    style: const TextStyle(
                      color: AppColors.textHi,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
          _roundBtn(Icons.add_rounded, () => apply(value + 1000)),
          IconButton(
            tooltip: context.tr('seg_use_now'),
            icon: const Icon(
              Icons.my_location_rounded,
              color: AppColors.pink,
              size: 22,
            ),
            onPressed: () => apply(app.player.position.inMilliseconds),
          ),
        ],
      ),
    );
  }

  /// 「剪成新歌」：這一段直接在背景做成一首真正的歌（放進 Clip & Merge 歌單），做好就能再剪、再合併。
  Future<void> _clipToSong() async {
    if (!_lengthOk()) return;
    final SongModel? cur = app.current;
    if (cur == null) return;
    final bool started = await exportClipFlow(
      widget.parent,
      songId: cur.id,
      startMs: _start,
      endMs: _end,
      title: '${cur.title} ${fmtMs(_start).replaceAll(':', '.')}-${fmtMs(_end).replaceAll(':', '.')}',
      asSong: true,
    );
    if (started && mounted) Navigator.of(context).pop();
  }

  /// 以前存的片段（還不是歌）正在播：一鍵變成真正的歌，之後就能再剪。
  Future<void> _oldClipToSong() async {
    final QEntry? e = app.currentEntry;
    if (e == null || !e.isClip) return;
    final SongModel? cur = app.current;
    final bool started = await exportClipFlow(
      widget.parent,
      songId: e.songId,
      startMs: e.clipStartMs,
      endMs: e.clipEndMs,
      title: e.label.isNotEmpty ? e.label : (cur?.title ?? 'Clip'),
      asSong: true,
    );
    if (started && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final SongModel? s = app.current;
    if (s == null) return;
    if (!_lengthOk()) return;
    // 免費版只留一個片段：已經有的話，先問要不要取代。VIP 的片段不會被取代。
    final bool free = !vip.clipsUnlimited;
    final SavedClip? old = free ? app.freeClip : null;
    if (old != null) {
      final bool yes = await askConfirm(
        context,
        title: context.tr('clip_replace_title'),
        message: context.tr(
          'clip_replace_msg2',
          <String, String>{'name': old.name},
        ),
        okLabel: context.tr('clip_replace_ok'),
      );
      if (!yes || !mounted) return;
    }
    final String suggested = '${s.title} ${fmtMs(_start).replaceAll(':', '.')}-${fmtMs(_end).replaceAll(':', '.')}';
    final String? name = await askText(
      context,
      title: context.tr('clip_name_title'),
      initial: suggested,
      hint: context.tr('name_hint'),
      okLabel: context.tr('save'),
      maxLength: 80,
    );
    if (name == null) return;
    final String finalName = name.trim().isEmpty ? suggested : name.trim();
    app.addClip(
      songId: s.id,
      name: finalName,
      startMs: _start,
      endMs: _end,
      free: free,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    if (widget.parent.mounted) {
      showToast(widget.parent, widget.parent.tr('clip_saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final double maxH = MediaQuery.of(context).size.height * 0.88;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SheetHandle(),
            SheetTitle(context.tr('seg_title')),
            if (app.currentIsClip)
              _oldClip(context)
            else if (_total < 2000)
              _message(context.tr('seg_unavailable'))
            else
              _controls(context),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  /// 以前存的片段正在播：有原生功能的版本可以直接把它變成歌；精簡版維持原本的說明。
  Widget _oldClip(BuildContext context) {
    if (!kNativeEnabled) return _message(context.tr('seg_is_clip'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _message(context.tr('seg_old_clip')),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: GradientButton(
            label: context.tr('seg_old_make'),
            icon: Icons.library_music_rounded,
            onTap: _oldClipToSong,
          ),
        ),
      ],
    );
  }

  Widget _message(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textMid,
          fontSize: 14.5,
          height: 1.45,
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final bool active = app.segment != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            context.tr('seg_hint'),
            style: const TextStyle(
              color: AppColors.textLow,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: AppColors.pink,
              inactiveTrackColor: AppColors.line,
              thumbColor: Colors.white,
              overlayColor: const Color(0x33F472B6),
              rangeThumbShape: const RoundRangeSliderThumbShape(
                enabledThumbRadius: 8,
              ),
            ),
            child: RangeSlider(
              min: 0,
              max: _total.toDouble(),
              values: RangeValues(_start.toDouble(), _end.toDouble()),
              onChanged: (RangeValues v) {
                setState(() {
                  _start = v.start.round();
                  _end = v.end.round();
                  if (_end - _start < 1000) {
                    if (_start + 1000 <= _total) {
                      _end = _start + 1000;
                    } else {
                      _start = _end - 1000;
                    }
                  }
                });
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                '0:00',
                style: const TextStyle(color: AppColors.textLow, fontSize: 12),
              ),
              Text(
                fmtMs(_total),
                style: const TextStyle(color: AppColors.textLow, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _timeRow(context.tr('seg_start'), _start, _setStart),
          _timeRow(context.tr('seg_end'), _end, _setEnd),
          if (_timeErr != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                _timeErr!,
                style: const TextStyle(color: AppColors.rose, fontSize: 12.5),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 6),
            child: Text(
              context.tr(
                'seg_length',
                <String, String>{'t': fmtMsTenth(_end - _start)},
              ),
              style: const TextStyle(color: AppColors.textMid, fontSize: 13.5),
            ),
          ),
          if (!vip.clipsUnlimited) ...<Widget>[
            Text(
              vip.clipLengthOk(_end - _start)
                  ? context.tr(
                      'clip_free_note2',
                      <String, String>{'sec': '${kFreeClipMs ~/ 1000}'},
                    )
                  : context.tr(
                      'clip_too_long',
                      <String, String>{
                        'sec': '${kFreeClipMs ~/ 1000}',
                        't': fmtMsTenth(_end - _start),
                      },
                    ),
              style: TextStyle(
                color: vip.clipLengthOk(_end - _start)
                    ? AppColors.textLow
                    : AppColors.rose,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
          ] else
            const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: GradientButton(
                  label: context.tr('seg_loop'),
                  icon: Icons.repeat_rounded,
                  onTap: () {
                    if (!_lengthOk()) return;
                    app.startSegment(_start, _end, true);
                    Navigator.of(context).pop();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GradientButton(
                  label: context.tr('seg_once'),
                  icon: Icons.play_arrow_rounded,
                  filled: false,
                  onTap: () {
                    if (!_lengthOk()) return;
                    app.startSegment(_start, _end, false);
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (kNativeEnabled) ...<Widget>[
            GradientButton(
              label: context.tr('seg_clip'),
              icon: Icons.content_cut_rounded,
              filled: false,
              onTap: _clipToSong,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
              child: Text(
                context.tr('seg_clip_hint'),
                style: const TextStyle(
                  color: AppColors.textLow,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 10),
            GradientButton(
              label: context.tr('clip_export'),
              icon: Icons.ios_share_rounded,
              filled: false,
              onTap: () {
                if (!_lengthOk()) return;
                final SongModel? cur = app.current;
                if (cur == null) return;
                exportClipFlow(
                  widget.parent,
                  songId: cur.id,
                  startMs: _start,
                  endMs: _end,
                  title: '${cur.title} ${fmtMs(_start).replaceAll(':', '.')}-${fmtMs(_end).replaceAll(':', '.')}',
                );
              },
            ),
          ] else
            GradientButton(
              label: context.tr('seg_save_clip'),
              icon: Icons.content_cut_rounded,
              filled: false,
              onTap: _save,
            ),
          if (active)
            Center(
              child: TextButton(
                onPressed: () {
                  app.stopSegment();
                  Navigator.of(context).pop();
                },
                child: Text(
                  context.tr('seg_stop'),
                  style: const TextStyle(
                    color: AppColors.rose,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// =====================================================================
// 片段清單
// =====================================================================

void openClips(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const ClipsPage()),
  );
}

class ClipsPage extends StatelessWidget {
  const ClipsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: AppColors.textHi,
                        size: 20,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Text(
                        context.tr('clips_title'),
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: app,
                  builder: (BuildContext context, Widget? child) {
                    final List<SavedClip> list = List<SavedClip>.of(app.clips);
                    if (list.isEmpty) {
                      return EmptyState(
                        icon: Icons.content_cut_rounded,
                        title: context.tr('clips_empty_title'),
                        message: context.tr('clips_empty_msg'),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: list.length + 1,
                      itemBuilder: (BuildContext context, int i) {
                        if (i == 0) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                            child: GradientButton(
                              label: context.tr('clips_play_all'),
                              icon: Icons.play_arrow_rounded,
                              onTap: () => _play(context, list, 0),
                            ),
                          );
                        }
                        return _ClipRow(
                          clip: list[i - 1],
                          onPlay: () => _play(context, list, i - 1),
                        );
                      },
                    );
                  },
                ),
              ),
              const MiniPlayer(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _play(BuildContext context, List<SavedClip> list, int index) async {
    final bool ok = await app.playClips(list, index);
    if (!ok && context.mounted) {
      noteFail(context.tr('cant_play'));
    }
  }
}

class _ClipRow extends StatelessWidget {
  const _ClipRow({required this.clip, required this.onPlay});

  final SavedClip clip;
  final VoidCallback onPlay;

  Future<void> _rename(BuildContext context) async {
    final String? name = await askText(
      context,
      title: context.tr('rename'),
      initial: clip.name,
      hint: context.tr('name_hint'),
      okLabel: context.tr('save'),
      maxLength: 80,
    );
    if (name == null || name.trim().isEmpty) return;
    app.renameClip(clip, name);
  }

  Future<void> _delete(BuildContext context) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            ctx.tr('clip_delete_title'),
            style: const TextStyle(
              color: AppColors.textHi,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            ctx.tr('clip_delete_msg', <String, String>{'name': clip.name}),
            style: const TextStyle(color: AppColors.textMid),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                ctx.tr('cancel'),
                style: const TextStyle(color: AppColors.textMid),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                ctx.tr('delete'),
                style: const TextStyle(
                  color: AppColors.rose,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (yes == true) app.deleteClip(clip);
  }

  @override
  Widget build(BuildContext context) {
    final SongModel? s = app.songById(clip.songId);
    final String sub = s == null
        ? context.tr('clip_song_missing')
        : '${s.title} · ${fmtMs(clip.startMs)}-${fmtMs(clip.endMs)}'
            ' (${fmtMs(clip.lengthMs)})';
    return PlaylistRow(
      cover: const IconCover(
        size: 58,
        icon: Icons.content_cut_rounded,
        colors: <Color>[AppColors.cyan, AppColors.violet],
        radius: 16,
      ),
      title: clip.name,
      subtitle: sub,
      onTap: s == null ? () {} : onPlay,
      trailing: PopupMenuButton<String>(
        color: AppColors.surface,
        icon: const Icon(Icons.more_vert_rounded, color: AppColors.textLow),
        onSelected: (String v) async {
          if (v == 'next') {
            final bool wasEmpty = !app.hasQueue;
            final int n = await app.playClipsNext(<SavedClip>[clip]);
            if (!context.mounted) return;
            if (n == 0) {
              noteFail(context.tr('cant_play'));
            } else if (!wasEmpty) {
              showToast(context, context.trn('toast_play_next', n), queueLink: true);
            }
          } else if (v == 'queue') {
            openQueue(context);
          } else if (v == 'export') {
            await exportClipFlow(
              context,
              songId: clip.songId,
              startMs: clip.startMs,
              endMs: clip.endMs,
              title: clip.name,
              clipId: clip.id,
            );
          } else if (v == 'song') {
            await exportClipFlow(
              context,
              songId: clip.songId,
              startMs: clip.startMs,
              endMs: clip.endMs,
              title: '${clip.name} (cut)',
              clipId: clip.id,
              asSong: true,
            );
          } else if (v == 'ringtone') {
            final String? path = await app.prepareClip(clip);
            if (!context.mounted) return;
            if (path == null) {
              unawaited(bgFail(context.tr('clip_export_failed')));
            } else {
              await ringtoneFlow(context, path: path, title: clip.name);
            }
          } else if (v == 'rename') {
            await _rename(context);
          } else if (v == 'delete') {
            await _delete(context);
          }
        },
        itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'next',
            child: Text(c.tr('menu_play_next')),
          ),
          PopupMenuItem<String>(
            value: 'queue',
            child: Text(c.tr('queue_title')),
          ),
          if (kNativeEnabled)
            PopupMenuItem<String>(
              value: 'export',
              child: Text(c.tr('clip_export')),
            ),
          if (kNativeEnabled)
            PopupMenuItem<String>(
              value: 'song',
              child: Text(c.tr('clip_save_song')),
            ),
          if (kNativeEnabled)
            PopupMenuItem<String>(
              value: 'ringtone',
              child: Text(c.tr('menu_ringtone')),
            ),
          PopupMenuItem<String>(
            value: 'rename',
            child: Text(c.tr('rename')),
          ),
          PopupMenuItem<String>(
            value: 'delete',
            child: Text(c.tr('delete')),
          ),
        ],
      ),
    );
  }
}
