/// Pixel text infrastructure (module constants, font tables, shortcode
/// expansion, glyph rendering, fitting and per-effect budgets).
///
/// Pure Dart (no Flutter imports): the `fx_*` text generators and their tests
/// share this file as the single source of truth for "what pixels does this
/// string draw on the 44x11 panel".
///
/// Reference:
/// ```python
/// FONT_5X7 = {...}        # 95 glyphs, 0x20..0x7E, 5 bytes each (column-major)
///                           + our V2 lowercase a-z (121 entries total)
/// ICONS_7X7 = {...}       # 20 emoji, 7 bytes each
/// SHORTCODES = {...}      # ':code:' -> emoji
/// def render_pixel_text(text): ...   # -> bool array shaped (7, W)
/// def fit_text(msg, max_width): ...  # -> (bitmap, cropped_text)
/// def clamp_text_for_effect(name, text): ...
/// ```
library;

// Physical panel geometry, module constants defined here
// (W_PHYS = 44). Text bitmaps themselves are always 7 rows tall
// (H = 11 only matters for the per-effect grids, not the glyphs).
const int _wPhys = 44;
const int _textRows = 7;

/// A rendered 7-row bitmap together with its column count.
///
/// `rows` is always exactly 7 rows of `width` bools: `rows[r][c]` is the LED
/// at row `r` (0 = top), column `c` (0 = left).
///
/// Glyphs taller than the 7-row banner band escape it entirely: their strip
/// columns stay EMPTY (false) in `rows` — so every effect's scroll and width
/// math is unchanged — and each rides along at full height in [tall] for the
/// effect to composite. Never resampled, never squashed.
class PixelText {
  final List<List<bool>> rows;

  /// Full-height companion glyphs too tall for the band, in strip order.
  final List<TallGlyph> tall;

  final int width;

  const PixelText(this.rows, this.width, [this.tall = const <TallGlyph>[]]);
}

/// One full-height companion glyph: a pixel matrix too tall for the 7-row
/// banner band, carried alongside it at natural size.
class TallGlyph {
  /// Strip column (index into [PixelText.rows]' columns) where this glyph's
  /// first column sits. Strip columns `[startCol, startCol + width)` are all
  /// `false` inside [PixelText.rows] — this glyph replaces them.
  final int startCol;

  /// `height` rows of `width` bools (up to the panel's 11 rows), at natural
  /// size — never resampled.
  final List<List<bool>> matrix;

  const TallGlyph(this.startCol, this.matrix);

  int get width => matrix.isEmpty ? 0 : matrix[0].length;
  int get height => matrix.length;

  /// Column offset inside this glyph for strip column [stripCol], or null
  /// when [stripCol] is not covered by it.
  int? offsetOf(int stripCol) {
    if (matrix.isEmpty) return null;
    return (stripCol >= startCol && stripCol < startCol + width)
        ? stripCol - startCol
        : null;
  }
}

/// Row mapper nesting a companion glyph centered inside the band
/// `[bandTop, bandTop + bandHeight)` — floor-rounded so an even-height
/// glyph stays within at most half a row of the band's center.
int Function(TallGlyph, int) centeredOnBand(int bandTop, int bandHeight) =>
    (TallGlyph glyph, int row) =>
        bandTop + ((bandHeight - glyph.height) >> 1) + row;

/// Appends one runtime glyph's signed columns to [cols]: matrices >7 rows
/// leave their band columns empty and ride in [tall] at natural size;
/// shorter ones fill the band top-aligned. Shared by the clipart and
/// selected-font registries.
void _addRuntimeGlyph(List<List<bool>> cols, List<TallGlyph> tall,
    List<List<bool>> glyph) {
  final int glyphRows = glyph.length;
  if (glyphRows > _textRows) {
    // Too tall for the band: full-height companion. Its strip columns
    // stay empty in `rows` so scroll/width math is untouched; each
    // effect composites it via blitTallColumn at natural size.
    final int startCol = cols.length;
    for (int c = 0; c < glyph[0].length; c++) {
      cols.add(List<bool>.filled(_textRows, false));
    }
    tall.add(TallGlyph(startCol, glyph));
  } else {
    for (int c = 0; c < glyph[0].length; c++) {
      cols.add(<bool>[
        for (int r = 0; r < _textRows; r++)
          (r < glyphRows && glyph[r][c]),
      ]);
    }
  }
}

