import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';

/// Task 17, Part B: the theme is our navy palette everywhere, and text on
/// it reads at 4.5:1 or better.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

void main() {
  const t = RealityTheme.scheme;
  final pairs = <String, (Color, Color)>{
    'text on background': (RealityTheme.text, RealityTheme.background),
    'text on surface': (t.onSurface, t.surface),
    'text on elevated': (RealityTheme.text, RealityTheme.elevated),
    'text on highest': (RealityTheme.text, t.surfaceContainerHighest),
    'muted on background': (RealityTheme.muted, RealityTheme.background),
    'muted on surface': (t.onSurfaceVariant, t.surface),
    'muted on elevated': (RealityTheme.muted, RealityTheme.elevated),
    'button text on teal': (t.onPrimary, t.primary),
    'teal on surface': (t.primary, t.surface),
    'teal on elevated': (t.primary, RealityTheme.elevated),
    'selected chip / tonal': (t.onSecondaryContainer, t.secondaryContainer),
    'lavender container': (t.onTertiaryContainer, t.tertiaryContainer),
    'snackbar': (RealityTheme.text, RealityTheme.raised),
    'error on surface': (t.error, t.surface),
  };
  for (final e in pairs.entries) {
    test('${e.key} is at least 4.5:1', () {
      expect(contrast(e.value.$1, e.value.$2), greaterThanOrEqualTo(4.5));
    });
  }

  test('no generated Material tones are left in the scheme', () {
    final theme = RealityTheme.dark;
    final c = theme.colorScheme;
    final palette = {
      RealityTheme.background,
      RealityTheme.surface,
      RealityTheme.elevated,
      RealityTheme.raised,
      RealityTheme.accentSoft,
      RealityTheme.lavenderSoft,
      RealityTheme.border,
    };
    for (final surface in [
      c.surface,
      c.surfaceContainerLowest,
      c.surfaceContainerLow,
      c.surfaceContainer,
      c.surfaceContainerHigh,
      c.surfaceContainerHighest,
      c.secondaryContainer,
      c.tertiaryContainer,
      c.primaryContainer,
    ]) {
      expect(palette, contains(surface));
    }
    expect(theme.dialogTheme.backgroundColor, RealityTheme.surface);
    expect(theme.chipTheme.selectedColor, RealityTheme.accentSoft);
    expect(theme.snackBarTheme.backgroundColor, RealityTheme.raised);
  });
}
