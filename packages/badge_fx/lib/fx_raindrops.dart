import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor: `age = (u - phase) % 1.0`
/// goes negative for early frames — Python then wraps up, so normalize the
/// result into `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_raindrops` — ripples with the causal DROP: every
/// cycle a single LED accelerates down from above, splashes a 3px crown on
/// impact, and its ripple is born exactly there.
///
/// Reference: the full `fx_raindrops` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxRaindrops({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(77);
  const int nDrops = 5;
  // (dx, dy, spawn_phase) — two uniform draws per drop.
  final List<(double, double, double)> drops =
      List<(double, double, double)>.generate(
    nDrops,
    (int i) => (
      rng.uniform(4, (_wPhys - 5).toDouble()),
      rng.uniform(2, (_h - 3).toDouble()),
      i / nDrops,
    ),
  );
  const double fall = 0.07, splash = 0.05, ripple = 0.42;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nFrames;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (final (double dx, double dy, double spawnPhase) in drops) {
      final double age = _wrap(u - spawnPhase, 1.0);
      final int xi = fxRound(dx); // int(round(dx))
      final int yi = fxRound(dy); // int(round(dy))
      if (age < fall) {
        // the drop (single LED); p = age / FALL, gravity: accelerating
        final double p = age / fall;
        final int yy = fxRound(dy - 3.2 * (1 - p * p));
        if (yy >= 0 && yy < _h) {
          grid[yy][xi] = true;
        }
      } else if (age < fall + splash) {
        // impact splash crown
        grid[yi][xi] = true;
        final double k = (age - fall) / splash;
        if (yi >= 1 && k < 0.7) {
          grid[yi - 1][xi] = true;
        }
        if (k > 0.3 && yi >= 1) {
          for (final int ox in const <int>[-1, 1]) {
            if (xi + ox >= 0 && xi + ox < _wPhys) {
              grid[yi - 1][xi + ox] = true;
            }
          }
        }
      } else if (age < fall + splash + ripple) {
        // ripple, born at impact
        final double a = (age - fall - splash) / ripple;
        final double rad = a * 10.5;
        for (int y = 0; y < _h; y++) {
          for (int x = 0; x < _wPhys; x++) {
            final double ax = (x - dx) * 0.85;
            final double ay = (y - dy) * 1.35;
            final double dist = math.sqrt(ax * ax + ay * ay); // np.hypot
            if ((dist - rad).abs() < 0.48) {
              final bool on = rad <= 6.2 || (x + y) % 2 == 0;
              if (on) {
                grid[y][x] = true; // grid |= ring (existing cells stay lit)
              }
            }
          }
        }
        if (a < 0.06) {
          grid[yi][xi] = true; // drop still dimpling
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}