/// Compose the companion glyph covering strip column [stripCol] into
/// [grid] column [gridCol]. [rowOf] maps a glyph row to a grid row;
/// out-of-range rows are clipped by [grid] (the panel edge).
///
/// Returns true when a glyph covers this strip column. Callers blit the
/// 7-row band FIRST and this SECOND — the glyph's rows overlap the band's,
/// so assignment order matters.
bool blitTallColumn(PixelText banner, int stripCol, int gridCol,
    List<List<bool>> grid, int Function(TallGlyph, int) rowOf) {
  bool hit = false;
  for (final TallGlyph glyph in banner.tall) {
    final int? offset = glyph.offsetOf(stripCol);
    if (offset == null) continue;
    hit = true;
    final int gridRows = grid.length;
    for (int r = 0; r < glyph.matrix.length; r++) {
      final int dst = rowOf(glyph, r);
      if (dst >= 0 && dst < gridRows && glyph.matrix[r][offset]) {
        grid[dst][gridCol] = true;
      }
    }
  }
  return hit;
}

/// Ink extent of a rendered banner in NEST coordinates: a source row r
/// lands at `[origin] + rel`, where [origin] is the band's top (exactly
/// what [centeredOnBand] uses). Combines the 7-row band and every
/// companion glyph so effects can size envelopes, waves and cursors to
/// what is actually LIT.
///
/// Font canvases carry empty headroom (cap/x-height/descender layout),
/// so this is the difference between "the logo touches the ceiling" and a
/// 2-row gap. Empty banners fall back to the full band. Returns
/// `(top, bottom)`.
(int, int) inkExtent(PixelText bmp) {
  final int bandH = bmp.rows.length;
  int top = 0;
  int bot = 0;
  bool seen = false; // NOT a sentinel inside `top`/`bot`: rel CAN be -1
  void hit(int rel) {
    if (!seen || rel < top) top = rel;
    if (!seen || rel > bot) bot = rel;
    seen = true;
  }

  for (int r = 0; r < bandH; r++) {
    if (bmp.rows[r].contains(true)) hit(r);
  }
  for (final TallGlyph glyph in bmp.tall) {
    final int base = (bandH - glyph.height) >> 1;
    for (int r = 0; r < glyph.height; r++) {
      if (glyph.matrix[r].contains(true)) hit(base + r);
    }
  }
  if (!seen) return (0, bandH - 1);
  return (top, bot);
}

