import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, module constants defined here (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

// newton-big = fx_newton stripped to ROPES + BALLS (ceiling bar gone -
// ropes run straight off row 0) with the user's 4x4 ball pattern:
//     .xx.          --- 4 cells wide: xx at c1,2
//     xxxx          --- full row
//     xxxx          --- full row
//     .xx.          --- rounded nubs
// Packed TOUCHING (5 x 4 = 20 cols, start c12): adjacent balls share
// a side but the .xx. notches at top/bottom keep every ball readable
// as its own bump = the user's "touching + sense of separation".
// Swing law copied verbatim from fx_newton (amp .72, 4 cycles/loop,
// balls 0 and 4 only) = same seamless motion. Rope length 8.5 = ball
// centre rests on row 8.5 (boxes flush on rows 7..10), swings lift
// the outer boxes to rows 5..8.
const int _d = 4;
const int _ball0 = 12; // rest left coordinate of ball 0
const double _len = 8.5; // rope length = rest centre height
const int _swings = 4; // swing cycles per loop (as in fx_newton)
const double _amp = 0.72; // rad

/// Bresenham line segment clipped to (H, W_PHYS) — `draw_line`
/// verbatim (endpoints via Python's `round()`, ties-to-even).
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

/// The user's ball pixel (rows 0..3 within the 4x4 box).
bool _ballOn(int r, int c) {
  if (r == 0 || r == _d - 1) return c == 1 || c == 2; // .xx.
  return c >= 0 && c < _d; // full row
}

/// Effect helper `fx_newton_big` — [LANDSCAPE] frameless Newton's
/// cradle: five user-shaped 4x4 balls packed edge-to-edge along the
/// floor, each hanging off a rope from the top edge; the two outer
/// balls swing. Pure math, no RNG.
List<List<List<bool>>> fxNewtonBig({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * _swings * f / nFrames;
    final double swing = math.sin(t);
    final double leftAng = swing < 0 ? swing * _amp : 0.0;
    final double rightAng = swing > 0 ? swing * _amp : 0.0;

    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    for (int idx = 0; idx < 5; idx++) {
      final int restLeft = _ball0 + _d * idx;
      final double restCx = restLeft + (_d - 1) / 2.0;
      final double ang = idx == 0
          ? leftAng
          : (idx == 4 ? rightAng : 0.0);
      final double bx = restCx + math.sin(ang) * _len;
      final double by = math.cos(ang) * _len;
      _drawLine(grid, restCx, 0.0, bx, by);

      final int dx = fxRound(math.sin(ang) * _len);
      final int left = restLeft + dx;
      final int top = fxRound(by - (_d - 1) / 2.0);
      for (int r = 0; r < _d; r++) {
        for (int c = 0; c < _d; c++) {
          if (!_ballOn(r, c)) continue;
          final int yy = top + r;
          final int xx = left + c;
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