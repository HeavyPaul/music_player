// 播放頁封面下緣的跳動音柱。只是裝飾（不是真的頻譜），歌曲播放時才會動，暫停就停住。

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'settings.dart';
import 'theme.dart';

class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, required this.width});

  final double width;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars>
    with SingleTickerProviderStateMixin {
  static const int _count = 24;

  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void initState() {
    super.initState();
    app.player.playingStream.listen(_onPlaying);
    if (app.player.playing) _ctl.repeat();
  }

  void _onPlaying(bool playing) {
    if (!mounted) return;
    if (playing) {
      if (!_ctl.isAnimating) _ctl.repeat();
    } else {
      _ctl.stop();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? child) {
        if (!settings.bars) return const SizedBox.shrink();
        return IgnorePointer(
          child: SizedBox(
            width: widget.width,
            height: 46,
            child: AnimatedBuilder(
              animation: _ctl,
              builder: (BuildContext context, Widget? child) {
                final double t = _ctl.value * 2 * math.pi;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List<Widget>.generate(_count, (int i) {
                    final double a = math.sin(t * (1 + i % 3) + i * 0.9);
                    final double b = math.sin(t * 2 + i * 0.37);
                    final double h = 0.18 + 0.82 * ((a + b + 2) / 4);
                    return Container(
                      width: widget.width / (_count * 2.2),
                      height: 8 + 38 * h,
                      decoration: BoxDecoration(
                        gradient: AppColors.accent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
