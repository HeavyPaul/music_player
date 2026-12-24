// 這個檔案管「剪影片」：在影片播放頁選出一段（幾分幾秒到幾分幾秒），存成一支新的影片（存在 Movies/Soundlight Clips）。
// 影片不會重新壓縮，所以很快、畫質不會變；代價是開頭會落在最近的「關鍵影格」，可能比你選的早幾秒。

import 'dart:async';

import 'package:flutter/material.dart';

import 'entitlements.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';
import 'util.dart';
import 'video_library.dart';
import 'widgets.dart';

/// 打開「剪影片」面板。[positionMs] 是目前播放到的位置（當作預設的開始），[totalMs] 是影片全長。
Future<void> showVideoCutSheet(
  BuildContext context,
  VideoItem item,
  int positionMs,
  int totalMs,
) {
  return showAppSheet<void>(
    context,
    (BuildContext sheetContext) => _VideoCutSheet(
      parent: context,
      item: item,
      positionMs: positionMs,
      totalMs: totalMs,
    ),
  );
}

class _VideoCutSheet extends StatefulWidget {
  const _VideoCutSheet({
    required this.parent,
    required this.item,
    required this.positionMs,
    required this.totalMs,
  });

  final BuildContext parent;
  final VideoItem item;
  final int positionMs;
  final int totalMs;

  @override
  State<_VideoCutSheet> createState() => _VideoCutSheetState();
}

class _VideoCutSheetState extends State<_VideoCutSheet> {
  int _start = 0;
  int _end = 0;
  int _total = 0;
  String? _timeErr;

  @override
  void initState() {
    super.initState();
    _total = widget.totalMs;
    if (_total >= 2000) {
      _start = widget.positionMs.clamp(0, _total - 1000).toInt();
      _end = (_start + 30000).clamp(_start + 1000, _total).toInt();
    }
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

  Widget _timeRow(String label, int value, void Function(int) apply) {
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
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (!requireVip(context, Feature.clipExport)) return;
    final String suggested =
        '${widget.item.title} ${fmtMs(_start)}-${fmtMs(_end)}';
    final String? name = await askText(
      context,
      title: context.tr('vcut_name_title'),
      initial: suggested,
      hint: context.tr('name_hint'),
      okLabel: context.tr('save'),
      maxLength: 80,
    );
    if (name == null || !mounted) return;
    final String finalName = name.trim().isEmpty ? suggested : name.trim();
    final BuildContext parent = widget.parent;
    final int videoId = widget.item.id;
    final int startMs = _start;
    final int endMs = _end;
    Navigator.of(context).pop();
    if (!parent.mounted) return;
    final String working = parent.tr('vcut_working');
    unawaited(
      showDialog<void>(
        context: parent,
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
                    working,
                    style: const TextStyle(color: AppColors.textHi),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final bool ok = await nativeTools.cutVideo(
      videoId: videoId,
      startMs: startMs,
      endMs: endMs,
      title: finalName,
    );
    if (ok) {
      // 新的影片進了手機的影片庫：重新讀一次，清單就會多一支。
      await videos.load(silent: true);
    }
    if (parent.mounted) {
      Navigator.of(parent, rootNavigator: true).pop();
      showToast(parent, parent.tr(ok ? 'vcut_saved' : 'vcut_failed'));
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
            SheetTitle(context.tr('vcut_title')),
            if (_total < 2000)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
                child: Text(
                  context.tr('seg_unavailable'),
                  style: const TextStyle(
                    color: AppColors.textMid,
                    fontSize: 14.5,
                    height: 1.45,
                  ),
                ),
              )
            else
              _controls(context),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            context.tr('vcut_hint'),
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
                  _timeErr = null;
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
              const Text(
                '0:00',
                style: TextStyle(color: AppColors.textLow, fontSize: 12),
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
            padding: const EdgeInsets.only(top: 6, bottom: 12),
            child: Text(
              context.tr(
                'seg_length',
                <String, String>{'t': fmtMsTenth(_end - _start)},
              ),
              style: const TextStyle(color: AppColors.textMid, fontSize: 13.5),
            ),
          ),
          GradientButton(
            label: context.tr('vcut_save'),
            icon: Icons.content_cut_rounded,
            onTap: _save,
          ),
        ],
      ),
    );
  }
}
