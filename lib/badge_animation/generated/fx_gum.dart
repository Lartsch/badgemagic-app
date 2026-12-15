import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

double _frac(double t) => t - t.floorToDouble();

/// Ellipse stroke used by the bubble, mirroring `led_badge.py::outline`.
void _outline(List<List<bool>> g, double cx, double cy, double rx, double ry) {
  int? prevX;
  int? prevY;
  for (int i = 0; i < 129; i++) {
    final double th = 2 * math.pi * i / 128;
    final int x = fxRound(cx + rx * math.cos(th));
    final int y = fxRound(cy + ry * math.sin(th));
    if (prevY != null &&
        y >= 0 &&
        y < _h &&
        prevY >= 0 &&
        prevY < _h) {
      _drawLine(g, prevX!, prevY, x, y); // stroke, not dotted path
    }
    prevX = x;
    prevY = y;
  }
}

/// Port of `led_badge.py::rx_of` (constant in this revision).
double _rxOf(double p) => 0.0;

/// Port of `led_badge.py::fx_gum` — face inflates a HUGE gum bubble, the
/// FACE strains (shiver), the bubble SQUEEZES, then POP: rays + chunks +
/// broken thread, 2 gags per loop. Pure math, no RNG.
///
/// Reference: the `fx_gum` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxGum({required int nFrames, String? text}) {
  const int cycles = 2;
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = _frac(cycles * f / nFrames);
    final List<List<bool>> g =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final bool pop = t >= 0.86;
    final bool shred = t >= 0.72 && t < 0.86;
    final bool strainEyes = t >= 0.64 && t < 0.94; // X eyes while straining
    // strain while inflating (last third), shiver hard before the pop
    final bool strain = (t > 0.45) && !pop && !shred;
    final int shx = (strain && t > 0.66 && (f ~/ 2) % 2 != 0) ? 1 : 0;
    final List<int> ex = <int>[14 + shx, 21 + shx]; // wide-set eyes
    for (final int x in ex) {
      const int y = 3;
      if (strainEyes) {
        // strain: squeezed X eyes
        _drawLine(g, x - 1, y - 1, x + 1, y + 1);
        _drawLine(g, x + 1, y - 1, x - 1, y + 1);
      } else {
        g[y][x] = true;
        g[y - 1][x] = true; // tall cartoon eyes
      }
    }
    final double gx = 30.0; // mouth
    final double gy = 5.0;
    double rx = 0.0;
    double ry = 0.0;
    if (t < 0.72) {
      // inflate
      final double p = t / 0.72;
      rx = 1.0 + 7.0 * math.pow(p, 1.35).toDouble();
      ry = math.min(3.6, 0.8 + 3.4 * math.pow(p, 1.1).toDouble()).toDouble();
      rx *= 1 + 0.09 * math.sin(t * 61);
      ry *= 1 - 0.07 * math.sin(t * 61);
      _outline(g, gx, gy, rx, ry);
      final double sx = gx - rx * 0.55; // shine
      final double sy = gy - ry * 0.5;
      if (sy >= 0) {
        g[sy.toInt()][sx.toInt()] = true;
      }
      // ONE-row gum thread
      final int threadEnd = (gx - rx).toInt() - 1;
      for (int k = 14; k < threadEnd; k++) {
        if ((k + f) % 3 != 0) {
          // snapped, not smeared
          g[5][k] = true;
        }
      }
    } else if (t < 0.80) {
      // SQUEEZE before the pop
      final double p = (t - 0.72) / 0.08;
      rx = 8.4 - 2.0 * p;
      ry = 4.0 + 0.6 * p;
      _outline(g, gx, gy, rx, ry);
    } else if (t < 0.94) {
      // POP
      final double p = (t - 0.80) / 0.14;
      for (int i = 0; i < 16; i++) {
        // rays
        final double th = 2 * math.pi * i / 16;
        final double L = 3 + 5 * math.min(1, p * 1.6).toDouble();
        for (final double rr in <double>[L, L + 1.4]) {
          // Python also computes x/y here (dead values, kept for parity).
          fxRound(gx + _rxOf(p) * math.cos(th));
          fxRound(gy + 4 * math.sin(th) * (0.6 + p));
          final int xx = fxRound(gx + rr * math.cos(th) - 0);
          final int yy = fxRound(gy + rr * 0.8 * math.sin(th));
          if (xx >= 0 && xx < _wPhys && yy >= 0 && yy < _h) {
            g[yy][xx] = true;
          }
        }
      }
      for (int i = 0; i < 7; i++) {
        // sticky chunks
        final double th = 2 * math.pi * i / 7 + 0.4;
        final double rr = 6 + 6 * p;
        final int x = fxRound(gx + rr * math.cos(th));
        final int y = fxRound(gy + rr * 0.8 * math.sin(th) + 3 * p * p * (i % 2 + 1));
        if (x >= 0 && x < _wPhys && y >= 0 && y < _h) {
          g[y][x] = true;
          g[y][_wPhys - 1 < x + 1 ? _wPhys - 1 : x + 1] = true;
        }
      }
    } else {
      // aftermath: saggy thread
      final double p = (t - 0.94) / 0.06;
      final int x0 = 13 + (6 * p).toInt();
      for (int k = x0; k < x0 + 5; k++) {
        if (k < _wPhys) {
          g[5 + (k - x0) % 2][k] = true;
        }
      }
    }
    frames.add(g);
  }
  return frames;
}

/// Bresenham line segment clipped to (H, W_PHYS), mirroring
/// `led_badge.py::draw_line`.
void _drawLine(List<List<bool>> grid, num x0r, num y0r, num x1r, num y1r) {
  int x0 = fxRound(x0r.toDouble());
  int y0 = fxRound(y0r.toDouble());
  final int x1 = fxRound(x1r.toDouble());
  final int y1 = fxRound(y1r.toDouble());
  final int dx = (x1 - x0).abs();
  final int dy = (y1 - y0).abs();
  final int sx = x0 < x1 ? 1 : -1;
  final int sy = y0 < y1 ? 1 : -1;
  int err = dx - dy;
  while (true) {
    if (x0 >= 0 && x0 < _wPhys && y0 >= 0 && y0 < _h) {
      grid[y0][x0] = true;
    }
    if (x0 == x1 && y0 == y1) {
      break;
    }
    final int e2 = 2 * err;
    if (e2 > -dy) {
      err -= dy;
      x0 += sx;
    }
    if (e2 < dx) {
      err += dx;
      y0 += sy;
    }
  }
}