/// CRISP 5x7 pixel bitmap font, 95 glyphs for 0x20..0x7E.
///
/// Each glyph is 5 bytes; a byte is one COLUMN and bit 0 (LSB) is the TOP
/// row, then decoded LSB-first up to bit 6 (row 6).
const Map<String, List<int>> font5x7 = <String, List<int>>{
  ' ': <int>[0x00, 0x00, 0x00, 0x00, 0x00],
  '!': <int>[0x00, 0x00, 0x5F, 0x00, 0x00],
  '"': <int>[0x00, 0x07, 0x00, 0x07, 0x00],
  '#': <int>[0x14, 0x7F, 0x14, 0x7F, 0x14],
  r'$': <int>[0x24, 0x2A, 0x7F, 0x2A, 0x12],
  '%': <int>[0x23, 0x13, 0x08, 0x64, 0x62],
  '&': <int>[0x36, 0x49, 0x55, 0x22, 0x50],
  "'": <int>[0x00, 0x05, 0x03, 0x00, 0x00],
  '(': <int>[0x00, 0x1C, 0x22, 0x41, 0x00],
  ')': <int>[0x00, 0x41, 0x22, 0x1C, 0x00],
  '*': <int>[0x14, 0x08, 0x3E, 0x08, 0x14],
  '+': <int>[0x08, 0x08, 0x3E, 0x08, 0x08],
  ',': <int>[0x00, 0x50, 0x30, 0x00, 0x00],
  '-': <int>[0x08, 0x08, 0x08, 0x08, 0x08],
  '.': <int>[0x00, 0x60, 0x60, 0x00, 0x00],
  '/': <int>[0x20, 0x10, 0x08, 0x04, 0x02],
  '0': <int>[0x3E, 0x51, 0x49, 0x45, 0x3E],
  '1': <int>[0x00, 0x42, 0x7F, 0x40, 0x00],
  '2': <int>[0x42, 0x61, 0x51, 0x49, 0x46],
  '3': <int>[0x21, 0x41, 0x45, 0x4B, 0x31],
  '4': <int>[0x18, 0x14, 0x12, 0x7F, 0x10],
  '5': <int>[0x27, 0x45, 0x45, 0x45, 0x39],
  '6': <int>[0x3C, 0x4A, 0x49, 0x49, 0x30],
  '7': <int>[0x01, 0x71, 0x09, 0x05, 0x03],
  '8': <int>[0x36, 0x49, 0x49, 0x49, 0x36],
  '9': <int>[0x06, 0x49, 0x49, 0x29, 0x1E],
  ':': <int>[0x00, 0x36, 0x36, 0x00, 0x00],
  ';': <int>[0x00, 0x56, 0x36, 0x00, 0x00],
  '<': <int>[0x08, 0x14, 0x22, 0x41, 0x00],
  '=': <int>[0x14, 0x14, 0x14, 0x14, 0x14],
  '>': <int>[0x00, 0x41, 0x22, 0x14, 0x08],
  '?': <int>[0x02, 0x01, 0x51, 0x09, 0x06],
  '@': <int>[0x32, 0x49, 0x79, 0x41, 0x3E],
  'A': <int>[0x7E, 0x11, 0x11, 0x11, 0x7E],
  'B': <int>[0x7F, 0x49, 0x49, 0x49, 0x36],
  'C': <int>[0x3E, 0x41, 0x41, 0x41, 0x22],
  'D': <int>[0x7F, 0x41, 0x41, 0x22, 0x1C],
  'E': <int>[0x7F, 0x49, 0x49, 0x49, 0x41],
  'F': <int>[0x7F, 0x09, 0x09, 0x09, 0x01],
  'G': <int>[0x3E, 0x41, 0x49, 0x49, 0x7A],
  'H': <int>[0x7F, 0x08, 0x08, 0x08, 0x7F],
  'I': <int>[0x00, 0x41, 0x7F, 0x41, 0x00],
  'J': <int>[0x20, 0x40, 0x41, 0x3F, 0x01],
  'K': <int>[0x7F, 0x08, 0x14, 0x22, 0x41],
  'L': <int>[0x7F, 0x40, 0x40, 0x40, 0x40],
  'M': <int>[0x7F, 0x02, 0x0C, 0x02, 0x7F],
  'N': <int>[0x7F, 0x04, 0x08, 0x10, 0x7F],
  'O': <int>[0x3E, 0x41, 0x41, 0x41, 0x3E],
  'P': <int>[0x7F, 0x09, 0x09, 0x09, 0x06],
  'Q': <int>[0x3E, 0x41, 0x51, 0x21, 0x5E],
  'R': <int>[0x7F, 0x09, 0x19, 0x29, 0x46],
  'S': <int>[0x46, 0x49, 0x49, 0x49, 0x31],
  'T': <int>[0x01, 0x01, 0x7F, 0x01, 0x01],
  'U': <int>[0x3F, 0x40, 0x40, 0x40, 0x3F],
  'V': <int>[0x1F, 0x20, 0x40, 0x20, 0x1F],
  'W': <int>[0x3F, 0x40, 0x38, 0x40, 0x3F],
  'X': <int>[0x63, 0x14, 0x08, 0x14, 0x63],
  'Y': <int>[0x07, 0x08, 0x70, 0x08, 0x07],
  'Z': <int>[0x61, 0x51, 0x49, 0x45, 0x43],
  '[': <int>[0x00, 0x7F, 0x41, 0x41, 0x00],
  r'\': <int>[0x02, 0x04, 0x08, 0x10, 0x20],
  ']': <int>[0x00, 0x41, 0x41, 0x7F, 0x00],
  '^': <int>[0x04, 0x02, 0x01, 0x02, 0x04],
  '_': <int>[0x40, 0x40, 0x40, 0x40, 0x40],
  '{': <int>[0x08, 0x7F, 0x41, 0x00, 0x00],
  '|': <int>[0x00, 0x00, 0x7F, 0x00, 0x00],
  '}': <int>[0x00, 0x41, 0x7F, 0x08, 0x00],
  '~': <int>[0x08, 0x04, 0x08, 0x10, 0x08],
  // V2 ROUND 4 - FINAL (3 rounds of hand-drawn glyphs failed user review:
  // "weird spacing" -> "y not visible" -> "p floats" -> "it got worse").
  // ADOPTED the lowercase from the SAME CLASSIC 5x7 family our caps come
  // from (O/H/K/L byte-identical to ours; A/S/M differ only by variant) -
  // Adafruit glcdfont's classic 'Standard ASCII 5x7 font' (BSD-style,
  // credited) - the field-proven glyphs of millions of LED/LCD displays.
  // This set already encodes every lesson: standoff stems (p/q never read
  // as o), j = right dot + left foot (never i), g = bowl + hook down to
  // the baseline, y = diagonal + planted legs, serifed i/l/t, bottoms
  // inked through baseline row 6. Mono 5x7 contract intact: 26 x 5 cols
  // -> textPx('a'..'z') == textPx('A'..'Z') == 155, goldens frozen.
  'a': <int>[0x20, 0x54, 0x54, 0x78, 0x40],
  'b': <int>[0x7F, 0x28, 0x44, 0x44, 0x38],
  'c': <int>[0x38, 0x44, 0x44, 0x44, 0x28],
  'd': <int>[0x38, 0x44, 0x44, 0x28, 0x7F],
  'e': <int>[0x38, 0x54, 0x54, 0x54, 0x18],
  'f': <int>[0x00, 0x08, 0x7E, 0x09, 0x02],
  'g': <int>[0x18, 0xA4, 0xA4, 0x9C, 0x78],
  'h': <int>[0x7F, 0x08, 0x04, 0x04, 0x78],
  'i': <int>[0x00, 0x44, 0x7D, 0x40, 0x00],
  'j': <int>[0x20, 0x40, 0x40, 0x3D, 0x00],
  'k': <int>[0x7F, 0x10, 0x28, 0x44, 0x00],
  'l': <int>[0x00, 0x41, 0x7F, 0x40, 0x00],
  'm': <int>[0x7C, 0x04, 0x78, 0x04, 0x78],
  'n': <int>[0x7C, 0x08, 0x04, 0x04, 0x78],
  'o': <int>[0x38, 0x44, 0x44, 0x44, 0x38],
  'p': <int>[0xFC, 0x18, 0x24, 0x24, 0x18],
  'q': <int>[0x18, 0x24, 0x24, 0x18, 0xFC],
  'r': <int>[0x7C, 0x08, 0x04, 0x04, 0x08],
  's': <int>[0x48, 0x54, 0x54, 0x54, 0x24],
  't': <int>[0x04, 0x04, 0x3F, 0x44, 0x24],
  'u': <int>[0x3C, 0x40, 0x40, 0x20, 0x7C],
  'v': <int>[0x1C, 0x20, 0x40, 0x20, 0x1C],
  'w': <int>[0x3C, 0x40, 0x30, 0x40, 0x3C],
  'x': <int>[0x44, 0x28, 0x10, 0x28, 0x44],
  'y': <int>[0x4C, 0x50, 0x20, 0x10, 0x0C],
  'z': <int>[0x44, 0x64, 0x54, 0x4C, 0x44],
};

