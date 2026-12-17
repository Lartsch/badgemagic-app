/// Clipart glyph preparation shared by the APP's emoji resolver and the
/// CLI's baked-clipart path — one implementation so both render `<<id>>`
/// art through byte-identical shaping (trim / band-pad / companion rules).
///
/// Pure Dart by design: the bake generator runs Flutter-side to produce
/// the CLI's data tables, but consumption stays in `badge_fx` where the
/// CLI can reach it without Flutter.
library;

import 'package:badge_fx/generated/clipart_glyphs.dart';

/// Trim empty border rows/cols. Heights up to the panel's 11 rows are
/// kept at NATURAL size (taller-than-band art rides the effects' full-
/// height companion layer — no squash, no stretch); only taller-than-
/// the-panel input gets centre-cropped, and art fitting the 7-row band
/// is centre-padded into it exactly like before.
///
/// [matrix] is `0/1` ints in row-major badge form (as produced by the
/// app's `generateLedHexMatrix` pipeline or a baked CLI table).
List<List<bool>> prepareClipartGlyph(List<List<int>> matrix) {
  if (matrix.isEmpty || matrix[0].isEmpty) return <List<bool>>[];
  final int h = matrix.length;
  final int w = matrix[0].length;

  int top = -1, bottom = -1, left = -1, right = -1;
  for (int r = 0; r < h; r++) {
    for (int c = 0; c < w; c++) {
      if (matrix[r][c] == 1) {
        if (top < 0) top = r;
        bottom = r;
        if (left < 0 || c < left) left = c;
        if (c > right) right = c;
      }
    }
  }
  if (top < 0) return <List<bool>>[];

  int ch = bottom - top + 1;
  final int cw = right - left + 1;
  const int slotRows = 7;
  const int panelRows = 11;

  // Taller than the panel: centre-crop (the only place art can't keep
  // its natural size — the panel simply has no rows to spare).
  int cropTop = 0;
  if (ch > panelRows) {
    cropTop = (ch - panelRows) ~/ 2;
    bottom -= ch - panelRows;
    ch = panelRows;
  }

  if (ch > slotRows) {
    // Full-height companion: natural rows, trimmed cols only.
    return <List<bool>>[
      for (int r = 0; r < ch; r++)
        <bool>[
          for (int c = 0; c < cw; c++)
            matrix[top + cropTop + r][left + c] == 1
        ],
    ];
  }

  // Fits the band: centre-pad into exactly 7 rows (unchanged behaviour).
  final int padTop = (slotRows - ch) ~/ 2;
  return <List<bool>>[
    for (int r = 0; r < slotRows; r++)
      <bool>[
        for (int c = 0; c < cw; c++)
          (r - padTop >= 0 &&
              r - padTop < ch &&
              matrix[top + cropTop + r - padTop][left + c] == 1)
      ],
  ];
}

/// One baked row-string ("0"/"1" chars) -> the 0/1 ints
/// [prepareClipartGlyph] consumes.
List<List<int>> decodeGlyph(List<String> rows) => <List<int>>[
      for (final String row in rows)
        <int>[for (final int unit in row.codeUnits) unit == 0x31 ? 1 : 0],
    ];

final RegExp _bakedPlaceholder = RegExp(r'<<(\d{1,4})>>');

/// CLI-side `<<id>>` expansion against the BAKED bundle - the counterpart
/// of the app's EmojiTextResolver.expand for the E2 delivery:
///
///  * a known bundled id becomes its private-use char and lands in
///    [glyphSink] (so the compute() tuple registers it child-side,
///    exactly like the app's registry rides along);
///  * pad-seam / stale / out-of-range ids DROP (app parity: no crash,
///    no literal `<<..>>` on the panel);
///  * `:shortcode:` syntax does NOT exist here (E2 retirement).
///
/// Returns the text with every resolvable placeholder replaced.
String expandBakedPlaceholders(
    String text, Map<String, List<List<bool>>> glyphSink) {
  if (!text.contains('<<')) return text;
  final StringBuffer out = StringBuffer();
  int last = 0;
  for (final Match m in _bakedPlaceholder.allMatches(text)) {
    out.write(text.substring(last, m.start));
    last = m.end;
    final int id = int.parse(m.group(1)!);
    final BakedClipartGlyph? baked = bakedClipartGlyphs[id];
    if (baked == null) continue; // pad seam / unknown -> drop
    final List<List<bool>> prepared =
        prepareClipartGlyph(decodeGlyph(baked.rows));
    if (prepared.isEmpty) continue;
    final String pua = String.fromCharCode(0xE000 + id);
    glyphSink[pua] = prepared;
    out.write(pua); // the marker becomes its private-use char IN the text
  }
  out.write(text.substring(last));
  return out.toString();
}
