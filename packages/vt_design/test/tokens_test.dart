import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_design/vt_design.dart';

void main() {
  test('brand colour is the spec green in light and dark', () {
    expect(VtColors.light.brand, const Color(0xFF1E641D));
    expect(VtColors.dark.brand, const Color(0xFF7FCB73));
  });

  test('body text is 16', () {
    expect(VtText.body.fontSize, 16);
  });

  test('no text style is smaller than 14', () {
    for (final style in [...VtText.all, VtText.numeral]) {
      expect(style.fontSize, greaterThanOrEqualTo(14));
    }
  });

  test('text styles and the theme address the fonts bundled by this package',
      () {
    // Fonts shipped by a package are registered under this prefix; a bare
    // family name would silently fall back to the platform font.
    for (final style in [...VtText.all, VtText.numeral]) {
      expect(style.fontFamily, startsWith('packages/vt_design/'));
    }
    expect(VtText.display.fontFamily, 'packages/vt_design/Bricolage Grotesque');
    expect(VtText.display.fontFamilyFallback, ['packages/vt_design/Figtree']);
    expect(VtText.body.fontFamily, 'packages/vt_design/Figtree');
    expect(
      VtText.label.copyWith(color: const Color(0xFF000000)).fontFamily,
      'packages/vt_design/Figtree',
    );
    final theme = buildVtTheme(Brightness.light);
    expect(theme.textTheme.bodyMedium!.fontFamily, 'packages/vt_design/Figtree');
    expect(theme.textTheme.labelSmall!.fontFamily, 'packages/vt_design/Figtree');
  });
}
