import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python's module-level `_frac(t)`: the fractional part, always in `[0, 1)`.
double _frac(double t) => t - t.floorToDouble();

/// Python's module-level `draw_line(grid, x0, y0, x1, y1)` — Bresenham line
/// segment clipped to (H, W_PHYS), both endpoints through Python `round()`.
void _drawLine(List<List<bool>> grid, double x0, double y0, double x1,
    double y1) {
  int a = fxRound(x0), b = fxRound(y0);
  final int xe = fxRound(x1), ye = fxRound(y1);
  final int dx = (xe - a).abs();
  final int dy = (ye - b).abs();
  final int sx = a < xe ? 1 : -1;
  final int sy = b < ye ? 1 : -1;
  int err = dx - dy;
  while (true) {
    if (a >= 0 && a < _wPhys && b >= 0 && b < _h) {
      grid[b][a] = true;
    }
    if (a == xe && b == ye) {
      break;
    }
    final int e2 = 2 * err;
    if (e2 > -dy) {
      err -= dy;
      a += sx;
    }
    if (e2 < dx) {
      err += dx;
      b += sy;
    }
  }
}

/// Python's module-level `outline(g, cx, cy, rx, ry)` — 128-segment ellipse
/// stroke, each consecutive sample pair joined with `draw_line`.
void _outline(List<List<bool>> g, double cx, double cy, double rx, double ry) {
  int? prevX, prevY;
  for (int i = 0; i < 129; i++) {
    final double th = 2 * math.pi * i / 128;
    final int x = fxRound(cx + rx * math.cos(th));
    final int y = fxRound(cy + ry * math.sin(th));
    if (prevX != null &&
        prevY != null &&
        y >= 0 &&
        y < _h &&
        prevY >= 0 &&
        prevY < _h) {
      _drawLine(g, prevX.toDouble(), prevY.toDouble(), x.toDouble(),
          y.toDouble()); // stroke, not dotted path
    }
    prevX = x;
    prevY = y;
  }
}

