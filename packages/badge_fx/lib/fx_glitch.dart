import 'fx_support.dart';
import 'py_random.dart';
import 'pixel_text.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_glitch` — cyberpunk static burst + scanline
/// tearing + centered reveal.
///
/// ONE `random.Random(3838)` instance lives outside the frame loop. RNG
/// draws happen ONLY inside the active XOR-noise / tear windows, in frame
/// order — that draw ORDER is what pins the golden spritesheet.
///
/// Reference:
/// ```python
/// def fx_glitch(n_frames, text=None, **_):
///     rng = random.Random(3838)
///     label = render_pixel_text(text if text else "38C3 💀")
///     lh, lw = label.shape
///     frames = []
///     for f in range(n_frames):
///         u_loop = f / max(1, n_frames)
///         base = np.zeros((H, W_PHYS), dtype=bool)
///         r0 = (H - lh) // 2
///         if lw <= W_PHYS:
///             c0 = (W_PHYS - lw) // 2
///             base[r0 : r0 + lh, c0 : c0 + lw] = label
///         else:
///             start = max(0, (lw - W_PHYS) // 2)
///             dw = min(lw - start, W_PHYS)
///             base[r0 : r0 + lh, 0 : dw] = label[:, start:start + dw]
///         u = u_loop * 3.0
///         phase = u - int(u)
///         grid = base.copy()
///         if phase < 0.14:
///             noise = np.array([[rng.random() < 0.35 for _ in range(W_PHYS)]
///                               for _ in range(H)])
///             grid ^= noise
///         elif (0.34 <= phase < 0.40) or (0.68 <= phase < 0.76):
///             for r in range(H):
///                 if rng.random() < 0.55:
///                     shift = rng.randint(-6, 6)
///                     grid[r] = np.roll(grid[r], shift)
///             bar_r = rng.randint(0, H - 1)
///             grid[bar_r] = ~grid[bar_r]
///         frames.append(grid)
///     return frames
/// ```
List<List<List<bool>>> fxGlitch({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(3838);
  final PixelText label = renderPixelText(
      (text == null || text.isEmpty) ? '38C3 \u{1F480}' : text);
  final int lh = label.rows.length;
  final int lw = label.width;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double uLoop = f / (nFrames > 1 ? nFrames : 1);
    final List<List<bool>> base =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    final int r0 = (_h - lh) ~/ 2;
    final int Function(TallGlyph, int) rowOf = centeredOnBand(r0, lh);
    if (lw <= _wPhys) {
      final int c0 = (_wPhys - lw) ~/ 2;
      for (int r = 0; r < lh && r0 + r < _h; r++) {
        for (int c = 0; c < lw; c++) {
          base[r0 + r][c0 + c] = label.rows[r][c];
        }
      }
      for (int c = 0; c < lw; c++) {
        blitTallColumn(label, c, c0 + c, base, rowOf);
      }
    } else {
      // centre-crop reveal — the tear plays over the real label.
      final int start = (lw - _wPhys) ~/ 2;
      final int dw = (lw - start) < _wPhys ? (lw - start) : _wPhys;
      for (int r = 0; r < lh && r0 + r < _h; r++) {
        for (int c = 0; c < dw; c++) {
          base[r0 + r][c] = label.rows[r][start + c];
        }
      }
      for (int c = 0; c < dw; c++) {
        blitTallColumn(label, start + c, c, base, rowOf);
      }
    }

    final double u = uLoop * 3.0;
    final double phase = u - u.toInt(); // Python: u - int(u), u >= 0

    final List<List<bool>> grid = <List<bool>>[
      for (final List<bool> row in base) List<bool>.of(row),
    ];

    if (phase < 0.14) {
      // XOR static: row-major draws, one random() per cell.
      for (int r = 0; r < _h; r++) {
        for (int c = 0; c < _wPhys; c++) {
          if (rng.random() < 0.35) {
            grid[r][c] = !grid[r][c];
          }
        }
      }
    } else if ((phase >= 0.34 && phase < 0.40) ||
        (phase >= 0.68 && phase < 0.76)) {
      // scanline tearing: drawn ONLY inside this window.
      for (int r = 0; r < _h; r++) {
        if (rng.random() < 0.55) {
          final int shift = rng.randint(-6, 6);
          // np.roll(row, shift): new[i] = old[(i - shift) mod W]
          final List<bool> rolled = List<bool>.filled(_wPhys, false);
          for (int c = 0; c < _wPhys; c++) {
            rolled[c] = grid[r][fxMod(c - shift, _wPhys)];
          }
          grid[r] = rolled;
        }
      }
      final int barR = rng.randint(0, _h - 1);
      for (int c = 0; c < _wPhys; c++) {
        grid[barR][c] = !grid[barR][c];
      }
    }
    frames.add(grid);
  }
  return frames;
}