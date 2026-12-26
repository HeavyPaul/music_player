// 這個檔案管「外觀」：顏色、背景、共用的小工具。
// 想換配色，只要改下面 AppColors 裡的顏色。

import 'package:flutter/material.dart';

/// 暫定的 App 名稱。上架前請先在 Google Play 搜尋、查商標，確認沒有撞名再改。
/// 改名要同時改兩個地方：這一行，以及 tools/patch_android.py 最上面的 APP_NAME。
const String kAppName = 'SoundLife';

/// 完整名稱（桌面圖示下面、工作切換畫面顯示的名字）。
const String kAppFullName = 'Music Player - SoundLife';
const String kAppVersion = '2.9.14';

class AppColors {
  AppColors._();

  static const Color base = Color(0xFF0A0B14);
  static const Color surface = Color(0xFF171A2E);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color violetSoft = Color(0xFFB794F6);
  static const Color pink = Color(0xFFF472B6);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color amber = Color(0xFFFBBF24);
  static const Color orange = Color(0xFFFB923C);
  static const Color blue = Color(0xFF60A5FA);
  static const Color rose = Color(0xFFFB7185);

  static const Color textHi = Color(0xFFFFFFFF);
  static const Color textMid = Color(0xB3FFFFFF);
  static const Color textLow = Color(0x80FFFFFF);
  static const Color line = Color(0x1FFFFFFF);
  static const Color glass = Color(0x14FFFFFF);

  static const LinearGradient accent = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[violet, pink],
  );
}

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.dark(
      primary: AppColors.violet,
      secondary: AppColors.pink,
      surface: AppColors.surface,
    ),
    scaffoldBackgroundColor: AppColors.base,
    canvasColor: AppColors.surface,
    // 紫色按鈕上的字一律白色（以前是黑色，看不清楚）。
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(foregroundColor: Colors.white),
    ),
    // 開關打開時，圓點是白色（以前是黑色）。
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>(
        (Set<WidgetState> st) => st.contains(WidgetState.selected) ? Colors.white : null,
      ),
    ),
  );
}

/// 用數字（例如歌曲 id）產生一個固定的顏色，沒有封面時拿來當底色。
Color hueColor(int seed, {double saturation = 0.55, double lightness = 0.38}) {
  final double hue = ((seed.abs() * 47) % 360).toDouble();
  return HSLColor.fromAHSL(1.0, hue, saturation, lightness).toColor();
}

String fmtDuration(Duration d) {
  final int total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final int h = total ~/ 3600;
  final int m = (total % 3600) ~/ 60;
  final int s = total % 60;
  final String ss = s.toString().padLeft(2, '0');
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:$ss';
  }
  return '$m:$ss';
}

/// 深色底＋三團柔和的光暈（極光效果）。每個頁面都包一層。
class AuroraBackground extends StatelessWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  Widget _blob(Color color, double size) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[color, color.withAlpha(0)],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ColoredBox(color: AppColors.base),
        Positioned(
          top: -150,
          left: -130,
          child: _blob(const Color(0x667C4DFF), 470),
        ),
        Positioned(
          top: 220,
          right: -230,
          child: _blob(const Color(0x3322D3EE), 440),
        ),
        Positioned(
          bottom: -170,
          left: -70,
          child: _blob(const Color(0x40F472B6), 470),
        ),
        child,
      ],
    );
  }
}
