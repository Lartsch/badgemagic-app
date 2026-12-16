import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_dna` — 3D rotating double helix spanning all
/// 11 rows with animated base rungs. Pure math, no RNG.
///
/// Reference: the full `fx_dna` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxDna({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    // int(round((f / n_frames) * 4)) — Python round() is ties-to-even.
    final int rungShift = fxRound((f / nFrames) * 4);
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    for (int x = 0; x < _wPhys; x++) {
      final double phase = x * 0.28 - t * 2;
      final double y1 = 5.0 + 4.7 * math.sin(phase);
      final double y2 = 5.0 + 4.7 * math.sin(phase + math.pi);
      final double z1 = math.cos(phase);
      final double z2 = math.cos(phase + math.pi);

      if (x % 4 == 0) {
        final int rMin = fxRound(math.min(y1, y2)); // int(round(min(y1, y2)))
        final int rMax = fxRound(math.max(y1, y2)); // int(round(max(y1, y2)))
        for (int r = math.max(0, rMin); r < math.min(_h, rMax + 1); r++) {
          if ((r + rungShift) % 2 == 0) {
            grid[r][x] = true;
          }
        }
      }

      // for y_val, z_val in ((y1, z1), (y2, z2))
      const int pairCount = 2;
      for (int i = 0; i < pairCount; i++) {
        final double yVal = i == 0 ? y1 : y2;
        final double zVal = i == 0 ? z1 : z2;
        final int ry = fxRound(yVal); // int(round(y_val))
        if (ry >= 0 && ry < _h) {
          grid[ry][x] = true;
        }
        if (zVal > 0.2 && ry + 1 >= 0 && ry + 1 < _h) {
          grid[ry + 1][x] = true;
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}