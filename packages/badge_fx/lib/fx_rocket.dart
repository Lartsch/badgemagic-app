import 'dart:math' as math;

import 'fx_support.dart';
import 'np_random.dart';
import 'py_random.dart';

// Portrait canvas as originally specified (P_COLS = H = 11, P_ROWS = W_PHYS = 44).
const int _pRows = 44;
const int _pCols = 11;

// Timeline windows & ship trajectory.
//
// Retuned at 3x (40-frame laps, u = f/40) to carve a PAUSE out of the end
// of every lap: after the ship clears frame the pad+stars hold alone for
// 8 frames (0.53 s at 15fps) before the next countdown. The lap is a
// fully packed budget - the break can only come from content - so the
//
//   hold [0..4]=5f | ignite [5..9]=5f | full smoke [10..15]=6f |
//   decay [16..21]=6f | gap [22..26]=5f | wisp fade [27..31]=5f |
//   BREAK [32..39]=8f
//
// split keeps every causal stage >= floor 5 while ending the climb at
// u=0.797 (ship gone: noseRow <= -7.5) instead of 0.955 - i.e. the climb
// traverses the same 42 rows ~10% quicker, the cost of the 0.5s break.
// The pre-launch gates moved 0.17/0.35 -> 0.125/0.25 to buy those frames.
const double _ignite = 0.125;
const double _lift = 0.25;
const double _exit = 0.82; // ship fully clear of frame at u ~= 0.80
const int _park = 32; // nose row parked
const int _travel = 42; // rows to clear

// _ROCKET_SHIP: 5x8 sprite, centred nose-up (painted at columns 3 + c).
const List<String> _ship = <String>[
  '..#..',
  '.###.',
  '#####',
  '##.##',
  '#####',
  '.###.',
  '.###.',
  '..#..',
];

// _ROCKET_STARS: (col, row, twinkle cycles, phase0); 0 cycles = steady star.
const List<List<num>> _stars = <List<num>>[
  <num>[9, 1, 2, 0.15],
  <num>[3, 2, 0, 0.0],
  <num>[6, 5, 3, 0.6],
  <num>[0, 4, 2, 0.45],
  <num>[1, 8, 0, 0.0],
  <num>[10, 7, 2, 0.8],
  <num>[8, 12, 3, 0.2],
  <num>[4, 18, 0, 0.0],
  <num>[10, 21, 2, 0.35],
  <num>[7, 27, 3, 0.7],
  <num>[2, 30, 2, 0.05],
  <num>[9, 33, 0, 0.0],
];

