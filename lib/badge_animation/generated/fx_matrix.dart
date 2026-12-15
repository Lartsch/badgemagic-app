import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor: result always in `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_matrix` — periodic digital rain with shimmering
/// trails (100% seamless).
///
/// Reference: the full `fx_matrix` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxMatrix({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(38);

  // for _ in range(W_PHYS): length / span / cycles / offset, in that RNG order.
  final List<(int, int, int, double)> colsCfg =
      List<(int, int, int, double)>.generate(
    _wPhys,
    (_) {
      final int length = rng.randint(4, 8);
      final int span = _h + length + rng.randint(2, 7);
      final int cycles = rng.choice(const <int>[1, 2]);
      final double offset = rng.random();
      return (length, span, cycles, offset);
    },
  );

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final double u = f / nFrames;
    for (int col = 0; col < colsCfg.length; col++) {
      final (int length, int span, int cycles, double offset) = colsCfg[col];
      final double phase = _wrap(u * cycles + offset, 1.0);
      final int head = fxRound(phase * span) - 1;
      for (int tail = 0; tail < length; tail++) {
        final int row = head - tail;
        if (row >= 0 && row < _h) {
          if (tail == 0 || ((row * 7 + col * 13) % 5 != 0)) {
            grid[row][col] = true;
          }
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}