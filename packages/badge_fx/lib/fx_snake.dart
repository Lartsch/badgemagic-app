import 'py_random.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

// Pacing: two cells of simulation per rendered frame (2x the original
// 15 cells/s), and +3 segments per pellet eaten. Length cap stays at the
// original 22 (user: length was good). Path quality is handled in the
// candidate cost (see _cmpCandidate): a straight-run bias against
// zigzag, plus a penalty for hugging the body's own tail-side so the
// snake keeps gaps and never doubles back one row/col alongside itself
// (at this resolution that reads as a thick double line).
const int _moveSteps = 2;
const int _growPerFood = 3;
const int _maxLen = 22;

// End-of-loop story (seam design). The simulation has memory, so frame 0
// can never match frame nFrames-1 mid-play - instead the loop TELLS a
// cause-and-effect death:
//   live game -> final 10f: snake SPRINTS to the nearest screen edge
//   (it freezes on contact instead of wandering) -> on impact a 10-frame
//   EXPLOSION burst erupts at the impact point (shell grows, thins out,
//   dies out as sparks - no full-row wall, just the crash itself)
//   -> food alone -> fresh spawn board, held static over the last 5
//   frames so it is IDENTICAL to the state frame 0 starts from (only the
//   food's 2-frame blink differs) -> wrap is a literal state match.
//   nFrames 120 => sprint 86..95, crash 96..105, food-only 106..114,
//   spawn 115..119.
const int _sprintAt = 10; // frames before impact spent sprinting
const int _crashPhase = 10; // explosion burst length
const int _clearPhase = 9; // food alone on an otherwise empty board
const int _spawnHold = 5; // fresh board held before the wrap

/// One candidate move. Key layout: `(exits == 0, cost, -exits,
/// (nr, nc))` — sorted ascending, `False < True`; cost is
/// `manhattan(food) + turn + squeeze` where
///  * `turn` (+1) steers only when the straight cell is genuinely worse
///    (straight-run bias - no zigzag planting),
///  * `squeeze` (+2) fires when the candidate touches the body beyond
///    the neck (Manhattan distance 1) - that is exactly the cell a
///    parallel double-line run would occupy, so the snake pays daylight
///    for hugging itself and otherwise keeps gaps.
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

/// Starting board - also the state held during the spawn-hold phase, i.e.
/// `frames[nFrames-1] == frames[0]` modulo food blink. A fresh snake of
/// length 6 parked mid-board = "new game", the same board frame 0 opens on.
List<(int, int)> _freshSnake() => <(int, int)>[
      (5, 10),
      (5, 9),
      (5, 8),
      (5, 7),
      (5, 6),
      (5, 5),
    ];

