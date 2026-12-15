import 'dart:math' as math;

import 'fx_support.dart';

// Canvas, mirroring led_badge.py's module constants (_CM_ROWS = 11,
// _CM_COLS = 44).
const int _cmRows = 11;
const int _cmCols = 44;
const int _cmFloor = 10; // ONE filled floor row
const int _cmHoleX0 = 41; // floor gap IS the mouse hole
const int _cmXStart = 2;
const int _cmXHole = 26; // nap spot -> hole: 24 px each way
const int _cmBreathCycles = 6; // integer breathing cycles/loop

// Poses drawn facing RIGHT; the mouse faces LEFT.
const List<String> _catLie = <String>[
  '......#.#...',
  '...#######..',
  '.######.###.',
  '.##########.',
  '.###########',
];
const List<String> _catStand = <String>[
  '#......#.#..',
  '#.....#####.',
  '##########..',
  '.#########..',
  '..#.#..#.#..',
  '..#.#..#.#..',
];
const List<String> _catSit = <String>[
  '#......#.#..',
  '#...#######.',
  '###########.',
  '.#####.####.',
  '..###..#.#..',
  '..###..#.#..',
];
const List<String> _catRunA = <String>[
  '#......#.#..',
  '#.....#####.',
  '###########.',
  '.##########.',
  '.#.#...#.#..',
  '#.#.....#.#.',
];
const List<String> _catRunB = <String>[
  '#......#.#..',
  '#.....#####.',
  '###########.',
  '.##########.',
  '...##.#.#...',
  '....##.#.#..',
];
const List<String> _catSkid = <String>[
  '#.....#.#...',
  '#.....#####.',
  '##########..',
  '.########...',
  '..#.#..#.#..',
  '.#.#.....#.#',
];
const List<String> _catLook = <String>[
  '#.....#.#...',
  '#....#####..',
  '##########..',
  '.#########..',
  '..#.#..#.#..',
  '..#.#..#.#..',
];
const List<String> _catWalkA = <String>[
  '#......#.#..',
  '#.....#####.',
  '##########..',
  '.#########..',
  '..#..##..#..',
  '.#..#...#.#.',
];
const List<String> _catWalkB = <String>[
  '#......#.#..',
  '#.....#####.',
  '##########..',
  '.#########..',
  '...##..##...',
  '..#..##..#..',
];
const List<String> _mouse = <String>[
  '..##..#',
  '.######',
  '######.',
  '..###..',
];

/// Port of `led_badge.py::fx_cat_mouse` — cartoon chase gag that ends
/// exactly in its starting pose (cat naps, wakes, bolts for the mouse hole,
/// skids, looks around, trots home, sleeps again). Pure math, no RNG.
///
/// Reference: the full `fx_cat_mouse` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxCatMouse({required int nFrames, String? text}) {
  final int n = nFrames.toInt();

  // fr(frac) = int(round(frac * n)) — Python round() is ties-to-even.
  int fr(double frac) => fxRound(frac * n);

  final int peekS = fr(0.045);
  final int wake = fr(0.135);
  final int dashS = fr(0.175);
  final int dashE = fr(0.535);
  final int diveS = fr(0.420);
  final int mouseOut = fr(0.460);
  final int skidE = fr(0.585);
  final int lookE = fr(0.645);
  final int trotS = lookE;
  final int trotE = fr(0.905);
  final int lie = fr(0.945);
  final int xStart = _cmXStart;
  final int xHole = _cmXHole;
  final int span = xHole - xStart;

  final List<List<List<bool>>> out = <List<List<bool>>>[];
  for (int i = 0; i < n; i++) {
    final double u = i / n;
    final List<List<bool>> f =
        List.generate(_cmRows, (_) => List<bool>.filled(_cmCols, false));

    // floor: static scenery; the open notch at the right edge IS the hole.
    for (int c = 0; c < _cmHoleX0; c++) {
      f[_cmFloor][c] = true;
    }

    final bool asleep = i < wake || i >= lie;
    final int bob = (asleep &&
            (u * _cmBreathCycles) % 1.0 >= 0.25 &&
            (u * _cmBreathCycles) % 1.0 < 0.5)
        ? 1
        : 0;

    final List<String> pose;
    final int x;
    if (i < wake) {
      // nap spot
      pose = _catLie;
      x = xStart;
    } else if (i < dashS) {
      // wakes up
      pose = _catStand;
      x = xStart;
    } else if (i < dashE) {
      // bolt for the hole
      x = xStart +
          math.min(span * (i - dashS) ~/ math.max(1, dashE - dashS), span);
      final int step = math.max(1, (dashE - dashS) ~/ 8);
      pose = ((i - dashS) ~/ step) % 2 == 0 ? _catRunA : _catRunB;
    } else if (i < skidE) {
      // skid
      pose = _catSkid;
      x = xHole;
    } else if (i < lookE) {
      // puzzled
      pose = _catLook;
      x = xHole;
    } else if (i < trotE) {
      // trot home
      x = xHole -
          math.min(span * (i - trotS) ~/ math.max(1, trotE - trotS), span);
      final int step = math.max(1, (trotE - trotS) ~/ 6);
      pose = ((i - trotS) ~/ step) % 2 == 0 ? _catWalkA : _catWalkB;
    } else if (i < lie) {
      // sits, then lies down
      pose = _catSit;
      x = xStart;
    } else {
      pose = _catLie;
      x = xStart;
    }
    _cmPaint(f, pose, x, _cmFloor - pose.length - bob);

    // the mouse: one rare peek, then it sinks into the hole <= 1 px/frame
    if (peekS <= i && i < diveS) {
      _cmPaint(f, _mouse, 36, 6);
    } else if (diveS <= i && i < mouseOut) {
      final int y = 6 + math.min(3, i - diveS);
      // stop at y = 8: below that row only the tail tip would strand alone
      if (y <= 8) {
        _cmPaint(f, _mouse, 36, y);
      }
    }

    out.add(f);
  }
  return out;
}

/// Port of `led_badge.py::_cm_paint` — OR `art` into `frame`; everything
/// stays ON TOP of the floor row so the floor pixels never change.
void _cmPaint(List<List<bool>> frame, List<String> art, int x, int y) {
  for (final List<int> cell in _cmCells(art)) {
    final int rr = y + cell[0];
    final int cc = x + cell[1];
    if (rr >= 0 && rr < _cmFloor && cc >= 0 && cc < _cmCols) {
      frame[rr][cc] = true;
    }
  }
}

/// Port of `led_badge.py::_cm_cells` — [(row, col)] for an ASCII sprite.
List<List<int>> _cmCells(List<String> art) {
  final List<List<int>> cells = <List<int>>[];
  for (int r = 0; r < art.length; r++) {
    final String line = art[r];
    for (int c = 0; c < line.length; c++) {
      if (line[c] == '#') {
        cells.add(<int>[r, c]);
      }
    }
  }
  return cells;
}