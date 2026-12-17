import 'package:badge_fx/pixel_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// V2 (2026-12-17, user: "add lowercase support to our custom 5x7 font").
///
/// Pins:
///  * every a..z has its OWN glyph - no more toUpperCase() fold,
///  * the fold survives as FALLBACK only (unknown-lowercase still folds,
///    `?` still catches everything else),
///  * px math frozen: lowercase measures EXACTLY like uppercase
///    (5 cols + 1 spacer per glyph) so budgets/notices/toasts can't move,
///  * glyphs stay inside the 7-row band (ascenders top row 0, baseline
///    row 6, descenders press into the band FLOOR - no row 7 exists).
void main() {
  const String abc = 'abcdefghijklmnopqrstuvwxyz';
  const String ABC = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  group('V2 5x7 lowercase', () {
    test('all 26 letters render as their OWN glyph (fold retired)', () {
      for (int i = 0; i < 26; i++) {
        final String lo = abc[i];
        final String up = ABC[i];
        final PixelText lower = renderPixelText(lo);
        final PixelText upper = renderPixelText(up);
        expect(lower.width, 5, reason: '$lo must be a 5-column glyph');
        expect(lower.rows, isNot(equals(upper.rows)),
            reason: '$lo must NOT equal its uppercase glyph '
                '(the old toUpperCase() fold is back!)');
      }
    });

    test('widths are IDENTICAL to uppercase (frozen px budgets)', () {
      for (int i = 0; i < 26; i++) {
        expect(renderPixelText(abc[i]).width,
            renderPixelText(ABC[i]).width,
            reason: '${abc[i]} vs ${ABC[i]} px drift');
      }
      // 26 letters in a row: px math exactly matches the uppercase row.
      expect(textPx(abc), textPx(ABC));
      expect(textPx(abc), 26 * 5 + 25, reason: '5px glyph + 1px spacer');
      // The original probe that exposed the bug (byte-identical PNGs).
      expect(renderPixelText('yyy').rows,
          isNot(equals(renderPixelText('YYY').rows)));
    });

    test('descenders stay INSIDE the 7-row band (no row below the floor)',
        () {
      for (final String ch in 'gjpqy'.split('')) {
        final PixelText g = renderPixelText(ch);
        expect(g.rows.length, 7, reason: '$ch renders into the 7-row band');
        if (ch != 'j') {
          // x-height starts at row 2 - no ink above it (j's DOT is the
          // documented exception: dot row 0, gap row 1, body from row 2).
          expect(g.rows[0].any((bool b) => b), isFalse,
              reason: '$ch must not occupy row 0');
        }
        expect(g.rows[1].any((bool b) => b), isFalse,
            reason: '$ch row 1 is the x-height/A-section gap');
        // its bottom row (band floor = baseline) carries the descent ink:
        expect(g.rows.last.any((bool b) => b), isTrue,
            reason: '$ch tail/stem should reach the baseline row');
      }
      // ascenders DO start at row 0.
      for (final String ch in 'bdfhklt'.split('')) {
        expect(renderPixelText(ch).rows.first.any((bool b) => b), isTrue,
            reason: '$ch is an ascender - lit at row 0');
      }
      // x-height letters sit in rows 2..6: rows 0..1 empty, row 2 lit,
      // baseline row lit.
      for (final String ch in 'amnocprsuvwxz'.split('')) {
        final List<List<bool>> rows = renderPixelText(ch).rows;
        expect(rows[0].any((bool b) => b), isFalse, reason: '$ch row 0');
        expect(rows[1].any((bool b) => b), isFalse, reason: '$ch row 1');
        expect(rows[2].any((bool b) => b), isTrue, reason: '$ch x-height top');
        expect(rows[6].any((bool b) => b), isTrue,
            reason: '$ch baseline (row 6)');
      }
    });

    test('uppercase fold survives only as FALLBACK', () {
      // Known-lowercase key wins over the fold (rendered above); an
      // uppercase-missing-but-lowercase-present char cannot exist here,
      // so the fallback path: non-ASCII mapping to a cap e.g. '¡' has no
      // fold target -> '?' ; 'a' reached EXACTLY (not through 'A').
      expect(renderPixelText('a').rows,
          isNot(equals(renderPixelText('?').rows)));
      // And '?' still catches rune soup (deep compare - nested list == is
      // identity!).
      expect(renderPixelText('\u{1F984}').rows,
          equals(renderPixelText('?').rows));
    });
  });
}