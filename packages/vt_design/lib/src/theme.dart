import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Builds the Material theme from the design tokens.
ThemeData buildVtTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? VtColors.dark : VtColors.light;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.brand,
    onPrimary: c.onBrand,
    primaryContainer: c.brandContainer,
    onPrimaryContainer: c.onBrandContainer,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.error,
    onError: c.onError,
    errorContainer: c.errorContainer,
    onErrorContainer: c.error,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    outline: c.lineStrong,
    outlineVariant: c.line,
    scrim: c.scrim,
  );

  TextStyle ink(TextStyle s) => s.copyWith(color: c.ink);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.canvas,
    canvasColor: c.canvas,
    fontFamily: VtText.bodyFamily,
    package: VtText.fontPackage,
    extensions: [c],
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    textTheme: TextTheme(
      displaySmall: ink(VtText.display),
      headlineMedium: ink(VtText.titleL),
      headlineSmall: ink(VtText.titleM),
      titleLarge: ink(VtText.titleM),
      titleMedium: ink(VtText.titleS),
      bodyLarge: ink(VtText.bodyL),
      bodyMedium: ink(VtText.body),
      labelLarge: ink(VtText.label),
      bodySmall: ink(VtText.caption).copyWith(color: c.muted),
      labelMedium: ink(VtText.caption),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.canvas,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: ink(VtText.titleS),
      systemOverlayStyle: brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    iconTheme: IconThemeData(color: c.ink, size: 24),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.brand,
      selectionColor: c.brandContainer,
      selectionHandleColor: c.brand,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.brand,
      linearTrackColor: c.sunken,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: c.scrim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(VtRadius.l)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VtRadius.l),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: ink(VtText.body),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VtRadius.m),
        side: BorderSide(color: c.line),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
