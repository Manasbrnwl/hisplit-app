import 'package:flutter/material.dart';

/// Semantic colour tokens. Widgets read these, never raw hex values, so a
/// theme change is a remap here and nothing else.
@immutable
class HisplitColors extends ThemeExtension<HisplitColors> {
  const HisplitColors({
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.borderSubtle,
    required this.ink,
    required this.onInk,
    required this.brand,
    required this.brandSoft,
    required this.onBrand,
    required this.good,
    required this.goodSoft,
    required this.bad,
    required this.badSoft,
    required this.warn,
    required this.warnSoft,
    required this.track,
    required this.neutralFill,
    required this.navBg,
    required this.navPill,
    required this.navText,
    required this.navTextActive,
    required this.glass,
    required this.glassEdge,
  });

  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color text;
  final Color textSecondary; // labels, sub-lines (≥4.5:1 on surface)
  final Color textTertiary; // second line of two-tone headlines (large text only)
  final Color borderSubtle;

  /// Primary buttons are ink, so the brand blue stays special.
  final Color ink;
  final Color onInk;

  final Color brand; // electric blue: highlights, stacked cards, links
  final Color brandSoft;
  final Color onBrand;

  final Color good; // money in, settled, under budget
  final Color goodSoft;
  final Color bad; // you owe, over budget
  final Color badSoft;

  /// The state between fine and over: a limit nearly reached, a goal about to
  /// slip. It exists so "four days of slack" does not have to render as alarm
  /// red — which is what teaches people to stop reading the colour.
  final Color warn;
  final Color warnSoft;

  /// The background of a progress bar. Visible, but clearly unfilled: at
  /// 1.1:1 it was invisible and the bar looked broken, while at full neutral
  /// strength a bar with nothing spent read as a bar that was full.
  final Color track;

  /// A neutral that is a value in its own right, not an absence — the "free"
  /// share of the commitment bar, which is real money and has to read as a
  /// filled segment. 3.2:1 on its card in both themes.
  final Color neutralFill;

  final Color navBg;
  final Color navPill;
  final Color navText;
  final Color navTextActive;

  /// The fill of a surface that floats over moving content: the nav bar and
  /// the bottom sheets. Translucent on purpose — a blur behind an opaque
  /// fill is work nobody sees — but only as far as the text on it allows.
  /// Every figure on these surfaces still has to clear 4.5:1 against the
  /// brightest thing that can pass behind, which is a white button.
  final Color glass;

  /// The one-pixel lift that separates glass from what is behind it. Without
  /// it a translucent panel has no edge and reads as a rendering fault.
  final Color glassEdge;

