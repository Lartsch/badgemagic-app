import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas (P_ROWS = 44, P_COLS = 11), mirroring led_badge.py's
// module constants. Frames are built in portrait layout and transposed to
// the physical (H, W_PHYS) layout on append.
const int _periRows = 44;
const int _periCols = 11;
const int _periTowerTop = 38; // conning tower: rows 38..39, cols 4..6
const int _periHullTop = 40; // hull: rows 40..43 (bottom edge)
const int _periCol = 5; // periscope shaft column
const int _periExtMax = 36; // extension in rows -> head reaches row 2
const (double, double) _periRise = (0.02, 0.35);
const (double, double) _periSweep = (0.35, 0.65);
const (double, double) _periRetract = (0.65, 0.97);
const double _periSweepAmp = 1.4; // px: rounds to -1 / 0 / +1
const int _periSweepCyc = 3; // INTEGER full left-right sweeps
const int _periWaterRow = 8; // sea surface: 8 clear AIR rows above it
const List<int> _periCrests = <int>[1, 4, 7, 10];
const int _periGlintRow = 10;
const List<(double, double)> _periGlints = <(double, double)>[
  (0.0, 4.0),
  (math.pi, 4.0),
]; // (phase in RADIANS, amp)
const List<(double, double, double, int)> _periBubbles =
    <(double, double, double, int)>[
  (0.12, 0.11, 8.0, 2), // (start, life, rows, col)
  (0.55, 0.11, 8.0, 8),
];
const (double, double, double) _periFish =
    (0.74, 0.93, 16.0); // (start, end, top row)

// 6x3 fish silhouette ("#.##.." facing RIGHT), `_FISH_SPR` in Python.
const List<String> _fishSpr = <String>['#.##..', '.#####', '#.##..'];
const int _fishW = 6;
const int _fishH = 3;

bool _hullCell(int r, int c) {
  if (r == 40) return 3 <= c && c < 8; // deck lip under the tower
  if (r == 41) {
    if (c == 2 || c == 8) return false; // portholes (static dark cuts)
    return 1 <= c && c < 10;
  }
  if (r == 42 || r == 43) return true;
  return false;
}

bool _towerCell(int r, int c) =>
    _periTowerTop <= r && r < _periHullTop && 4 <= c && c <= 6;

/// Periscope extension in rows (0 = fully stowed inside the tower).
double _periExt(double u) {
  final (double a0, double a1) = _periRise;
  final double b1 = _periSweep.$2;
  final double c1 = _periRetract.$2;
  if (u < a0) return 0.0;
  if (u < a1) return _periExtMax * (u - a0) / (a1 - a0);
  if (u < b1) return _periExtMax.toDouble();
  if (u < c1) return _periExtMax * (1.0 - (u - b1) / (c1 - b1));
  return 0.0;
}

/// Horizontal wiggle of the scope head (0 outside the sweep window).
int _periHeadDx(int f, int n) {
  final double u = f / n.toDouble();
  final (double b0, double b1) = _periSweep;
  if (!(b0 <= u && u < b1)) return 0;
  final double p = (u - b0) / (b1 - b0);
  return fxRound(
      _periSweepAmp * math.sin(2.0 * math.pi * _periSweepCyc * p));
}

/// Bubble row at frame [f], or `null` outside its own window.
int? _periBubbleY(int f, int n, double start, double life, double rise) {
  final double u = f / n.toDouble();
  if (!(start <= u && u < start + life)) return null;
  return fxRound(39.0 - rise * ((u - start) / life));
}

/// Top-left column of the crossing fish, or `null` outside its window.
double? _periFishX(int f, int n, double fs, double fe) {
  final double u = f / n.toDouble();
  if (!(fs < u && u < fe)) return null;
  return -6.0 + 17.0 * ((u - fs) / (fe - fs));
}

/// Paints the 6x3 fish silhouette with its top-left cell at (x0, y0);
/// cells outside the canvas are skipped.
void _drawFish(List<List<bool>> grid, double x0, double y0,
    {required bool right}) {
  for (int rr = 0; rr < _fishH; rr++) {
    final String pat = _fishSpr[rr];
    for (int cc = 0; cc < _fishW; cc++) {
      if (pat[cc] != '#') continue;
      final double c = x0 + (right ? cc : (_fishW - 1 - cc));
      final int yi = fxRound(y0) + rr;
      final int xi = fxRound(c);
      if (0 <= yi && yi < _periRows && 0 <= xi && xi < _periCols) {
        grid[yi][xi] = true;
      }
    }
  }
}

/// Port of `led_badge.py::fx_periscope` — [PORTRAIT] submarine periscope:
/// hull sits on the bottom, the scope rises clear above the waves, sweeps
/// left/right three times and retracts before the loop restarts. Pure math
/// (sin/cos/trapezoid phase windows), no RNG.
///
/// Reference: the full `fx_periscope` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPeriscope({required int nFrames, String? text}) {
  final int n = math.max(1, nFrames);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < n; f++) {
    final double u = f / n.toDouble();

    // --- water: static line + static crests + integer-cycle glints
    final List<List<bool>> grid =
        List.generate(_periRows, (_) => List<bool>.filled(_periCols, false));
    for (int c = 0; c < _periCols; c++) {
      grid[_periWaterRow][c] = true;
    }
    for (final int c in _periCrests) {
      grid[_periWaterRow + 1][c] = true;
    }
    for (final (double ph, double amp) in _periGlints) {
      final int gx =
          fxRound(_periCols ~/ 2 + amp * math.cos(2.0 * math.pi * u + ph));
      if (0 <= gx && gx < _periCols) {
        grid[_periGlintRow][gx] = true;
      }
    }

    // --- rare bubbles: straight up from beside the tower
    for (final (double start, double life, double rise, int col)
        in _periBubbles) {
      final int? by = _periBubbleY(f, n, start, life, rise);
      if (by != null) {
        grid[by][col] = true;
      }
    }

    // --- rare fish crossing, fully off-canvas before u = 1
    final (double fs, double fe, double fy) = _periFish;
    final double? fpx = _periFishX(f, n, fs, fe);
    if (fpx != null) {
      _drawFish(grid, fpx, fy, right: true);
    }

    // --- periscope (head + shaft); drawn UNDER the tower/hull mask
    final double ext = _periExt(u);
    if (ext > 0.0) {
      final int htop = fxRound(_periTowerTop - ext);
      final int dx = _periHeadDx(f, n);
      for (int c = 4 + dx; c <= 6 + dx; c++) {
        grid[htop][c] = true; // scope housing
      }
      grid[htop + 1][4 + dx] = true; // yoke
      grid[htop + 1][6 + dx] = true;
      if (htop + 2 <= _periTowerTop) {
        for (int r = htop + 2; r <= _periTowerTop; r++) {
          grid[r][_periCol] = true; // shaft down to tower
        }
      }
    }

    // --- steady boat: painted last so it always wins
    for (int r = 0; r < _periRows; r++) {
      for (int c = 0; c < _periCols; c++) {
        if (_towerCell(r, c) || _hullCell(r, c)) {
          grid[r][c] = true;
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