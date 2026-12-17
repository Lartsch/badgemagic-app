import 'dart:math' as math;

import 'fx_support.dart';
import 'pixel_text.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_sinescroll` — Amiga-style vertical sine-wave
/// scrolling text + emoji banner. Pure timeline math, no RNG.
///
/// Reference:
/// ```python
/// def fx_sinescroll(n_frames, text=None, **_):
///     msg = text if text else "38C3 🚀 HACK THE PLANET 👾 "
///     if not msg.endswith("   "):
///         msg = msg.rstrip() + "   "
///     banner = render_pixel_text(msg)
///     bh, bw = banner.shape
///     for f in range(n_frames):
///         scroll_x = int(round((f / n_frames) * bw))
///         phase = 2 * math.pi * f / n_frames
///         for col in range(W_PHYS):
///             src_col = (scroll_x + col) % bw
///             y_offset = int(round(2.0 + 2.0 * math.sin(col * 0.22 + phase * 3)))
///             for r in range(bh):
///                 dst_r = r + y_offset
///                 if 0 <= dst_r < H and banner[r, src_col]:
///                     grid[dst_r, col] = True
///     return frames
/// ```
List<List<List<bool>>> fxSinescroll({required int nFrames, String? text}) {
  String msg =
      (text == null || text.isEmpty) ? '38C3 \u{1F680} HACK THE PLANET \u{1F47E} ' : text;
  if (!msg.endsWith('   ')) {
    msg = '${rstripText(msg)}   ';
  }
  final PixelText banner = renderPixelText(msg);
  final int bw = banner.width;
  // Wave keyed to the LIT extent: the old `2 + 2*sin` amplitude was
  // tuned for a 7-row band and permanently clipped caps/descenders of
  // taller font canvases. For inkH=7/inkTop=0 (our own font, emoji)
  // `amp + amp*sin == 2.0 + 2.0*sin` bit-for-bit -> default output and
  // goldens unchanged; the ink-relative shift keeps every glyph inside
  // rows 0..10 for ANY font.
  //
  // F5 (2026-12-17, user rule): MOTION WINS. The pure-containment
  // amplitude died at inkH=11 (full-height emoji -> sine gone). Floor
  // the amplitude at the DEFAULT wave's 2.0: taller canvases now shear
  // ±2 rows and are allowed to kiss off-panel at the wave extremes;
  // containment only ever reigned where it didn't kill motion. The
  // floor is a no-op for inkH<=7 (amp >= 2 already) -> goldens frozen.
  final (int inkTop, int inkBottom) = inkExtent(banner);
  final int inkH = inkBottom - inkTop + 1;
  final double amp = math.max(2.0, (_h - inkH) / 2.0);

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final int scrollX = fxRound((f / nFrames) * bw);
    final double phase = 2 * math.pi * f / nFrames;
    for (int col = 0; col < _wPhys; col++) {
      final int srcCol = (scrollX + col) % bw;
      final double wave = math.sin(col * 0.22 + phase * 3);
      final int yOffset = fxRound(amp + amp * wave);
      for (int r = 0; r < banner.rows.length; r++) {
        final int dstR = r - inkTop + yOffset;
        if (0 <= dstR && dstR < _h && banner.rows[r][srcCol]) {
          grid[dstR][col] = true;
        }
      }
      // Full-height companion glyph rides the SAME sine offset as its
      // band row (ink-relative, panel-clipped).
      blitTallColumn(
          banner,
          srcCol,
          col,
          grid,
          (TallGlyph g, int r) =>
              yOffset +
              ((banner.rows.length - g.height) >> 1) +
              r -
              inkTop);
    }
    frames.add(grid);
  }
  return frames;
}