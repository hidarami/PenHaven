import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// APP COLORS
// Cadmus uses two colours: pure black and pure white. Light mode is mostly
// white with black type; dark mode is mostly black with white type. Which
// colour dominates is the only difference between the two.
//
// The greys in the app (muted text, hairlines, glass) are those two colours
// at reduced strength, so hierarchy never needs a third hue.
//
// Single source of truth for every colour value in Cadmus.
// ─────────────────────────────────────────────────────────────────────────────

class AppColors {
  AppColors._();

  // ── The two colours ────────────────────────────────────────────────────────
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);

  /// True while the app is in dark mode. Set by AppState whenever the
  /// writer switches, so [ink], [paper] and [accent] always match the screen.
  static bool dark = false;

  /// The dominant colour for text and controls right now.
  static Color get ink => dark ? white : black;

  /// The dominant colour for surfaces right now.
  static Color get paper => dark ? black : white;

  /// The one accent is the ink itself: things you can act on are simply
  /// drawn in full strength.
  static Color get accent => ink;

  // ── Glass (controls floating over content) ─────────────────────────────────
  static const Color glassWhite = Color(0x26FFFFFF); // White 15%
  static const Color glassBorder = Color(0x80FFFFFF); // White 50%

  // ── Text ───────────────────────────────────────────────────────────────────
  static const Color textLight = black;
  static const Color textDark = white;
  static const Color mutedLight = Color(0xFF595959); // black at 65%: 7:1 on white
  static const Color mutedDark = Color(0xFFA6A6A6); // white at 65%: 8:1 on black

  // ── Page background ────────────────────────────────────────────────────────
  static const Color normalLight = white;
  static const Color normalDark = black;

  // ── Markdown / Editor ──────────────────────────────────────────────────────
  static Color get blockquoteBorder => ink.withValues(alpha: 0.5);
  static Color get blockquoteBg => ink.withValues(alpha: 0.06);
  static const Color codeBgLight = Color(0xFFF2F2F2);
  static const Color codeBgDark = Color(0xFF141414);
  static Color get linkColor => ink;

  // ── Divider / Border ───────────────────────────────────────────────────────
  static const Color dividerLight = Color(0x1F000000); // black 12%
  static const Color dividerDark = Color(0x29FFFFFF); // white 16%

  // ── Destructive actions ────────────────────────────────────────────────────
  // No separate warning colour: destructive actions are named plainly
  // ("Delete") and confirmed, in the ink colour.
  static Color get danger => ink;

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Derives a readable high-contrast text color from a background.
  static Color readableText(Color bg) {
    return bg.computeLuminance() > 0.4 ? textLight : textDark;
  }

  /// Derives a muted/secondary text color from a background.
  static Color readableMuted(Color bg) {
    return bg.computeLuminance() > 0.4 ? mutedLight : mutedDark;
  }
}
