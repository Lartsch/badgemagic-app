import 'dart:math';

import 'fx_support.dart';
import 'py_random.dart';
import 'pixel_text.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_sparkle` — centered banner surrounded by
/// twinkling stars & shooting sparks.
///
/// TWO independent RNG instances: `Random(909)` (star phases/types) is drawn
/// ONLY while building the star table (before the frame loop), `Random(2027)`
/// (positions) drives the shuffled greedy placement. Draw order within each
/// stream is what pins the golden spritesheet.
///
/// Reference:
/// ```python
/// def fx_sparkle(n_frames, text=None, **_):
///     rng = random.Random(909)
///     msg = text if text else "38C3 ⭐"
///     bmp = render_pixel_text(msg)
///     if bmp.shape[1] > W_PHYS:
///         bmp = render_pixel_text(msg.rstrip() + "    ")
///     bh, bw = bmp.shape
///     BIG_P, BIG_W = 0.10, 0.06
///     spot = random.Random(2027)
///     cells = [(x, y) for y in range(H) for x in range(W_PHYS)]
///     placed = []
///     for _ in range(64):                     # shuffled greedy first
///         spot.shuffle(cells)
///         placed = []
///         for cell in cells:
///             if all(max(abs(cell[0] - a[0]), abs(cell[1] - a[1])) >= 3
///                    for a in placed):
///                 placed.append(cell)
///                 if len(placed) >= 30:
///                     break
///         if len(placed) >= 30:
///             break
///     if len(placed) < 30:                    # top-up: deterministic sweep
///         for y in range(H):
///             for x in range(W_PHYS):
///                 if (x, y) in placed:
///                     continue
///                 if all(max(abs(x - a[0]), abs(y - a[1])) >= 3 for a in placed):
///                     placed.append((x, y))
///                 if len(placed) >= 30:
///                     break
///             if len(placed) >= 30:
///                 break
///     stars = []
///     for x, y in placed[:30]:
///         rng.randint(0, W_PHYS - 1)
///         rng.randint(0, H - 1)
///         stars.append((x, y, rng.random(), rng.choice([2, 3, 4]), rng.random() < BIG_P))
///     frames = []
///     for f in range(n_frames):
///         u = f / n_frames
///         grid = np.zeros((H, W_PHYS), dtype=bool)
///         if bw <= W_PHYS:
///             c0 = (W_PHYS - bw) // 2
///             grid[2 : 2 + bh, c0 : c0 + bw] = bmp
///         else:
///             scroll = int(round((f / max(1, n_frames)) * bw))
///             for col in range(W_PHYS):
///                 grid[2 : 2 + bh, col] = bmp[:, (scroll + col) % bw]
///         for sx, sy, p0, cycles, big in stars:
///             phase = (u * cycles + p0) % 1.0
///             if phase >= 0.30:
///                 continue
///             if not grid[sy, sx]:
///                 grid[sy, sx] = True
///             if big and phase < BIG_W:
///                 for dr, dc in ((-1, 0), (1, 0), (0, -1), (0, 1)):
///                     r2, c2 = sy + dr, sx + dc
///                     if 0 <= r2 < H and 0 <= c2 < W_PHYS and not grid[r2, c2]:
///                         grid[r2, c2] = True
///         frames.append(grid)
///     return frames
/// ```
class _Star {
  final int sx;
  final int sy;
  final double p0;
  final int cycles;
  final bool big;

  const _Star(this.sx, this.sy, this.p0, this.cycles, this.big);
}

