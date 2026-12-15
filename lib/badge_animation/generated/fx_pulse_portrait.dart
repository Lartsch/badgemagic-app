import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, mirroring led_badge.py's module constants:
// P_COLS = H = 11 (wide), P_ROWS = W_PHYS = 44 (tall). Frames are built in
// portrait orientation and transposed back to the physical (11 x 44) layout.
const int _pRows = 44;
const int _pCols = 11;

/// Python `round()`-style ties-to-even rounding of a double, then truncation
/// exactly like `np.rint(...).astype(int)`.
int _rintInt(double v) => fxRound(v);

/// 8-neighbour erosion core of [solid]: AND of the 3x3 neighbourhood
/// intersected with the canvas (out-of-range neighbours are skipped, mirroring
/// the NumPy in-place slice operations).
List<List<bool>> _erosionCore(List<List<bool>> solid) {
  return List<List<bool>>.generate(_pRows, (int r) {
    return List<bool>.generate(_pCols, (int c) {
      if (!solid[r][c]) return false;
      for (int dr = -1; dr <= 1; dr++) {
        for (int dc = -1; dc <= 1; dc++) {
          if (dr == 0 && dc == 0) continue;
          final int rr = r + dr;
          final int cc = c + dc;
          if (rr < 0 || rr >= _pRows || cc < 0 || cc >= _pCols) continue;
          if (!solid[rr][cc]) return false;
        }
      }
      return true;
    });
  });
}

const List<String> _improvedHeart = <String>[
  '.##...##.',
  '####.####',
  '#########',
  '.#######.',
  '..#####..',
  '...###...',
  '....#....',
];
const List<String> _spriteSmall = <String>[
  '.##.##.',
  '#######',
  '.#####.',
  '..###..',
  '...#...',
];
const List<String> _spriteTiny = <String>['##.##', '#####', '.###.', '..#..'];

