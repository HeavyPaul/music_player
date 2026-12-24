// 錄音頁：按一下開始錄，再按一下停止並存進音樂庫（Music/Soundlight 資料夾）。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'controller.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';

void openRecorder(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext c) => const RecorderPage()),
  );
}

class RecorderPage extends StatefulWidget {
  const RecorderPage({super.key});

  @override
  State<RecorderPage> createState() => _RecorderPageState();
}

class _RecorderPageState extends State<RecorderPage> {
  bool _recording = false;
  bool _busy = false;
  int _seconds = 0;
  Timer? _timer;

  String _stamp() {
    final DateTime n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)} ${two(n.hour)}.${two(n.minute)}.${two(n.second)}';
  }

  String _fmt(int s) {
    final String m = (s ~/ 60).toString().padLeft(2, '0');
    final String r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      PermissionStatus st = await Permission.microphone.status;
      if (!st.isGranted) {
        st = await Permission.microphone.request();
      }
      if (!st.isGranted) {
        if (mounted) showToast(context, context.tr('rec_denied'));
        return;
      }
      try {
        await app.player.pause(); // 錄音時先暫停音樂，不然會錄進去
      } catch (_) {
        // 暫停失敗就算了。
      }
      final String r = await nativeTools.recStart(
        trNow('rec_name', <String, String>{'date': _stamp()}),
      );
      if (!mounted) return;
      if (r == 'ok') {
        setState(() {
          _recording = true;
          _seconds = 0;
        });
        _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
          if (mounted) setState(() => _seconds += 1);
        });
      } else {
        showToast(
          context,
          context.tr(r == 'unsupported' ? 'rec_unsupported' : 'rec_error'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (_busy) return;
    setState(() => _busy = true);
    _timer?.cancel();
    final String r = await nativeTools.recStop();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _busy = false;
    });
    if (r == 'ok') {
      showToast(context, context.tr('rec_saved'));
      unawaited(
        Future<void>.delayed(
          const Duration(seconds: 1),
          () => app.loadLibrary(silent: true),
        ),
      );
    } else {
      showToast(context, context.tr(r == 'short' ? 'rec_short' : 'rec_error'));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_recording) {
      // 離開這一頁時還在錄：停下來並存好，不要白白錄了。
      unawaited(
        nativeTools.recStop().then(
              (String r) => r == 'ok'
                  ? Future<void>.delayed(
                      const Duration(seconds: 1),
                      () => app.loadLibrary(silent: true),
                    )
                  : null,
            ),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.base,
      body: AuroraBackground(
        child: SafeArea(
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
                    Text(
                      context.tr('rec_title'),
                      style: const TextStyle(
                        color: AppColors.textHi,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _fmt(_seconds),
                        style: TextStyle(
                          color: _recording ? AppColors.rose : AppColors.textHi,
                          fontSize: 56,
                          fontWeight: FontWeight.w200,
                        ),
                      ),
                      const SizedBox(height: 36),
                      GestureDetector(
                        onTap: _recording ? _stop : _start,
                        child: Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _recording ? AppColors.rose : AppColors.violet,
                          ),
                          child: Icon(
                            _recording ? Icons.stop_rounded : Icons.mic_rounded,
                            color: Colors.white,
                            size: 52,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        context.tr(_recording ? 'rec_stop' : 'rec_start'),
                        style: const TextStyle(
                          color: AppColors.textHi,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 36),
                        child: Text(
                          context.tr('rec_hint'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textLow,
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