List<List<List<bool>>> fxSparkle({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(909);
  final String msg =
      (text == null || text.isEmpty) ? '38C3 \u{2B50}' : text;
  PixelText bmp = renderPixelText(msg);
  if (bmp.width > _wPhys) {
    // keeps its scroller (user review) — pad for word spacing at the wrap seam.
    bmp = renderPixelText('${rstripText(msg)}    ');
  }
  final int bh = bmp.rows.length;
  final int bw = bmp.width;

  const double bigP = 0.10; // BIG_P — only ~10% of the stars can ever flare
  const double bigW = 0.06; // BIG_W — and only for 6% of their cycle

  // Star POSITIONS from the separate placement stream: rejection-sample from
  // a shuffled grid (Chebyshev >= 3 between any two twinkle centres), then a
  // deterministic top-up — order-preserving rng for phases/types.
  final PyRandom spot = PyRandom(2027);
  final List<List<int>> cells = <List<int>>[
    for (int y = 0; y < _h; y++)
      for (int x = 0; x < _wPhys; x++) <int>[x, y],
  ];
  List<List<int>> placed = <List<int>>[];

  placedLoop:
  for (int attempt = 0; attempt < 64; attempt++) {
    spot.shuffle(cells);
    placed = <List<int>>[];
    for (final List<int> cell in cells) {
      bool ok = true;
      for (final List<int> a in placed) {
        if (max((cell[0] - a[0]).abs(), (cell[1] - a[1]).abs()) < 3) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      placed.add(cell);
      if (placed.length >= 30) break;
    }
    if (placed.length >= 30) break placedLoop;
  }
  if (placed.length < 30) {
    // top-up: deterministic sweep, row-major
    topUpLoop:
    for (int y = 0; y < _h; y++) {
      for (int x = 0; x < _wPhys; x++) {
        bool present = false;
        for (final List<int> a in placed) {
          if (a[0] == x && a[1] == y) {
            present = true;
            break;
          }
        }
        if (present) continue;
        bool ok = true;
        for (final List<int> a in placed) {
          if (max((x - a[0]).abs(), (y - a[1]).abs()) < 3) {
            ok = false;
            break;
          }
        }
        if (ok) placed.add(<int>[x, y]);
        if (placed.length >= 30) break topUpLoop;
      }
    }
  }

  // Star table: drain the two coordinate draws the old uniform sampler made
  // so every phase/type/flare flag stays on the reviewed schedule — in the
  // order [drain, drain, random, choice, random] per star.
  final List<_Star> stars = <_Star>[];
  for (final List<int> p in placed.take(30)) {
    rng.randint(0, _wPhys - 1);
    rng.randint(0, _h - 1);
    final double p0 = rng.random();
    final int cycles = rng.choice(<int>[2, 3, 4]);
    final bool big = rng.random() < bigP;
    stars.add(_Star(p[0], p[1], p0, cycles, big));
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nFrames;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    // banner first — stars are then allowed ONLY into dark cells.
    final int Function(TallGlyph, int) rowOf = centeredOnBand(2, bh);
    if (bw <= _wPhys) {
      final int c0 = (_wPhys - bw) ~/ 2;
      for (int r = 0; r < bh && 2 + r < _h; r++) {
        for (int c = 0; c < bw; c++) {
          grid[2 + r][c0 + c] = bmp.rows[r][c];
        }
      }
      for (int c = 0; c < bw; c++) {
        blitTallColumn(bmp, c, c0 + c, grid, rowOf);
      }
    } else {
      // ticker: one lap per loop (seam-exact, modulo the padded width)
      final int scroll = fxRound((f / (nFrames > 1 ? nFrames : 1)) * bw);
      for (int col = 0; col < _wPhys; col++) {
        final int srcCol = fxMod(scroll + col, bw);
        for (int r = 0; r < bh && 2 + r < _h; r++) {
          grid[2 + r][col] = bmp.rows[r][srcCol];
        }
        blitTallColumn(bmp, srcCol, col, grid, rowOf);
      }
    }

    for (final _Star s in stars) {
      final double phase = (u * s.cycles + s.p0) % 1.0;
      if (phase >= 0.30) continue; // ~1/3 duty
      if (!grid[s.sy][s.sx]) {
        grid[s.sy][s.sx] = true;
      }
      if (s.big && phase < bigW) {
        // rare stars flare 4-arm briefly
        const List<List<int>> arms = <List<int>>[
          <int>[-1, 0],
          <int>[1, 0],
          <int>[0, -1],
          <int>[0, 1],
        ];
        for (final List<int> d in arms) {
          final int r2 = s.sy + d[0];
          final int c2 = s.sx + d[1];
          if (r2 >= 0 && r2 < _h && c2 >= 0 && c2 < _wPhys && !grid[r2][c2]) {
            grid[r2][c2] = true;
          }
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}