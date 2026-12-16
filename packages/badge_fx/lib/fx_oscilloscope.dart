import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_oscilloscope` — AM/FM modulated synthesizer
/// waveform with harmonic overtones. Pure math (deterministic), no RNG.
///
/// Reference: the `fx_oscilloscope` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxOscilloscope({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int x = 0; x < _wPhys; x += 4) {
      grid[5][x] = true;
    }
    final double envelope = 0.55 + 0.45 * math.sin(t * 2);
    int? prevY;
    for (int x = 0; x < _wPhys; x++) {
      // u = x / W_PHYS * 2 * math.pi  (left-to-right grouping preserved)
      final double u = x / _wPhys * 2 * math.pi;
      final double carrier =
          math.sin(u * 3 - t * 4 + 1.4 * math.sin(u * 2 + t * 2));
      final double overtone = 0.35 * math.cos(u * 7 + t * 6);
      // int(round(5.0 + 4.8 * envelope * (carrier + overtone) / 1.35))
      final double py0 =
          5.0 + 4.8 * envelope * (carrier + overtone) / 1.35;
      int py = fxRound(py0);
      if (py < 0) {
        py = 0;
      } else if (py > _h - 1) {
        py = _h - 1;
      }
      grid[py][x] = true;
      if (prevY != null && (py - prevY).abs() > 1) {
        final int step = py > prevY ? 1 : -1;
        for (int midY = prevY + step; midY != py; midY += step) {
          grid[midY][x] = true;
        }
      }
      prevY = py;
    }
    frames.add(grid);
  }
  return frames;
}