/// Effect helper `fx_rocket` — [PORTRAIT] countdown liftoff: a ship
/// on the pad ignites and climbs out of frame through a starry sky.
///
/// Per frame `f` TWO independent RNGs are built:
///  * `np.random.RandomState(f)` → [NpRandomState], only when the smoke
///    density `d > 0`: one `random_sample(lanes.sum())` draw whose values are
///    assigned to the lane mask in row-major order of the True cells.
///  * CPython `random.Random(f * 7 + 3)` → [PyRandom] (plus
///    `random.Random(f * 13 + 5)` for the wisps) for the flame/trail.
///
/// Returned frames are the portrait grid transposed to (11, 44).
List<List<List<bool>>> fxRocket({required int nFrames, String? text}) {
  // Steady structure (pad) and exhaust lanes, built once like the Python
  // module-level arrays (they are re-created per frame there too, but never
  // mutate).
  final List<List<bool>> pad = List<List<bool>>.generate(
      _pRows, (_) => List<bool>.filled(_pCols, false));
  for (int c = 2; c <= 8; c++) {
    pad[40][c] = true; // deck
  }
  for (int r = 41; r <= 42; r++) {
    pad[r][3] = true; // legs
    pad[r][7] = true;
  }
  for (int c = 0; c < _pCols; c++) {
    pad[43][c] = true; // ground line
  }
  const List<(int, int)> clouds = <(int, int)>[
    (15, 6),
    (16, 5),
    (16, 6),
    (16, 7),
    (24, 2),
    (25, 1),
    (25, 2),
    (25, 3),
  ];
  for (final (int r, int c) in clouds) {
    pad[r][c] = true;
  }

  final List<List<bool>> lanes = List<List<bool>>.generate(
      _pRows, (_) => List<bool>.filled(_pCols, false));
  for (int r = 39; r <= 43; r++) {
    for (int c = 0; c <= 2; c++) {
      lanes[r][c] = true;
    }
    for (int c = 8; c <= 10; c++) {
      lanes[r][c] = true;
    }
  }
  for (int r = 38; r <= 39; r++) {
    for (int c = 0; c <= 1; c++) {
      lanes[r][c] = true;
    }
    for (int c = 9; c <= 10; c++) {
      lanes[r][c] = true;
    }
  }
  // int(lanes.sum()) — True cells, enumerated in row-major order (this is
  // the order numpy's boolean-mask assignment fills).
  final List<(int, int)> laneCells = <(int, int)>[
    for (int r = 0; r < _pRows; r++)
      for (int c = 0; c < _pCols; c++)
        if (lanes[r][c]) (r, c),
  ];
  final int laneCount = laneCells.length;

  double noseRow(double u) {
    if (u < _lift) return _park.toDouble();
    final double k = math.max(0.0, (u - _lift) / (_exit - _lift));
    return _park - _travel * math.pow(k, 1.5).toDouble();
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  const int speedMult = 3;
  for (int f = 0; f < nFrames; f++) {
    // narrative %1: every staged window (ignite/lift/exit) lives in u<1,
    // so replaying the launch per cycle is what "faster" means here -
    // plain f*k/n would blank the sky for the remaining 3/4 of the loop.
    final double u = (f * speedMult / math.max(1, nFrames)) % 1.0;
    final List<List<bool>> grid = List<List<bool>>.generate(
        _pRows, (_) => List<bool>.filled(_pCols, false));

    // stars (twinkle gates skip their own threshold band -> seam-exact)
    for (final List<num> star in _stars) {
      final int x = star[0].toInt();
      final int y = star[1].toInt();
      final int cyc = star[2].toInt();
      final double p0 = star[3].toDouble();
      if (cyc != 0 && (u * cyc + p0) % 1.0 >= 0.5) continue;
      grid[y][x] = true;
    }

    // exhaust smoke density profile
    double d = 0.0;
    if (u >= _ignite && u < _lift) {
      d = (u - _ignite) / (_lift - _ignite);
    } else if (u >= _lift && u < 0.40) {
      d = 1.0;
    } else if (u >= 0.40 && u < 0.55) {
      d = 1.0 - (u - 0.40) / 0.15;
    }
    if (d > 0) {
      final NpRandomState r = NpRandomState(f);
      // grid[lanes] = values < 0.55*d — mask assignment fills the True cells
      // in row-major order.
      final List<double> values = r.randomSampleN(laneCount);
      for (int i = 0; i < laneCells.length; i++) {
        final (int rr, int cc) = laneCells[i];
        grid[rr][cc] = values[i] < 0.55 * d;
      }
    }
    // grid |= pad
    for (int r = 0; r < _pRows; r++) {
      for (int c = 0; c < _pCols; c++) {
        if (pad[r][c]) grid[r][c] = true;
      }
    }

    final int ytop = fxRound(noseRow(u));

    if (u >= _ignite && ytop < _pRows && ytop + _ship.length > 0) {
      final PyRandom rr = PyRandom(f * 7 + 3);
      final double k =
          math.min(1.0, math.max(0.0, (u - _lift) / (_exit - _lift)));
      if (u < _lift) {
        // ignition: flame forced sideways down the flame trench
        final int reach =
            1 + ((u - _ignite) / (_lift - _ignite) * 3).toInt();
        for (final int row in const <int>[41, 42]) {
          for (int dc = -reach; dc <= reach; dc++) {
            final int c = _pCols ~/ 2 + dc;
            if (c >= 0 && c < _pCols && rr.random() < 0.75) {
              grid[row][c] = true;
            }
          }
        }
      } else {
        // climbing: hard column under the nozzle, flickering +-1
        final int ln =
            fxRound(2.0 + 5.0 * k) + (rr.random() < 0.5 ? 1 : 0);
        for (int i = 0; i < ln; i++) {
          final int r = ytop + _ship.length + i;
          if (r >= 0 && r < _pRows) {
            grid[r][5] = true;
            if (i < ln - 1 && rr.random() < 0.5) {
              grid[r][5 + rr.choice(const <int>[-1, 1])] = true;
            }
          }
        }
        // exhaust trail: sparse boiling wisps below the flame
        if (ytop < _pRows) {
          // Trailing-wisp ease-out: [0.675 .. ship-gone) = [27..31] = 5f.
          final double fade = u < 0.675
              ? 1.0
              : math.max(0.0, (_exit - u) / (_exit - 0.675));
          final PyRandom rt = PyRandom(f * 13 + 5);
          final int base = ytop + _ship.length + ln;
          for (int i = 0; i < 7; i++) {
            final int r = base + i;
            if (r >= _pRows) break;
            if (rt.random() < 0.55 * fade) {
              grid[r][rt.choice(const <int>[4, 5, 6])] = true;
            }
          }
        }
      }
    }

    // the ship paints last (bulldozes through smoke; skips off-canvas rows)
    for (int i = 0; i < _ship.length; i++) {
      final int r = ytop + i;
      if (r >= 0 && r < _pRows) {
        final String row = _ship[i];
        for (int c = 0; c < row.length; c++) {
          if (row[c] == '#') grid[r][3 + c] = true;
        }
      }
    }

    // frames.append(grid.T) — portrait canvas transposed to (H, W_PHYS)
    final List<List<bool>> out = List<List<bool>>.generate(
        _pCols, (_) => List<bool>.filled(_pRows, false));
    for (int r = 0; r < _pCols; r++) {
      for (int c = 0; c < _pRows; c++) {
        out[r][c] = grid[c][r];
      }
    }
    frames.add(out);
  }
  return frames;
}