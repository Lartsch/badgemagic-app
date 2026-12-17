import 'dart:math' as math;

import 'fx_support.dart';
import 'pixel_text.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_bounce` — bouncing logo/emoji with corner flash.
///
/// Two travel modes, chosen by how wide the logo is: a compact logo bounces
/// off the panel walls (classic DVD behaviour), while a logo that covers more
/// than half the panel wraps around the edges instead — otherwise it would be
/// trapped with only a few pixels of travel and appear frozen. Text is fitted
/// to 42px of panel room and cut BEFORE rendering — the envelope motion only
/// ever carries a logo it can actually show. Pure timeline math, no RNG.
///
/// Reference:
/// ```python
/// def fx_bounce(n_frames, text=None, **_):
///     msg = text if text else "38C3 🚀"
///     bmp, cropped = fit_text(msg, W_PHYS - 2)
///     bh, bw = bmp.shape
///     max_y = max(1, H - bh)
///     wrap = bw > W_PHYS // 2
///     max_x = (W_PHYS - 1) if wrap else max(1, W_PHYS - bw)
///     X_SWEEPS = 5
///     Y_SWEEPS = 7
///     def tri(p):
///         p %= 2.0
///         return p if p <= 1.0 else 2.0 - p
///     for f in range(n_frames):
///         u = f / n_frames
///         x0 = int(round(tri(u * X_SWEEPS) * max_x))
///         y0 = int(round(tri(u * Y_SWEEPS) * max_y))
///         if wrap:
///             for j in range(bw):
///                 grid[y0 : y0 + bh, (x0 + j) % W_PHYS] = bmp[:, j]
///         else:
///             grid[y0 : y0 + bh, x0 : x0 + bw] = bmp
///         if x0 == 0 or x0 == max_x or y0 == 0 or y0 == max_y:
///             grid[0, 0] = grid[0, W_PHYS - 1] = grid[H - 1, 0] = grid[H - 1, W_PHYS - 1] = True
///     return frames
/// ```
List<List<List<bool>>> fxBounce({required int nFrames, String? text}) {
  final String msg = (text == null || text.isEmpty) ? '38C3 \u{1F680}' : text;
  // Python also prints a stderr headsup when `cropped != msg`; as a pure
  // generator this port just performs the crop (see `fitText`/`textClampNotice`).
  final PixelText bmp = fitText(msg, _wPhys - 2).$1;

  final int bh = bmp.rows.length;
  final int bw = bmp.width;
  // Envelope keyed to what is actually LIT (not the raw band): font
  // canvases carry empty headroom, so band-keyed travel would bounce
  // lowercase a visible gap short of every wall AND clip descenders when
  // travelling down. For our own 7-row font (inkTop 0, inkH 7) this
  // reduces exactly to the old maths -> default output is unchanged.
  final (int inkTop, int inkBottom) = inkExtent(bmp);
  final int inkH = inkBottom - inkTop + 1;
  // Travel room = what the panel has LEFT after the actual ink height.
  // F5 (2026-12-17, user rule): MOTION WINS - the pure-containment
  // value froze at 0 for inkH=11 (full-height logo = statuette). Floor
  // the travel at 2 rows: the logo hops with a deliberate off-panel
  // kiss at the extremes (rows dip below the panel edge, per the user:
  // "full height content can go off-screen to allow effects").
  // InkH<=9 already had >= 2 rows -> floor is a no-op there, and the
  // default 7-row band keeps its exact 4 -> goldens frozen.
  final int maxY = math.max(2, _h - inkH);
  final bool wrap = bw > _wPhys ~/ 2;
  final int maxX = wrap ? _wPhys - 1 : math.max(1, _wPhys - bw);
  // Sweeps per loop: integers only, so the loop seam lines up exactly. Chosen
  // so the logo changes position roughly every frame instead of next to never.
  const int xSweeps = 5;
  const int ySweeps = 7;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nFrames;
    final int x0 = fxRound(_tri(u * xSweeps) * maxX);
    final int y0 = fxRound(_tri(u * ySweeps) * maxY);

    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    // Band anchor such that the INK's first row sits at y0: at the wall
    // extremes (y0 == 0 / maxY) the ink itself touches panel rows 0/10.
    final int origin = y0 - inkTop;
    if (wrap) {
      // <= panel wide: nudge each logo column into place; the sub-panel
      // gap rolls around with it (the classic floating-object look)
      final int Function(TallGlyph, int) rowOf =
          (TallGlyph g, int r) => origin + ((bh - g.height) >> 1) + r;
      for (int j = 0; j < bw; j++) {
        final int col = (x0 + j) % _wPhys;
        for (int r = 0; r < bh; r++) {
          final int dst = origin + r;
          if (dst >= 0 && dst < _h) {
            grid[dst][col] = bmp.rows[r][j];
          }
        }
        // Companion glyph rides the SAME envelope offset (clipped by panel).
        blitTallColumn(bmp, j, col, grid, rowOf);
      }
    } else {
      final int Function(TallGlyph, int) rowOf =
          (TallGlyph g, int r) => origin + ((bh - g.height) >> 1) + r;
      for (int c = 0; c < bw; c++) {
        for (int r = 0; r < bh; r++) {
          final int dst = origin + r;
          if (dst >= 0 && dst < _h) {
            grid[dst][x0 + c] = bmp.rows[r][c];
          }
        }
        blitTallColumn(bmp, c, x0 + c, grid, rowOf);
      }
    }

    if (x0 == 0 || x0 == maxX || y0 == 0 || y0 == maxY) {
      grid[0][0] = true;
      grid[0][_wPhys - 1] = true;
      grid[_h - 1][0] = true;
      grid[_h - 1][_wPhys - 1] = true;
    }
    frames.add(grid);
  }
  return frames;
}

/// Python's triangle wave: `p %= 2.0` then fold back at 1.0.
///
/// Inputs here are non-negative (`u >= 0`), so Python's Euclidean float mod
/// equals Dart's `%`; the guard keeps the sign rule explicit anyway.
double _tri(double p) {
  p = p % 2.0;
  if (p < 0) {
    p += 2.0;
  }
  return p <= 1.0 ? p : 2.0 - p;
}