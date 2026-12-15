import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, mirroring led_badge.py's module constants
// (_FW_ROWS = 44, _FW_COLS = 11); the physical frame is its transpose.
const int _fwRows = 44;
const int _fwCols = 11;

const int _fwGround = 43;

/// Skyline bumps above the ground line: (row, col).
const List<(int, int)> _fwBumps = <(int, int)>[
  (42, 0), (42, 1), (42, 2), (41, 3), (42, 4),
  (41, 5), (42, 6), (41, 7), (42, 9), (42, 10),
];

/// Twinkling stars: (x, y, cycles/loop, phase).
const List<(int, int, int, double)> _fwStars = <(int, int, int, double)>[
  (1, 4, 4, 0.10),
  (6, 8, 2, 0.60),
  (9, 12, 4, 0.35),
  (3, 19, 2, 0.85),
  (8, 26, 4, 0.15),
  (4, 33, 2, 0.45),
];

/// (spawn_phase, launch_x, burst_x, burst_y, spokes)
const List<(double, double, double, double, int)> _fwShells =
    <(double, double, double, double, int)>[
  (0.00, 1.0, 3.0, 8.0, 9),
  (0.34, 9.0, 7.0, 6.0, 11),
  (0.67, 5.0, 5.0, 10.0, 7),
];

/// Each shell's life; 0.20 = cooldown.
const double _fwSpan = 0.80;

/// Stage edges inside the life.
const double _fwAscend = 0.58;
const double _fwFlash = 0.65;

/// Port of `led_badge.py::fx_fireworks_portrait` — rockets climb a 44-row
/// night sky and bloom over a skyline. Pure math, no RNG.
///
/// Reference: the `fx_fireworks_portrait` body in
/// `custom-animations/led_badge.py`.
List<List<List<bool>>> fxFireworksPortrait({required int nFrames, String? text}) {
  int n = nFrames;
  if (n < 1) {
    n = 1;
  }
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < n; f++) {
    final double u = f / n;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_fwRows, (_) => List<bool>.filled(_fwCols, false));

    // stars: integer cycles -> u = 1 lands on the same phase as u = 0
    for (final (sx, sy, cyc, p0) in _fwStars) {
      if (cyc != 0 && (u * cyc + p0) % 1.0 >= 0.5) {
        continue;
      }
      grid[sy][sx] = true;
    }

    for (final (spawn, lx, bx, by, spokes) in _fwShells) {
      // age = (u - spawn) % 1.0
      final double age = (u - spawn) % 1.0;
      if (age >= _fwSpan) {
        continue;
      }
      final double s = age / _fwSpan;
      // x half-reach on 11 cols
      double cap = 4.5;
      if (bx + 0.5 < cap) cap = bx + 0.5;
      if (10.5 - bx < cap) cap = 10.5 - bx;

      if (s < _fwAscend) {
        // smoothstep head: speed = 0 at ignition AND at the apex
        double k = s / _fwAscend;
        k = k * k * (3.0 - 2.0 * k);
        final double rx = lx + (bx - lx) * k;
        // Python: ry = (_FW_GROUND - 0.0) + (by - _FW_GROUND) * k
        final double ry = 43.0 + (by - 43.0) * k;
        final int ix = fxRound(rx);
        final int iy = fxRound(ry);
        if (ix >= 0 && ix < _fwCols && iy >= 0 && iy < _fwRows) {
          grid[iy][ix] = true;
        }
        for (int lead = 1; lead < 5; lead++) {
          // 4 px tail, tip sparkles
          final double tx = rx - (bx - lx) * 0.05 * lead;
          final double ty = ry + lead;
          final int itx = fxRound(tx);
          final int ity = fxRound(ty);
          if (itx >= 0 && itx < _fwCols && ity >= 0 && ity < _fwRows) {
            // tips die on odd frames
            if (lead < 3 || (f + lead) % 2 == 0) {
              grid[ity][itx] = true;
            }
          }
        }
      } else if (s < _fwFlash) {
        final int ix = fxRound(bx);
        final int iy = fxRound(by);
        for (final (dr, dc) in
            <(int, int)>[(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]) {
          if (iy + dr >= 0 &&
              iy + dr < _fwRows &&
              ix + dc >= 0 &&
              ix + dc < _fwCols) {
            grid[iy + dr][ix + dc] = true;
          }
        }
      } else {
        // bloom: TALL ellipse (portrait) + gravity droop
        final double bp = (s - _fwFlash) / (1.0 - _fwFlash);
        final double rad = 0.9 + bp * (cap - 0.9);
        final double droop = 2.4 * bp * bp;
        for (int k_ = 0; k_ < spokes; k_++) {
          final double ang = (2 * math.pi * k_ / spokes) + 0.15;
          final double sx = bx + math.cos(ang) * rad;
          final double sy = by + math.sin(ang) * rad * 1.30 + droop;
          final int ix = fxRound(sx);
          final int iy = fxRound(sy);
          if (ix >= 0 && ix < _fwCols && iy >= 0 && iy < _fwRows) {
            if (bp < 0.55 || ((f + k_) % 2 == 0)) {
              grid[iy][ix] = true;
            }
          }
          if (bp < 0.45) {
            // inner ray keeps the ring solid
            final int ix2 = fxRound(bx + math.cos(ang) * rad * 0.52);
            final int iy2 =
                fxRound(by + math.sin(ang) * rad * 0.52 * 1.30 + droop * 0.5);
            if (ix2 >= 0 && ix2 < _fwCols && iy2 >= 0 && iy2 < _fwRows) {
              grid[iy2][ix2] = true;
            }
          }
        }
      }
    }

    // night art LAST: rockets/embers hide BEHIND the skyline
    for (int c = 0; c < _fwCols; c++) {
      grid[_fwGround][c] = true;
    }
    for (final (r, c) in _fwBumps) {
      grid[r][c] = true;
    }

    frames.add(_transposePortrait(grid));
  }
  return frames;
}

/// Physical (rows, cols) -> (cols, rows) layout: `grid.T` in Python.
List<List<bool>> _transposePortrait(List<List<bool>> grid) {
  final int rows = grid.length;
  final int cols = grid[0].length;
  return List<List<bool>>.generate(
      cols, (int c) => List<bool>.generate(rows, (int r) => grid[r][c]));
}