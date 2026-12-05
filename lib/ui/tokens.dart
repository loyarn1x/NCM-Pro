import 'package:material_ui/material_ui.dart';

import 'motion/app_page_route.dart';

/// ─── MD3 全量规范主题（唯一主题来源）─────────────────────────
/// 所有颜色一律取自 ColorScheme 角色，禁止页面自定义颜色。
/// 间距/圆角仍走 4pt 栅格 Token。

/// 4pt 栅格间距。
abstract final class Spacing {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s48 = 48;
}

/// 固定布局尺寸。
abstract final class AppLayout {
  /// 迷你播放条高度。
  static const double miniPlayerHeight = 64;

  /// 迷你播放条与导航/屏幕底部的间距。
  static const double miniPlayerGap = 4;
}

/// 圆角阶梯（MD3 shape scale）。
abstract final class AppRadius {
  static const double sm = 8; // xs
  static const double md = 12; // s
  static const double lg = 16; // m
  static const double xl = 28; // l
  static const double sheet = 28; // bottom sheet 规范值
}

/// 种子色：网易红。整套 MD3 色板（primary/secondary/tertiary/
/// neutral 的 0-100 tonal palette）由 Material 3 HCT 算法生成。
const Color _seed = Color(0xFFE5342E);

/// 全局 MD3 主题：色板、文字阶梯、组件级主题全部在此规范。
/// 深浅两套均由同一种子色生成，组件规范完全一致。
ThemeData buildDarkTheme() => _build(Brightness.dark);

ThemeData buildLightTheme() => _build(Brightness.light);

ThemeData _build(Brightness brightness) {
  // 深色基准：从种子色生成完整 ColorScheme（含 surfaceContainer 系列）。
  ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
  );

  // MD3 surface 系列微调：更中性、层次由 surfaceContainer 体现。
  scheme = scheme.copyWith(
    surface: scheme.surfaceContainerLowest,
    onSurface: scheme.onSurface,
    outlineVariant: scheme.outlineVariant,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: VisualDensity.standard,
    fontFamilyFallback: const [
      'Microsoft YaHei UI',
      'PingFang SC',
      'sans-serif',
    ],
  );

  final text = base.textTheme.copyWith(
    // MD3 文字阶梯：headline/title/body/label 全部显式规范化。
    displaySmall: base.textTheme.displaySmall?.copyWith(
      fontSize: 36,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
    ),
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w400,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w600,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14),
    bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
    ),
  );

  return base.copyWith(
    textTheme: text,
    // 全平台统一页面转场：同一条曲线、同一时长。
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: AppPageTransitionsBuilder(),
        TargetPlatform.iOS: AppPageTransitionsBuilder(),
        TargetPlatform.windows: AppPageTransitionsBuilder(),
        TargetPlatform.macOS: AppPageTransitionsBuilder(),
        TargetPlatform.linux: AppPageTransitionsBuilder(),
        TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
      },
    ),
    // ─── 组件级 MD3 规范绘制 ───
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 2,
      surfaceTintColor: scheme.surfaceTint,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      margin: EdgeInsets.zero,
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      iconColor: scheme.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Spacing.s16,
        vertical: Spacing.s4,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.onSecondaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
      height: 72,
      elevation: 0,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.secondaryContainer,
      selectedIconTheme: IconThemeData(color: scheme.onSecondaryContainer),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      groupAlignment: -1.0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        minimumSize: const Size(0, 40),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.secondaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
}
