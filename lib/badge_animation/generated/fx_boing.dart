import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_boing` — ball slams back and forth across the
/// panel, squashing flat on impact, stretching in flight; floor line + dent
/// + starburst. 4 returns per loop. Pure math, no RNG.
///
/// Reference: the full `fx_boing` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxBoing({required int nFrames, String? text}) {
  const int b = 4;
  const double left = 5.0;
  const double right = 38.0;
  const double ground = 9.0;
  const double top = 2.0;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double cycles = b * f / nFrames;
    final double t = cycles - cycles.floorToDouble(); // _frac(B * f / n)
    final int k = cycles.toInt() % b; // int(B * f / n) % B
    final bool back = k % 2 == 1;

    final List<List<bool>> g =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    final double x = back
        ? right - (right - left) * t
        : left + (right - left) * t;
    double y = ground - (ground - top) * 4 * t * (1 - t);
    final double dist = math.min(t, 1 - t);

    late final double rx;
    late final double ry;
    if (dist < 0.12) {
      // squash on impact
      rx = 4.0;
      ry = 1.0;
      y = ground;
    } else if (t > 0.30 && t < 0.70) {
      // stretch at apex
      rx = 1.5;
      ry = 3.0;
    } else {
      rx = 2.6;
      ry = 2.6;
    }
    _outline(g, x, y, rx, ry);

    // face on the ball: eyes swap sides on direction change
    final int ey = fxRound(y) - 1;
    final int exBase = fxRound(x);
    for (final int ex in <int>[exBase + 1, exBase - 1]) {
      if (ey >= 0 && ey < _h && ex >= 0 && ex < _wPhys) {
        g[ey][ex] = true;
      }
    }

    if (dist < 0.12) {
      // ground ONLY on impact — scuff line (row int(ground) + 1 = 10)
      final int xxFrom = math.max(0, (x - 7).toInt()); // int() truncates
      final int xxTo = math.min(_wPhys, (x + 8).toInt());
      for (int xx = xxFrom; xx < xxTo; xx++) {
        g[ground.toInt() + 1][xx] = true;
      }

      // starburst + floor dent
      final double p = 1 - dist / 0.12;
      final double len = 2 + 3 * p;
      for (int i = 0; i < 6; i++) {
        final double th = math.pi * i / 5;
        final double x1 =
            x + (rx + 1) * math.cos(th) * (back ? -1 : 1);
        final double y1 = ground - math.sin(th).abs() * (2 + len * p);
        _drawLine(g, x, y, x1, y1);
      }
      _drawLine(g, x - 3, ground + 2, x + 3, ground + 2);
    }

    frames.add(g);
  }
  return frames;
}

/// Port of `led_badge.py::outline` — 129-point ellipse sampled on a 128-seg
/// circle, stroked as line segments between consecutive samples.
void _outline(
    List<List<bool>> g, double cx, double cy, double rx, double ry) {
  int prevX = 0;
  int prevY = 0;
  bool hasPrev = false;
  for (int i = 0; i < 129; i++) {
    final double th = 2 * math.pi * i / 128;
    final int x = fxRound(cx + rx * math.cos(th));
    final int y = fxRound(cy + ry * math.sin(th));
    if (hasPrev && y >= 0 && y < _h && prevY >= 0 && prevY < _h) {
      _drawLine(g, prevX, prevY, x, y);
    }
    prevX = x;
    prevY = y;
    hasPrev = true;
  }
}

/// Port of `led_badge.py::draw_line` — Bresenham line segment clipped to
/// (H, W_PHYS). Inputs are rounded with Python's ties-to-even rule.
void _drawLine(List<List<bool>> grid, num x0, num y0, num x1, num y1) {
  int ix0 = fxRound(x0.toDouble());
  int iy0 = fxRound(y0.toDouble());
  final int ix1 = fxRound(x1.toDouble());
  final int iy1 = fxRound(y1.toDouble());
  final int dx = (ix1 - ix0).abs();
  final int dy = (iy1 - iy0).abs();
  final int sx = ix0 < ix1 ? 1 : -1;
  final int sy = iy0 < iy1 ? 1 : -1;
  int err = dx - dy;
  while (true) {
    if (ix0 >= 0 && ix0 < _wPhys && iy0 >= 0 && iy0 < _h) {
      grid[iy0][ix0] = true;
    }
    if (ix0 == ix1 && iy0 == iy1) break;
    final int e2 = 2 * err;
    if (e2 > -dy) {
      err -= dy;
      ix0 += sx;
    }
    if (e2 < dx) {
      err += dx;
      iy0 += sy;
    }
  }
}