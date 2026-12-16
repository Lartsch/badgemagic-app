import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Streak lag: the trail is the star's path over this much depth travel.
const double _sfLag = 0.021;

/// Python `%` on a double with a positive divisor — `(u - lag) % 1.0` can
/// start negative, so wrap the result into `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_starfield2` — 3D perspective warp starfield:
/// 40 centre-origin polar rays off one vanishing point, depth ramp
/// `w = 1.036 + 29 * p**1.3`, quarter-path streaks, 2px dash past 14 px.
///
/// Reference: the full `fx_starfield2` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxStarfield2({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(42);
  final List<(double, double, double, double, int)> stars =
      <(double, double, double, double, int)>[];
  for (int i = 0; i < 40; i++) {
    final double ang = 2 * math.pi * i / 40.0 + rng.uniform(-0.04, 0.04);
    final double rb = 1.3 + rng.random() * 0.4;
    final double p0 =
        _wrap(i / 40.0 + rng.uniform(-0.012, 0.012), 1.0);
    stars.add((
      math.cos(ang),
      math.sin(ang),
      rb,
      p0,
      const <int>[1, 2, 2][i % 3],
    ));
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final double u = f / nFrames;
    for (final (double ux0, double uy0, double rb, double p0, int cycles)
        in stars) {
      final double p = _wrap(p0 + u * cycles, 1.0);
      final double w = 1.036 + 29.0 * math.pow(p, 1.3).toDouble();
      // radius clamped to 0 inside the origin px: drawn ON pixel until then
      final double rc = math.max(0.0, rb * w - 1.45);
      final double sx = 21.5 + ux0 * rc;
      final double sy = 5.0 + uy0 * rc;

      final double pp = _wrap(p0 + (u - _sfLag) * cycles, 1.0);
      if (pp < p) {
        // streak: a third-of-life leap behind the head
        final double wpp = 1.036 + 29.0 * math.pow(pp, 1.3).toDouble();
        final double rcp = math.max(0.0, rb * wpp - 1.45);
        final double qx = 21.5 + ux0 * rcp;
        final double qy = 5.0 + uy0 * rcp;
        final double ddx = sx - qx, ddy = sy - qy;
        final int sk = math.min(6, math.max(1, math.sqrt(ddx * ddx + ddy * ddy).ceil()));
        for (int si = 1; si <= sk; si++) {
          final int ix = fxRound(qx + (sx - qx) * si / sk);
          final int iy = fxRound(qy + (sy - qy) * si / sk);
          if (ix >= 0 && ix < _wPhys && iy >= 0 && iy < _h) {
            grid[iy][ix] = true;
          }
        }
      }

      final int ix = fxRound(sx);
      final int iy = fxRound(sy);
      if (ix >= 0 && ix < _wPhys && iy >= 0 && iy < _h) {
        grid[iy][ix] = true; // dot
        if (math.sqrt(math.pow(sx - 21.5, 2).toDouble() +
                math.pow(sy - 5.0, 2).toDouble()) >=
            14.0) {
          // size step: second pixel on the OUTWARD side of the ray
          final int gx = (sx - 21.5).abs() >= (sy - 5.0).abs()
              ? ix + (sx > 21.5 ? 1 : -1)
              : ix;
          final int gy = (sy - 5.0).abs() > (sx - 21.5).abs()
              ? iy + (sy > 5.0 ? 1 : -1)
              : iy;
          if (gx >= 0 && gx < _wPhys && gy >= 0 && gy < _h) {
            grid[gy][gx] = true;
          }
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}