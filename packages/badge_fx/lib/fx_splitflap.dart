import 'fx_support.dart';
import 'py_random.dart';
import 'pixel_text.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_splitflap` — airport departure-board /
/// password-cracker glyph lock-in.
///
/// ONE `random.Random(3838)` instance lives outside the frame loop; the
/// scramble draw happens only for unlocked non-space chars, in (frame, idx)
/// order — the draw ORDER is what pins the golden spritesheet.
///
/// Reference:
/// ```python
/// def fx_splitflap(n_frames, text=None, **_):
///     rng = random.Random(3838)
///     raw = expand_shortcodes(text if text else "38C3 👾")
///     chars = list(raw) if raw else ["3", "8", "C", "3"]
///     pool = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&*@"
///     lock_end = int(n_frames * 0.65)
///     frames = []
///     for f in range(n_frames):
///         cur_chars = []
///         for idx, ch in enumerate(chars):
///             lock_frame = int(((idx + 1) / len(chars)) * lock_end)
///             if ch == " " or f >= lock_frame:
///                 cur_chars.append(ch)
///             else:
///                 cur_chars.append(pool[(f * 3 + idx * 7 + rng.randint(0, 5)) % len(pool)])
///         bmp = render_pixel_text("".join(cur_chars))
///         bh, bw = bmp.shape
///         grid = np.zeros((H, W_PHYS), dtype=bool)
///         if bw <= W_PHYS:
///             c0 = (W_PHYS - bw) // 2
///             grid[2 : 2 + bh, c0 : c0 + bw] = bmp
///         else:
///             start = max(0, (bw - W_PHYS) // 2)
///             dw = min(bw - start, W_PHYS)
///             grid[2 : 2 + bh, 0 : dw] = bmp[:, start:start + dw]
///         if f < lock_end and f % 2 == 0:   # (shimmer - NOT ported, see
///             grid[5, ::2] = False          #  fxSplitflap below)
///         frames.append(grid)
///     return frames
/// ```
List<List<List<bool>>> fxSplitflap({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(3838);
  final String raw =
      ((text == null || text.isEmpty) ? '38C3 \u{1F47E}' : text).replaceAll('\u{FE0F}', '');
  // Python `list(raw)` splits into CODE POINTS — mirror with `runes`.
  List<String> chars = <String>[
    for (final int rune in raw.runes) String.fromCharCode(rune),
  ];
  if (chars.isEmpty) {
    chars = <String>['3', '8', 'C', '3'];
  }
  const String pool = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#\$%&*@';
  final int lockEnd = (nFrames * 0.65).toInt();

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<String> curChars = <String>[];
    for (int idx = 0; idx < chars.length; idx++) {
      final String ch = chars[idx];
      final int lockFrame =
          (((idx + 1) / chars.length) * lockEnd).toInt();
      if (ch == ' ' || f >= lockFrame) {
        curChars.add(ch);
      } else {
        // RNG drawn ONLY for unlocked non-space chars, in (frame, idx) order.
        final int pick = rng.randint(0, 5);
        curChars.add(pool[fxMod(f * 3 + idx * 7 + pick, pool.length)]);
      }
    }

    final PixelText bmp = renderPixelText(curChars.join());
    final int bh = bmp.rows.length;
    final int bw = bmp.width;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    if (bw <= _wPhys) {
      final int c0 = (_wPhys - bw) ~/ 2;
      for (int r = 0; r < bh && 2 + r < _h; r++) {
        for (int c = 0; c < bw; c++) {
          grid[2 + r][c0 + c] = bmp.rows[r][c];
        }
      }
      final int Function(TallGlyph, int) rowOf = centeredOnBand(2, bh);
      for (int c = 0; c < bw; c++) {
        blitTallColumn(bmp, c, c0 + c, grid, rowOf);
      }
    } else {
      // centre-crop the overflow — a departure board never ticks sideways.
      final int start = (bw - _wPhys) ~/ 2;
      final int dw = (bw - start) < _wPhys ? (bw - start) : _wPhys;
      for (int r = 0; r < bh && 2 + r < _h; r++) {
        for (int c = 0; c < dw; c++) {
          grid[2 + r][c] = bmp.rows[r][start + c];
        }
      }
      final int Function(TallGlyph, int) rowOf = centeredOnBand(2, bh);
      for (int c = 0; c < dw; c++) {
        blitTallColumn(bmp, start + c, c, grid, rowOf);
      }
    }

    // The pre-lock SHIMMER is REMOVED (user verdict 2026-12-17, FINAL:
    // "remove the shimmer again, its still not fixed and got even worse -
    // not worth the time right now"). Two fixes were tried - frozen
    // ink-row (parked flicker) and sweeping glint (still wrong) - so the
    // python-port half-row blink is gone entirely. The board keeps its
    // scramble tumble + staggered lock; pre-lock frames now differ only
    // by character state. Fixture re-blessed.
    frames.add(grid);
  }
  return frames;
}