/// 7x7 pixel emojis/icons, keyed by their full String (astral-plane emoji
/// occupy two UTF-16 code units — String-keyed maps handle that correctly).
///
/// Each entry is 7 bytes (rows); the renderer decodes bit 6 down to bit 0 as
/// columns left-to-right.
///
/// Role since emoji unification: renders raw emoji CHARS (effect default
/// texts like `38C3 \u{1F680} ...`, or text the user pasted directly).
/// `:shortcode:` expansion was retired (E2, 2026-12-17) in favour of the
/// app-style `<<id>>`; the PICKER's emojis are ordinary `pixel_*.svg`
/// clipart vectors (single id family).
const Map<String, List<int>> icons7x7 = <String, List<int>>{
  '\u{1F680}': <int>[0x08, 0x1C, 0x3E, 0x3E, 0x7F, 0x1C, 0x22], // :rocket:
  '\u{2764}': <int>[0x36, 0x7F, 0x7F, 0x7F, 0x3E, 0x1C, 0x08], // :heart:
  '\u{1F480}': <int>[0x3E, 0x7F, 0x55, 0x7F, 0x3E, 0x2A, 0x2A], // :skull:
  '\u{1F47E}': <int>[0x22, 0x14, 0x7F, 0x5D, 0x7F, 0x7F, 0x55], // :invader:
  '\u{1F525}': <int>[0x08, 0x18, 0x3C, 0x7E, 0x7E, 0x7E, 0x3C], // :fire:
  '\u{26A1}': <int>[0x0C, 0x18, 0x30, 0x7E, 0x0C, 0x18, 0x30], // :zap:
  '\u{1F642}': <int>[0x3E, 0x41, 0x55, 0x41, 0x55, 0x49, 0x3E], // :smile:
  '\u{1F60E}': <int>[0x3E, 0x41, 0x77, 0x77, 0x41, 0x55, 0x3E], // :cool:
  '\u{1F427}': <int>[0x1C, 0x3E, 0x2A, 0x3E, 0x7F, 0x7F, 0x36], // :linux:/:tux:
  '\u{1F37A}': <int>[0x3C, 0x26, 0x3E, 0x26, 0x26, 0x26, 0x3C], // :beer:
  '\u{2615}': <int>[0x14, 0x28, 0x7E, 0x7F, 0x7E, 0x7E, 0x3C], // :coffee:
  '\u{1F3B5}': <int>[0x06, 0x05, 0x04, 0x04, 0x3C, 0x7C, 0x38], // :music:
  '\u{2B50}': <int>[0x08, 0x08, 0x7F, 0x3E, 0x1C, 0x36, 0x22], // :star:
  '\u{1F916}': <int>[0x1C, 0x08, 0x7F, 0x55, 0x7F, 0x49, 0x7F], // :robot:
  '\u{2622}': <int>[0x22, 0x77, 0x36, 0x08, 0x1C, 0x1C, 0x00], // :nuke:
  '\u{1F431}': <int>[0x42, 0x66, 0x7E, 0x5A, 0x7E, 0x3C, 0x00], // :cat:
  '\u{1F4E1}': <int>[0x38, 0x44, 0x92, 0x28, 0x10, 0x38, 0x7C], // :wifi:/:radar:
  '\u{1F512}': <int>[0x1C, 0x22, 0x22, 0x7F, 0x77, 0x77, 0x7F], // :lock:
  '\u{1F511}': <int>[0x38, 0x44, 0x38, 0x10, 0x18, 0x10, 0x18], // :key:
  '\u{1F41B}': <int>[0x22, 0x14, 0x3E, 0x7F, 0x3E, 0x7F, 0x22], // :bug:
};

