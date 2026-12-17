/// Single source of truth for the app's selectable font faces (F4).
///
/// BOTH consumers read this table - no copies, no drift by construction:
///
///  * the app's `FontProvider` maps [BadgeFontSpec] onto GoogleFonts'
///    runtime download (network fetch + cache, no bundled TTFs);
///  * the CLI mirrors the exact same fetch through its `--font` option
///    (css2 stylesheet -> TTF URL -> on-disk cache -> pure-Dart raster).
///
/// Never pre-ship the TTFs: their redistribution is allowed (OFL), but the
/// project deliberately fetches on demand exactly like google_fonts does,
/// so an offline device falls back the same way everywhere and no font
/// payload bloats the repository/APK.
library;

/// One selectable family.
class BadgeFontSpec {
  const BadgeFontSpec({
    required this.family,
    required this.weight,
    required this.fontSize,
    this.sourceSha256,
    this.sourceLength,
  });

  /// Display name in the font selector (`--font` value, app picker row).
  final String family;

  /// Weight in CSS numbers (400/500/700) - dart:ui's FontWeight has no
  /// place in pure badge_fx, so ints travel and UI layers map them.
  final int weight;

  /// TextPainter size the app rasterises the T's glyphs at.
  final double fontSize;

  /// SHA-256 of the EXACT bytes google_fonts serves the app for this
  /// family+weight (`https://fonts.gstatic.com/s/a/<sha256>.ttf`, pin
  /// harvested from google_fonts 6.3.3's generated manifest). The CLI
  /// downloads from the same content-addressed URL and VERIFIES the
  /// digest, so its font face is byte-identical to the app's by
  /// construction - no css2/UA probing, no subset drift. `null` marks a
  /// NON-downloadable selector entry (our baked [Pixel 5x7]).
  final String? sourceSha256;

  /// Expected byte length (google_fonts' parallel pin) - cheap first
  /// cache check before hashing.
  final int? sourceLength;
}

/// The app's font selector contents - canonical, order-documented.
/// `Pixel 5x7` must be last-visible as its own sentinel slug-less entry.
const String pixel5x7Family = 'Pixel 5x7';

const List<BadgeFontSpec> badgeFontSpecs = <BadgeFontSpec>[
  BadgeFontSpec(
      family: 'Roboto',
      weight: 700,
      fontSize: 12,
      sourceSha256:
          '05b2d0935046846efe2c8786ad1c5d909a11c3431787eea52f2fc70f2a8a6edf',
      sourceLength: 82928),
  BadgeFontSpec(
      family: 'Open Sans',
      weight: 700,
      fontSize: 12,
      sourceSha256:
          '70912d3aa6f6d974980b50d4a984b453706d6bc9708ba07f386f3b48db2aa828',
      sourceLength: 98548),
  BadgeFontSpec(
      family: 'Lato',
      weight: 700,
      fontSize: 12,
      sourceSha256:
          'af2c9fa2534c5e1605d24015fabe84c697e5381b0549e4ad3a1bedc21df911ae',
      sourceLength: 33996),
  BadgeFontSpec(
      family: 'Poppins',
      weight: 500,
      fontSize: 12,
      sourceSha256:
          'c0ba5609d6562c76ab7db73fa9c9b283d210598cb318a45d4085f540e4753d60',
      sourceLength: 152860),
  BadgeFontSpec(
      family: 'Montserrat',
      weight: 700,
      fontSize: 12,
      sourceSha256:
          'f7d4074869afb39d444728a57fe9d7dd18321cd8b7f94f014e8429c7a7b95c96',
      sourceLength: 109200),
  BadgeFontSpec(
      family: 'Orbitron',
      weight: 700,
      fontSize: 10,
      sourceSha256:
          '5c3fa971c5845c6ac9ea72144c267ceeb345f838bb0cc89e9ce62bde3189c033',
      sourceLength: 17684),
  BadgeFontSpec(
      family: 'Lexend',
      weight: 700,
      fontSize: 12,
      sourceSha256:
          'fcb392c9317e0b9da44817c3cda1f6d85a802746be689a2189ca14e7c9e4e236',
      sourceLength: 70928),
  BadgeFontSpec(
      family: pixel5x7Family, weight: 400, fontSize: 12),
];

/// Case-insensitive selector lookup (app picker passes exact strings, the
/// CLI accepts any user spelling).
BadgeFontSpec? badgeFontSpecByName(String name) {
  for (final BadgeFontSpec spec in badgeFontSpecs) {
    if (spec.family.toLowerCase() == name.trim().toLowerCase()) return spec;
  }
  return null;
}

/// Content-addressed URL google_fonts itself uses (its
/// GoogleFontsFile.url): byte-identical payload guaranteed - the sha256
/// in the spec both locates AND verifies it.
String googleFontFileUrl(BadgeFontSpec spec) {
  final String? sha = spec.sourceSha256;
  if (sha == null) {
    throw ArgumentError('${spec.family} is not a downloadable family');
  }
  return 'https://fonts.gstatic.com/s/a/$sha.ttf';
}

/// The charset the app prepares for a font selection (mirrors the app's
/// `EmojiTextResolver._syncFontGlyphs` - this helper exists SO the CLI can
/// reuse the same set without copying it out of the resolver):
///
///  * `' '` + `'?'` always (space measures, `?` is the fallback glyph of
///    splitflap/fx pipelines and of unknown chars),
///  * FX_SCRAMBLE: the splitflap scramble alphabet,
///  * every rune of the typed text that is NOT an emoji (icons7x7 wins
///    first app-side) and NOT a clipart PUA key.
const String fxScramblePool = r'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&*@';

Set<String> neededFontGlyphs(String text, bool Function(String ch) skip) {
  final Set<String> needed = <String>{' ', '?'};
  for (final int rune in fxScramblePool.runes) {
    needed.add(String.fromCharCode(rune));
  }
  for (final int rune in text.runes) {
    final String ch = String.fromCharCode(rune);
    if (skip(ch)) continue;
    needed.add(ch);
  }
  return needed;
}