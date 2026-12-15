import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor — `(d - advance - seg) % P`
/// starts negative (early distances against a grown `advance`), so the result
/// is wrapped into `[0, mod)` like CPython's float `%`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_raypulse` — eight warp rays firing dashes outward
/// from a dark vanishing point.
///
/// Reference: the full `fx_raypulse` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxRaypulse({required int nFrames, String? text}) {
  const int rays = 8;
  const double period = 12.0, advanceStep = 132.0, head = 6.0;
  const double r0 = 5.0, step = 0.5;
  const int samples = 60;
  final double aspect = 1.4 * (_h - 1) / (_wPhys - 1);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final double cx = 21.5 + 1.5 * math.sin(t);
    final double cy = 5.0 + 0.4 * math.cos(t * 2);
    final double advance = advanceStep * f / nFrames;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int i = 0; i < rays; i++) {
      final double ang = 2 * math.pi * (i + 0.5) / rays; // half-sector rays
      final double ux = math.cos(ang), uy = math.sin(ang);
      for (int s = 0; s < samples; s++) {
        final double d = s * step;
        final int x = fxRound(cx + ux * (r0 + d));
        final int y = fxRound(cy + uy * (r0 + d) * aspect);
        if (!(x >= 0 && x < _wPhys && y >= 0 && y < _h)) {
          break; // ray left the panel
        }
        if (_wrap(d - advance - i * period / 4, period) < head) {
          grid[y][x] = true;
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}