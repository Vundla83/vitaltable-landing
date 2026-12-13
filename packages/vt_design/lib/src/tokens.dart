import 'package:flutter/material.dart';

/// Colour tokens for the "Kitchen garden" design. Feature code reads colours
/// only through `context.vt`; no literal colours outside this file.
@immutable
class VtColors extends ThemeExtension<VtColors> {
  const VtColors({
    required this.canvas,
    required this.surface,
    required this.sunken,
    required this.ink,
    required this.muted,
    required this.line,
    required this.lineStrong,
    required this.brand,
    required this.onBrand,
    required this.brandPressed,
    required this.brandContainer,
    required this.onBrandContainer,
    required this.accent,
    required this.onAccent,
    required this.caution,
    required this.cautionContainer,
    required this.error,
    required this.errorContainer,
    required this.onError,
    required this.band,
    required this.onBand,
    required this.onBandMuted,
    required this.bandChip,
    required this.leaf,
    required this.slotBreakfastBg,
    required this.slotBreakfastFg,
    required this.slotLunchBg,
    required this.slotLunchFg,
    required this.slotDinnerBg,
    required this.slotDinnerFg,
    required this.scrim,
    required this.shadow,
  });

  final Color canvas;
  final Color surface;
  final Color sunken;
  final Color ink;
  final Color muted;
  final Color line;
  final Color lineStrong;
  final Color brand;
  final Color onBrand;
  final Color brandPressed;
  final Color brandContainer;
  final Color onBrandContainer;
  final Color accent;
  final Color onAccent;
  final Color caution;
  final Color cautionContainer;
  final Color error;
  final Color errorContainer;
  final Color onError;

  /// The plan header band and text on it.
  final Color band;
  final Color onBand;
  final Color onBandMuted;
  final Color bandChip;

  final Color leaf;
  final Color slotBreakfastBg;
  final Color slotBreakfastFg;
  final Color slotLunchBg;
  final Color slotLunchFg;
  final Color slotDinnerBg;
  final Color slotDinnerFg;
  final Color scrim;

  /// Base colour for elevation shadows; transparent in dark mode, where
  /// surfaces step in tone instead of casting shadows.
  final Color shadow;

  static const light = VtColors(
    canvas: Color(0xFFF6F8F3),
    surface: Color(0xFFFFFFFF),
    sunken: Color(0xFFECF0E7),
    ink: Color(0xFF14201A),
    muted: Color(0xFF4F5D54),
    line: Color(0xFFD5DCCF),
    lineStrong: Color(0xFF7F8C82),
    brand: Color(0xFF1E641D),
    onBrand: Color(0xFFFFFFFF),
    brandPressed: Color(0xFF164D16),
    brandContainer: Color(0xFFDDEBD8),
    onBrandContainer: Color(0xFF123F12),
    accent: Color(0xFFF2B92E),
    onAccent: Color(0xFF14201A),
    caution: Color(0xFF7A4B00),
    cautionContainer: Color(0xFFFFF1D6),
    error: Color(0xFFB3261E),
    errorContainer: Color(0xFFFBE9E7),
    onError: Color(0xFFFFFFFF),
    band: Color(0xFF1E641D),
    onBand: Color(0xFFFFFFFF),
    onBandMuted: Color(0xFFD3E6CF),
    bandChip: Color(0x24FFFFFF),
    leaf: Color(0xFF4E9A3B),
    slotBreakfastBg: Color(0xFFFFF1C9),
    slotBreakfastFg: Color(0xFF5C4200),
    slotLunchBg: Color(0xFFDDEBD8),
    slotLunchFg: Color(0xFF123F12),
    slotDinnerBg: Color(0xFFE5E0F1),
    slotDinnerFg: Color(0xFF3F2A5A),
    scrim: Color(0x7A14201A),
    shadow: Color(0xFF14201A),
  );

  static const dark = VtColors(
    canvas: Color(0xFF0F1611),
    surface: Color(0xFF172019),
    sunken: Color(0xFF1F2A22),
    ink: Color(0xFFEDF2EA),
    muted: Color(0xFFA9B5AB),
    line: Color(0xFF2C3A30),
    lineStrong: Color(0xFF6F7D72),
    brand: Color(0xFF7FCB73),
    onBrand: Color(0xFF0B2A0B),
    brandPressed: Color(0xFF9AD890),
    brandContainer: Color(0xFF1F4A1E),
    onBrandContainer: Color(0xFFCFEBC8),
    accent: Color(0xFFF5C54A),
    onAccent: Color(0xFF14201A),
    caution: Color(0xFFFFD99A),
    cautionContainer: Color(0xFF3A2A0A),
    error: Color(0xFFFFB4AB),
    errorContainer: Color(0xFF442726),
    onError: Color(0xFF3B0D09),
    band: Color(0xFF1F4A1E),
    onBand: Color(0xFFEDF2EA),
    onBandMuted: Color(0xFFB9D6B3),
    bandChip: Color(0x1AFFFFFF),
    leaf: Color(0xFF9AD890),
    slotBreakfastBg: Color(0xFF3D3210),
    slotBreakfastFg: Color(0xFFF7DC8E),
    slotLunchBg: Color(0xFF1F4A1E),
    slotLunchFg: Color(0xFFCFEBC8),
    slotDinnerBg: Color(0xFF2E2640),
    slotDinnerFg: Color(0xFFD5C8F0),
    scrim: Color(0x99000000),
    shadow: Color(0x00000000),
  );

