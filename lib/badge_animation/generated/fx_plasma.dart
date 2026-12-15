import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_plasma` — multi-sine interference plasma
/// (seamless). Pure math, no RNG.
///
/// Reference:
/// ```python
/// def fx_plasma(n_frames, **_):
///     frames = []
///     y, x = np.mgrid[0:H, 0:W_PHYS]
///     for f in range(n_frames):
///         t = 2 * math.pi * f / n_frames
///         v1 = np.sin(x * 0.25 + t)
///         v2 = np.sin(y * 0.55 - t * 2)
///         v3 = np.sin(np.hypot(x - 22 + 10 * np.cos(t),
///                               y - 5 + 3 * np.sin(t)) * 0.45 - t * 2)
///         frames.append((v1 + v2 + v3) > 0.6)
///     return frames
/// ```
List<List<List<bool>>> fxPlasma({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    // Hoisted per frame — computed once in numpy as scalar broadcasts too.
    final double tenCosT = 10 * math.cos(t);
    final double threeSinT = 3 * math.sin(t);
    final double tTimes2 = t * 2;
    frames.add(List<List<bool>>.generate(_h, (int y) {
      final double yTerm = (y - 5) + threeSinT; // y - 5 + 3 * sin(t)
      final double v2 = math.sin(y * 0.55 - tTimes2);
      return List<bool>.generate(_wPhys, (int x) {
        final double xTerm = (x - 22) + tenCosT; // x - 22 + 10 * cos(t)
        // math.hypot(a, b) == sqrt(a*a + b*b) for these magnitudes.
        final double radius = math.sqrt(xTerm * xTerm + yTerm * yTerm);
        final double v1 = math.sin(x * 0.25 + t);
        final double v3 = math.sin(radius * 0.45 - tTimes2);
        return (v1 + v2) + v3 > 0.6;
      });
    }));
  }
  return frames;
}