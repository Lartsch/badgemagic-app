import 'package:badge_fx/fx_bounce.dart';
import 'package:badge_fx/fx_glitch.dart';
import 'package:badge_fx/fx_sinescroll.dart';
import 'package:badge_fx/fx_sparkle.dart';
import 'package:badge_fx/fx_splitflap.dart';
import 'package:badge_fx/fx_typewriter.dart';
import 'package:badge_fx/pixel_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('runtime emoji registry: natural width, 7-row slot (pad/cap), spacer',
      () {
    // 3x5 glyph, deliberately SHORTER than the 7-row banner slot.
    final List<List<bool>> glyph = <List<bool>>[
      <bool>[true, false, true],
      <bool>[true, true, true],
      <bool>[true, false, true],
    ];
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      '\u{E002}': glyph,
    });
    try {
      final PixelText bmp = renderPixelText('A\u{E002}B');
      // A = 5px + 1 spacer, glyph = 3px natural + 1 spacer, B = 5px;
      // the trailing spacer is popped (documented renderer rule) -> 15.
      expect(bmp.width, 6 + 4 + 5);
      expect(bmp.rows.length, 7);
      // The renderer places runtime glyph rows from row 0 (the app-side
      // resolver is what canonicalises clipart to exactly 7 centred rows);
      // cols 6..8 right after 'A' + its spacer.
      expect(bmp.rows[0][6], true); // glyph row 0, col 0
      expect(bmp.rows[0][7], false); // row 0 hole
      expect(bmp.rows[0][8], true); // glyph row 0, col 2
      expect(bmp.rows[2][6], true); // glyph row 2
      expect(bmp.rows[3][6], false); // below the glyph (unpadded tail)
      expect(bmp.rows.any((r) => r.length == bmp.width), true);

      // Raw emoji chars still render through the baked table with the
      // registry irrelevant (`:shortcode:` expansion itself is retired).
      expect(renderPixelText('\u{1F680}').width, 7);
      expect(_litCount(renderPixelText('\u{1F680}')) > 0, true);
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{}); // reset
    }
  });

  test('text budgets stay emoji-aware: fitText crops on glyph boundaries '
      'with runtime glyphs counted at their natural width', () {
    final List<List<bool>> wide = <List<bool>>[
      for (int r = 0; r < 7; r++) <bool>[true, false, false, false, false],
    ];
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      '\u{E003}': wide,
    });
    try {
      // 'AB' = 12 px, glyph = 5 + 1 spacer = 6, trailing spacer popped
      // -> 17 <= 18 fits whole.
      final (PixelText ok, String okText) = fitText('AB\u{E003}', 18);
      expect(ok.width, 17);
      expect(okText, 'AB\u{E003}');
      // Budget 15: the runtime glyph does not fit -> cropped BEFORE it,
      // never half-drawn ('AB' = 12 px, trailing spacer popped -> 11).
      final (PixelText croppedBmp, String croppedText) =
          fitText('AB\u{E003}', 15);
      expect(croppedText, 'AB');
      expect(croppedBmp.width, 11);
      // An embedded default emoji (the animations use these as fallback
      // text) still counts 7 px through the baked table alone.
      expect(textPx('\u{1F47E}'), 7);
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{}); // reset
    }
  });

  test('companion layer: a >7-row glyph rides full height, its band stays '
      'empty, width math unchanged', () {
    final List<List<bool>> art = List<List<bool>>.generate(
        9, (_) => <bool>[true, true, true, true]); // 9x4, ALL rows inked
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{'\u{E004}': art});
    try {
      final PixelText bmp = renderPixelText('A\u{E004}B');
      // Natural size preserved — never squashed to the 7-row band.
      expect(bmp.tall.length, 1);
      expect(bmp.tall[0].height, 9);
      expect(bmp.tall[0].width, 4);
      // Strip position: A = 5px + 1 spacer.
      expect(bmp.tall[0].startCol, 6);
      expect(bmp.tall[0].offsetOf(6), 0);
      expect(bmp.tall[0].offsetOf(9), 3);
      expect(bmp.tall[0].offsetOf(10), null);
      // Width: A(5) + spacer(1) + art(4) + spacer(1) + B(5), trailing
      // spacer popped — the very same math a normal glyph gets.
      expect(bmp.width, 16);
      // Where the art sits in the strip, the 7-row band is EMPTY (the
      // effect composites from `tall` instead).
      for (int r = 0; r < 7; r++) {
        for (int c = 6; c < 10; c++) {
          expect(bmp.rows[r][c], false,
              reason: 'band r$r c$c must stay empty under the art');
        }
      }
      expect(bmp.tall[0].matrix[8][3], true);
      // No companion for normal glyphs.
      expect(renderPixelText('AB\u{1F47E}').tall, isEmpty);
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
    }
  });

  test('all 7 text effects composite the companion BEYOND the 7-row band '
      '(band-exclusive pixels, frame/row/col exact)', () {
    final List<List<bool>> art = List<List<bool>>.generate(
        9, (_) => <bool>[true, true, true, true]);
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{'\u{E004}': art});
    try {
      // Each probe sits OUTSIDE the band top/bottom cell of its effect, at
      // a strip column whose BAND is empty — only the companion can light
      // it. (Glyph strip cols = 6..9.)
      final Map<String, List<List<List<bool>>> Function(int)> effects =
          <String, List<List<List<bool>>> Function(int)>{
        // F5 (motion floor): fixture inkH=9 -> amp floor 2 (was 1):
        // y(f0,c6) = fRound(2+2*sin(1.32)) = 4 -> companion rows 4..10.
        'sinescroll': (n) => fxSinescroll(nFrames: n, text: 'A\u{E004}B'),
        // typed+complete at f15 (typeEnd 14 < 15 < holdEnd 21), c0 = 11.
        'typewriter': (n) => fxTypewriter(nFrames: n, text: 'A\u{E004}B'),
        // f0: y0 = 0, x0 = 0 -> band 0..6, companion reaches row 7.
        'bounce': (n) => fxBounce(nFrames: n, text: 'A\u{E004}B'),
        // locks done at f20 (lockEnd 15), c0 = 14.
        'splitflap': (n) => fxSplitflap(nFrames: n, text: 'A\u{E004}B'),
        // f0 centered, c0 = 14; stars only enter DARK cells.
        'sparkle': (n) => fxSparkle(nFrames: n, text: 'A\u{E004}B'),
        // f2 = clean phase (0.25: no noise, no tear windows).
        'glitch': (n) => fxGlitch(nFrames: n, text: 'A\u{E004}B'),
      };
      // (frame, row, col) probes literal-computed above per effect.
      final Map<String, List<List<int>>> probes = <String, List<List<int>>>{
        'sinescroll': <List<int>>[
          <int>[0, 4, 6], // top of the companion (rows 4..10 at col 6)
          <int>[0, 10, 6], // bottom of the companion
        ],
        'typewriter': <List<int>>[
          <int>[15, 1, 17],
          <int>[15, 9, 17],
        ],
        'bounce': <List<int>>[
          <int>[0, 7, 6], // below band (0..6)
        ],
        'splitflap': <List<int>>[
          <int>[20, 1, 20],
          <int>[20, 9, 20],
        ],
        'sparkle': <List<int>>[
          <int>[0, 1, 20],
          <int>[0, 9, 20],
        ],
        'glitch': <List<int>>[
          <int>[2, 1, 20],
          <int>[2, 9, 20],
        ],
      };

      effects.forEach((String name, List<List<List<bool>>> Function(int) run) {
        final List<List<List<bool>>> frames = run(24);
        expect(frames.isNotEmpty, true, reason: name);
        expect(frames[0].length, 11, reason: '$name rows');
        expect(frames[0][0].length, 44, reason: '$name cols');
        for (final List<int> probe in probes[name]!) {
          final int f = probe[0], r = probe[1], c = probe[2];
          expect(frames[f][r][c], true,
              reason: '$name: companion must light f$f r$r c$c '
                  '(band-exclusive cell)');
        }
      });
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
    }
  });

  test('F1 invariant: selected-font glyphs override font5x7, and clearing '
      'them restores the byte-identical default', () {
    const String sample = 'Hello 38C3!';
    final List<List<bool>> beforeRows = renderPixelText(sample)
        .rows
        .map((List<bool> r) => List<bool>.of(r))
        .toList();
    final int beforeWidth = renderPixelText(sample).width;

    // A 7-wide x 11-row canvas glyph for 'A' — unlike font5x7's 5px 'A',
    // so the override is observable in width math too.
    final List<List<bool>> canvas = List<List<bool>>.generate(
        11, (int r) => List<bool>.generate(7, (int c) => (r + c) % 3 == 0));
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{'A': canvas});
    try {
      final PixelText over = renderPixelText('A');
      expect(over.width, 7, reason: 'budget must see the SELECTED width');
      expect(over.tall.length, 1);
      expect(over.tall[0].height, 11); // canvas rides at full height
      for (int r = 0; r < 7; r++) {
        for (int c = 0; c < 7; c++) {
          expect(over.rows[r][c], false,
              reason: 'font canvas rides tall, band stays empty');
        }
      }
      // Mixed string: override 'A' (tall) + font5x7 'B' (band) side by
      // side — both glyph sources coexist in one banner.
      final mixed = renderPixelText('AB');
      expect(mixed.tall.length, 1);
      expect(mixed.rows[0][8], true); // B starts after A(7) + spacer

      // CLEARING: byte-identical to the pre-registration default — the
      // whole feature is a no-op without a selected font.
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
      expect(renderPixelText(sample).width, beforeWidth);
      expect(
          renderPixelText(sample).rows,
          equals(beforeRows),
          reason: 'no_FONT selection must be byte-identical to font5x7');
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
    }
  });

  test('F1 invariant: pixel-based limits (textPx/fitText/clamp) work over '
      'selected-font glyphs without touching TEXT_PX_LIMITS', () {
    final List<List<bool>> wide = List<List<bool>>.generate(
        11, (_) => List<bool>.filled(9, true)); // 9px 'A' canvas
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{'A': wide});
    try {
      expect(textPx('A'), 9); // budgets measure RENDERED pixels
      expect(textPx('AB'), 9 + 1 + 5); // + spacer + font5x7 'B' (5)
      // fitText crops on GLYPH boundaries against the real width:
      final (PixelText part, String cropped) = fitText('AA', 12);
      expect(cropped, 'A'); // 19px pair vs 12px budget -> whole glyphs only
      expect(part.width, 9);
      // The table itself is untouched (animation-side compatibility):
      expect(TEXT_PX_LIMITS, <String, int>{
        'sinescroll': 220,
        'typewriter': 76,
        'splitflap': 44,
        'sparkle': 220,
        'glitch': 44,
        'bounce': 42, // review round: was missing -> help promised 42px
                      // but no crop notice could ever fire for bounce
      });
      // clamp applies px budgets to whatever font is registered:
      final String? clamped = clampTextForEffect('splitflap', 'AAAA AAAA');
      expect(clamped, isNotNull);
      expect(textPx(clamped!), lessThanOrEqualTo(44));
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
    }
  });
}

int _litCount(PixelText bmp) {
  int n = 0;
  for (final List<bool> row in bmp.rows) {
    for (final bool v in row) {
      if (v) n++;
    }
  }
  return n;
}