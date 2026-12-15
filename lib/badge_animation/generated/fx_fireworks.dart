import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// (spawn_phase, launch_x, burst_x, burst_y, n_spokes)
const List<(double, double, double, double, int)> _shells =
    <(double, double, double, double, int)>[
  (0.00, 11.0, 13.0, 2.5, 10),
  (0.33, 33.0, 31.0, 2.5, 10),
  (0.66, 21.5, 21.5, 2.2, 12),
];

/// Each shell's lifetime as a fraction of the loop (0.20 = cooldown).
const double _activeSpan = 0.54;

/// Port of `led_badge.py::fx_fireworks` — staggered rockets shooting up with
/// tails & blooming into radial starbursts. Pure math, no RNG.
///
/// Reference: the `fx_fireworks` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxFireworks({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nFrames;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    for (final (spawnPhase, lx, bx, by, nSpokes) in _shells) {
      // age = (u - spawn_phase) % 1.0  (Python float modulo: sign of
      // the divisor — Dart's `%` on doubles agrees for divisor > 0).
      final double age = (u - spawnPhase) % 1.0;
      if (age >= _activeSpan) {
        continue;
      }

      // s: 0.0 -> 1.0 across this shell's lifetime
      final double s = age / _activeSpan;

      if (s < 0.28) {
        // Stage 1: Rocket ascending with 2-pixel spark trail
        final double lp = s / 0.28;
        final double ease = 1.0 - (1.0 - lp) * (1.0 - lp);
        final double rx = lx + (bx - lx) * lp;
        // Python: ry = (H - 1) + (by - (H - 1)) * ease
        final double ry = 10.0 + (by - 10.0) * ease;
        final int ix = fxRound(rx);
        final int iy = fxRound(ry);
        if (ix >= 0 && ix < _wPhys && iy >= 0 && iy < _h) {
          grid[iy][ix] = true;
        }
        for (final int trail in <int>[1, 2]) {
          final int ty = iy + trail;
          final int tx = fxRound(rx - (bx - lx) * 0.08 * trail);
          if (tx >= 0 && tx < _wPhys && ty >= 0 && ty < _h) {
            grid[ty][tx] = true;
          }
        }
      } else if (s < 0.35) {
        // Stage 2: Crisp ignition flash at burst apex
        final int ix = fxRound(bx);
        final int iy = fxRound(by);
        for (final (dr, dc) in
            <(int, int)>[(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]) {
          if (iy + dr >= 0 && iy + dr < _h && ix + dc >= 0 && ix + dc < _wPhys) {
            grid[iy + dr][ix + dc] = true;
          }
        }
      } else {
        // Stage 3: Symmetrical radial starburst expanding & drooping under
        // gravity
        final double bp = (s - 0.35) / 0.65;
        final double rad = 1.2 + bp * 7.8;
        final double droop = 1.9 * (bp * bp);
        for (int k = 0; k < nSpokes; k++) {
          final double ang = (2 * math.pi * k / nSpokes) + 0.15;
          final double sx = bx + math.cos(ang) * rad * 1.45;
          final double sy = by + math.sin(ang) * rad * 0.62 + droop;
          final int ix = fxRound(sx);
          final int iy = fxRound(sy);
          if (ix >= 0 && ix < _wPhys && iy >= 0 && iy < _h) {
            if (bp < 0.55 || ((f + k) % 2 == 0)) {
              grid[iy][ix] = true;
            }
          }

          // Inner ray streak during early expansion so spokes read clearly
          if (bp < 0.45) {
            final int ix2 = fxRound(bx + math.cos(ang) * (rad * 0.52) * 1.45);
            final int iy2 = fxRound(by + math.sin(ang) * (rad * 0.52) * 0.62 +
                droop * 0.5);
            if (ix2 >= 0 && ix2 < _wPhys && iy2 >= 0 && iy2 < _h) {
              grid[iy2][ix2] = true;
            }
          }
        }
      }
    }

    frames.add(grid);
  }
  return frames;
}