/// Port of `led_badge.py::fx_splat` — a fly rattles against the corner 3 times
/// (cartoon buildup), SPLATS into an 8-ray star, then lies there with curled
/// legs wiggling + dizzy stars.
///
/// Reference: the full `fx_splat` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxSplat({required int nFrames, String? text}) {
  const int segCount = 3;
  const List<(int, int)> corners = <(int, int)>[(41, 2), (2, 2), (41, 8)];
  const List<(int, int)> starts = <(int, int)>[(8, 8), (35, 8), (8, 3)];
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final int seg = (segCount * f ~/ nFrames) % segCount;
    final double t = _frac(segCount * f / nFrames);
    final List<List<bool>> g =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final (int tx, int ty) = corners[seg];
    final (int sx, int sy) = starts[seg];
    final int dirx = tx > sx ? 1 : -1;
    if (t < 0.50) {
      // accelerating buzz
      final double p = math.pow(t / 0.50, 1.7).toDouble();
      final double jitter = 1.1 * math.sin(p * 26);
      final double x = sx + (tx - sx) * p;
      final double y = sy + (ty - sy) * p + jitter * (1 - p);
      final int xi = fxRound(x), yi = fxRound(y);
      _outline(g, xi.toDouble(), yi.toDouble(), 1.8, 1.2); // rounded fat body
      g[math.min(_h - 1, yi)][math.min(_wPhys - 1, xi + 1)] = true;
      g[math.min(_h - 1, yi - 1)][math.min(_wPhys - 1, xi + 2)] = true; // head
      final int wing = (f ~/ 2) % 2;
      final List<(int, int)> wings = wing != 0
          ? const <(int, int)>[(-2, -2), (2, -2)]
          : const <(int, int)>[(-3, -1), (3, 1)];
      for (final (int dx, int dy) in wings) {
        if (xi + dx >= 0 &&
            xi + dx < _wPhys &&
            yi + dy >= 0 &&
            yi + dy < _h) {
          g[yi + dy][xi + dx] = true;
        }
      }
      for (int k = 0; k < 3; k++) {
        // 3 legs, buzzing gait
        final int xx = xi - 1 + k;
        final int yy = yi + 2 + ((k + (wing != 0 ? 1 : 0)) % 2);
        if (xx >= 0 && xx < _wPhys && yy >= 0 && yy < _h) {
          g[yy][xx] = true;
        }
      }
      for (final double kk in const <double>[0.22, 0.36, 0.50, 0.64]) {
        // dashed speed trail
        final double trail = math.max(0.0, p - kk);
        final double bx = sx + (tx - sx) * trail;
        final double by = sy + (ty - sy) * trail;
        if (bx >= 0 && bx < _wPhys && by >= 0 && by < _h) {
          g[by.toInt()][bx.toInt()] = true;
        }
      }
    } else if (t < 0.62) {
      // RATTLES (buildup)
      final int r = ((t - 0.50) / 0.04).toInt();
      final int x = math.min(
          _wPhys - 1, math.max(0, tx - dirx * (2 + r % 3)));
      final int y = math.min(_h - 1, math.max(0, ty + (r % 2 == 0 ? 1 : 0)));
      g[y][x] = true;
      for (final (int dx, int dy) in
          const <(int, int)>[(-1, 0), (1, 0), (0, -1)]) {
        final int xx = x + dx, yy = y + dy;
        if (xx >= 0 && xx < _wPhys && yy >= 0 && yy < _h) {
          g[yy][xx] = true;
        }
      }
      _drawLine(g, tx.toDouble(), ty.toDouble(), (tx - dirx).toDouble(),
          ty.toDouble()); // impact ding lines
    } else if (t < 0.74) {
      // SPLAT
      final double p = (t - 0.62) / 0.12;
      final double l = 2.0 + 4.5 * math.min(1.0, p * 1.9);
      final int x = math.min(_wPhys - 1, tx), y = math.min(_h - 1, ty);
      g[y][x] = true;
      if (p < 0.85) {
        const List<(double, double)> dirs = <(double, double)>[
          (-1, 0),
          (1, 0),
          (0, -1),
          (0, 1),
          (-.8, -.6),
          (.8, -.6),
          (-.8, .6),
          (.8, .6),
        ];
        for (final (double thx, double thy) in dirs) {
          for (final double rr in <double>[l, l + 1.2]) {
            final int xx = fxRound(x + thx * rr);
            final int yy = fxRound(y + thy * rr);
            if (xx >= 0 && xx < _wPhys && yy >= 0 && yy < _h) {
              g[yy][xx] = true;
            }
          }
        }
      }
      // slide-down smear + comic '!' (the punchline)
      final int smear = (7 * math.max(0.0, p - 0.35) / 0.65).toInt();
      final int bangCol = x + (tx > _wPhys ~/ 2 ? -1 : 1);
      for (int k = 1; k <= smear; k++) {
        final int yy = y + k, xx = bangCol;
        if (xx >= 0 && xx < _wPhys && yy >= 0 && yy < _h) {
          g[yy][xx] = true;
        }
      }
      final int bx = x + (tx > _wPhys ~/ 2 ? 6 : -6);
      if (p > 0.3 && bx >= 0 && bx < _wPhys) {
        for (int yy = math.max(0, y - 3); yy < y; yy++) {
          g[yy][bx] = true;
        }
        g[math.min(_h - 1, y + 1)][bx] = true; // bang dot
      }
    } else {
      // aftermath: legs wiggle
      final int x = math.min(_wPhys - 1, tx), y = math.min(_h - 1, ty);
      g[y][x] = true;
      final int wig = (f ~/ 3) % 3;
      for (int i = 0; i < 2; i++) {
        for (int k = 1; k < 4; k++) {
          final int yy = k <= 2 ? y - k : y - 2 + ((k + wig) % 2);
          final int xx = x - dirx * k;
          // `not (i and k > 2)` — i is 0 for the first arm, 1 for the second
          if (xx >= 0 && xx < _wPhys && yy >= 0 && yy < _h && !(i == 1 && k > 2)) {
            g[yy][xx] = true;
          }
          // Python's trailing `g[yy, xx] if 0 <= yy < H else None` inside
          // `if i and k <= 2 ...` only *reads* the cell — a no-op (the same
          // assignment already happened above) — so it is omitted here.
        }
      }
      for (final int dx in const <int>[-3, 3]) {
        final int xx = math.min(_wPhys - 1, math.max(0, x + dx));
        final int yy = y - 2 + ((f ~/ 3 + dx) % 3 == 0 ? 1 : 0);
        if (yy >= 0 && yy < _h) {
          g[yy][xx] = true;
        }
      }
      _drawLine(g, (x - dirx * 4).toDouble(), y.toDouble(),
          (x - dirx * 5).toDouble(), y.toDouble()); // wings droop
    }
    frames.add(g);
  }
  return frames;
}