  static const light = HisplitColors(
    bg: Color(0xFFF2F2F4),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF5F5F7),
    text: Color(0xFF0B0B0F),
    textSecondary: Color(0xFF6B6B76),
    textTertiary: Color(0xFF9A9AA3),
    borderSubtle: Color(0xFFECECEF),
    ink: Color(0xFF0B0B0F),
    onInk: Color(0xFFFFFFFF),
    brand: Color(0xFF2130E8),
    brandSoft: Color(0xFFE3E8FF),
    onBrand: Color(0xFFFFFFFF),
    good: Color(0xFF1A8A50),
    goodSoft: Color(0xFFDDF5E7),
    bad: Color(0xFFD93A40),
    badSoft: Color(0xFFFDE8E8),
    warn: Color(0xFF9A5B00), // 5.4:1 on surface, 4.8:1 on warnSoft
    warnSoft: Color(0xFFFFF0D6),
    track: Color(0xFFC9C9D2), // a bar you can see, that still reads as unfilled
    neutralFill: Color(0xFF8E8E99), // 3.2:1 on white
    navBg: Color(0xC70E0E12), // 78%: enough of the blur shows to read as glass
    navPill: Color(0xFF2A2A31),
    navText: Color(0xFFC2C2CC), // 5.8:1 over the nav at its lightest
    navTextActive: Color(0xFFFFFFFF),
    glass: Color(0xD6FFFFFF),
    glassEdge: Color(0x1A000000),
  );

  static const dark = HisplitColors(
    bg: Color(0xFF0B0B0F),
    surface: Color(0xFF17171C),
    surfaceMuted: Color(0xFF1F1F26),
    text: Color(0xFFF2F2F5),
    textSecondary: Color(0xFFA3A3AD),
    textTertiary: Color(0xFF75757F),
    borderSubtle: Color(0xFF2A2A31),
    ink: Color(0xFFF2F2F5),
    onInk: Color(0xFF0B0B0F),
    brand: Color(0xFF6B78FF),
    brandSoft: Color(0xFF1E2250),
    onBrand: Color(0xFFFFFFFF),
    good: Color(0xFF4CD48A),
    goodSoft: Color(0xFF12301F),
    bad: Color(0xFFFF7A7F),
    badSoft: Color(0xFF3A1719),
    warn: Color(0xFFF0B354), // 9.6:1 on surface, 7.4:1 on warnSoft
    warnSoft: Color(0xFF3A2A12),
    track: Color(0xFF30303A), // a bar you can see, that still reads as unfilled
    neutralFill: Color(0xFF676773), // 3.2:1 on surface
    navBg: Color(0xC71F1F26), // 78%: enough of the blur shows to read as glass
    navPill: Color(0xFF34343D),
    navText: Color(0xFFC8C8D2), // 5.1:1 over the nav at its lightest
    navTextActive: Color(0xFFFFFFFF),
    glass: Color(0xD617171C),
    glassEdge: Color(0x24FFFFFF),
  );

  @override
  HisplitColors copyWith() => this;

  @override
  HisplitColors lerp(ThemeExtension<HisplitColors>? other, double t) {
    if (other is! HisplitColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return HisplitColors(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surfaceMuted: l(surfaceMuted, other.surfaceMuted),
      text: l(text, other.text),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      borderSubtle: l(borderSubtle, other.borderSubtle),
      ink: l(ink, other.ink),
      onInk: l(onInk, other.onInk),
      brand: l(brand, other.brand),
      brandSoft: l(brandSoft, other.brandSoft),
      onBrand: l(onBrand, other.onBrand),
      good: l(good, other.good),
      goodSoft: l(goodSoft, other.goodSoft),
      bad: l(bad, other.bad),
      badSoft: l(badSoft, other.badSoft),
      warn: l(warn, other.warn),
      warnSoft: l(warnSoft, other.warnSoft),
      track: l(track, other.track),
      neutralFill: l(neutralFill, other.neutralFill),
      navBg: l(navBg, other.navBg),
      navPill: l(navPill, other.navPill),
      navText: l(navText, other.navText),
      navTextActive: l(navTextActive, other.navTextActive),
      glass: l(glass, other.glass),
      glassEdge: l(glassEdge, other.glassEdge),
    );
  }
}

/// Spacing and radius scale from the approved prototype.
abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;

  /// Cards sit 12 from the screen edge; text inside them sits at 20.
  static const cardInset = 12.0;
  static const screenPad = 20.0;
}

abstract final class Radii {
  static const card = 28.0;
  static const tile = 24.0;
  static const row = 18.0;
  static const button = 14.0;
  static const sheet = 30.0;
}

/// Motion: strong ease-out for things entering, drawer curve for sliding.
abstract final class Motion {
  static const easeOut = Cubic(0.23, 1, 0.32, 1);
  static const drawer = Cubic(0.32, 0.72, 0, 1);
  static const press = Duration(milliseconds: 140);
  static const slide = Duration(milliseconds: 420);
  static const enter = Duration(milliseconds: 520);
}

extension HisplitThemeX on BuildContext {
  HisplitColors get colors => Theme.of(this).extension<HisplitColors>()!;
  bool get reduceMotion => MediaQuery.of(this).disableAnimations;
}
