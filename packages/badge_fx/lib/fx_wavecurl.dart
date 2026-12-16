import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_wavecurl` — breaking-wave crest that travels
/// left to right with a stipple body, drifting glints and a curling lip.
/// Pure math (deterministic), no RNG.
///
List<List<List<bool>>> fxWavecurl({required int nFrames, String? text}) {
  final List<List<List<bool>>> fr = <List<List<bool>>>[];
  final int n = nFrames;
  // 2/3 of the reviewed 4x (user cap). Seam-valid candidates <= 2.667 are
  // only k=2: phase needs 2k integer, the stiff stipple needs 12k%4==0, and
  // sin(x*0.5 - t*5) needs 5k integer - 2.5/2.67 all break at least one,
  // k=3 would exceed the cap. k=2 doubles every stage budget (60f cycles),
  // so the lip/glint floors gain headroom.
  const int speedMult = 2;
  for (int f = 0; f < n; f++) {
    final double t = 2 * math.pi * f * speedMult / n;
    // int(round((f / n) * 12)) — moving stipple light. 12*k stays integer.
    final int stiff = fxRound((f * speedMult / n) * 12);
    // phase = (2f/n)%1.0 — 2 break cycles per loop (2k at speed > 1).
    final double phase = (2 * f * speedMult / n) % 1.0;
    final List<List<bool>> g =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final double xc = -8 + (_wPhys + 16) * phase; // break travels L->R
    final double a = 4.2 * math.sin(math.pi * math.min(phase * 1.4, 1.0));
    final double curl = math.max(0.0, (phase - 0.45)) * 4.0;
    for (int x = 0; x < _wPhys; x++) {
      final double base = 6.6 - 0.7 * math.sin(x * 0.5 - t * 5);
      final double h = a * math.exp(-_sq((x - xc) / 5.5));
      // int(round(base - h)); ri = max(0, min(H - 1, rij))
      int ri = fxRound(base - h);
      if (ri < 0) {
        ri = 0;
      } else if (ri > _h - 1) {
        ri = _h - 1;
      }
      g[ri][x] = true;
      if (ri + 1 < _h) {
        g[ri + 1][x] = true;
      }
      for (int r = ri + 2; r < _h; r++) {
        // ((x - stiff + r * 2) % 4) == 0  — Python floor modulo.
        if (fxMod(x - stiff + r * 2, 4) == 0) {
          g[r][x] = true;
        }
      }
      if ((f + x * 3) % 5 == 0) {
        // rr = ri + 3 + ((x + f) // 7) % 4
        final int rr = ri + 3 + ((x + f) ~/ 7) % 4;
        if (rr < _h && rr < ri + 7) {
          g[rr][x] = true;
        }
      }
    }
    if (curl > 0.3) {
      final int lx = (xc + 4 + curl).toInt(); // int() truncates toward zero
      final int ly = (6.6 - a * 0.8).toInt();
      // Lip floor: curl.toInt() (=floor) gated the signature lip away at
      // 4x (only 4 frames/cycle). fxRound raises the threshold to curl>=0.5,
      // which lands on phase>=0.575 = f%15 in 9..14 -> 6 contiguous frames.
      for (int k = 0; k < fxRound(curl); k++) {
        final int x2 = lx - k;
        final int yy = ly - 1 - k ~/ 2;
        if (x2 >= 0 && x2 < _wPhys && yy >= 0 && yy < _h) {
          g[yy][x2] = true;
        }
      }
      for (final int k in const <int>[2, 4, 6, 8]) {
        final int x2 = (xc + 5 + k).toInt();
        if (x2 >= 0 && x2 < _wPhys && ly - 1 < _h) {
          // Absolute f, NOT scaled: row-double twinkle (2 on/2 off = 3.75Hz).
          // Scaling it into narrative time either aliases to a constant (k even
          // => always on) or strobes. Texture, not narrative - keep wall-clock.
          if ((f ~/ 2 + k) % 2 == 0) {
            g[math.max(0, ly - 1)][x2] = true;
          }
          if ((f ~/ 3 + k) % 2 == 1 && ly - 2 >= 0) {
            g[ly - 2][x2] = true;
          }
        }
      }
    }
    fr.add(g);
  }
  return fr;
}

/// `((x) ** 2)` for a double — exact square, as NumPy/CPython evaluate
/// `z ** 2`.
double _sq(double z) => z * z;