import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor — `(d - advance) % PERIOD`
/// starts negative for large `advance`, so wrap into `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// `math.hypot(dx, dy)` from CPython's libm differs from `sqrt(a*a + b*b)` by
/// up to 1 ULP on some inputs — the port uses the plain square-root form, which
/// was verified (see `test/generated_fx_batch_e_test.dart`) to produce the
/// identical lit/unlit decisions for every cell of this effect.
double _hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

/// Port of `led_badge.py::fx_signal` — slim transmission tower: narrow lattice
/// mast (nearly parallel legs), blinking beacon, expanding elliptical wave
/// arcs passing BEHIND it.
///
/// Reference: the full `fx_signal` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxSignal({required int nFrames, String? text}) {
  const double ax = 21.5, ay = 2.0;
  const double period = 9.0, head = 1.5;
  const double advance = 8 * period;
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> g =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final double adv = advance * f / nFrames;
    for (int yy = 0; yy < _h - 1; yy++) {
      for (int xx = 0; xx < _wPhys; xx++) {
        final double dx = xx - ax;
        final double dy = (yy - ay) * 1.55;
        final double d = _hypot(dx, dy);
        if (d >= 5.0 && d <= 26.0 && _wrap(d - adv, period) < head) {
          g[yy][xx] = true;
        }
      }
    }
    // slim mast over the waves; interior cleared so pulses never show through
    for (int y = 2; y < _h; y++) {
      final double sp = _spreadAt(y);
      final int xl = fxRound(ax - sp), xr = fxRound(ax + sp);
      if (y >= 4) {
        for (int x = xl; x <= xr; x++) {
          g[y][x] = false;
        }
      }
      g[y][xl] = true;
      g[y][xr] = true;
      if (y == 5 || y == 7 || y == 9) {
        for (int x = xl + 1; x < xr; x++) {
          g[y][x] = (x % 2 == 0);
        }
      }
    }
    // base pads
    final double spB = _spreadAt(_h - 1);
    final int xlB = fxRound(ax - spB), xrB = fxRound(ax + spB);
    g[_h - 1][xlB - 1] = true;
    g[_h - 1][xlB] = true;
    g[_h - 1][xrB] = true;
    g[_h - 1][xrB + 1] = true;
    // base shield: no arc pixels weld onto the lower mast
    for (final int y in const <int>[8, 9]) {
      final double sp = _spreadAt(y);
      final int xl = fxRound(ax - sp), xr = fxRound(ax + sp);
      for (int c = xl - 2; c < xl; c++) {
        if (c >= 0) {
          g[y][c] = false;
        }
      }
      for (int c = xr + 1; c < xr + 3; c++) {
        if (c < _wPhys) {
          g[y][c] = false;
        }
      }
    }
    // beacon painted last
    if ((f ~/ 2) % 2 == 0) {
      g[1][ax.toInt()] = true; // int(ax)
      g[0][ax.toInt()] = true;
    }
    frames.add(g);
  }
  return frames;
}

/// Python's local `spread_at(y)` helper inside `fx_signal`.
double _spreadAt(int y) => 1.5 + 2.5 * ((y - 2) / (_h - 1 - 2));