/// Effect helper `fx_snake` — autonomous Nokia-style AI Snake
/// hunting food pellets.
///
List<List<List<bool>>> fxSnake({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(55);
  List<(int, int)> snake = _freshSnake();
  (int, int) food = (5, 28);
  int grow = 0; // unflushed growth, +1 kept tail per remaining count

  const List<(int, int)> dirs =
      <(int, int)>[(-1, 0), (1, 0), (0, -1), (0, 1)];

  // Death/spawn boundaries scale with the loop so short renders keep a
  // sane story; nFrames=120 => impact 96, crash ends 106, spawn 115.
  final int deathAt = nFrames < 40
      ? nFrames
      : nFrames - _crashPhase - _clearPhase - _spawnHold;
  final int crashEnd = deathAt + _crashPhase;
  final int spawnAt = nFrames - _spawnHold;
  final int sprintAt = deathAt - _sprintAt; // sprint starts here
  // Which edge the snake is driven into: picked when the sprint starts
  // (the nearer one), and where the impact cell will sit.
  int edgeSide = -1;
  // Impact cell, captured exactly at the moment the live game ends.
  int impactR = -1;
  int impactC = -1;

  // One simulation step. edge >= 0 forces a sprint toward that screen
  // edge instead of the food: the head FREEZES on contact (that is the
  // impact), otherwise the normal food-seeking AI runs with the
  // turn/squeeze costs from _cmpCandidate.
  void step(int edge) {
    final (int headR, int headC) = snake[0];
    if (edge >= 0 && headR == edge) {
      return; // pinned against the screen edge - impact reached
    }
    final Set<(int, int)> bodySet =
        snake.sublist(0, snake.length - 1).toSet();
    // Body beyond the neck: candidates touching these are hugging the
    // snake's own side (the double-line configuration) -> squeeze cost.
    final Set<(int, int)> farBody = snake.length > 2
        ? snake.sublist(2).toSet()
        : const <(int, int)>{};
    final (int, int) heading = snake.length >= 2
        ? (headR - snake[1].$1, headC - snake[1].$2)
        : (0, 0);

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
        final int cost = edge >= 0
            ? (nr - edge).abs()
            : (nr - food.$1).abs() +
                (nc - food.$2).abs() +
                ((nr - headR != heading.$1 || nc - headC != heading.$2)
                    ? 1
                    : 0) +
                (farBody.any(((int, int) g) =>
                        (g.$1 - nr).abs() + (g.$2 - nc).abs() == 1)
                    ? 2
                    : 0);
        candidates.add((exits == 0, cost, -exits, nr, nc));
      }
    }

    if (candidates.isEmpty) {
      // Fully enclosed: freeze in place (astronomically rare at 22 cells
      // on a 44x11 board, and a freeze still reads as "the snake is dead"
      // during the death phase instead of teleporting like the old reset).
      return;
    }
    candidates.sort(_cmpCandidate);
    final (int, int) nxt = (candidates[0].$4, candidates[0].$5);
    snake.insert(0, nxt);
    if (nxt == food) {
      grow += _growPerFood;
      food = _spawnFood(rng, snake.toSet());
    }
    if (grow > 0) {
      grow--;
    } else {
      snake.removeLast();
    }
    while (snake.length > _maxLen) {
      snake.removeLast();
    }
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final bool live = f < deathAt;
    final bool spawning = f >= spawnAt;
    final bool crashing = f >= deathAt && f < crashEnd;
    if (f == sprintAt && edgeSide < 0) {
      // nearer edge, measured from where the head stands at sprint start
      edgeSide = snake[0].$1 <= 5 ? 0 : _h - 1;
    }
    if (f == deathAt) {
      impactR = snake[0].$1;
      impactC = snake[0].$2;
    }

    // --- draw the current state FIRST (draw-then-step), so frame 0 shows
    // the untouched fresh board and the spawn hold can mirror it exactly.
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    if (live || spawning) {
      final List<(int, int)> shown = spawning ? _freshSnake() : snake;
      for (final (int r, int c) in shown) {
        grid[r][c] = true;
      }
    }

    // Crash burst at the impact point, 10 frames: solid shell grows
    // (t0..t2), thins to parity dots (t3..t4), then sparks twinkle out
    // (t5..t9). Clipped by the board naturally (impact sits on an edge).
    if (crashing && impactR >= 0) {
      final int t = f - deathAt;
      for (int r = 0; r < _h; r++) {
        for (int c = 0; c < _wPhys; c++) {
          final int d = (r - impactR).abs() > (c - impactC).abs()
              ? (r - impactR).abs()
              : (c - impactC).abs(); // Chebyshev shell distance
          bool on;
          if (t <= 2) {
            on = d <= t + 1; // solid shell grows: 3x3, ring2, ring3
          } else if (t == 3) {
            on = d <= 3 && (r + c) % 2 == 0; // thin to half density
          } else if (t == 4) {
            on = d <= 1 || (d == 3 && (r + c) % 2 == 1); // core + strays
          } else if (t == 5) {
            on = d <= 4 && (r + c + t) % 3 == 0;
          } else if (t == 6) {
            on = d <= 4 && (r + c + t) % 4 == 0;
          } else if (t == 7) {
            on = d <= 5 && (r + 2 * c + t) % 5 == 0;
          } else if (t == 8) {
            on = d <= 5 && (r + 2 * c + t) % 6 == 0;
          } else {
            on = d <= 4 && (2 * r + c + t) % 7 == 0; // dying embers
          }
          if (on) {
            grid[r][c] = true;
          }
        }
      }
    }

    // food: blinks all game, alone during [crashEnd, spawnAt), gone on the
    // spawn board (frame 0 re-lights it - 1px of the seam, by design).
    final bool showFood = live || (crashEnd <= f && f < spawnAt);
    if (showFood && f % 2 == 0) {
      grid[food.$1][food.$2] = true;
    }
    frames.add(grid);

    // --- then advance the simulation while the game is live.
    if (live) {
      final int seek = (f >= sprintAt && edgeSide >= 0) ? edgeSide : -1;
      for (int s = 0; s < _moveSteps; s++) {
        step(seek);
      }
    }
  }
  return frames;
}