/// Runtime-registered glyphs as direct pixel matrices (rows x cols, true =
/// lit) - unlike [icons7x7] these may be WIDER than 7, which is what lets
/// real clipart art sit inline in a banner at its natural width. Heights up
/// to the panel's 11 rows are kept NATURAL: matrices taller than the 7-row
/// band ride in [PixelText.tall] as full-height companions instead of being
/// squashed (the app trims/registers them before generating custom `[T]`
/// effects, so EVERY consumer that shapes text (renderPixelText, and width
/// derived via [textPx]/[fitText] - the single catch point for width
/// calculation & the effects' text budgets) sees them with no further
/// plumbing. Keys may be clipart PUA chars OR plain TEXT chars (when the
/// app user picks a real font, the app rasterises that font's charset into
/// the same map so `[T]` effects follow the selection). The map is empty
/// by default: CLI, tests and the app's own default keep rendering our
/// baked [font5x7] table.
Map<String, List<List<bool>>> _runtimeEmojiIcons = <String, List<List<bool>>>{};

/// Registers (or replaces) the runtime glyph registry. The app passes one
/// map it keeps mutating as its glyph cache fills - later rasterisations
/// become visible without re-registering.
void registerRuntimeEmojiIcons(Map<String, List<List<bool>>> icons) {
  _runtimeEmojiIcons = icons;
}

