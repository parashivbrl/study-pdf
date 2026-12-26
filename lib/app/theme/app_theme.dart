import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_metrics.dart';
import 'theme_tokens.dart';

class AppTheme {
  static ThemeData fromTokens(ThemeTokens tokens) {
    final scheme = ColorScheme(
      brightness: tokens.brightness,
      primary: tokens.accent,
      onPrimary: tokens.brightness == Brightness.dark
          ? const Color(0xFF121411)
          : Colors.white,
      secondary: tokens.accent,
      onSecondary: tokens.ink,
      error: const Color(0xFFB42318),
      onError: Colors.white,
      surface: tokens.surface,
      onSurface: tokens.ink,
    );

    final textTheme = TextTheme(
      displaySmall: TextStyle(
        color: tokens.ink,
        fontSize: 32,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.8,
      ),
      headlineSmall: TextStyle(
        color: tokens.ink,
        fontSize: 22,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
      ),
      titleMedium: TextStyle(
        color: tokens.ink,
        fontSize: 17,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleSmall: TextStyle(
        color: tokens.ink,
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(
        color: tokens.ink,
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: TextStyle(
        color: tokens.ink,
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: TextStyle(
        color: tokens.muted,
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: TextStyle(
        color: tokens.ink,
        fontSize: 15,
        height: 1.2,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: TextStyle(
        color: tokens.muted,
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
    );

    final radiusMd = BorderRadius.circular(AppMetrics.radiusMd);
    final radiusLg = BorderRadius.circular(AppMetrics.radiusLg);

    return ThemeData(
      useMaterial3: true,
      brightness: tokens.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.canvas,
      canvasColor: tokens.canvas,
      dividerColor: tokens.hairline,
      splashFactory: InkRipple.splashFactory,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: AppMetrics.toolbar,
        titleSpacing: AppMetrics.pageInset,
        systemOverlayStyle: tokens.brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.headlineSmall,
      ),
      iconTheme: IconThemeData(color: tokens.ink, size: AppMetrics.icon),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppMetrics.control),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: tokens.ink,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppMetrics.control),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(AppMetrics.control, AppMetrics.control),
          foregroundColor: tokens.accent,
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: tokens.muted),
        border: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: tokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: tokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: tokens.accent, width: 1.4),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: radiusLg),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: tokens.muted.withValues(alpha: 0.45),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppMetrics.radiusXl),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: tokens.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: tokens.canvas),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radiusMd),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return tokens.brightness == Brightness.dark
                ? const Color(0xFF121411)
                : Colors.white;
          }
          return tokens.surface;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tokens.accent;
          return tokens.hairline;
        }),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: tokens.muted,
        textColor: tokens.ink,
        minVerticalPadding: 12,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppMetrics.pageInset,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.hairline,
        thickness: AppMetrics.hairline,
        space: AppMetrics.hairline,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.accent,
        linearTrackColor: tokens.hairline,
      ),
    );
  }
}
