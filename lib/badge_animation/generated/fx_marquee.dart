import 'fx_support.dart';
import 'pixel_text.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_marquee` — smooth horizontal LED ticker with
/// animated top/bottom chase rails. Pure timeline math, no RNG.
///
/// Reference:
/// ```python
/// def fx_marquee(n_frames, text=None, **_):
///     msg = text if text else "38C3 // ALL CREATURES WELCOME 🐧🔥 "
///     if not msg.endswith("   "):
///         msg = msg.rstrip() + "   "
///     banner = render_pixel_text(msg)
///     bh, bw = banner.shape
///     for f in range(n_frames):
///         grid = np.zeros((H, W_PHYS), dtype=bool)
///         rail_shift = int(round((f / n_frames) * 8))
///         for c in range(W_PHYS):
///             if (c + rail_shift) % 4 < 2:
///                 grid[0, c] = True
///             if (c - rail_shift) % 4 < 2:
///                 grid[H - 1, c] = True
///         scroll_x = int(round((f / n_frames) * bw))
///         for col in range(W_PHYS):
///             src_col = (scroll_x + col) % bw
///             grid[2 : 2 + bh, col] = banner[:, src_col]
///     return frames
/// ```
List<List<List<bool>>> fxMarquee({required int nFrames, String? text}) {
  String msg = (text == null || text.isEmpty)
      ? '38C3 // ALL CREATURES WELCOME \u{1F427}\u{1F525} '
      : text;
  if (!msg.endsWith('   ')) {
    msg = '${rstripText(msg)}   ';
  }
  final PixelText banner = renderPixelText(msg);
  final int bw = banner.width;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final int railShift = fxRound((f / nFrames) * 8);
    for (int c = 0; c < _wPhys; c++) {
      if (fxMod(c + railShift, 4) < 2) {
        grid[0][c] = true;
      }
      if (fxMod(c - railShift, 4) < 2) {
        grid[_h - 1][c] = true;
      }
    }

    final int scrollX = fxRound((f / nFrames) * bw);
    for (int col = 0; col < _wPhys; col++) {
      final int srcCol = (scrollX + col) % bw;
      for (int r = 0; r < banner.rows.length; r++) {
        grid[2 + r][col] = banner.rows[r][srcCol];
      }
    }
    frames.add(grid);
  }
  return frames;
}