/// Inter-glyph spacer column (one blank column between glyphs of any
/// source: font, icon or runtime registry entry).
const List<bool> _spacer =
    <bool>[false, false, false, false, false, false, false];

/// Renders 5x7 ASCII text mixed with 7x7 pixel emojis into a
/// 7-row bool matrix:
///  * ASCII glyphs are 5 columns + 1 spacer column (each byte of the glyph is
///    one column, LSB-first = top row),
///  * icons are 7 columns + 1 spacer column (bit 6 = leftmost),
///  * the trailing spacer is popped (unless the string renders empty, which
///    yields a 7x1 all-false matrix),
///  * ASCII has LOWER-case glyphs of its own (V2); the fold to uppercase
///    only remains as a fallback for characters missing from the table,
///    then unknown characters fall back to the `?` glyph.
///
/// Space characters: only the banner-effects' padding relies on width, the
/// glyph itself is blank either way.
PixelText renderPixelText(String text) {
  // `:shortcode:` expansion retired (E2: app-style `<<id>>` only).
  // U+FE0F stripping survives - it is raw-emoji hygiene, not syntax:
  // typed ❤️ must key off icons7x7's bare codepoint.
  final String source = text.replaceAll('\u{FE0F}', '');
  final List<List<bool>> cols = <List<bool>>[];
  final List<TallGlyph> tall = <TallGlyph>[];

  for (final int rune in source.runes) {
    final String ch = String.fromCharCode(rune);
    final List<int>? icon = icons7x7[ch];
    if (icon != null) {
      // bit 6 first -> leftmost column.
      for (int bit = 6; bit >= 0; bit--) {
        cols.add(<bool>[
          for (final int row in icon) ((row >> bit) & 1) == 1,
        ]);
      }
      cols.add(_spacer);
    } else if (_runtimeEmojiIcons[ch] != null) {
      // Runtime glyph (clipart PUA char, or a selected-font TEXT glyph the
      // app rasterised): direct pixel matrix, natural width/height.
      _addRuntimeGlyph(cols, tall, _runtimeEmojiIcons[ch]!);
      cols.add(_spacer);
    } else {
      // Exact key first (V2: lowercase has OWN glyphs now); the
      // uppercase fold survives as fallback for anything the table
      // still lacks, then '?'.
      final List<int>? glyph =
          font5x7[ch] ?? font5x7[ch.toUpperCase()] ?? font5x7['?'];
      // Each byte is one column; bit 0 (LSB) is the top row.
      for (final int byte in glyph!) {
        cols.add(<bool>[
          for (int bit = 0; bit < 7; bit++) ((byte >> bit) & 1) == 1,
        ]);
      }
      cols.add(_spacer);
    }
  }

  if (cols.isEmpty) {
    return PixelText(
        List<List<bool>>.generate(_textRows, (_) => List<bool>.filled(1, false)), 1);
  }
  if (cols.length > 1) {
    cols.removeLast(); // trailing spacer popped
  }
  final int width = cols.length;
  return PixelText(
    List<List<bool>>.generate(
        _textRows, (int r) => List<bool>.generate(width, (int c) => cols[c][r])),
    width,
    tall,
  );
}

/// Rendered pixel width of [s] (emoji-aware: a 7x7 icon is 7px, an ASCII
/// glyph 6px including its inter-glyph spacer). Helper used by the per-effect
/// text budgets below.
int textPx(String s) => renderPixelText(s).width;

