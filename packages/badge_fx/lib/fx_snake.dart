import 'py_random.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// One candidate move, mirroring Python's tuple ordering
/// `(exits == 0, dist, -exits, (nr, nc))` — sorted ascending, `False < True`,
/// ties broken by distance, then more exits first, then row/column.
int _cmpCandidate(
    (bool, int, int, int, int) a, (bool, int, int, int, int) b) {
  if (a.$1 != b.$1) return a.$1 ? 1 : -1;
  if (a.$2 != b.$2) return a.$2 - b.$2;
  if (a.$3 != b.$3) return a.$3 - b.$3;
  if (a.$4 != b.$4) return a.$4 - b.$4;
  return a.$5 - b.$5;
}

/// `spawn_food(occupied)`: up to 100 uniform candidate cells, first free one
/// wins; falls back to (0, 0). Two `randint` draws per attempt, in order.
(int, int) _spawnFood(PyRandom rng, Set<(int, int)> occupied) {
  for (int i = 0; i < 100; i++) {
    final (int, int) cand =
        (rng.randint(0, _h - 1), rng.randint(0, _wPhys - 1));
    if (!occupied.contains(cand)) {
      return cand;
    }
  }
  return (0, 0);
}

/// Port of `led_badge.py::fx_snake` — autonomous Nokia-style AI Snake
/// hunting food pellets.
///
/// Reference: the full `fx_snake` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxSnake({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(55);
  List<(int, int)> snake = <(int, int)>[
    (5, 10),
    (5, 9),
    (5, 8),
    (5, 7),
    (5, 6),
    (5, 5),
  ];
  (int, int) food = (5, 28);

  const List<(int, int)> dirs =
      <(int, int)>[(-1, 0), (1, 0), (0, -1), (0, 1)];

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final (int headR, int headC) = snake[0];
    final Set<(int, int)> bodySet =
        snake.sublist(0, snake.length - 1).toSet();

    final List<(bool, int, int, int, int)> candidates =
        <(bool, int, int, int, int)>[];
    for (final (int dr, int dc) in dirs) {
      final int nr = headR + dr;
      final int nc = headC + dc;
      if (nr >= 0 &&
          nr < _h &&
          nc >= 0 &&
          nc < _wPhys &&
          !bodySet.contains((nr, nc))) {
        int exits = 0;
        for (final (int adr, int adc) in dirs) {
          if (nr + adr >= 0 &&
              nr + adr < _h &&
              nc + adc >= 0 &&
              nc + adc < _wPhys &&
              !bodySet.contains((nr + adr, nc + adc))) {
            exits++;
          }
        }
        final int dist = (nr - food.$1).abs() + (nc - food.$2).abs();
        candidates.add((exits == 0, dist, -exits, nr, nc));
      }
    }

    if (candidates.isEmpty) {
      snake = <(int, int)>[(5, 10), (5, 9), (5, 8), (5, 7), (5, 6)];
      food = _spawnFood(rng, snake.toSet());
    } else {
      candidates.sort(_cmpCandidate);
      final (int, int) nxt = (candidates[0].$4, candidates[0].$5);
      snake.insert(0, nxt);
      if (nxt == food) {
        if (snake.length > 22) {
          snake.removeLast();
        }
        food = _spawnFood(rng, snake.toSet());
      } else {
        snake.removeLast();
      }
    }

    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (final (int r, int c) in snake) {
      grid[r][c] = true;
    }
    if (f % 2 == 0) {
      grid[food.$1][food.$2] = true;
    }
    frames.add(grid);
  }
  return frames;
}