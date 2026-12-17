import 'package:badge_fx/fx_bounce.dart';
import 'package:badge_fx/fx_glitch.dart';
import 'package:badge_fx/fx_sinescroll.dart';
import 'package:badge_fx/fx_sparkle.dart';
import 'package:badge_fx/fx_splitflap.dart';
import 'package:badge_fx/fx_typewriter.dart';
import 'package:badge_fx/pixel_text.dart';
import 'package:flutter_test/flutter_test.dart';

// F2: text animations must look good with ALL fonts. These probes run
// Google-font-like 11-row canvases (ascender / x-height / descender)
// through every text effect and pin what the ink actually does:
// envelope contact, clipping, cursor span, centering.
//
// Our own font5x7 never reaches these paths' special cases (ink = the
// exact 7-row band) — its invariance is pinned by the frozen golden
// spritesheets in generated_fx_*_test.dart.

/// Ascender 'H' (canvas rows 1..8), x-height 'u' (4..9), descender
/// 'p' (4..10): a lowercase landscape like Roboto/Inter present.
List<List<bool>> _canvas(int top, int bot, {int width = 5}) =>
    List.generate(11, (int r) => List.filled(width, r >= top && r <= bot));

List<List<bool>> _block({int width = 5}) =>
    List.generate(11, (_) => List.filled(width, true));

int _lit(List<List<bool>> frame, {int colFrom = 0, int colTo = 43}) {
  int n = 0;
  for (final List<bool> row in frame) {
    for (int c = colFrom; c <= colTo; c++) {
      if (row[c]) n++;
    }
  }
  return n;
}

int _top(List<List<bool>> frame, {int colFrom = 1, int colTo = 42}) {
  for (int r = 0; r < 11; r++) {
    for (int c = colFrom; c <= colTo; c++) {
      if (frame[r][c]) return r;
    }
  }
  return -1;
}

int _bottom(List<List<bool>> frame, {int colFrom = 1, int colTo = 42}) {
  for (int r = 10; r >= 0; r--) {
    for (int c = colFrom; c <= colTo; c++) {
      if (frame[r][c]) return r;
    }
  }
  return -1;
}

