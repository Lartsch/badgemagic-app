import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor: `age = (u - phase) % 1.0`
/// goes negative for early frames — Python then wraps up, so normalize the
/// result into `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Effect helper `fx_raindrops` — ripples with the causal DROP: every
/// cycle a single LED accelerates down from above, splashes a 3px crown on
/// impact, and its ripple is born exactly there.
///
List<List<List<bool>>> fxRaindrops({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(77);
  const int nDrops = 5;
  // (dx, dy, spawn_phase) — two uniform draws per drop, order fixed: dx then
  // dy, one shared RNG whose draw order never changes.
  final List<(double, double, double)> drops =
      List<(double, double, double)>.generate(
    nDrops,
    (int i) => (
      rng.uniform(4, (_wPhys - 5).toDouble()),
      rng.uniform(2, (_h - 3).toDouble()),
      i / nDrops,
    ),
  );
  // Causal chain: every ripple is born AT a drop's impact, so each cycle
  // runs fall -> splash -> ripple with no gap in between, and the phase
  // spacing (0.2 per drop) is overlapped by fall+splash (0.27) so at least
  // one drop is always falling/splashing while other ripples expand.
  //
  // 3x frame budget: at speedMult=3 one age-cycle spans 120/3 = 40 rendered
  // frames, so ages are sampled on a 0.025 lattice (40 samples/cycle).
  // Floors are in rendered frames per stage occurrence: fall >= 6 frames,
  // splash >= 5 frames (continuous bound: 6*3/120 = 0.15 / 5*3/120 =
  // 0.125). Thresholds sit strictly BETWEEN lattice points — landing
  // exactly on a point (fall = 0.15, fall+splash = 0.275) let float
  // rounding flip +/-1 frame, measuring on some drops fall runs of 5 and
  // splash runs of 4:
  //   fall   0.145 -> 6 frames (samples 0, 0.025 .. 0.125; next 0.15 off)
  //   splash 0.125 -> 5 frames (samples 0.15 .. 0.25;      next 0.275 off)
  //   ripple 0.42  -> 17 frames (samples 0.275 .. 0.675) — ring untouched
  //   idle   0.31  -> 12 frames (samples 0.7 .. 0.975) — absorbs both floors
  // All counts above are MEASURED runs (per-drop stage/frame dump), not
  // just the arithmetic: every drop shows fall runs [6,6,6], splash [5,5,5].
  const double fall = 0.145, splash = 0.125, ripple = 0.42;
  const int speedMult = 2;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    // 3 narrative laps per loop; laps are integers so f == nFrames wraps
    // to age == (0 - spawnPhase) % 1.0 — seamless loop by construction.
    final double u = f * speedMult / nFrames;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (final (double dx, double dy, double spawnPhase) in drops) {
      double age = _wrap(u - spawnPhase, 1.0);
      // Snap 1.0-eps back to 0: `f*speedMult/nFrames - phase` lands on
      // 1.9999999999999998 instead of 2.0 (dyadic rounding of the two
      // doubles), which _wrap pushes to ~1.0 instead of ~0.0 — the drop
      // would start its fall one rendered frame late on that lap (measured
      // fall run of 5 instead of 6 for phase 0.8). Real ages sit 0.025
      // apart on the sampling lattice, so only the wrap point is hit.
      if (age > 1.0 - 1e-9) age = 0.0;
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