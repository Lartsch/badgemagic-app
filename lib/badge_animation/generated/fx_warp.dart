import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor: the result is always in
/// `[0, mod)` even for a negative dividend (Dart's `%` follows the sign of
/// the dividend for ints; normalize defensively anyway).
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_warp` — hyperspace vector speed-lines with
/// periodic ray phases (100% seamless).
///
/// Reference: the full `fx_warp` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxWarp({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(101);
  // rays = [(rng.uniform(0, 2 * math.pi), rng.random(), rng.choice([1, 2, 3]))
  //         for _ in range(30)]
  final List<(double, double, int)> rays = List<(double, double, int)>.generate(
    30,
    (_) => (
      rng.uniform(0, 2 * math.pi),
      rng.random(),
      rng.choice(const <int>[1, 2, 3]),
    ),
  );

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final double u = f / nFrames;
    final double vx = 21.5 + 8.0 * math.sin(t);
    final double vy = 5.0 + 2.2 * math.cos(t * 2);

    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    for (final (double angle, double p0, int cycles) in rays) {
      final double p = _wrap(p0 + u * cycles, 1.0);
      final double dist1 = p * 26.0;
      final double dist0 = math.max(0.0, (p - 0.16) * 26.0);
      final int steps = math.max(2, (dist1 - dist0).toInt() + 1);
      final int denom = math.max(1, steps - 1);
      for (int sI = 0; sI < steps; sI++) {
        final double d =
            dist0 + (dist1 - dist0) * (sI / denom); // s_i / max(1, steps - 1)
        final int px = fxRound(vx + math.cos(angle) * d);
        final int py = fxRound(vy + math.sin(angle) * d * 0.55);
        if (px >= 0 && px < _wPhys && py >= 0 && py < _h) {
          grid[py][px] = true;
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}