/// Port of `led_badge.py::fx_pulse_portrait` — [PORTRAIT] heart-balloons'
/// 3-stage heart centred on the strip, emitting ripples that are born as a
/// scaled heart outline, freeze at `S_GOOD`, then split into a crown climbing
/// and a wedge sinking off-panel. Pure math, no RNG.
///
/// Reference: the full `fx_pulse_portrait` body in
/// `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPulsePortrait({required int nFrames, String? text}) {
  const int beats = 4; // same beat windows as pulse2 / heart-balloons
  const int rings = 2; // concurrent ripples (each splits into halves)
  const int runs = 4; // lives per loop -> exact seam
  const double growFrac = 0.15; // first 15% of life: grow, then freeze
  const double sGood = 1.5; // frozen ripple size
  const double travel = 26.0; // rows walked before the ring is off-panel
  const int pTop = 18; // heart rows 18..24, centred both axes

  // Seed stamp of the heart on the portrait canvas.
  final List<List<bool>> stamp =
      List.generate(_pRows, (_) => List<bool>.filled(_pCols, false));
  final int x0 = (_pCols - _improvedHeart[0].length) ~/ 2;
  for (int r = 0; r < _improvedHeart.length; r++) {
    for (int c = 0; c < _improvedHeart[r].length; c++) {
      if (_improvedHeart[r][c] == '#') {
        stamp[pTop + r][x0 + c] = true;
      }
    }
  }
  final double yc = (pTop + 3).toDouble(); // heart centre row (21)
  const double xc = (_pCols - 1) / 2.0; // heart centre col (5)

  // Authored departing art (11 wide = full column, 8-connected by hand).
  List<List<bool>> stampFrom(List<String> rows, int atRow) {
    final List<List<bool>> m =
        List.generate(_pRows, (_) => List<bool>.filled(_pCols, false));
    for (int r = 0; r < rows.length; r++) {
      for (int c = 0; c < rows[r].length; c++) {
        if (rows[r][c] == '#') {
          m[atRow + r][c] = true;
        }
      }
    }
    return m;
  }

  final List<List<bool>> crown = stampFrom(
      const <String>[
        '.###...###.', // lobes over a WIDE heart gap
        '#...#.#...#', // flanks + both edge hints (sym!)
        '.....#.....', // centre tip drops 1 row -> V-sharp
      ],
      pTop - 3); // rows 15..17, above the heart
  final List<List<bool>> wedge = stampFrom(
      const <String>[
        '#.........#', // open ends at the hinge side
        '.#.......#.',
        '..#.....#..',
        '...#...#...',
        '....#.#....',
        '.....#.....', // tip
      ],
      pTop + 7); // just below the heart bottom

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    final List<List<bool>> grid =
        List.generate(_pRows, (_) => List<bool>.filled(_pCols, false));

    for (int k = 0; k < rings; k++) {
      final double phase = (u * runs + k / rings) % 1.0;
      if (phase < growFrac) {
        // BIRTH: outline of the seed heart, growing to S_GOOD.
        final double scale = math.pow(sGood, phase / growFrac).toDouble();
        // Backdrop of clipped/zoomed coordinates, as in numpy:
        // sr = rint(yc + (rr - yc) / scale)
        final List<List<bool>> solid =
            List.generate(_pRows, (_) => List<bool>.filled(_pCols, false));
        for (int rr = 0; rr < _pRows; rr++) {
          for (int cc = 0; cc < _pCols; cc++) {
            final int sr = _rintInt(yc + (rr - yc) / scale);
            final int sc = _rintInt(xc + (cc - xc) / scale);
            if (sr < 0 || sr >= _pRows || sc < 0 || sc >= _pCols) continue;
            solid[rr][cc] = stamp[sr][sc];
          }
        }
        final List<List<bool>> core = _erosionCore(solid);
        for (int rr = 0; rr < _pRows; rr++) {
          for (int cc = 0; cc < _pCols; cc++) {
            if (solid[rr][cc] && !core[rr][cc]) {
              grid[rr][cc] = true;
            }
          }
        }
        continue;
      }
      // DEPARTURE: hand-authored halves, frozen size, pure shifts.
      final int offset = fxRound(((phase - growFrac) / (1.0 - growFrac)) * travel);
      for (int r = 0; r < _pRows - offset; r++) {
        for (int c = 0; c < _pCols; c++) {
          if (crown[offset + r][c]) grid[r][c] = true;
        }
      }
      for (int r = 0; r < _pRows - offset; r++) {
        for (int c = 0; c < _pCols; c++) {
          if (wedge[r][c]) grid[offset + r][c] = true;
        }
      }
    }

    // 3-stage beat, windows identical to heart-balloons, now centred.
    final double phase = (u * beats) % 1.0;
    final List<String> sprite;
    final int top;
    if (phase < 0.08 || (0.72 <= phase && phase < 1.0)) {
      sprite = _spriteTiny;
      top = pTop + 2;
    } else if (phase < 0.15 || (0.65 <= phase && phase < 0.72)) {
      sprite = _spriteSmall;
      top = pTop + 1;
    } else if (phase < 0.32 || (0.48 <= phase && phase < 0.65)) {
      sprite = _improvedHeart;
      top = pTop;
    } else {
      sprite = _spriteSmall;
      top = pTop + 1;
    }
    final int sx = (_pCols - sprite[0].length) ~/ 2;
    for (int r = 0; r < sprite.length; r++) {
      for (int c = 0; c < sprite[r].length; c++) {
        if (sprite[r][c] == '#') {
          grid[top + r][sx + c] = true;
        }
      }
    }

    // Transpose: physical (H, W_PHYS) layout, grid.T in Python.
    final List<List<bool>> physical = List.generate(
        11, (int r) => List<bool>.generate(44, (int c) => grid[c][r]));
    frames.add(physical);
  }
  return frames;
}