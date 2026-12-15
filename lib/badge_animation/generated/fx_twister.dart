import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_twister` — classic Amiga 3D horizontal rotating
/// twister bar (spans full 11 rows). Pure math (deterministic), no RNG.
///
/// Reference: the `fx_twister` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxTwister({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  const double cy = 5.0;
  const double radius = 5.0;
  for (int f = 0; f < nFrames; f++) {
    // t = 2 * math.pi * f / n_frames  (left-to-right grouping preserved)
    final double t = 2 * math.pi * f / nFrames;
    final List<List<bool>> grid = List.generate(
        _h, (_) => List<bool>.filled(_wPhys, false));
    for (int x = 0; x < _wPhys; x++) {
      final double theta = t * 2 + x * 0.13 + 1.15 * math.sin(t + x * 0.05);
      final List<double> ys = <double>[
        for (int k = 0; k < 4; k++)
          cy + radius * math.sin(theta + k * (math.pi / 2)),
      ];
      for (int k = 0; k < 4; k++) {
        final double ya = ys[k];
        final double yb = ys[(k + 1) % 4];
        if (yb > ya) {
          // int(round(ya)) / int(round(yb)) — Python round() is ties-to-even.
          final int r0 = math.max(0, fxRound(ya));
          final int r1 = math.min(_h - 1, fxRound(yb));
          for (int r = r0; r <= r1; r++) {
            if (r == r0 || r == r1) {
              grid[r][x] = true;
            } else if (k == 0) {
              grid[r][x] = true;
            } else if (k == 1 && (x + r) % 2 == 0) {
              grid[r][x] = true;
            } else if (k == 2 && (x % 2 == 0)) {
              grid[r][x] = true;
            } else if (k == 3 && (x + r) % 3 == 0) {
              grid[r][x] = true;
            }
          }
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}