/// Effect helper `fit_text` (also spelled `fit_text` in prose): the
/// longest prefix of [msg] whose bitmap fits [maxWidth] columns.
///
/// Cropping happens on glyph boundaries only, so a 5x7 letter or a 7x7 emoji
/// is either drawn completely or not at all — never sliced down its middle.
/// Returns `(bitmap, croppedText)`.
///
/// Python slices by CODE POINT; the walk below therefore steps over whole
/// UTF-16 characters (surrogate pairs) too.
(PixelText, String) fitText(String msg, int maxWidth) {
  final PixelText bmp = renderPixelText(msg);
  if (bmp.width <= maxWidth) {
    return (bmp, msg);
  }
  // Code-point boundaries as UTF-16 indices: bounds[i] is the index after
  // i code points, bounds[0] = 0.
  final List<int> bounds = <int>[0];
  int i = 0;
  while (i < msg.length) {
    final int unit = msg.codeUnitAt(i);
    final bool highSurrogate = unit >= 0xD800 && unit <= 0xDBFF;
    i += (highSurrogate && i + 1 < msg.length) ? 2 : 1;
    bounds.add(i);
  }
  int cut = bounds.length - 1; // == Python's len(msg) in code points
  while (cut > 0 &&
      renderPixelText(msg.substring(0, bounds[cut])).width > maxWidth) {
    cut -= 1;
  }
  final String cropped = msg.substring(0, bounds[cut]);
  return (renderPixelText(cropped), cropped);
}

/// Shared scroll readability cap: one lap of <= 5 panels per loop
/// (`5 * W_PHYS` pixels = 220px).
// ignore: constant_identifier_names — historical snake_case name kept.
const int READABLE_PX = 5 * _wPhys;

/// Per-effect `--text` budgets in RENDERED PIXELS (emoji-aware; characters
/// would lie: a 7x7 emoji draws 8px wide, an ASCII glyph 6px).
///
/// Matches `originally `TEXT_PX_LIMITS`:
///  * ticker (sinescroll) -> one lap per loop, >5 panels unreadable,
///  * terminal line (typewriter) -> whole line readable in the hold,
///  * centered boards (splitflap/glitch) -> STRICT screen-width caps,
///  * bounce -> its own historical `fitText(msg, W_PHYS - 2)` cap, pinned
///    here too so the crop notice and the pre-clamp agree with the render
///    (was missing -> help said 42px but no notice ever fired).
// ignore: constant_identifier_names — historical snake_case name kept.
const Map<String, int> TEXT_PX_LIMITS = <String, int>{
  'sinescroll': READABLE_PX, // scrolls; 5 panels/lap max
  'typewriter': 2 * (_wPhys - 6), // 76px = two terminal screens ~ 12 chars
  'splitflap': _wPhys, // strictly screen width (44px), no ticker
  'sparkle': READABLE_PX, // keeps its scroller, SAME readability cap
  'glitch': _wPhys, // full-bleed reveal, never scrolls
  'bounce': _wPhys - 2, // 42px: matches fxBounce's own fitText(msg, W..-2)
};

/// Python `str.isspace()` — the exact set `str.strip()` removes.
bool _pyIsSpace(int rune) {
  if (rune < 0x80) {
    if (rune >= 0x09 && rune <= 0x0D) return true; // \t \n \v \f \r
    if (rune >= 0x1C && rune <= 0x1F) return true; // file/group/record/unit sep
    if (rune == 0x20) return true; // space
    return false;
  }
  if (rune == 0x85) return true; // NEL
  if (rune == 0xA0) return true; // NBSP
  if (rune == 0x1680) return true;
  if (rune >= 0x2000 && rune <= 0x200A) return true;
  if (rune == 0x2028 || rune == 0x2029) return true;
  if (rune == 0x202F || rune == 0x205F || rune == 0x3000) return true;
  return false;
}

