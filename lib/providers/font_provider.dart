import 'package:badge_fx/font_specs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Our own baked 5x7 pixel font, offered in the SAME font selector as the
/// real font families: stock default animations decode it from
/// `font5x7` (badge_fx) instead of rasterising via TextPainter, and it
/// doubles as the default typeface of the `[T]` animations whenever no
/// font is selected. Not deprecated - the user asked to KEEP it as a
/// selectable option (2026-12-17).
const String pixel5x7Font = pixel5x7Family;

class FontProvider extends ChangeNotifier {
  String? _selectedFont;

  /// Canonical family list - shared with the CLI (`--font`) through
  /// badge_fx/font_specs.dart so the two surfaces cannot drift (F4).
  /// [badgeFontSpecs] is the SOURCE; this getter stays for the picker.
  List<String> get availableFonts =>
      badgeFontSpecs.map((BadgeFontSpec s) => s.family).toList();

  String? get selectedFont => _selectedFont;

  void changeFont(String? newFont) {
    _selectedFont = newFont;
    notifyListeners();
  }

  TextStyle get selectedTextStyle {
    const baseStyle = TextStyle(fontSize: 12, color: Colors.black);
    if (_selectedFont == null) return baseStyle;

    final BadgeFontSpec? spec = badgeFontSpecByName(_selectedFont!);
    if (spec == null || spec.sourceSha256 == null) {
      // `Pixel 5x7`/unknown pick: no TextPainter face - stock animations
      // decode our table directly (see Converters); a plain style just
      // identifies the pick.
      return baseStyle;
    }

    // Downloads on demand + caches via google_fonts, reading the SAME
    // spec table the CLI fetches its TTFs from (weight/size/family are
    // data, not per-call literals anymore).
    final FontWeight weight = FontWeight.values.firstWhere(
      (FontWeight w) => w.value == spec.weight,
      orElse: () => FontWeight.normal,
    );
    return GoogleFonts.getFont(spec.family,
        textStyle: baseStyle.copyWith(
            fontSize: spec.fontSize, fontWeight: weight));
  }
}