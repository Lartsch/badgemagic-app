import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, mirroring led_badge.py's module constants:
// P_COLS = H = 11 (wide), P_ROWS = W_PHYS = 44 (tall).
const int _pRows = 44;
const int _pCols = 11;

// --- static layers lifted straight from the source art ---------------------
const List<(int, List<int>)> _palmSun = <(int, List<int>)>[
  (0, <int>[4]),
  (1, <int>[1, 3, 4, 6]),
  (2, <int>[2, 3, 4, 5]),
  (3, <int>[2, 3, 4, 5]),
  (4, <int>[1, 2, 3, 4, 5, 6]),
  (5, <int>[2, 3, 4, 5]),
  (6, <int>[1, 3, 4, 6]),
  (7, <int>[4]),
];
const List<(int, List<int>)> _palmFronds = <(int, List<int>)>[
  (13, <int>[1, 2, 5, 8, 9]),
  (14, <int>[0, 3, 5, 7, 10]),
  (15, <int>[4, 6]),
  (16, <int>[2, 3, 5, 7, 8]),
  (17, <int>[1, 4, 5, 6, 9]),
  (18, <int>[0, 3, 5, 7, 10]),
  (19, <int>[2, 5, 8]),
  (20, <int>[2, 5, 8]),
  (21, <int>[1, 5, 9]),
  (22, <int>[1, 5, 9]),
];

/// Trunk widths per row: rows 23..40 (row 40 overridden to 6 afterwards,
/// exactly like `_PALM_TRUNK` in Python).
final Map<int, int> _palmTrunk = <int, int>{
  for (int r = 23; r <= 40; r++)
    r: r <= 25 ? 5 : r <= 29 ? 4 : r <= 33 ? 3 : r <= 36 ? 4 : 5,
}..[40] = 6;

/// Representative row per flat run of the trunk base (`_PALM_TRUNK_REPS`),
/// computed AFTER the row-40 override, like Python.
final Map<int, int> _palmTrunkReps = () {
  final Map<int, int> reps = <int, int>{};
  int? prev;
  int run = 0;
  for (int r = 23; r <= 40; r++) {
    final int b = _palmTrunk[r]!;
    if (prev == null || b != prev) {
      run = r;
    }
    reps[r] = run;
    prev = b;
  }
  return reps;
}();

const List<(int, List<int>)> _palmTrunkExtra = <(int, List<int>)>[
  (39, <int>[6]),
  (40, <int>[7]),
];
const List<List<int>> _palmShore = <List<int>>[
  <int>[1, 2, 3, 4, 5, 6, 8, 9], // top edge (static)
  <int>[0, 1, 3, 4, 5, 6, 7, 8, 9, 10], // sand (static, art gaps kept)
  <int>[0, 2, 3, 4, 5, 6, 7, 8, 9, 10], // base (static)
];

// Loop tunables (module level in Python).
const double _palmWindPhase = 5.25; // radians
const int _palmWindCycles = 3; // gusts per loop (integer -> exact seam)
const double _palmTwinklePhase = 0.125;
const double _palmCocoPhase = 0.27;

const List<(int, int, int)> _palmGlints = <(int, int, int)>[
  (41, 7, 6),
];
const List<(int, int, int)> _palmGrains = <(int, int, int)>[
  (41, 1, 8),
  (41, 4, 14),
  (41, 6, 18),
  (41, 9, 22),
];

/// Column of the trunk at row [r] after this frame's bend (mirror of the
/// draw) — `_palm_trunk_col` in Python.
int _palmTrunkCol(int r, double wind, int dxCrown) {
  final int base = _palmTrunk[r]!;
  int d;
  if (r >= 40) {
    d = 0;
  } else if (_palmTrunkReps[r] == 23) {
    d = dxCrown;
  } else {
    final int rep = _palmTrunkReps[r]!;
    final double k =
        math.pow(math.max(0.0, (40 - rep) / 19.0), 0.6).toDouble();
    d = fxRound(wind * k);
  }
  return math.max(3, math.min(_pCols - 1, base + d));
}

