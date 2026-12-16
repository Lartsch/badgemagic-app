import 'fx_support.dart';
import 'np_random.dart';

// Canvas constants from led_badge.py: W_PHYS = 44, H = 11.
const int _h = 11;
const int _wPhys = 44;

// Conway's Life: 3x3 glider template OR-ed into randomised windows.
const List<List<int>> _glider = <List<int>>[
  <int>[0, 1, 0],
  <int>[0, 0, 1],
  <int>[1, 1, 1],
];

/// Port of `led_badge.py::fx_life` — Conway's Game of Life with period-2
/// oscillator detection & glider injection.
///
/// One `np.random.default_rng(1337)` lives OUTSIDE the frame loop: it seeds
/// the initial soup (`rng.random((H, W_PHYS)) > 0.68`, row-major fill) and is
/// re-entered inside the loop for the glider window draws, in Python's call
/// order (row then col, three times per injection).
List<List<List<bool>>> fxLife({required int nFrames, String? text}) {
  final Pcg64 rng = Pcg64.forSeed(1337);
  // grid = rng.random((H, W_PHYS)) > 0.68 — shaped draws fill row-major with
  // sequential .random() calls.
  List<List<bool>> grid = List<List<bool>>.generate(
    _h,
    (_) => List<bool>.generate(_wPhys, (_) => rng.random() > 0.68),
  );
  // prev1 = np.zeros_like(grid); prev2 = np.zeros_like(grid)
  List<List<bool>> prev1 = _zeros();
  List<List<bool>> prev2 = _zeros();

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int step = 0; step < nFrames; step++) {
    frames.add(_copy(grid));

    // neighbors = sum over the 8 shifted copies of grid
    // (np.roll wraps around; summing over the symmetric dy/dx set lets us
    // count the 8 neighbours directly).
    final List<List<int>> neighbors = List<List<int>>.generate(
      _h,
      (int r) => List<int>.generate(
        _wPhys,
        (int c) {
          int n = 0;
          for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
              if (dy == 0 && dx == 0) continue;
              if (grid[fxMod(r + dy, _h)][fxMod(c + dx, _wPhys)]) n++;
            }
          }
          return n;
        },
      ),
    );

    // next_grid = (neighbors == 3) | (grid & (neighbors == 2))
    final List<List<bool>> next = List<List<bool>>.generate(
      _h,
      (int r) => List<bool>.generate(
        _wPhys,
        (int c) {
          final int n = neighbors[r][c];
          return n == 3 || (grid[r][c] && n == 2);
        },
      ),
    );

    final bool stuck = _equal(next, prev1) ||
        _equal(next, prev2) ||
        _countTrue(next) < 8;
    if (stuck) {
      // r0 = int(rng.integers(0, H - 3)); c0 = int(rng.integers(0, W-3))
      for (int g = 0; g < 3; g++) {
        final int r0 = rng.integers(0, _h - 3);
        final int c0 = rng.integers(0, _wPhys - 3);
        for (int dr = 0; dr < 3; dr++) {
          for (int dc = 0; dc < 3; dc++) {
            if (_glider[dr][dc] == 1) next[r0 + dr][c0 + dc] = true;
          }
        }
      }
    }
    // prev2, prev1, grid = prev1, grid, next_grid
    prev2 = prev1;
    prev1 = grid;
    grid = next;
  }
  return frames;
}

List<List<bool>> _zeros() =>
    List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

List<List<bool>> _copy(List<List<bool>> src) => List<List<bool>>.generate(
    _h, (int r) => List<bool>.from(src[r]));

/// `np.array_equal(a, b)` for boolean grids.
bool _equal(List<List<bool>> a, List<List<bool>> b) {
  for (int r = 0; r < _h; r++) {
    for (int c = 0; c < _wPhys; c++) {
      if (a[r][c] != b[r][c]) return false;
    }
  }
  return true;
}

/// `np.sum(grid)` for a boolean grid: count of true cells.
int _countTrue(List<List<bool>> grid) {
  int n = 0;
  for (int r = 0; r < _h; r++) {
    for (int c = 0; c < _wPhys; c++) {
      if (grid[r][c]) n++;
    }
  }
  return n;
}