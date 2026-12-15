import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor — `(u * cycles + p0) % 1.0`
/// and the splash trigger phase both need Python's always-non-negative
/// remainder, so keep the result in `[0, mod)`.
double _wrap(double v, double mod) => ((v % mod) + mod) % mod;

/// Port of `led_badge.py::fx_rain` — side-view downpour: fat 3-row cloud deck,
/// 1px slanted drops falling to the very bottom, splash crowns on impact and
/// two lightning strikes per loop.
///
/// Reference: the full `fx_rain` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxRain({required int nFrames, String? text}) {
  const List<(int, int)> clouds = <(int, int)>[(1, 16), (26, 16)];
  const List<String> cloudRows = <String>[
    '..####...####....',
    '.#############.##.',
    '##################.',
  ];
  // ORDERED rain: 11 evenly-spaced lanes, 2 drops each, uniform speed,
  // uniform lean, phases spread exactly 1/22 apart -> drop cells form a
  // regular diagonal lattice instead of a random scatter.
  final List<(double, double, int, int, int)> drops =
      <(double, double, int, int, int)>[];
  for (int lane = 0; lane < 11; lane++) {
    for (int j = 0; j < 2; j++) {
      drops.add((
        2.0 + 4.0 * lane, // column every 4 px
        (lane + 11 * j) / 22.0, // 22 evenly spread phases
        2, // identical fall cycles
        1, // identical lean, all one way
        1, // 1px drops
      ));
    }
  }
  // splash triggers are deliberately NOT aligned with the even fall phases:
  // per-lane scrambled offsets desynchronize impact order.
  final List<double> splRot = List<double>.generate(
      22, (int di) => (((di * 7) % 22) / 22) * 0.94);

  const List<(int, int)> shaft = <(int, int)>[
    (0, 3),
    (-1, 4),
    (-1, 5),
    (-2, 6),
    (-1, 7),
    (-2, 8),
    (-3, 9),
    (-3, 10),
  ];
  const List<(int, int)> fork = <(int, int)>[(1, 5), (2, 6)];

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nFrames;
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final int drift = (f * _wPhys) ~/ nFrames; // whole deck slides L->R, wraps

    for (final (int x0, int wdt) in clouds) {
      for (int ry = 0; ry < cloudRows.length; ry++) {
        final String row = cloudRows[ry];
        final int limit = wdt < row.length ? wdt : row.length;
        for (int i = 0; i < limit; i++) {
          if (row[i] == '#') {
            grid[ry][(x0 + i + drift) % _wPhys] = true;
          }
        }
      }
    }

    for (int dropI = 0; dropI < drops.length; dropI++) {
      final (double x0, double p0, int cycles, int wind, int length) =
          drops[dropI];
      final double age = _wrap(u * cycles + p0, 1.0);
      final double headX = x0 + wind * age;
      // fall runs past the panel edge: the drop is swallowed at row 10
      // (virtual row 11), then only its 2-pixel splash remains
      final double headY = 2.6 + age * (11.0 - 2.6);
      final int hx = _wrap(headX, 44.0).toInt(); // int(head_x % W_PHYS)
      final int hy = headY.toInt(); // int(head_y)
      final int lx = hx;
      for (int k = 0; k < length; k++) {
        final int sy = hy - k;
        final int sx = fxRound(headX - k * 0.9) % _wPhys;
        if (sy >= 0 && sy < _h - 1) {
          grid[sy][sx] = true;
        }
      }
      final double a = _wrap(age - 0.881 - splRot[dropI], 1.0);
      if (a < 0.03) {
        // brief 2-pip flash (~2 frames), diagonal L/R on the bottom row
        for (final int dx in const <int>[-1, 1]) {
          if (lx + dx >= 0 && lx + dx < _wPhys) {
            grid[_h - 1][lx + dx] = true;
          }
        }
      }
    }

    // occasional lightning: classic jagged bolt + fork, 2 zaps x 2 frames.
    final bool strike = (f >= 34 && f < 38) || (f >= 86 && f < 90);
    if (strike) {
      final int root = (f < 60 ? (9 + drift) : (34 + drift)) % _wPhys;
      final List<(int, int)> parts = f % 2 == 0
          ? <(int, int)>[...shaft, ...fork]
          : <(int, int)>[...shaft];
      for (final (int co, int r) in parts) {
        grid[r][(root + co) % _wPhys] = true;
      }
    }
    frames.add(grid);
  }
  return frames;
}