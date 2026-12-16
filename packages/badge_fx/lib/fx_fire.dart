import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor: result always in `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Effect helper `fx_fire` — licking S-curved flame tongues with a
/// glowing ember bed and rising sparks.
///
/// All randomness goes through a single `random.Random(3838)` consumed in
/// Python call order (tongues first, then sparks).
List<List<List<bool>>> fxFire({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(3838);
  const int nTongues = 10;

  // tongues: (bx0, p1, p2, c1, c2) — four RNG draws per tongue.
  final List<(double, double, double, int, int)> tongues =
      List<(double, double, double, int, int)>.generate(
    nTongues,
    (int k) => (
      2.0 + k * 4.3,
      rng.uniform(0, 2 * math.pi),
      rng.uniform(0, 2 * math.pi),
      rng.choice(const <int>[2, 3]),
      rng.choice(const <int>[3, 4]),
    ),
  );

  // sparks: (x0, p0, cycles, sway_amp, sway_phase) — five RNG draws each.
  final List<(double, double, int, double, double)> sparks =
      List<(double, double, int, double, double)>.generate(
    13,
    (_) => (
      rng.uniform(2, (_wPhys - 3).toDouble()),
      rng.random(),
      rng.choice(const <int>[2, 3]),
      rng.uniform(0.8, 1.8),
      rng.uniform(0, 2 * math.pi),
    ),
  );

  // Playback speedup: every time term in this effect is periodic in t (2*pi)
  // or u (wraps), so scaling both by an INTEGER keeps the loop's seam intact
  // while the flame bed, tongue sway and rising sparks all advance faster.
  const int speedMult = 2;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames * speedMult;
    final double u = f / nFrames * speedMult;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    // Glowing coal/fire bed along the bottom row with subtle breathing
    // flickers.
    for (int c = 0; c < _wPhys; c++) {
      if (math.sin(c * 0.85 + t * 3) > -0.75) {
        grid[_h - 1][c] = true;
      }
    }

    // Distinct tapering, swaying flame tongues (shifted 1 row lower).
    for (final (double bx0, double p1, double p2, int c1, int c2) in tongues) {
      final double bx = bx0 + 0.7 * math.sin(t * 2 + p1);
      double tipY = 3.7 + 1.45 * math.sin(t * c1 + p1) +
          0.70 * math.cos(t * c2 + p2);
      tipY = math.max(2.0, math.min(6.8, tipY));
      final int rTop = fxRound(tipY); // int(round(tip_y))
      final double span = math.max(1.0, (_h - 1) - tipY);

      for (int r = rTop; r < _h; r++) {
        final double hFrac = math.max(0.0, (r - tipY) / span);
        final double sway =
            1.35 * (1.0 - hFrac) * math.sin(r * 0.82 + t * 3 + p2);
        final double cx = bx + sway;
        final double halfW = 0.35 + 2.15 * math.pow(hFrac, 1.15).toDouble();
        final int cStart = math.max(0, fxRound(cx - halfW));
        final int cEnd = math.min(_wPhys - 1, fxRound(cx + halfW));
        // grid[r, c_start:c_end + 1] = True — empty when cStart > cEnd.
        for (int c = cStart; c <= cEnd && c >= 0; c++) {
          if (c < _wPhys) {
            grid[r][c] = true;
          }
        }
      }
    }

    // Rising sparks detaching from flame tips into the upper headroom.
    for (int idx = 0; idx < sparks.length; idx++) {
      final (double x0, double p0, int cycles, double swayAmp,
              double swayPhase) =
          sparks[idx];
      final double age = _wrap(u * cycles + p0, 1.0);
      final double sy = 6.8 - age * 7.6;
      if (sy >= 0.0 && sy <= 6.2 && age < 0.90) {
        final double sx =
            _wrap(x0 + swayAmp * math.sin(age * 4 * math.pi + swayPhase),
                _wPhys.toDouble());
        final int ix = fxRound(sx) % _wPhys; // int(round(sx)) % W_PHYS
        final int iy = fxRound(sy);
        if (age < 0.68 || ((f + idx) % 2 == 0)) {
          grid[iy][ix] = true;
        }
      }
    }

    frames.add(grid);
  }
  return frames;
}