import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_rasterbars` — classic C64/Amiga overlapping
/// horizontal copper raster bars.
///
/// The Python version broadcasts `(H,1)` row distances against `(1,W)` column
/// indices; the port expands that broadcast into the two nested loops below
/// (same value per cell, same left-to-right float grouping).
///
/// Reference: the full `fx_rasterbars` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxRasterbars({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int b = 0; b < 4; b++) {
      final double center =
          5.0 + 4.4 * math.sin(t * (1 + (b % 2)) + b * 1.55);
      for (int y = 0; y < _h; y++) {
        final double dist = (y - center).abs(); // np.abs(y - center)
        final bool core = dist < 0.75;
        for (int x = 0; x < _wPhys; x++) {
          final bool glow = dist >= 0.75 &&
              dist < 1.85 &&
              ((x + y + b) % 2) == 0; // (x + y + b) % 2 == 0
          if (core || glow) {
            grid[y][x] = true; // grid |= core | glow (existing cells stay on)
          }
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}