  /// Card elevation: a hairline of shadow in light mode, none in dark.
  List<BoxShadow> get e1 => shadow.a == 0
      ? const []
      : [
          BoxShadow(
            color: shadow.withValues(alpha: 0.06),
            offset: const Offset(0, 1),
            blurRadius: 2,
          ),
        ];

  /// Sticky bars and sheets.
  List<BoxShadow> get e2 => shadow.a == 0
      ? const []
      : [
          BoxShadow(
            color: shadow.withValues(alpha: 0.08),
            offset: const Offset(0, -4),
            blurRadius: 16,
          ),
        ];

  @override
  VtColors copyWith() => this;

  @override
  VtColors lerp(ThemeExtension<VtColors>? other, double t) {
    if (other is! VtColors) return this;
    return t < 0.5 ? this : other;
  }
}

extension VtColorsContext on BuildContext {
  VtColors get vt => Theme.of(this).extension<VtColors>()!;
}

/// Type scale. Sizes are the spec's; nothing goes below 14.
abstract final class VtText {
  static const displayFamily = 'Bricolage Grotesque';
  static const bodyFamily = 'Figtree';

  /// The package that ships both font files. Fonts bundled by a package
  /// are registered as `packages/<package>/<family>`; passing this as
  /// `TextStyle.package` adds that prefix to the family and its fallbacks.
  static const fontPackage = 'vt_design';

  static TextStyle _display(double size, double height) => TextStyle(
        fontFamily: displayFamily,
        fontFamilyFallback: const [bodyFamily],
        package: fontPackage,
        fontSize: size,
        height: height / size,
        fontWeight: FontWeight.w600,
        // The font file defaults to its largest optical size (96), which is
        // drawn tight for posters; match the optical size to the text size
        // as a browser does.
        fontVariations: [
          const FontVariation('wght', 600),
          FontVariation('opsz', size.clamp(12, 96).toDouble()),
          const FontVariation('wdth', 100),
        ],
        letterSpacing: -0.015 * size,
      );

  static TextStyle _body(double size, double height, int weight) => TextStyle(
        fontFamily: bodyFamily,
        package: fontPackage,
        fontSize: size,
        height: height / size,
        fontWeight: FontWeight.values[(weight ~/ 100) - 1],
        fontVariations: [FontVariation('wght', weight.toDouble())],
      );

  static final display = _display(34, 40);
  static final titleL = _display(26, 32);
  static final titleM = _display(21, 28);
  static final titleS = _body(18, 24, 600);
  static final bodyL = _body(17, 26, 400);
  static final body = _body(16, 24, 400);
  static final label = _body(16, 20, 600);
  static final caption = _body(14, 20, 500);

  /// The large household-size figure in the stepper.
  static final numeral = _display(64, 72);

  static List<TextStyle> get all =>
      [display, titleL, titleM, titleS, bodyL, body, label, caption];
}

abstract final class VtSpace {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x10 = 40;
  static const double x14 = 56;

  /// Horizontal screen gutter.
  static const double gutter = 20;

  /// The widest a column of content gets.
  static const double maxContent = 640;

  /// The gutter that centres content of at most [maxContent] in [width].
  static double gutterFor(double width) {
    final side = (width - maxContent) / 2;
    return side > gutter ? side : gutter;
  }
}

/// Whether text is large enough (over 130%) that rows should stack.
bool vtLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(100) > 130;

abstract final class VtRadius {
  static const double s = 8;
  static const double m = 12;
  static const double l = 20;
  static const double full = 999;
}

abstract final class VtMotion {
  static const press = Duration(milliseconds: 120);
  static const state = Duration(milliseconds: 200);
  static const screen = Duration(milliseconds: 320);
  static const reduced = Duration(milliseconds: 100);
  static const Curve curve = Curves.easeOutCubic;

  /// [normal], or the short crossfade duration when the user has asked the
  /// system to reduce motion.
  static Duration of(BuildContext context, Duration normal) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false ? reduced : normal;
}

/// Smallest allowed tap target edge.
const double kVtMinTap = 48;