/// Port of `led_badge.py::fx_palm` — [PORTRAIT] sun over a swaying palm:
/// gusts bend crown and trunk in a one-frame top-down whip, a bird crosses
/// the sky twice, a coconut drops down each lane, and the shore rows twinkle.
/// Pure math (sin phases + static art tables), no RNG.
///
/// Reference: the full `fx_palm` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPalm({required int nFrames, String? text}) {
  const int nCoco = 2; // one per lane
  const double cocoLife = 0.5; // exactly half a loop each
  const int cocoFalls = 2; // runs per half-loop
  const double cocoTop = 24.0; // fall ends at row 40, resting on the shore

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    final List<List<bool>> grid =
        List.generate(_pRows, (_) => List<bool>.filled(_pCols, false));

    // --- sun: disc + tips permanent, flare ends twinkle in staggered halves
    final int q = ((u + _palmTwinklePhase) * 8).toInt() % 8;
    if (q != 0 && q != 1) {
      grid[3][0] = true;
      grid[3][1] = true;
    }
    if (q != 6 && q != 7) {
      grid[3][6] = true;
      grid[3][7] = true;
    }
    for (final (int r, List<int> cols) in _palmSun) {
      for (final int c in cols) {
        grid[r][c] = true;
      }
    }

    // --- wind: top-down whip (upper fronds lead by one frame)
    final double uHi =
        ((f + 1) % math.max(1, nFrames)) / math.max(1, nFrames);
    final double windHi = math.sin(_palmWindPhase +
        2.0 * math.pi * _palmWindCycles * uHi);
    final double wind =
        math.sin(_palmWindPhase + 2.0 * math.pi * _palmWindCycles * u);
    final int dxHi = fxRound(windHi);
    final int dx = fxRound(wind);
    for (final (int r, List<int> cols) in _palmFronds) {
      final int dxr = r <= 18 ? dxHi : dx;
      for (final int c in cols) {
        final int cc = c + dxr;
        if (!(0 <= cc && cc < _pCols)) continue; // tip slides out of frame
        if ((cc == 0 || cc == _pCols - 1) && c != 0 && c != _pCols - 1) {
          continue; // never grow onto an edge the source art keeps empty
        }
        grid[r][cc] = true;
      }
    }
    for (final int r in _palmTrunk.keys) {
      grid[r][_palmTrunkCol(r, wind, dx)] = true;
    }
    for (final (int r, List<int> cols) in _palmTrunkExtra) {
      for (final int c in cols) {
        grid[r][c] = true;
      }
    }

    // --- shore: fully static, all life in-place twinkle
    for (final int c in _palmShore[0]) {
      grid[41][c] = true;
    }
    for (final int c in _palmShore[1]) {
      grid[42][c] = true;
    }
    for (final int c in _palmShore[2]) {
      grid[43][c] = true;
    }
    for (final (int gr, int gc, int kp) in _palmGlints) {
      if ((u * kp).toInt() % 2 != 0) {
        grid[gr][gc] = true;
      }
    }
    for (final (int gr, int gc, int kp) in _palmGrains) {
      if ((u * kp).toInt() % 2 != 0) {
        grid[gr][gc] = false;
      }
    }

    // --- bird: two crossings per loop, flapping every other frame
    for (final int k in const <int>[0, 1]) {
      final double p = (u + 0.5 * k) % 1.0;
      final double t;
      if (0.10 <= p && p < 0.34) {
        t = (p - 0.10) / 0.24;
      } else if (0.60 <= p && p < 0.84) {
        t = (p - 0.60) / 0.24;
      } else {
        continue;
      }
      final int x = fxRound(12 - t * 14);
      if (!(0 <= x && x < _pCols)) continue;
      grid[10][x] = true;
      final int wingRow = (f ~/ 2) % 2 == 0 ? 9 : 11;
      for (final int dxc in const <int>[-1, 1]) {
        if (0 <= x + dxc && x + dxc < _pCols) {
          grid[wingRow][x + dxc] = true;
        }
      }
    }

    // --- coconuts: one per lane, half-a-loop phase offset, rarely visible
    for (int i = 0; i < nCoco; i++) {
      final double p = (u + _palmCocoPhase + 0.5 * i) % 1.0;
      if (p >= cocoLife) continue;
      final double run = (p / cocoLife * cocoFalls) % 1.0;
      final double y = cocoTop + run * (40.0 - cocoTop);
      final int x = i == 0 ? 1 : 9;
      final int yi = math.min(_pRows - 1, fxRound(y));
      for (final int yy in <int>[yi, yi - 1]) {
        if (yy < cocoTop - 1 || yy >= _pRows) continue;
        if ((x - _palmTrunkCol(yy, wind, dx)).abs() <= 1) continue;
        grid[yy][x] = true;
      }
    }

    // Transpose: physical (H, W_PHYS) layout, grid.T in Python.
    final List<List<bool>> physical = List.generate(
        11, (int r) => List<bool>.generate(44, (int c) => grid[c][r]));
    frames.add(physical);
  }
  return frames;
}