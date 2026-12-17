import 'fx_support.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

// ---------------------------------------------------------------------------
// Arcade-authentic Pac-Man story (rewrite per user: "make sense to people
// who know the game"). Single dot corridor (row 5), 120-frame loop:
//
//   Stage A  f 0..42   pac waits at the left edge (3f), turns right and
//                      chomps down the corridor; ghost ENTERS from the
//                      left edge (its home pen is off-screen there) and
//                      trails the hunt. Dots die exactly when the mouth
//                      front passes each column.
//   Stage B  f 43..47  corner: pac's mouth reaches c43 -> power pellet
//                      (3x3, cols 41..43) eaten the SAME frame it turns
//                      and the ghost turns FRIGHTENED instantly - the
//                      classic trigger. Beat: pac holds in the corner
//                      mouth-open while the inverted ghost starts to
//                      creep away.
//   Stage C  f 48..57  reversal: pac now chases the frightened ghost
//                      LEFT (1 col/f vs the frightened 1/3 col/f crawl -
//                      frightened ghosts are slow, and they flee).
//   Stage D  f 58..66  CAUGHT: ghost swallowed at c21..27, classic "200"
//                      pops in the exact death spot (pac holds mouth open
//                      to the right of it, clear of every glyph cell).
//   Stage E  f 67..89  released: only the ghost's EYES remain and stream
//                      back left - toward home - until they clear the
//                      display edge.
//   Stage F  f 64..114 dots respawn in a staggered right-to-left wave
//                      (new round forming), power pellet reappears at 114
//                      already back on its 8f blink phase so f119 pixel-
//                      matches f0: seam = 0.
//
// Chomp is tied to columns travelled (not raw f), mouth override while
// pac holds (eat beat + "200" beat), and every blink/scroll cycle is a
// divisor of 120 (8f pellet blink) -> the loop never strobes or pops.
// Pure math, no RNG.
// ---------------------------------------------------------------------------

