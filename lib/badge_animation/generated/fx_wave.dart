import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_wave` — rolling surf: a rippling swell travels
/// left to right, stipple noise lives only in the bottom rows, and the wave
/// detonates into a breakdown fizz slightly early. Pure math (deterministic
/// index arithmetic), no RNG.
///
/// Reference: the full `fx_wave` body in `custom-animations/led_badge.py`
/// (`NOISE = 2`).
List<List<List<bool>>> fxWave({required int nFrames, String? text}) {
  const int noise = 2; // NOISE = 2 in the Python source
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final int stiff =
        fxRound((f / nFrames) * 12); // int(round((f / n_frames) * 12))
    final double life = (3 * f / nFrames) % 1.0; // (3 * f / n_frames) % 1.0
    final double xc = -6.0 + (_wPhys + 6.0) * life;
    final double ampVar = 4.9 + 0.35 * math.sin(t * 2);
    final double offVar = 0.4 * math.sin(t * 1);
    final double sinPiLife = math.sin(math.pi * life);
    // A = amp_var * (math.sin(math.pi * life) ** 0.6)
    final double a = ampVar * math.pow(sinPiLife, 0.6).toDouble();

    final List<List<bool>> grid = List.generate(
        _h, (_) => List<bool>.filled(_wPhys, false));

    for (int x = 0; x < _wPhys; x++) {
      final double b = 6.0 + offVar - 0.7 * math.sin(x * 0.5 - t * 5);
      final double q = (x - xc) / 5.5;
      // h = A * math.exp(-(((x - xc) / 5.5) ** 2))
      final double h = a * math.exp(-math.pow(q, 2).toDouble());
      int ri = fxRound(b - h); // int(round(b - h)) — ties-to-even
      // max(0, min(H - NOISE - 2, ri))
      ri = math.max(0, math.min(_h - noise - 2, ri));
      grid[ri][x] = true;
      if (ri + 1 < _h) {
        grid[ri + 1][x] = true;
      }
    }

    // Stipple noise texture: rows 9,10 ONLY.
    for (int r = _h - noise; r < _h; r++) {
      for (int x = 0; x < _wPhys; x++) {
        if (fxMod(x - stiff + r * 2, 4) == 0) {
          grid[r][x] = true;
        }
      }
    }

    // Breakdown (starts early): if 0.66 < life < 0.94
    if (0.66 < life && life < 0.94) {
      final double k = (life - 0.66) / 0.28;
      final int top = math.max(
          2, (6.0 + offVar - a * math.sin(math.pi * life)).toInt());
      final int xxStart = math.max(0, xc.toInt() - 5);
      final int yyEnd = math.min(
          _h - noise, top + 3 + (2 * k).toInt()); // int(2 * k) truncates
      final int fizz = 1 + (3 * k).toInt();
      for (int xx = xxStart; xx < _wPhys; xx++) {
        for (int yy = top; yy < yyEnd; yy++) {
          if (fxMod(xx * 7 + yy * 3 + f * 3, 5) < fizz) {
            grid[yy][xx] = true;
          }
        }
      }
    }

    frames.add(grid);
  }
  return frames;
}