void main() {
  tearDown(() {
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
  });

  test('inkExtent: band, tall canvas and mixed in nest coordinates', () {
    // Our font: ink IS the full 7-row band -> (0, 6).
    final PixelText ours = renderPixelText('ABC');
    expect(inkExtent(ours), (0, 6));

    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      'H': _canvas(1, 8),
    });
    try {
      // Tall canvas nests at (7 - 11) >> 1 = -2: H's ink rows 1..8 ->
      // rel -1..6.
      final PixelText tall = renderPixelText('H');
      expect(inkExtent(tall), (-1, 6));

      // Mixed: band emoji 'heart' (icons7x7, band rows 0..6) + tall H.
      final PixelText mixed = renderPixelText('\u{2764}H');
      expect(inkExtent(mixed), (-1, 6));
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
    }

    // Empty banner falls back to the whole band.
    expect(inkExtent(renderPixelText('   ')), (0, 6));
  });

  test('bounce: lowercase ink TOUCHES the ceiling at y0=0 (user report)', () {
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      'u': _canvas(4, 9),
      'p': _canvas(4, 10),
    });
    final List<List<List<bool>>> frames = fxBounce(nFrames: 24, text: 'up');
    // f0: u=0 -> y0=0. x-height ink must start at panel row 0.
    expect(_top(frames[0]), 0,
        reason: 'lowercase must reach the ceiling, not float 2 rows below');
    // And with maxY = 11 - inkH the descender end still lands on row 10
    // somewhere in the loop without ever exceeding the panel.
    bool touchedFloor = false;
    for (final List<List<bool>> f in frames) {
      expect(_bottom(f) <= 10, true);
      if (_bottom(f) == 10) touchedFloor = true;
    }
    expect(touchedFloor, true);
  });

  test('bounce: a full-height logo NEVER loses rows to the panel edges', () {
    // Nearly full-width block: inkH = 11 -> no vertical room, and every
    // frame must show ink touching BOTH panel rows 0 and 10 (the old
    // band-keyed envelope drifted or clipped at y0 != 2 and lost rows).
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      'X': _block(width: 40),
    });
    final List<List<List<bool>>> frames = fxBounce(nFrames: 24, text: 'X');
    for (int f = 0; f < frames.length; f++) {
      expect(_top(frames[f]), 0,
          reason: 'frame $f: logo must touch the ceiling');
      expect(_bottom(frames[f]), 10,
          reason: 'frame $f: logo must touch the floor');
    }
  });

  test('sinescroll: the wave keeps 11-row canvases inside the panel', () {
    // Ink rows 4..10 -> rel 2..8, inkH 7, so the wave DOES get its full
    // amplitude here. At f0 the scroll offset is 0 and the whole 44-wide
    // glyph is on screen: the ink-relative mapping shows every single lit
    // cell (the old band-relative one clipped caps at the top of the wave
    // and descenders at the bottom).
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      'X': _canvas(4, 10, width: 44),
    });
    final List<List<List<bool>>> frames = fxSinescroll(nFrames: 24, text: 'X');
    expect(_lit(frames[0]), 44 * 7,
        reason: 'every lit cell survives -> nothing clipped at the '
            'wave extremes (old: caps/descenders lost at the extremes)');
  });

  test('typewriter: cursor spans the rendered ink (caps AND descenders)', () {
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      'H': _canvas(1, 8),
      'u': _canvas(4, 9),
      'p': _canvas(4, 10),
    });
    final List<List<List<bool>>> frames = fxTypewriter(nFrames: 24, text: 'Hup');
    // Full text typed from typeEnd=14; blink on while f < holdEnd=21.
    // Cursor column: EXACTLY rows 1..10 solid (no fixture glyph spans
    // canvas rows 1..10 simultaneously: H=1..8, u=4..9, p=4..10).
    bool cursorFound = false;
    for (int f = 14; f < 21; f++) {
      if ((f ~/ 3) % 2 != 0) continue;
      for (int c = 0; c < 44; c++) {
        bool solid = true;
        for (int r = 1; r <= 10; r++) {
          if (!frames[f][r][c]) {
            solid = false;
            break;
          }
        }
        if (solid) {
          cursorFound = true;
          // The old cursor was a fixed 2..8 stub.
          expect(frames[f][0][c], false, reason: 'cursor starts at row 1');
          break;
        }
      }
    }
    expect(cursorFound, true,
        reason: 'cursor must track caps..descenders (was rows 2..8)');
  });

  test('splitflap/glitch/sparkle: full canvas centering keeps caps AND '
      'descenders on-panel (verify-only effects)', () {
    registerRuntimeEmojiIcons(<String, List<List<bool>>>{
      'H': _canvas(1, 8),
      'u': _canvas(4, 9),
      'p': _canvas(4, 10),
    });
    // All three composite the canvas 0..10 with no travel: H's cap row
    // and p's descender row must both be present once the full text is
    // shown (splitflap: locked at f >= lockEnd = 15).
    final List<List<List<bool>>> split = fxSplitflap(nFrames: 24, text: 'Hup');
    expect(_lit(split[20], colFrom: 1, colTo: 42), greaterThan(0),
        reason: 'splitflap shows late frame');
    expect(split[20][1].contains(true), true, reason: 'cap row present');
    expect(split[20][10].contains(true), true, reason: 'descender row present');

    final List<List<List<bool>>> gl = fxGlitch(nFrames: 24, text: 'Hup');
    expect(gl[2][1].contains(true), true, reason: 'f2 = clean phase, cap row');
    expect(gl[2][10].contains(true), true, reason: 'descender row');

    final List<List<List<bool>>> sp = fxSparkle(nFrames: 24, text: 'Hup');
    expect(sp[0][1].contains(true), true, reason: 'cap row');
    expect(sp[0][10].contains(true), true, reason: 'descender row');
  });
}