import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_flythrough` — occlusion-order fly-through:
/// contour rings born at the portal edge sweep outward off the panel while
/// four fixed corridor walls converge on a dark portal. Pure math, no RNG.
///
/// Reference: the `fx_flythrough` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxFlythrough({required int nFrames, String? text}) {
  // normalized ellipse: panel half extents
  const double aspectX = 22.0;
  const double aspectY = 5.5;
  const double hx = 6.2; // wall launch point (matches hole edge)
  const double hy = 1.6;
  const double holeR = 0.28;
  const double h0 = 0.30;
  const double gx = 4.5;
  const int kRings = 3;
  const int traversals = 4;
  const double band = 1.34;
  final double cx = (_wPhys - 1) / 2.0;
  final double cy = (_h - 1) / 2.0;

  double rad(num x, num y) {
    final double dx = (x.toDouble() - cx) / aspectX;
    final double dy = (y.toDouble() - cy) / aspectY;
    return math.sqrt(dx * dx + dy * dy);
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    // far layer: four corridor walls -> panel corners
    for (final int sx1 in <int>[-1, 1]) {
      for (final int sy1 in <int>[-1, 1]) {
        _drawLine(
          grid,
          cx + sx1 * hx,
          cy + sy1 * hy,
          cx + sx1 * (_wPhys - 1) / 2.0,
          cy + sy1 * (_h - 1) / 2.0,
        );
      }
    }

    // near layer: rings far -> near; band erases, rim paints
    final List<double> ringRadii = <double>[];
    for (int k = 0; k < kRings; k++) {
      final double phase =
          (traversals * f / nFrames + k / kRings) % 1.0;
      ringRadii.add(h0 * math.pow(gx, phase).toDouble());
    }
    ringRadii.sort();
    for (final double h in ringRadii) {
      final double b0 = h;
      final double b1 = h * band + 0.04 * h * h;
      for (int y = 0; y < _h; y++) {
        for (int x = 0; x < _wPhys; x++) {
          final double r = rad(x, y);
          if (r >= b0 && r < b1) {
            grid[y][x] = false; // nearer ring covers what's behind
          }
        }
      }
      for (int i = 0; i < 96; i++) {
        // rim: sampled ellipse outline
        final double th = 2 * math.pi * i / 96;
        final int xi = fxRound(cx + aspectX * h * math.cos(th));
        final int yi = fxRound(cy + aspectY * h * math.sin(th));
        if (xi >= 0 && xi < _wPhys && yi >= 0 && yi < _h) {
          grid[yi][xi] = true;
        }
      }
    }

    for (int y = 0; y < _h; y++) {
      // hard black portal, always last
      for (int x = 0; x < _wPhys; x++) {
        if (rad(x, y) < holeR) {
          grid[y][x] = false;
        }
      }
    }

    frames.add(grid);
  }
  return frames;
}

/// Bresenham line segment clipped to (H, W_PHYS), mirroring
/// `led_badge.py::draw_line`.
void _drawLine(List<List<bool>> grid, double x0r, double y0r, double x1r,
    double y1r) {
  int x0 = fxRound(x0r);
  int y0 = fxRound(y0r);
  final int x1 = fxRound(x1r);
  final int y1 = fxRound(y1r);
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