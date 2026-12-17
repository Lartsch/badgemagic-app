import 'dart:math' as math;

import 'fx_support.dart';
import 'pixel_text.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_typewriter` — hacker terminal typewriter with
/// blinking block cursor and scanline wipe. Pure timeline math, no RNG.
///
/// Reference:
/// ```python
/// def fx_typewriter(n_frames, text=None, **_):
///     raw = expand_shortcodes(text if text else "ROOT@38C3:~#")
///     chars = list(raw)
///     total_chars = max(1, len(chars))
///     type_end = int(n_frames * 0.62)
///     hold_end = int(n_frames * 0.88)
///     for f in range(n_frames):
///         grid = np.zeros((H, W_PHYS), dtype=bool)
///         if f < hold_end:
///             n_shown = total_chars if f >= type_end else max(1, int((f / max(1, type_end)) * total_chars) + 1)
///             sub_str = "".join(chars[:n_shown])
///             bmp = render_pixel_text(sub_str)
///             bh, bw = bmp.shape
///             max_visible = W_PHYS - 6
///             if bw <= max_visible:
///                 c0 = max(1, (W_PHYS - (bw + 5)) // 2)
///                 grid[2 : 2 + bh, c0 : c0 + bw] = bmp
///                 cursor_x = c0 + bw + 1
///             else:
///                 src_start = bw - max_visible
///                 grid[2 : 2 + bh, 1 : 1 + max_visible] = bmp[:, src_start:]
///                 cursor_x = 1 + max_visible + 1
///             if (f // 3) % 2 == 0 and cursor_x < W_PHYS:
///                 grid[2:9, cursor_x : min(W_PHYS, cursor_x + 4)] = True
///         else:
///             u = (f - hold_end) / max(1, n_frames - hold_end)
///             wipe_x = int(round(u * (W_PHYS - 1)))
///             bmp = render_pixel_text(raw)
///             bh, bw = bmp.shape
///             c0 = max(0, (W_PHYS - bw) // 2)
///             clip_w = min(bw, W_PHYS - c0)
///             grid[2 : 2 + bh, c0 : c0 + clip_w] = bmp[:, :clip_w]
///             grid[:, :wipe_x] = False
///             grid[:, wipe_x] = True
///     return frames
/// ```
List<List<List<bool>>> fxTypewriter({required int nFrames, String? text}) {
  final String raw =
      ((text == null || text.isEmpty) ? 'ROOT@38C3:~#' : text).replaceAll('\u{FE0F}', '');
  // Python `list(raw)` splits into CODE POINTS — mirror with `runes`, so one
  // 2-code-unit emoji counts as a single glyph.
  final List<String> chars = <String>[
    for (final int rune in raw.runes) String.fromCharCode(rune),
  ];
  final int totalChars = math.max(1, chars.length);
  // Python `int(...)` on a non-negative double == truncation toward zero.
  final int typeEnd = (nFrames * 0.62).toInt();
  final int holdEnd = (nFrames * 0.88).toInt();
  // Cursor spans the FULL string's ink extent (stable while typing;
  // equals band rows 2..8 for our own 7-row font -> default unchanged,
  // while taller font canvases get a cursor that matches their caps AND
  // descenders instead of a fixed 7-row stub).
  final (int rawExtTop, int rawExtBottom) = inkExtent(renderPixelText(raw));
  final int cursorTop = math.max(0, 2 + rawExtTop);
  final int cursorBottom = math.min(_h - 1, 2 + rawExtBottom);

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    if (f < holdEnd) {
      final int nShown = f >= typeEnd
          ? totalChars
          : math.max(1, ((f / math.max(1, typeEnd)) * totalChars).toInt() + 1);
      final String subStr = chars.sublist(0, nShown).join();
      final PixelText bmp = renderPixelText(subStr);
      final int bw = bmp.width;
      const int maxVisible = _wPhys - 6;
      final int c0;
      final int cursorX;
      if (bw <= maxVisible) {
        c0 = math.max(1, (_wPhys - (bw + 5)) ~/ 2);
        _blit(bmp, grid, 2, c0);
        cursorX = c0 + bw + 1;
      } else {
        final int srcStart = bw - maxVisible;
        _blit(bmp, grid, 2, 1, srcCol0: srcStart, count: maxVisible);
        cursorX = 1 + maxVisible + 1;
      }

      if ((f ~/ 3) % 2 == 0 && cursorX < _wPhys) {
        final int cursorEnd = math.min(_wPhys, cursorX + 4);
        for (int row = cursorTop; row <= cursorBottom; row++) {
          for (int x = cursorX; x < cursorEnd; x++) {
            grid[row][x] = true;
          }
        }
      }
    } else {
      final double u = (f - holdEnd) / math.max(1, nFrames - holdEnd);
      final int wipeX = fxRound(u * (_wPhys - 1));
      final PixelText bmp = renderPixelText(raw);
      final int bw = bmp.width;
      final int c0 = math.max(0, (_wPhys - bw) ~/ 2);
      final int clipW = math.min(bw, _wPhys - c0);
      _blit(bmp, grid, 2, c0, count: clipW);
      for (int row = 0; row < _h; row++) {
        for (int x = 0; x < wipeX; x++) {
          grid[row][x] = false;
        }
        grid[row][wipeX] = true;
      }
    }
    frames.add(grid);
  }
  return frames;
}

/// Copy the bitmap's columns into [grid] starting at row [dstRow],
/// left-aligned at column [dstCol] (numpy `grid[2:2+bh, c0:c0+bw] = bmp`).
///
/// Only `[srcCol0, srcCol0+count)` of the strip is drawn (the wipe /
/// overflow crops), and columns belonging to a full-height companion glyph
/// compose that glyph too — band first, glyph second, both clipped to the
/// panel. [count] < 0 means "to the end of the strip".
void _blit(PixelText bmp, List<List<bool>> grid, int dstRow, int dstCol,
    {int srcCol0 = 0, int count = -1}) {
  final int bandH = bmp.rows.length;
  final int Function(TallGlyph, int) rowOf = centeredOnBand(dstRow, bandH);
  final int end = count < 0 ? bmp.width : math.min(bmp.width, srcCol0 + count);
  for (int c = srcCol0; c < end; c++) {
    final int gridCol = dstCol + (c - srcCol0);
    if (gridCol < 0 || gridCol >= grid[0].length) continue;
    for (int r = 0; r < bandH; r++) {
      final int dst = dstRow + r;
      if (dst >= 0 && dst < grid.length) {
        grid[dst][gridCol] = bmp.rows[r][c];
      }
    }
    blitTallColumn(bmp, c, gridCol, grid, rowOf);
  }
}