const List<List<int>> _pacOpenR = <List<int>>[
  <int>[0, 1, 1, 1, 1, 0, 0],
  <int>[1, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 0, 0, 0],
  <int>[1, 1, 1, 0, 0, 0, 0],
  <int>[1, 1, 1, 1, 0, 0, 0],
  <int>[1, 1, 1, 1, 1, 1, 0],
  <int>[0, 1, 1, 1, 1, 0, 0],
];
const List<List<int>> _pacClosed = <List<int>>[
  <int>[0, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[0, 1, 1, 1, 1, 1, 0],
];

/// Hunting ghost (home pen = off-screen left; drawn entering/facing right).
const List<List<int>> _ghost = <List<int>>[
  <int>[0, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 0, 1, 1, 0, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 0, 1, 0, 1, 0, 1],
];

/// Frightened ghost: same dome silhouette (reads as "the same ghost")
/// but round wide-set eyes (r2) and the zigzag scared mouth (r4) - the
/// two details a player recognises instantly.
const List<List<int>> _ghostFright = <List<int>>[
  <int>[0, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 0, 1, 0, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 0, 1, 0, 1, 0, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 0, 1, 0, 1, 0, 1],
];

/// Released eyes: two small round eyes that stream back to the pen.
const List<List<int>> _ghostEyes = <List<int>>[
  <int>[0, 0, 0, 0, 0, 0, 0],
  <int>[0, 0, 0, 0, 0, 0, 0],
  <int>[0, 0, 0, 0, 0, 0, 0],
  <int>[0, 1, 0, 0, 0, 1, 0],
  <int>[1, 1, 1, 0, 1, 1, 1],
  <int>[0, 1, 0, 0, 0, 1, 0],
  <int>[0, 0, 0, 0, 0, 0, 0],
];

/// Classic 3x5 digits for the "200" score popup.
const List<List<int>> _digit2 = <List<int>>[
  <int>[1, 1, 1],
  <int>[0, 0, 1],
  <int>[1, 1, 1],
  <int>[1, 0, 0],
  <int>[1, 1, 1],
];
const List<List<int>> _digit0 = <List<int>>[
  <int>[1, 1, 1],
  <int>[1, 0, 1],
  <int>[1, 0, 1],
  <int>[1, 0, 1],
  <int>[1, 1, 1],
];

/// Ordinary corridor dots (row 5) + the frame each is chomped and the
/// frame it respawns (staggered new-round wave).
const List<int> _dotCols = <int>[8, 14, 20, 26, 32, 38];
const Map<int, int> _dotRegrowFrame = <int, int>{
  38: 64,
  32: 72,
  26: 80,
  20: 88,
  14: 96,
  8: 104,
};

// Power pellet: 3x3 in the right corner (rows 4..6, cols 41..43); slow
// 8f blink (8 divides 120 -> f119 and f0 sit on the same blink phase).
const int _pellow0 = 41;
const int _pelRow0 = 4;
const int _pelEatFrame = 43; // mouth front reaches c43 (pac at x=37)
const int _pelRegrowFrame = 114;

// Stage frames (see story header; every stage >= 5 real frames).
const int _runEnd = 42; // chomp run right
const int _turnFrame = 43; // eat + turn + fright, all one beat
const int _chaseStart = 48; // reversal
const int _killFrame = 58; // ghost swallowed, "200" pops
const int _popupEnd = 66; // popup held through here
const int _eyesStart = 67; // eyes released
const int _eyesGone = 90; // eyes clear the left edge

/// Paint a sprite (foreground=1 cells) at (x0, y0), clipped.
void _blit(List<List<bool>> grid, List<List<int>> sprite, int x0, int y0,
    {required bool flipX}) {
  for (int r = 0; r < sprite.length; r++) {
    for (int c = 0; c < sprite[r].length; c++) {
      final int sc = flipX ? sprite[r].length - 1 - c : c;
      final int dr = y0 + r;
      final int dc = x0 + c;
      if (sprite[r][sc] == 1 &&
          dr >= 0 &&
          dr < _h &&
          dc >= 0 &&
          dc < _wPhys) {
        grid[dr][dc] = true;
      }
    }
  }
}

int _pacXAt(int f) {
  if (f <= 2) return 0; // dwell at the start line, facing left
  if (f <= _turnFrame) return fxRound((f - 3) * 37 / 40); // 0 -> 37
  if (f < _chaseStart) return 37; // corner hold (beat)
  if (f < _killFrame) return 37 - (f - _chaseStart); // pursuit left
  if (f <= _popupEnd) return 27; // hold through the "200"
  return 27 - fxRound((f - _popupEnd - 1) * 27 / 52); // f67: 27, f119: 0
}

/// Ghost left coordinate per frame (also used to decide visibility).
int _ghostXAt(int f) {
  if (f <= 5) return -7; // home pen, off-screen
  if (f <= _runEnd) return -7 + fxRound((f - 6) * 33 / 36); // enters -> 26
  if (f <= _killFrame) return 26 - fxRound((f - _turnFrame) / 3); // flees
  if (f < _eyesStart) return -7; // swallowed: nothing to draw
  if (f < _eyesGone) return 18 - fxRound((f - _eyesStart) * 25 / 23);
  return -7; // eyes cleared the edge: home pen
}

/// First frame the chomping mouth front (pacX + 6) reaches dot column
/// [d] on the right run - computed once from the movement law.
int _dotEatFrame(int d) {
  for (int f = 3; f <= _runEnd; f++) {
    if (_pacXAt(f) + 6 >= d) return f;
  }
  return _runEnd;
}

/// Effect helper `fx_pacman` — arcade Pac-Man: corridor dot run, corner
/// power pellet, frightened ghost reversal with catch and "200" popup,
/// eyes flying home, dots respawning as the next round forms. Pure math
/// (deterministic), no RNG.
List<List<List<bool>>> fxPacman({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    // Story authored on a 120-frame loop; other budgets resample the
    // same timeline (f * 120 ~/ n) so the loop keeps its boundaries.
    final int phase = nFrames == 120 ? f : f * 120 ~/ nFrames;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    final int pacX = _pacXAt(phase);
    final int ghostX = _ghostXAt(phase);
    final bool facingRight = phase >= 3 && phase <= _runEnd;

    // --- corridor dots: dead from the frame the mouth front passes
    // them until the staggered new-round respawn wave brings them back.
    for (final int d in _dotCols) {
      final int eat = _dotEatFrame(d);
      final int regrow = _dotRegrowFrame[d] ?? 999;
      if (!(phase >= eat && phase < regrow)) {
        grid[5][d] = true;
      }
    }
    // power pellet: 3x3 blinking blob until eaten; back on phase f114
    // (respawned AFTER the 112..119 blink window it must share with f0).
    final bool pelEaten = phase >= _pelEatFrame && phase < _pelRegrowFrame;
    final bool pelBlink = (phase ~/ 8) % 2 == 0;
    if (!pelEaten && pelBlink) {
      for (int r = _pelRow0; r < _pelRow0 + 3; r++) {
        for (int c = _pellow0; c < _pellow0 + 3; c++) {
          grid[r][c] = true;
        }
      }
    }

    // --- ghost: hunting (enters from its off-screen left pen) /
    // frightened (turn frame = pellet beat) / swallowed / eyes / home
    if (phase <= _runEnd && ghostX >= -6) {
      _blit(grid, _ghost, ghostX, 2, flipX: false);
    } else if (phase >= _turnFrame && phase < _killFrame) {
      _blit(grid, _ghostFright, ghostX, 2, flipX: false);
    } else if (phase >= _eyesStart && phase < _eyesGone) {
      _blit(grid, _ghostEyes, ghostX, 2, flipX: false);
    }

    // --- "200" popup: rows 1..5, cols 16..26 - the death spot (ghost
    // spanned 21..27), left of pac who holds at x=27: no cell overlap.
    if (phase >= _killFrame && phase <= _popupEnd) {
      _drawScore(grid, 16, 1);
    }

    // --- pac: chomp synced to columns travelled; mouth held wide open
    // during the corner eat-beat and the score popup.
    final bool open = (phase >= _turnFrame && phase <= _popupEnd)
        ? true
        : (pacX ~/ 2) % 2 == 0;
    _blit(grid, open ? _pacOpenR : _pacClosed, pacX, 2,
        flipX: !facingRight);

    frames.add(grid);
  }
  return frames;
}

/// "200" in 3x5 digits with 1-col gaps (11 cells wide total).
void _drawScore(List<List<bool>> grid, int x0, int y0) {
  void digit(List<List<int>> g, int x) {
    for (int r = 0; r < 5; r++) {
      for (int c = 0; c < 3; c++) {
        final int dr = y0 + r;
        final int dc = x + c;
        if (g[r][c] == 1 && dr >= 0 && dr < _h && dc >= 0 && dc < _wPhys) {
          grid[dr][dc] = true;
        }
      }
    }
  }

  digit(_digit2, x0);
  digit(_digit0, x0 + 4);
  digit(_digit0, x0 + 8);
}