import 'package:material_ui/material_ui.dart';

/// Shared midnight palette for myReality.
abstract final class RealityTheme {
  static const background = Color(0xFF0B1426);
  static const surface = Color(0xFF14233D);
  static const elevated = Color(0xFF1B2D4A);
  static const text = Color(0xFFF5F7FB);
  static const muted = Color(0xFF99A9BF);
  static const accent = Color(0xFF91D9CE);
  static const border = Color(0xFF30415C);
  static const lavender = Color(0xFFB9B3EB);

  /// One step above [elevated] (the highest surface: menus, pressed).
  static const raised = Color(0xFF223658);

  /// Teal and lavender at 20% over [elevated]: selected chips, tonal
  /// buttons, the round +/- buttons. Navy, never Material's grey-green.
  static const accentSoft = Color(0xFF334F64);
  static const lavenderSoft = Color(0xFF3B486A);

  /// Every colour the app's widgets read, set from our palette, so nothing
  /// falls back to Material's generated (grey-green) tones.
  static const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: accent,
    onPrimary: background,
    primaryContainer: elevated,
    onPrimaryContainer: text,
    primaryFixed: accent,
    primaryFixedDim: accent,
    onPrimaryFixed: background,
    onPrimaryFixedVariant: background,
    secondary: lavender,
    onSecondary: background,
    secondaryContainer: accentSoft,
    onSecondaryContainer: text,
    secondaryFixed: lavender,
    secondaryFixedDim: lavender,
    onSecondaryFixed: background,
    onSecondaryFixedVariant: background,
    tertiary: lavender,
    onTertiary: background,
    tertiaryContainer: lavenderSoft,
    onTertiaryContainer: text,
    tertiaryFixed: lavender,
    tertiaryFixedDim: lavender,
    onTertiaryFixed: background,
    onTertiaryFixedVariant: background,
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF5C2430),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: surface,
    onSurface: text,
    onSurfaceVariant: muted,
    surfaceDim: background,
    surfaceBright: elevated,
    surfaceContainerLowest: background,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: elevated,
    surfaceContainerHighest: raised,
    outline: border,
    outlineVariant: border,
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: text,
    onInverseSurface: background,
    inversePrimary: Color(0xFF2E6B63),
    surfaceTint: Colors.transparent,
  );

  static ThemeData get dark {
    final rounded16 = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: border, width: .6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: elevated,
        selectedColor: accentSoft,
        disabledColor: surface,
        secondarySelectedColor: accentSoft,
        checkmarkColor: accent,
        iconTheme: const IconThemeData(color: accent, size: 18),
        labelStyle: const TextStyle(color: text),
        secondaryLabelStyle: const TextStyle(color: text),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected) ? accent : border,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? background : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : elevated,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : border,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: raised,
        contentTextStyle: const TextStyle(color: text),
        actionTextColor: accent,
        behavior: SnackBarBehavior.floating,
        shape: rounded16,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: elevated,
        surfaceTintColor: Colors.transparent,
        shape: rounded16,
        textStyle: const TextStyle(color: text),
      ),
      menuTheme: const MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(elevated),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? accentSoft : elevated,
          ),
          foregroundColor: const WidgetStatePropertyAll(text),
          side: const WidgetStatePropertyAll(BorderSide(color: border)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent),
      ),
      listTileTheme: const ListTileThemeData(iconColor: accent),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(background),
        side: const BorderSide(color: muted, width: 1.5),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 23,
          fontWeight: FontWeight.w700,
          letterSpacing: -.8,
          color: text,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        margin: const EdgeInsets.only(bottom: 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: border, width: .6),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: background,
        indicatorColor: elevated,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
      // FilledButton.tonal reads secondaryContainer (accentSoft) from the
      // scheme above.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: rounded16,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: elevated,
        linearMinHeight: 7,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        showDragHandle: true,
        modalBackgroundColor: surface,
      ),
    );
  }
}
