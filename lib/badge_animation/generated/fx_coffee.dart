import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_coffee` — coffee break gag: googly-eyed mug
/// steams, vibrates after caffeine, then sips (twice per loop). Pure math,
/// no RNG.
///
/// Reference: the full `fx_coffee` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxCoffee({required int nFrames, String? text}) {
  const int x0Body = 14; // X0, mug body columns (inclusive)
  const int x1Body = 29; // X1

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nFrames;
    final double p = (2 * u) % 1.0;
    final bool jitter = p >= 0.58 && p < 0.78;
    final bool sipping = p >= 0.78 && p < 0.94;
    // dx = (1 if f % 2 == 0 else -1) if jitter else (0 if not sipping else 2)
    final int dx = jitter
        ? (f % 2 == 0 ? 1 : -1)
        : (sipping ? 2 : 0);
    final List<List<bool>> g =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    // steam: three wisps swaying above the rim
    for (int si = 0; si < 3; si++) {
      final int sx0 = const <int>[18, 22, 26][si];
      for (int r = 0; r < 2; r++) {
        final int off = fxRound(1.7 *
            math.sin(u * 2 * math.pi * (2 + si) + si * 2.1 + r));
        if (!(sipping && si == 1)) {
          final int xx = sx0 + off + dx;
          if (xx >= 0 && xx < _wPhys) {
            g[r][xx] = true;
          }
        }
      }
    }

    final int x0 = x0Body + dx;
    final int x1 = x1Body + dx;
    for (int x = x0; x <= x1; x++) {
      g[3][x] = true;
      for (int y = 4; y < 10; y++) {
        g[y][x0] = true;
        g[y][x1] = true;
      }
    }
    for (int x = x0; x <= x1; x++) {
      g[10][x] = true;
    }
    // coffee surface just under the rim; drains while sipping
    for (int x = x0 + 1; x < x1; x++) {
      final bool weave = (x + f ~/ 4) % 6 == 0 && !sipping;
      if (!(sipping && x > x1 - 4) && !weave) {
        g[4][x] = true;
      }
    }
    // handle: elliptical C-loop with diagonal corners
    for (final int xx in <int>[x1 + 1, x1 + 2, x1 + 3, x1 + 4]) {
      g[3][xx] = true; // top bar meets the rim
    }
    g[3][x1 + 1] = false; // chamfer top-right
    g[4][x1 + 2] = false; // diagonal step
    for (int yy = 4; yy < 8; yy++) {
      g[yy][x1 + 1] = true;
      g[yy][x1 + 4] = true; // outer wall
    }
    g[7][x1 + 1] = false; // chamfer bottom-left
    g[8][x1 + 1] = true;
    g[8][x1 + 2] = true;
    g[8][x1 + 3] = true;
    g[8][x1 + 4] = false; // chamfer bottom-right

    // googly eyes: solid 2x2 blocks that dart; 3x3 when jittering
    final bool blink = (p >= 0.50 && p < 0.58) || (p >= 0.94 && p < 1.0);
    final int eL = x0 + 4;
    final int eR = x1 - 6;
    if (sipping) {
      // content: closed eyes (row 6 untouched)
      for (final int ex in <int>[eL, eR]) {
        g[5][ex] = true;
        g[5][ex + 1] = true;
      }
    } else if (blink) {
      for (final int ex in <int>[eL, eR]) {
        g[5][ex - 1] = true;
        g[5][ex] = true;
        g[5][ex + 1] = true;
      }
    } else if (jitter) {
      // caffeine: dilated 4-wide eyes
      for (final int ex in <int>[eL, eR]) {
        for (int dc = 0; dc < 4; dc++) {
          g[5][ex - 1 + dc] = true;
        }
      }
    } else {
      final int dart = const <int>[-1, 0, 1][(f ~/ 7) % 3];
      for (final int ex in <int>[eL, eR]) {
        g[5][ex + dart] = true;
        g[5][ex + dart + 1] = true;
      }
    }

    // lift the surface line off whatever eye pixels were actually drawn
    for (int x = x0 + 1; x < x1; x++) {
      if (g[5][x]) {
        g[4][x] = false;
      }
    }

    // mouth, row 8 — never collides with the eyes at rows 5-7
    if (sipping) {
      final int cx = x0 + 7;
      for (final int xx2 in <int>[cx - 1, cx, cx + 1]) {
        g[7][xx2] = true;
      }
      g[8][cx - 1] = true;
      g[8][cx + 1] = true;
    } else if (jitter) {
      for (int k = 0; k < 6; k++) {
        g[8 - (k % 2)][x0 + 5 + k] = true;
      }
    } else {
      _drawLine(g, x0 + 5, 8, x0 + 7, 7);
      _drawLine(g, x0 + 7, 7, x0 + 9, 7);
      _drawLine(g, x0 + 9, 7, x0 + 11, 8);
    }

    if (jitter) {
      // caffeine sparks around the mug
      for (final List<int> spark
          in <List<int>>[<int>[x0 - 2, 2], <int>[x1 + 5, 2], <int>[x0 - 3, 9], <int>[x1 + 6, 9]]) {
        final int sx = spark[0];
        final int sy = spark[1];
        if (sx >= 0 && sx < _wPhys && sy >= 0 && sy < _h - 1) {
          g[sy][sx] = true;
        }
      }
    }
    frames.add(g);
  }
  return frames;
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