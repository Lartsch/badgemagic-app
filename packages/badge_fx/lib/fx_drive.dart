import 'dart:math' as math;

import 'fx_support.dart';

// Canvas, mirroring led_badge.py's module constants (_ROWS = 11,
// _COLS = 44).
const int _rows = 11;
const int _cols = 44;

// Road geometry constants (see the fx_drive block in led_badge.py).
const int _roadVp = 22; // vanishing point column
const int _roadTip = 3; // half-width AT row 0
const double _roadSlope = 1.0; // angle, re-cut from 1.3
const int _roadGap = 2; // empty columns between edge line and trees
const double _roadU0 = 2.0; // depth scale, u units
const double _roadPow = 0.4; // sub-linear row -> depth curve
const double _roadDuty = 0.5; // world dash : world gap
const int _roadMarkStep = 10; // phase units per loop (m = n/10)
const int _roadScenPerLoop = 2; // traversals of the fan per loop
const int _roadSpan = 15; // depth rows travelled: 0 .. 15

// ORIGINAL conifer sprite: 5 wide x 6 tall.
const List<String> _roadTree = <String>[
  '..#..',
  '.###.',
  '.###.',
  '#####',
  '#####',
  '..#..',
];

// (side, spriteCells, phase offset): six trees, alternating shoulders.
const List<bool> _scenerySide = <bool>[true, false, true, false, true, false];
// _scenerySide[i]: true = right (+1), false = left (-1)
const List<double> _sceneryOff =
    <double>[0.0000, 0.1667, 0.3333, 0.5000, 0.6667, 0.8333];

final List<List<int>> _roadSpriteCells = _roadSprite(_roadTree);

/// Port of `led_badge.py::fx_drive` — first person night drive: the whole
/// panel IS the road (fan of edge lines, one continuous centre stripe and
/// six roadside trees sliding down both shoulders). Pure math, no RNG.
///
/// Reference: the full `fx_drive` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxDrive({required int nFrames, String? text}) {
  int n = nFrames.toInt();
  if (n < 1) {
    n = 1;
  }
  // m = max(1, int(round(n / _ROAD_MARK_STEP)))
  final int m = math.max(1, fxRound(n / _roadMarkStep));
  // us = [_ROAD_U0 * (R + 2) ** _ROAD_POW for R in range(_ROWS)]
  final List<double> us = <double>[
    for (int r = 0; r < _rows; r++) _roadU0 * math.pow(r + 2, _roadPow).toDouble(),
  ];

  final int treeHeight = _roadTree.length;
  final int treeWidth = _roadTree[0].length;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int i = 0; i < n; i++) {
    final double ph = (m * i) / n;
    final List<List<bool>> g =
        List.generate(_rows, (_) => List<bool>.filled(_cols, false));

    // --- road: the fan itself (static, every row) ----------------------
    for (int r = 0; r < _rows; r++) {
      final int hw = _roadHw(r);
      final int leftFrom = math.max(0, _roadVp - hw - 1);
      final int leftTo = _roadVp - hw + 1;
      for (int c = leftFrom; c < leftTo; c++) {
        g[r][c] = true;
      }
      final int rightFrom = _roadVp + hw;
      final int rightTo = _roadVp + hw + 2;
      for (int c = rightFrom; c < rightTo; c++) {
        g[r][c] = true;
      }
    }

    // --- one continuous street stripe, tip to viewer -------------------
    for (int r = 0; r < _rows; r++) {
      if ((us[r] - ph) % 1.0 < _roadDuty) {
        g[r][_roadVp] = true;
      }
    }

    // --- roadside trees (sorted so nothing is drawn 'under') -----------
    final double v0 = (_roadScenPerLoop * i) / n;
    for (int si = 0; si < _sceneryOff.length; si++) {
      final bool right = _scenerySide[si];
      final double off = _sceneryOff[si];
      // base = int(round(_ROAD_SPAN * ((v0 + off) % 1.0)))
      final int base = fxRound(_roadSpan * ((v0 + off) % 1.0));
      final int hw = _roadHw(base);
      final int x0 = right
          ? _roadVp + hw + 2 + _roadGap
          : (_roadVp - hw - 2 - _roadGap) - (treeWidth - 1);
      final int top = base - (treeHeight - 1);
      for (final List<int> cell in _roadSpriteCells) {
        final int rr = top + cell[0];
        final int cc = x0 + cell[1];
        if (rr >= 0 && rr < _rows && cc >= 0 && cc < _cols) {
          g[rr][cc] = true;
        }
      }
    }

    frames.add(g);
  }
  return frames;
}

/// Port of `led_badge.py::_road_hw` — road half-width at depth d.
int _roadHw(int d) =>
    _roadTip + (_roadSlope * d + 0.5).floor(); // int(math.floor(...))

/// Port of `led_badge.py::_road_sprite` — (lit cells, height, width) for a
/// sprite authored as '#'/'.' text.
List<List<int>> _roadSprite(List<String> art) {
  final List<List<int>> cells = <List<int>>[];
  for (int dr = 0; dr < art.length; dr++) {
    final String row = art[dr];
    for (int dc = 0; dc < row.length; dc++) {
      if (row[dc] == '#') {
        cells.add(<int>[dr, dc]);
      }
    }
  }
  return cells;
}