import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, module constants defined here
// (_PT_ROWS = 44, _PT_COLS = 11, _PT_CX = 5). Every frame is transposed
// back into the physical (H=11, W_PHYS=44) matrix before it is returned.
const int _ptRows = 44;
const int _ptCols = 11;
const int _ptCx = 5;

// _SAFE_STARS: suspended sparkle set, (x, y, cycles, phase0).
//
// Glitter reduction (user: "less sparkling in the overall water, but
// some"): originally 12 stars = 3 permanently lit + 9 blinking at 50%
// duty, i.e. 4-5 twinkles alive at any instant - read as glitter. Now 7
// stars: all 3 static sediment cells kept (they don't twinkle) and only
// the 4 blinkers remain, phases still spread so consecutive twinkles
// never clump together. Roughly halves the dance with the same
// suspended-sediment texture.
const List<List<num>> _safeStars = <List<num>>[
  <num>[6, 9, 0, 0.0], // static
  <num>[8, 26, 0, 0.0], // static
  <num>[9, 38, 0, 0.0], // static
  <num>[9, 2, 2, 0.2],
  <num>[10, 17, 3, 0.85],
  <num>[1, 29, 2, 0.62],
  <num>[3, 36, 2, 0.72],
];

// Fish sprite: 7 wide x 3 tall, forked-tail silhouette.
const List<String> _fish = <String>['#..###.', '#######', '#..###.'];

// Film-star scuba helmet diver, two kick poses (9 wide x 12 tall each).
const List<String> _diverA = <String>[
  '...###...',
  '..#####..',
  '..##.##..',
  '...###...',
  '##.###.##',
  '..#####..',
  '..#####..',
  '..#####..',
  '..##.##..',
  '..#..#...',
  '..#..#...',
  '.###.###.',
];
const List<String> _diverB = <String>[
  '...###...',
  '..#####..',
  '..##.##..',
  '...###...',
  '##.###.##',
  '..#####..',
  '..#####..',
  '..#####..',
  '..##.##..',
  '.#.....#.',
  '.#.....#.',
  '###...###',
];

// Fish crossing windows: (t0, t1, row, mirrored).
const List<double> _bodyT0 = <double>[0.10, 0.26, 0.50];
const List<double> _bodyT1 = <double>[0.60, 0.76, 0.97];
const List<int> _bodyRow = <int>[36, 9, 32];
const List<bool> _bodyMir = <bool>[false, true, false];

/// Effect helper `fx_diver` — [PORTRAIT] a diver holds depth while
/// bubbles surface and THREE fish cruise past. Pure math, no RNG.
///
List<List<List<bool>>> fxDiver({required int nFrames, String? text}) {
  const int sand = 43;
  const int cycles = 3; // CYCLES bubbles per loop
  const int rings = 4; // RINGS
  const int regulatorRow = 16; // y0: regulator row

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    final List<List<bool>> grid =
        List.generate(_ptRows, (_) => List<bool>.filled(_ptCols, false));
    _stars(grid, u); // suspended sparkle

    // three fish crossings, each fully off-canvas before its window ends
    for (int bi = 0; bi < 3; bi++) {
      final double t0 = _bodyT0[bi];
      final double t1 = _bodyT1[bi];
      if (!(u >= t0 && u < t1)) continue;
      final double p = (u - t0) / (t1 - t0);
      final bool mir = _bodyMir[bi];
      // x = (-9.0 + 20.0 * p) if not mir else (11.0 - 20.0 * p)
      final double x = mir ? 11.0 - 20.0 * p : -9.0 + 20.0 * p;
      final int kick =
          (u * (6 + bi) + 0.3 * bi) % 1.0 < 0.5 ? 1 : 0;
      _fishPaint(grid, x, _bodyRow[bi], _fish, mir, kick);
    }

    // bubbles: constant elevators from the regulator to the surface
    for (int j = 0; j < rings; j++) {
      final double p = (u * cycles + j / rings) % 1.0;
      final int yb = regulatorRow - fxRound(p * regulatorRow);
      final int xc =
          _ptCx - 1 + fxRound(math.sin(p * math.pi * 2));
      if (yb >= 0 && yb < _ptRows && xc >= 0 && xc < _ptCols) {
        grid[yb][xc] = true;
      }
    }

    // diver: depth bob + kick pose (both integer cycles -> seam-stable)
    final int yb = regulatorRow +
        fxRound(2 * math.sin(2 * math.pi * u * 2));
    final List<String> pose = (u * 4 + 0.9) % 1.0 < 0.5 ? _diverA : _diverB;
    for (int i = 0; i < pose.length; i++) {
      final String row = pose[i];
      final int r = yb + i;
      for (int c = 0; c < row.length; c++) {
        if (row[c] == '#') {
          final int cc = _ptCx - 4 + c; // 9 wide -> cols 1..9
          if (r >= 0 && r < _ptRows && cc >= 0 && cc < _ptCols) {
            grid[r][cc] = true;
          }
        }
      }
    }

    // steady sea floor + surface chop painted last
    for (int c = 0; c < _ptCols; c++) {
      grid[sand][c] = true;
    }
    for (final int x in const <int>[1, 4, 7, 10]) {
      if ((u * 2 + x * 0.13) % 1.0 < 0.5) {
        grid[0][x] = true;
      }
    }

    // frames.append(grid.T) — portrait canvas transposed to (H, W_PHYS)
    final List<List<bool>> out =
        List.generate(_ptCols, (_) => List<bool>.filled(_ptRows, false));
    for (int r = 0; r < _ptCols; r++) {
      for (int c = 0; c < _ptRows; c++) {
        out[r][c] = grid[c][r];
      }
    }
    frames.add(out);
  }
  return frames;
}

/// Effect helper `_stars` — suspended sparkle cells that blink on a
/// per-star duty cycle (a cycle of 0 means permanently lit).
void _stars(List<List<bool>> grid, double u) {
  for (final List<num> star in _safeStars) {
    final int x = star[0].toInt();
    final int y = star[1].toInt();
    final int cyc = star[2].toInt();
    final double p0 = star[3].toDouble();
    if (cyc != 0 && (u * cyc + p0) % 1.0 >= 0.5) {
      continue;
    }
    grid[y][x] = true;
  }
}

/// Effect helper `_fish` — paint a fish sprite at (x0, y0_) with an
/// optional mirror + tail kick.
void _fishPaint(List<List<bool>> grid, double x0, int y0, List<String> sprite,
    bool mirror, int kick) {
  final int w = sprite[0].length;
  for (int rr = 0; rr < sprite.length; rr++) {
    final String row = sprite[rr];
    for (int cc = 0; cc < row.length; cc++) {
      if (row[cc] != '#') continue;
      int col = cc;
      if (mirror) {
        col = w - 1 - cc;
      }
      final int r = y0 + rr;
      final int c = x0.toInt() + col + kick; // int(x0) truncates
      if (r >= 0 && r < _ptRows && c >= 0 && c < _ptCols) {
        grid[r][c] = true;
      }
    }
  }
}