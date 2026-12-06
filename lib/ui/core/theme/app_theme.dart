import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

class AppSizingTheme extends ThemeExtension<AppSizingTheme> {
  const AppSizingTheme({
    this.iconScale = 1,
    this.cardScale = 1,
    this.densityScale = 1,
  });

  final double iconScale;
  final double cardScale;
  final double densityScale;

  @override
  AppSizingTheme copyWith({
    double? iconScale,
    double? cardScale,
    double? densityScale,
  }) => AppSizingTheme(
    iconScale: iconScale ?? this.iconScale,
    cardScale: cardScale ?? this.cardScale,
    densityScale: densityScale ?? this.densityScale,
  );

  @override
  AppSizingTheme lerp(covariant AppSizingTheme? other, double t) {
    if (other == null) return this;
    return AppSizingTheme(
      iconScale: iconScale + (other.iconScale - iconScale) * t,
      cardScale: cardScale + (other.cardScale - cardScale) * t,
      densityScale: densityScale + (other.densityScale - densityScale) * t,
    );
  }
}

abstract final class AppFonts {
  static const display = 'Unbounded';
  static const body = 'Onest';
}

ThemeData buildAppTheme({
  ThemePalette? palette,
  double iconScale = 1,
  double cardScale = 1,
  double densityScale = 1,
  double visualDensity = 0,
}) {
  if (palette != null) AppColors.activate(palette);
  final scheme = ColorScheme.dark(
    primary: AppColors.text,
    onPrimary: AppColors.background,
    primaryContainer: AppColors.surfaceHigh,
    onPrimaryContainer: AppColors.text,
    secondary: AppColors.planned,
    onSecondary: AppColors.background,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
    onError: Colors.white,
    outline: AppColors.borderStrong,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    visualDensity: VisualDensity(
      horizontal: visualDensity,
      vertical: visualDensity,
    ),
    colorScheme: scheme,
    fontFamily: AppFonts.body,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: AppColors.surface,
    splashFactory: InkRipple.splashFactory,
    focusColor: AppColors.accentBright.withValues(alpha: 0.24),
  );

  final display = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.6,
    height: 1.02,
    color: AppColors.text,
  );
  final heading = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.7,
    height: 1.1,
    color: AppColors.text,
  );
  final title = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    height: 1.2,
    color: AppColors.text,
  );
  final body = TextStyle(
    fontFamily: AppFonts.body,
    fontWeight: FontWeight.w400,
    height: 1.55,
    color: AppColors.textSoft,
  );

  final textTheme = TextTheme(
    displayLarge: display.copyWith(fontSize: 64),
    displayMedium: display.copyWith(fontSize: 48),
    displaySmall: display.copyWith(fontSize: 36),
    headlineLarge: heading.copyWith(fontSize: 32),
    headlineMedium: heading.copyWith(fontSize: 26),
    headlineSmall: heading.copyWith(fontSize: 22),
    titleLarge: title.copyWith(fontSize: 20),
    titleMedium: title.copyWith(fontSize: 16),
    titleSmall: title.copyWith(fontSize: 14),
    bodyLarge: body.copyWith(fontSize: 16),
    bodyMedium: body.copyWith(fontSize: 14),
    bodySmall: body.copyWith(fontSize: 12.5, color: AppColors.textMuted),
    labelLarge: TextStyle(
      fontFamily: AppFonts.body,
      fontWeight: FontWeight.w600,
      fontSize: 13,
      letterSpacing: 0.1,
      color: AppColors.text,
    ),
    labelMedium: TextStyle(
      fontFamily: AppFonts.body,
      fontWeight: FontWeight.w600,
      fontSize: 11.5,
      letterSpacing: 0.2,
      color: AppColors.textSoft,
    ),
    labelSmall: TextStyle(
      fontFamily: AppFonts.body,
      fontWeight: FontWeight.w500,
      fontSize: 10.5,
      letterSpacing: 0.3,
      color: AppColors.textMuted,
    ),
  );

  return base.copyWith(
    extensions: [
      AppSizingTheme(
        iconScale: iconScale,
        cardScale: cardScale,
        densityScale: densityScale,
      ),
    ],
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: AppColors.text),
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.display,
        fontWeight: FontWeight.w600,
        fontSize: 16,
        color: AppColors.text,
      ),
    ),
    iconTheme: IconThemeData(color: AppColors.textSoft, size: 20),
    dividerTheme: DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: textTheme.headlineSmall,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      modalBarrierColor: Color(0xB3000000),
      elevation: 0,
      showDragHandle: false,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      shadowColor: Colors.black.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.borderStrong),
      ),
      textStyle: textTheme.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.text),
      behavior: SnackBarBehavior.floating,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.borderStrong),
      ),
      insetPadding: const EdgeInsets.all(20),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderStrong),
      ),
      textStyle: textTheme.labelMedium?.copyWith(color: AppColors.text),
      waitDuration: const Duration(milliseconds: 500),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.planned,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
      thumbColor: AppColors.planned,
      overlayColor: AppColors.planned.withValues(alpha: 0.16),
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: AppColors.planned,
      linearTrackColor: AppColors.surfaceSoft,
      circularTrackColor: AppColors.surfaceSoft,
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(8),
      thickness: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? 7
            : 5;
      }),
      thumbColor: WidgetStateProperty.resolveWith(
        (_) => AppColors.textMuted.withValues(alpha: 0.5),
      ),
      trackVisibility: const WidgetStatePropertyAll(false),
      crossAxisMargin: 3,
      mainAxisMargin: 12,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.surfaceHigh,
        foregroundColor: AppColors.text,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: textTheme.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textSoft,
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: BorderSide(color: AppColors.borderStrong),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: textTheme.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.textSoft,
        highlightColor: AppColors.surfaceSoft,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface.withValues(alpha: 0.86),
      hintStyle: textTheme.bodyMedium?.copyWith(color: AppColors.textFaint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.planned, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.danger),
      ),
      prefixIconColor: AppColors.textMuted,
      suffixIconColor: AppColors.textMuted,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.textMuted,
      textColor: AppColors.text,
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
