import 'fx_support.dart';

// Portrait canvas, mirroring led_badge.py's P_COLS = H = 11,
// P_ROWS = W_PHYS = 44; the physical frame is its transpose.
const int _pRows = 44;
const int _pCols = 11;

/// BIG rows 34..40; 34 clear rows above it.
const int _pTop = 34;

/// 9-7-5-3-1 V-tip heart (led_badge.py::IMPROVED_HEART).
const List<String> _big = <String>[
  '.##...##.',
  '####.####',
  '#########',
  '.#######.',
  '..#####..',
  '...###...',
  '....#....',
];

const List<String> _small = <String>['.##.##.', '#######', '.#####.', '..###..', '...#...'];
const List<String> _tiny = <String>['##.##', '#####', '.###.', '..#..'];

const int _rings = 3; // concurrent balloons (RISE/RINGS rows apart)
const int _cycles = 2; // rise runs per loop -> exact seam
const double _rise = 46.0; // travel per run; > panel, so balloons clip out

/// Port of `led_badge.py::fx_heart_balloons` — [PORTRAIT] source heart low
/// on the vertical strip, pulsing through THREE stages and releasing HEART
/// BALLOONS that float up the strip untouched. Pure math, no RNG.
///
/// Reference: the `fx_heart_balloons` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxHeartBalloons({required int nFrames, String? text}) {
  // balloon stencil = outline of BIG's solid shape, stamped at heart rows
  final List<List<bool>> stamp = List<List<bool>>.generate(
      _pRows, (_) => List<bool>.filled(_pCols, false));
  final int x0 = (_pCols - _big[0].length) ~/ 2;
  for (int r = 0; r < _big.length; r++) {
    for (int c = 0; c < _big[r].length; c++) {
      stamp[_pTop + r][x0 + c] = _big[r][c] == '#';
    }
  }
  // 4-neighbour erosion = solid fill
  final List<List<bool>> core =
      List<List<bool>>.generate(_pRows, (int r) => List<bool>.from(stamp[r]));
  for (int r = 1; r < _pRows; r++) {
    for (int c = 0; c < _pCols; c++) {
      core[r][c] = core[r][c] && stamp[r - 1][c];
    }
  }
  for (int r = 0; r < _pRows - 1; r++) {
    for (int c = 0; c < _pCols; c++) {
      core[r][c] = core[r][c] && stamp[r + 1][c];
    }
  }
  for (int r = 0; r < _pRows; r++) {
    for (int c = 1; c < _pCols; c++) {
      core[r][c] = core[r][c] && stamp[r][c - 1];
    }
  }
  for (int r = 0; r < _pRows; r++) {
    for (int c = 0; c < _pCols - 1; c++) {
      core[r][c] = core[r][c] && stamp[r][c + 1];
    }
  }
  final List<List<bool>> balloon = List<List<bool>>.generate(
      _pRows,
      (int r) => List<bool>.generate(
          _pCols, (int c) => stamp[r][c] && !core[r][c]));

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / (nFrames < 1 ? 1 : nFrames);
    final List<List<bool>> grid = List<List<bool>>.generate(
        _pRows, (_) => List<bool>.filled(_pCols, false));
    for (int j = 0; j < _rings; j++) {
      final double phase = ((u * _cycles + j / _rings) % 1.0);
      final int rise = fxRound(phase * _rise);
      if (rise >= _pRows) {
        continue;
      }
      // static stencil lifted `rise` rows: canvas[r - rise] = stencil[r]
      for (int r = 0; r < _pRows - rise; r++) {
        for (int c = 0; c < _pCols; c++) {
          if (balloon[rise + r][c]) {
            grid[r][c] = true;
          }
        }
      }
    }

    // 3-stage lub-dub: BIG peaks, SMALL shoulders, TINY rest
    final double p = (u * 4) % 1.0;
    final List<String> sprite;
    final int top;
    if (p < 0.08 || (p >= 0.72 && p < 1.0)) {
      sprite = _tiny;
      top = _pTop + 2;
    } else if (p < 0.15 || (p >= 0.65 && p < 0.72)) {
      // rising / falling shoulder
      sprite = _small;
      top = _pTop + 1;
    } else if (p < 0.32 || (p >= 0.48 && p < 0.65)) {
      // the two peaks
      sprite = _big;
      top = _pTop;
    } else {
      sprite = _small;
      top = _pTop + 1;
    }
    final int x0s = (_pCols - sprite[0].length) ~/ 2;
    for (int r = 0; r < sprite.length; r++) {
      for (int c = 0; c < sprite[r].length; c++) {
        if (sprite[r][c] == '#') {
          grid[top + r][x0s + c] = true;
        }
      }
    }
    frames.add(_transposePortrait(grid));
  }
  return frames;
}

/// Physical (rows, cols) -> (cols, rows) layout: `grid.T` in Python.
List<List<bool>> _transposePortrait(List<List<bool>> grid) {
  final int rows = grid.length;
  final int cols = grid[0].length;
  return List<List<bool>>.generate(
      cols, (int c) => List<bool>.generate(rows, (int r) => grid[r][c]));
}