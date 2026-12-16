import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_subwoofer` — a full-panel dot grille that
/// ripples outward from the centre on every beat, purely in dots.
/// Pure math (deterministic), no RNG.
///
/// NumPy source notes: `np.mgrid[0:H, 0:W_PHYS]` yields row `y` / column `x`
/// index grids; `np.hypot` is `sqrt(a * a + b * b)`; all scatter writes are
/// plain OR-into-True.
///
/// Reference: the `fx_subwoofer` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxSubwoofer({required int nFrames, String? text}) {
  final double cx = _wPhys / 2 - 0.5;
  final double cy = (_h - 1) / 2;

  // grille[yy, (yy // 2) % 2::2] = True  — 6 dot rows, staggered 1 px.
  final List<List<bool>> grille =
      List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
  for (int yy = 0; yy < _h; yy += 2) {
    final int start = (yy ~/ 2) % 2;
    for (int c = start; c < _wPhys; c += 2) {
      grille[yy][c] = true;
    }
  }

  const int beats = 7; // integer beats per loop (seam-proof)
  const double r0 = 1.0;
  const double r1 = 24.0;
  const double sigma = 2.2;
  const double amp = 1.5;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double b = ((f / nFrames) * beats) % 1.0;
    final double wave = r0 + (r1 - r0) * b;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int y = 0; y < _h; y++) {
      for (int x = 0; x < _wPhys; x++) {
        if (!grille[y][x]) continue; // `ok` masks to the grille
        final double dx = x - cx;
        final double dy = y - cy;
        // dist = np.hypot(x - cx, y - cy)
        final double dist = math.sqrt(dx * dx + dy * dy);
        // (x - cx) / np.maximum(dist, 1e-6); dist >= 1 on the grille.
        final double ux = dx / math.max(dist, 1e-6);
        final double uy = dy / math.max(dist, 1e-6);
        // push = AMP * np.exp(-((dist - wave) / SIGMA) ** 2)
        final double z = (dist - wave) / sigma;
        final double push = amp * math.exp(-(z * z));
        // nx = np.floor(x + ux * push + 0.5)
        final int nx = (x + ux * push + 0.5).floor();
        final int ny = (y + uy * push + 0.5).floor();
        if (nx < 0 || nx >= _wPhys || ny < 0 || ny >= _h) continue;
        grid[ny][nx] = true;
      }
    }
    frames.add(grid);
  }
  return frames;
}