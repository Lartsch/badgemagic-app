import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Bresenham line segment clipped to (H, W_PHYS) — `draw_line` verbatim
/// (endpoints via Python's `round()`, ties-to-even).
void _drawLine(List<List<bool>> grid, double x0, double y0, double x1,
    double y1) {
  int x = fxRound(x0);
  int y = fxRound(y0);
  final int xEnd = fxRound(x1);
  final int yEnd = fxRound(y1);
  final int dx = (xEnd - x).abs();
  final int dy = (yEnd - y).abs();
  final int sx = x < xEnd ? 1 : -1;
  final int sy = y < yEnd ? 1 : -1;
  int err = dx - dy;
  while (true) {
    if (x >= 0 && x < _wPhys && y >= 0 && y < _h) {
      grid[y][x] = true;
    }
    if (x == xEnd && y == yEnd) break;
    final int e2 = 2 * err;
    if (e2 > -dy) {
      err -= dy;
      x += sx;
    }
    if (e2 < dx) {
      err += dx;
      y += sy;
    }
  }
}

/// Port of `led_badge.py::fx_newton` — 5-ball Newton's cradle pendulum
/// simulation (integer swing count per loop, seamless). Pure math
/// (deterministic), no RNG.
List<List<List<bool>>> fxNewton({required int nFrames, String? text}) {
  const List<int> pivots = <int>[13, 17, 21, 25, 29];
  const double length = 8.2;
  const int swings = 4; // swing cycles per loop
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * swings * f / nFrames;
    final double swing = math.sin(t);
    final double leftAng = swing < 0 ? swing * 0.72 : 0.0;
    final double rightAng = swing > 0 ? swing * 0.72 : 0.0;

    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int c = 11; c < 32; c++) {
      grid[0][c] = true; // grid[0, 11:32] = True
    }

    for (int idx = 0; idx < pivots.length; idx++) {
      final int px = pivots[idx];
      final double ang = idx == 0
          ? leftAng
          : (idx == 4 ? rightAng : 0.0);
      final double bx = px + math.sin(ang) * length;
      final double by = 1.0 + math.cos(ang) * length;
      _drawLine(grid, px.toDouble(), 1.0, bx, by);

      final int ix = fxRound(bx);
      final int iy = fxRound(by);
      for (int dr = 0; dr <= 1; dr++) {
        for (int dc = 0; dc <= 1; dc++) {
          final int yy = iy + dr;
          final int xx = ix + dc;
          if (yy >= 0 && yy < _h && xx >= 0 && xx < _wPhys) {
            grid[yy][xx] = true;
          }
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}