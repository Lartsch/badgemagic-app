import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Our own baked 5x7 pixel font, offered in the SAME font selector as the
/// real font families: stock default animations decode it from
/// `font5x7` (badge_fx) instead of rasterising via TextPainter, and it
/// doubles as the default typeface of the `[T]` animations whenever no
/// font is selected. Not deprecated — the user asked to KEEP it as a
/// selectable option (2026-12-17).
const String pixel5x7Font = 'Pixel 5x7';

class FontProvider extends ChangeNotifier {
  String? _selectedFont;
  final List<String> availableFonts = const [
    'Roboto',
    'Open Sans',
    'Lato',
    'Poppins',
    'Montserrat',
    'Orbitron',
    'Lexend',
    pixel5x7Font,
  ];

  String? get selectedFont => _selectedFont;

  void changeFont(String? newFont) {
    _selectedFont = newFont;
    notifyListeners();
  }

  TextStyle get selectedTextStyle {
    const baseStyle = TextStyle(fontSize: 12, color: Colors.black);
    if (_selectedFont == null) return baseStyle;

    switch (_selectedFont!) {
      case 'Roboto':
        return GoogleFonts.roboto(
            textStyle: baseStyle.copyWith(fontWeight: FontWeight.w700));
      case 'Open Sans':
        return GoogleFonts.openSans(
            textStyle: baseStyle.copyWith(fontWeight: FontWeight.w700));
      case 'Lato':
        return GoogleFonts.lato(
            textStyle: baseStyle.copyWith(fontWeight: FontWeight.w700));
      case 'Poppins':
        return GoogleFonts.poppins(
            textStyle: baseStyle.copyWith(fontWeight: FontWeight.w500));
      case 'Montserrat':
        return GoogleFonts.montserrat(
            textStyle: baseStyle.copyWith(fontWeight: FontWeight.w700));
      case 'Orbitron':
        return GoogleFonts.orbitron(
            textStyle:
                baseStyle.copyWith(fontSize: 10, fontWeight: FontWeight.w700));
      case 'Lexend':
        return GoogleFonts.lexend(
            textStyle: baseStyle.copyWith(fontWeight: FontWeight.w700));
      case pixel5x7Font:
        // No TextPainter face: stock animations decode our table directly
        // (see Converters), so a plain style just identifies the pick.
        return baseStyle;
      default:
        return baseStyle;
    }
  }
}
