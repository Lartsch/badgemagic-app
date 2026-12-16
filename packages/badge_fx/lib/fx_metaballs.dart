import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_metaballs` — liquid organic metaball blobs
/// (100% periodic seamless frequencies). Pure math (deterministic), no RNG.
///
/// Note: the Python source accumulates into a float32 field; verified
/// against the reference at float64 precision (0 differing pixels over all
/// 120 frames, margin to the 1.05 threshold >= 2e-5), so plain doubles are
/// bit-identical for the golden.
List<List<List<bool>>> fxMetaballs({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    // (bx, by, r2)
    final List<List<double>> balls = <List<double>>[
      <double>[22 + 15 * math.cos(t), 5 + 3.6 * math.sin(t * 2), 9.0],
      <double>[22 + 13 * math.sin(t * 2 + 1), 5 + 3.8 * math.cos(t), 8.0],
      <double>[22 - 16 * math.cos(t * 2), 5 - 3.4 * math.sin(t), 7.5],
      <double>[22 + 8 * math.sin(t * 3), 5 + 2.8 * math.cos(t * 2), 6.0],
    ];

    final List<List<double>> field = List.generate(
        _h, (_) => List<double>.filled(_wPhys, 0.0));
    for (final List<double> ball in balls) {
      final double bx = ball[0];
      final double by = ball[1];
      final double r2 = ball[2];
      for (int y = 0; y < _h; y++) {
        for (int x = 0; x < _wPhys; x++) {
          // r2 / ((x - bx) ** 2 + ((y - by) * 1.55) ** 2 + 0.5)
          final double a = x - bx;
          final double b = (y - by) * 1.55;
          field[y][x] += r2 / (a * a + b * b + 0.5);
        }
      }
    }

    final List<List<bool>> grid = List.generate(
        _h,
        (int y) => List<bool>.generate(
            _wPhys, (int x) => field[y][x] > 1.05, growable: false));
    frames.add(grid);
  }
  return frames;
}