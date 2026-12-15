import 'fx_support.dart';

// Portrait canvas of fx_satellite: rows = y down, cols = x
// (mirrors led_badge.py's `_PT_ROWS, _PT_COLS = 44, 11`).
const int _ptRows = 44;
const int _ptCols = 11;

// (x, y, cycles/loop, phase): stars that never flicker out of phase.
const List<(int, int, int, double)> _safeStars =
    <(int, int, int, double)>[
  (9, 2, 2, 0.2),
  (2, 5, 3, 0.15),
  (6, 9, 0, 0.0),
  (0, 13, 2, 0.78),
  (10, 17, 3, 0.85),
  (4, 21, 2, 0.45),
  (8, 26, 0, 0.0),
  (1, 29, 2, 0.62),
  (7, 33, 3, 0.2),
  (3, 36, 2, 0.72),
  (9, 38, 0, 0.0),
  (1, 7, 3, 0.7),
];

// Diagonal satellite: solar-panel wings step down-left to down-right, a
// capsule module in the middle, and a dish on a short boom.
const List<String> _sat = <String>[
  '.....#.....', // antenna tip
  '....###....', // dish
  '....###....', // dish base
  '###.###.###', // array slat (open gaps to the module)
  '#.#######.#', // thin connection line pair 1 (2px hairlines)
  '###.###.###',
  '#.#.###.#.#', // plain perforated row = photovoltaic grid
  '###.###.###',
  '#.#######.#', // thin connection line pair 2
  '###.###.###', // array foot
  '....###....', // docking ring
  '.....#.....', // dock stub / boom
];

// shooting-star schedule: (t0, t1, start row, start col, dr, dc)
const List<(double, double, int, int, int, int)> _satStreaks =
    <(double, double, int, int, int, int)>[
  (0.10, 0.20, 30, 0, 1, 1), // low streak: clear of the ship
  (0.47, 0.57, 1, 10, 1, -1), // upper right -> left
  (0.74, 0.84, 0, 3, 1, 1), // top streak, ship is far below
];

/// Python `%` on a double with a positive divisor — wrapped into `[0, mod)`
/// for the star twinkle phases.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_satellite` — [PORTRAIT] a satellite glides down
/// the sky past a swirl of comets.
///
/// The Python canvas is 44 rows x 11 cols and every frame is returned
/// transposed (`frames.append(grid.T)`), so the port builds the portrait grid
/// and transposes it the same way.
///
/// Reference: the full `fx_satellite` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxSatellite({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / (nFrames > 1 ? nFrames : 1); // max(1, n_frames)
    final List<List<bool>> grid = List<List<bool>>.generate(
        _ptRows, (_) => List<bool>.filled(_ptCols, false));

    // stars twinkle on integer cycles
    for (final (int x, int y, int cyc, double p0) in _safeStars) {
      if (cyc != 0 && _wrap(u * cyc + p0, 1.0) >= 0.5) {
        continue;
      }
      grid[y][x] = true;
    }

    // ship pass: linear descent (straight down, no lateral drift)
    if (u >= 0.06 && u <= 0.94) {
      final double k = (u - 0.06) / 0.88;
      final int ytop = fxRound(-14 + 58 * k); // -14 .. 44: off both ends
      for (int i2 = 0; i2 < _sat.length; i2++) {
        final int r = ytop + i2;
        if (r >= 0 && r < _ptRows) {
          final String row = _sat[i2];
          for (int c = 0; c < row.length; c++) {
            if (row[c] == '#') {
              grid[r][c] = true;
            }
          }
        }
      }
    }

    // shooting stars LAST: the comets are never covered by the ship
    for (final (double t0, double t1, int r0, int c0, int dr, int dc)
        in _satStreaks) {
      if (u < t0 || u >= t1) {
        continue;
      }
      final int step = 11 < ((u - t0) / (t1 - t0) * 12).toInt()
          ? 11
          : ((u - t0) / (t1 - t0) * 12).toInt();
      final int hr = r0 + step * dr, hc = c0 + step * dc;
      for (int t = 0; t < 5; t++) {
        final int r = hr - t * dr, c = hc - t * dc;
        if (r >= 0 && r < _ptRows && c >= 0 && c < _ptCols) {
          grid[r][c] = true;
        }
      }
    }

    frames.add(_transpose(grid));
  }
  return frames;
}

/// Python's `grid.T` for the portrait canvas: result[row][col] = grid[col][row].
List<List<bool>> _transpose(List<List<bool>> grid) => List<List<bool>>.generate(
    _ptCols, (int r) => List<bool>.generate(_ptRows, (int c) => grid[c][r]));