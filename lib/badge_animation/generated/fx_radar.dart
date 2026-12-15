import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor — `(beam_ang - ang) % 2π`
/// goes negative for early frames, so wrap into `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_radar` — rotating submarine/air-traffic radar
/// sweep illuminating target blips.
///
/// Reference: the full `fx_radar` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxRadar({required int nFrames, String? text}) {
  final List<(double, double)> blips = <(double, double)>[
    (10.0, 2.0),
    (33.0, 2.5),
    (15.0, 8.5),
    (29.0, 8.0),
    (22.0, 1.0),
    (6.0, 6.0),
    (38.0, 6.5),
  ];
  const double cx = 21.5, cy = 5.0;
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double beamAng = (2 * math.pi * f / nFrames) - math.pi;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    grid[fxRound(cy)][fxRound(cx)] = true;

    for (int step = 1; step < 22; step++) {
      final int px = fxRound(cx + math.cos(beamAng) * step);
      final int py = fxRound(cy + math.sin(beamAng) * step * 0.5);
      if (px >= 0 && px < _wPhys && py >= 0 && py < _h) {
        grid[py][px] = true;
      }
    }

    for (final (double bx, double by) in blips) {
      final double ang = math.atan2((by - cy) * 2.0, bx - cx);
      final double lag = _wrap(beamAng - ang, 2 * math.pi);
      final int ix = fxRound(bx), iy = fxRound(by);
      if (lag < 0.45) {
        for (final int dr in const <int>[0, 1]) {
          for (final int dc in const <int>[0, 1]) {
            if (iy + dr >= 0 &&
                iy + dr < _h &&
                ix + dc >= 0 &&
                ix + dc < _wPhys) {
              grid[iy + dr][ix + dc] = true;
            }
          }
        }
      } else if (lag < 2.2) {
        grid[iy][ix] = true;
      }
    }

    frames.add(grid);
  }
  return frames;
}