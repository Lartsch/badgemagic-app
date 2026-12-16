import 'dart:math' as math;

import 'fx_support.dart';
import 'np_random.dart';

// Portrait canvas as originally specified (_PT_ROWS = 44, _PT_COLS = 11, _PT_CX = 5).
const int _ptRows = 44;
const int _ptCols = 11;
const int _ptCx = 5;

// _SAFE_STARS: (x, y, cycles, phase0) — steady stars plus duty-cycled ones.
const List<List<num>> _safeStars = <List<num>>[
  <num>[9, 2, 2, 0.2],
  <num>[2, 5, 3, 0.15],
  <num>[6, 9, 0, 0.0],
  <num>[0, 13, 2, 0.78],
  <num>[10, 17, 3, 0.85],
  <num>[4, 21, 2, 0.45],
  <num>[8, 26, 0, 0.0],
  <num>[1, 29, 2, 0.62],
  <num>[7, 33, 3, 0.2],
  <num>[3, 36, 2, 0.72],
  <num>[9, 38, 0, 0.0],
  <num>[1, 7, 3, 0.7],
];

// _UFO saucer sprite (5 rows x 11 wide = edge-to-edge, painted at
// column 0 + c). Grew from 3x9 - the brief said the saucer could be
// bigger ("enough vertical space"): dome, shoulder, full rim, lamp row,
// hull taper. Max top row is svc=2 + 4 = row 6, still clear of the
// rise target.
const List<String> _ufo = <String>[
  '....###....', // dome
  '..#######..', // shoulder
  '###########', // rim
  '.#.#.#.#.#.', // hull lamps
  '..#######..', // hull taper
];
// _UFO_LIT: lamp cols on the hull lamp row (svc + 3).
const List<int> _ufoLit = <int>[1, 3, 5, 7, 9];

// _PERSON stick man (8 rows x 7 wide), painted at columns 2 + wig + c.
const List<String> _person = <String>[
  '...#...', // head top
  '..###..', // head
  '...#...', // neck
  '.#####.', // arms out
  '...#...', // torso
  '...#...', // torso
  '..#.#..', // legs
  '.#...#.', // feet
];

/// Effect helper `fx_beam` — [PORTRAIT] a hovering saucer beams up
/// a stick man, then pockets it.
///
/// Per active frame `f` an `np.random.RandomState(f)` → [NpRandomState] is
/// constructed and draws one `random_sample()` per cone cell (row-major:
/// rows top..42, dc -hw..hw). The figure, halo, ground, man and saucer are
/// then painted in Python's order. Frames are transposed to (11, 44).
List<List<List<bool>>> fxBeam({required int nFrames, String? text}) {
  const int ground = 43;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    final List<List<bool>> grid = List<List<bool>>.generate(
        _ptRows, (_) => List<bool>.filled(_ptCols, false));
    _stars(grid, u);

    final int svc = fxRound(1 + math.sin(2 * math.pi * u * 2)); // gentle bob

    // beam as its OWN mask (1-cell halo gets cleared around the figure).
    // Stage windows tightened ~10% for the "increase speed a LITTLE"
    // note (stand .30->.27, beam .50->.44, rise .48->.44); the pockets
    // idle after the pocketing grows to compensate - action reads
    // faster, seam stays exact (windows are u constants, not scales).
    final List<List<bool>> beamM = List<List<bool>>.generate(
        _ptRows, (_) => List<bool>.filled(_ptCols, false));
    if (u >= 0.27 && u < 0.71) {
      final NpRandomState bn = NpRandomState(f);
      final int top = svc + _ufo.length; // hull underside
      for (int r = top; r < ground; r++) {
        final int hw = math.min(4, (r - top) ~/ 5); // cone widens slowly
        for (int dc = -hw; dc <= hw; dc++) {
          final int c = _ptCx + dc;
          if (c >= 0 && c < _ptCols && bn.randomSample() < 0.35) {
            beamM[r][c] = true;
          }
        }
      }
    }

    // figure position first - the halo has to exist before anything lands
    int cy = ground - _person.length; // standing: 35..42
    int wig = 0;
    if (u >= 0.27 && u < 0.71) {
      final double k = math.min(1.0, (u - 0.27) / 0.44);
      // rise target = hull lamp row (svc + _ufo.length - 1): the man
      // tucks behind the taller saucer exactly as at 3 rows
      cy = fxRound(ground.toDouble() -
          _person.length -
          (ground.toDouble() - _person.length - (svc + _ufo.length - 1)) * k);
      wig = (u * 8) % 1.0 < 0.5 ? 1 : 0;
    }
    final List<List<bool>> halo = List<List<bool>>.generate(
        _ptRows, (_) => List<bool>.filled(_ptCols, false));
    if (u < 0.71) {
      final int r0 = math.max(0, cy - 1);
      final int r1 = math.min(_ptRows, cy + _person.length + 1);
      final int c0 = math.max(0, 1 + wig);
      final int c1 = math.min(_ptCols, 10 + wig);
      for (int r = r0; r < r1; r++) {
        for (int c = c0; c < c1; c++) {
          halo[r][c] = true;
        }
      }
    }
    // grid |= beam_m & ~halo
    for (int r = 0; r < _ptRows; r++) {
      for (int c = 0; c < _ptCols; c++) {
        if (beamM[r][c] && !halo[r][c]) grid[r][c] = true;
      }
    }

    // steady ground / tufts painted AFTER the beam
    for (int c = 0; c < _ptCols; c++) {
      grid[ground][c] = true; // ground line
    }
    for (final int c in const <int>[1, 4, 9]) {
      grid[ground - 1][c] = true; // grass tufts
    }

    // stick man over the beam's leftovers
    if (u < 0.71) {
      for (int i2 = 0; i2 < _person.length; i2++) {
        final int r = cy + i2;
        final String row = _person[i2];
        for (int c = 0; c < row.length; c++) {
          if (row[c] != '#') continue;
          final int cc = 2 + wig + c;
          if (cc >= 0 && cc < _ptCols && r >= 0 && r < _ptRows) {
            grid[r][cc] = true;
          }
        }
      }
    }

    // saucer paints last: the cow slips behind the hull, never pops
    for (int i = 0; i < _ufo.length; i++) {
      final int r = svc + i;
      final String row = _ufo[i];
      for (int c = 0; c < row.length; c++) {
        if (row[c] == '#') grid[r][c] = true;
      }
    }
    for (final int c in _ufoLit) {
      grid[svc + 3][c] = true;
    }

    // frames.append(grid.T) — portrait canvas transposed to (H, W_PHYS)
    final List<List<bool>> out = List<List<bool>>.generate(
        _ptCols, (_) => List<bool>.filled(_ptRows, false));
    for (int r = 0; r < _ptCols; r++) {
      for (int c = 0; c < _ptRows; c++) {
        out[r][c] = grid[c][r];
      }
    }
    frames.add(out);
  }
  return frames;
}

/// Effect helper `_stars` — suspended sparkle cells that blink on a
/// per-star duty cycle (a cycle of 0 means permanently lit).
void _stars(List<List<bool>> grid, double u) {
  for (final List<num> star in _safeStars) {
    final int x = star[0].toInt();
    final int y = star[1].toInt();
    final int cyc = star[2].toInt();
    final double p0 = star[3].toDouble();
    if (cyc != 0 && (u * cyc + p0) % 1.0 >= 0.5) continue;
    grid[y][x] = true;
  }
}