import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_lissajous` — parametric Lissajous figure-8
/// with a seamless phosphor trail sampled at its own rate (independent of
/// the frame budget). Pure math (deterministic), no RNG.
List<List<List<bool>>> fxLissajous({required int nFrames, String? text}) {
  const int trailLen = 28;
  const double trailSpan = 0.24; // the glow always covers this much of a cycle
  final double step = 2 * math.pi / nFrames;
  final double trailStep = trailSpan * 2 * math.pi / trailLen;

  // def sample(t): px = int(round(21.5 + 20.5 * sin(3t + pi/4)))
  //                py = int(round(5.0 + 5.0 * sin(4t)))   -> (py, px)
  List<int> sample(double t) {
    final int px = fxRound(21.5 + 20.5 * math.sin(3 * t + math.pi / 4));
    final int py = fxRound(5.0 + 5.0 * math.sin(4 * t));
    return <int>[py, px];
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = f * step;
    // The glow is sampled at its own rate: trail[i] = sample(t - (27 - i)
    // * trail_step) for i in 0..27.
    final List<List<int>> trail = <List<int>>[
      for (int i = 0; i < trailLen; i++)
        sample(t - (trailLen - 1 - i) * trailStep),
    ];
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int idx = 0; idx < trail.length; idx++) {
      if (idx > trail.length - 13 || (idx % 2 == 0)) {
        final int r = trail[idx][0];
        final int c = trail[idx][1];
        grid[r][c] = true;
      }
    }
    frames.add(grid);
  }
  return frames;
}