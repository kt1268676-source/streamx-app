import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import 'streamx_colors.dart';
import 'streamx_typography.dart';

/// Material 3 dark theme for StreamX built on the Stitch design tokens.
ThemeData buildStreamXTheme() {
  const colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: StreamXColors.primary,
    onPrimary: StreamXColors.onPrimary,
    primaryContainer: StreamXColors.primary,
    onPrimaryContainer: Color(0xFF00424F),
    secondary: StreamXColors.violet,
    onSecondary: StreamXColors.onViolet,
    secondaryContainer: StreamXColors.violetContainer,
    onSecondaryContainer: Color(0xFFC4ABFF),
    tertiary: StreamXColors.tertiary,
    onTertiary: Color(0xFF00354A),
    tertiaryContainer: Color(0xFF23B2EC),
    onTertiaryContainer: Color(0xFF00415A),
    error: StreamXColors.error,
    onError: Color(0xFF690005),
    errorContainer: StreamXColors.errorContainer,
    onErrorContainer: StreamXColors.onErrorContainer,
    surface: StreamXColors.canvas,
    onSurface: StreamXColors.onSurface,
    surfaceContainerLowest: StreamXColors.surfaceContainerLowest,
    surfaceContainerLow: StreamXColors.surfaceContainerLow,
    surfaceContainer: StreamXColors.surfaceContainer,
    surfaceContainerHigh: StreamXColors.surfaceContainerHigh,
    surfaceContainerHighest: StreamXColors.surfaceContainerHighest,
    onSurfaceVariant: StreamXColors.onSurfaceVariant,
    outline: Color(0xFF869397),
    outlineVariant: StreamXColors.border,
    inverseSurface: StreamXColors.onSurface,
    onInverseSurface: Color(0xFF303037),
    inversePrimary: Color(0xFF00687A),
    surfaceTint: StreamXColors.primaryBright,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: StreamXColors.canvas,
    fontFamily: StreamXTypography.bodyFamily,
    textTheme: StreamXTypography.textTheme,

    // App bars are transparent over the obsidian canvas.
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: StreamXTypography.headlineSmall,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
    ),

    dividerTheme: const DividerThemeData(
      color: StreamXColors.glassBorder,
      thickness: 1,
      space: 1,
    ),

    // Filter pills: glass when idle, violet when selected.
    chipTheme: const ChipThemeData(
      backgroundColor: StreamXColors.glassSurfaceHigh,
      selectedColor: StreamXColors.violet,
      labelStyle: StreamXTypography.labelMedium,
      side: BorderSide(color: StreamXColors.glassBorder),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.pill)),
      ),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: StreamXColors.primary,
        foregroundColor: StreamXColors.onPrimary,
        disabledBackgroundColor: StreamXColors.surfaceContainerHigh,
        disabledForegroundColor: StreamXColors.textMuted,
        textStyle: StreamXTypography.labelLarge,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.pill)),
        ),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: StreamXColors.glassSurfaceHigh,
        foregroundColor: StreamXColors.onSurface,
        disabledForegroundColor: StreamXColors.textMuted,
        side: const BorderSide(color: StreamXColors.glassBorder),
        textStyle: StreamXTypography.labelLarge,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.pill)),
        ),
      ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: StreamXColors.primaryBright,
        textStyle: StreamXTypography.labelLarge,
        padding: const EdgeInsets.symmetric(
          horizontal: StreamXSpacing.sm,
          vertical: StreamXSpacing.xs,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.pill)),
        ),
      ),
    ),

    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: StreamXColors.onSurface,
        focusColor: StreamXColors.activeBorder,
        hoverColor: StreamXColors.activeBorder,
      ),
    ),

    // Full-pill search / input fields per the Stitch spec.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: StreamXColors.surface,
      hintStyle: const TextStyle(color: StreamXColors.textMuted),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 16,
      ),
      border: _pillBorder(StreamXColors.border),
      enabledBorder: _pillBorder(StreamXColors.border),
      focusedBorder: _pillBorder(StreamXColors.primary),
      errorBorder: _pillBorder(StreamXColors.error),
      focusedErrorBorder: _pillBorder(StreamXColors.error),
    ),

    snackBarTheme: SnackBarThemeData(
      backgroundColor: StreamXColors.surfaceContainerHigh,
      contentTextStyle: StreamXTypography.bodyMedium.copyWith(
        color: StreamXColors.onSurface,
      ),
      actionTextColor: StreamXColors.primaryBright,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.md)),
      ),
    ),

    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: StreamXColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: StreamXColors.surface,
      modalBarrierColor: Color(0x99000000),
      showDragHandle: true,
      dragHandleColor: StreamXColors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(StreamXRadius.sheet),
        ),
      ),
    ),

    dialogTheme: const DialogThemeData(
      backgroundColor: StreamXColors.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: StreamXTypography.headlineSmall,
      contentTextStyle: StreamXTypography.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.card)),
      ),
    ),

    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: StreamXColors.primary,
      linearTrackColor: StreamXColors.surfaceContainerHigh,
      circularTrackColor: StreamXColors.surfaceContainerHigh,
    ),

    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return StreamXColors.surfaceContainerHigh;
        }
        return StreamXColors.onSurface;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return StreamXColors.primary;
        }
        return StreamXColors.surfaceContainerHigh;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(
        StreamXColors.border,
      ),
    ),

    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: StreamXColors.surface,
      indicatorColor: StreamXColors.activeBorder,
      surfaceTintColor: Colors.transparent,
    ),

    // QA 2026-11-17: PredictiveBackPageTransitionsBuilder corrupts
    // StatefulShellRoute tab content on this device — posters paint as
    // flat grey boxes, scroll content escapes its viewport clip and
    // logcat fills with "TransformLayer is constructed with an invalid
    // matrix". The stable zoom transition renders the same pages
    // correctly (root cause: MIUI predictive-back + nested shells).
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
      },
    ),
  );
}

OutlineInputBorder _pillBorder(Color color) {
  return const OutlineInputBorder(
    gapPadding: 0,
    borderSide: BorderSide(width: 1),
    borderRadius: BorderRadius.all(Radius.circular(StreamXRadius.pill)),
  ).copyWith(borderSide: BorderSide(color: color));
}