/// Python `str.rstrip()` — strips whitespace off the tail.
///
/// The walk is code-unit based, which is safe because every code point in
/// `_pyIsSpace`'s set is BMP (never the second unit of a surrogate pair).
String rstripText(String s) {
  int end = s.length;
  while (end > 0 && _pyIsSpace(s.codeUnitAt(end - 1))) {
    end -= 1;
  }
  return s.substring(0, end);
}

/// Python `str.strip()` — whitespace off both ends.
String _pyStrip(String s) => rstripText(_pyStripLeft(s));

String _pyStripLeft(String s) {
  int start = 0;
  while (start < s.length && _pyIsSpace(s.codeUnitAt(start))) {
    start += 1;
  }
  return s.substring(start);
}

/// Python `repr()` quoting for notice strings: prefer single quotes unless
/// the text itself contains one.
String _pyRepr(String s) {
  final bool hasSingle = s.contains("'");
  final bool hasDouble = s.contains('"');
  if (hasSingle && !hasDouble) return '"$s"';
  return "'${s.replaceAll("'", "\\'")}'";
}

/// The stderr notice Python's `clamp_text_for_effect` would print for this
/// call, or `null` when nothing was cropped (pure-Dart stand-in for
/// `print(..., file=sys.stderr)`).
String? textClampNotice(String? name, String? text) =>
    _clampTextForEffect(name, text).$2;

/// Real, FONT-AWARE overflow data for user-facing surfaces (F3): how wide
/// the typed text renders in the CURRENT glyph registry (app: selected
/// Google font + clipart; CLI: --font face + baked clipart) vs what
/// [name] can show, plus the cropped form this effect will actually play.
///
/// Returns `(neededPx, limitPx, cropped)` when the text overflows -
/// `null` when it fits, no budget applies, or [text] is empty. The px
/// numbers come from the SAME `fitText`/`renderPixelText` path the effects
/// consume, never from character counts.
(int, int, String)? textCropInfo(String? name, String? text) {
  final int? limit = name == null ? null : TEXT_PX_LIMITS[name];
  if (text == null || text.isEmpty || limit == null) return null;
  final int needed = renderPixelText(text).width;
  if (needed <= limit) return null;
  return (needed, limit, clampTextForEffect(name, text)!);
}

/// Effect helper `clamp_text_for_effect` (returns only the cropped
/// text; use [textClampNotice] for the stderr-headsup, if any).
///
/// Applies [name]'s per-effect scroll budget (`null` passes through). Only a
/// hard tail-crop above the budget; anything at panel scale is left whole.
/// Never rejects: when cropping happened, prefer cutting at a WORD boundary
/// when most of the budget survives — `'fuer ein'` beats `'fuer ein e'`; a
/// lone long word falls back to glyphs.
String? clampTextForEffect(String? name, String? text) =>
    _clampTextForEffect(name, text).$1;

/// `(croppedText, notice)` core shared by [clampTextForEffect] and
/// [textClampNotice].
(String?, String?) _clampTextForEffect(String? name, String? text) {
  final int? limit = name == null ? null : TEXT_PX_LIMITS[name];
  if (text == null || text.isEmpty || limit == null) {
    return (text, null);
  }
  String cropped = fitText(text, limit).$2;
  if (cropped != text) {
    // prefer cutting at a word boundary when most of the budget survives -
    // 'fuer ein' beats 'fuer ein e'; a lone long word falls back to glyphs
    final int sp = rstripText(cropped).lastIndexOf(' ');
    if (sp > 0) {
      final String words = _pyStrip(cropped.substring(0, sp));
      if (renderPixelText(words).width >= limit ~/ 2) {
        cropped = words;
      }
    }
    final int fullW = renderPixelText(text).width;
    // Head mirrors the reference print; the tail is effect-NEUTRAL (the
    // old 'sinescroll takes a long banner.' claimed a ticker for every
    // [T] effect, typewriter/splitflap/glitch/bounce included).
    final String notice =
        '[!] --text renders ${fullW}px but $name shows at most '
        '${limit}px on screen; showing ${_pyRepr(cropped)} there '
        '(cropped to fit, never rejected).';
    return (cropped, notice);
  }
  return (cropped, null);
}