import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, module constants defined here
// (_FSH_ROWS = 44, _FSH_COLS = 11); the physical frame is its transpose.
const int _fshRows = 44;
const int _fshCols = 11;

/// Line anchor column at the top edge.
const int _fshAnchor = 5;

// --- beats (fractions of the loop, every boundary strictly inside (0, 1)) ---
const double _fshSwim0 = 0.09; // fish swims in (4x: -> [3..7] = 5f)
const double _fshSwim1 = 0.26;
const double _fshBiteAt = 0.30; // single 3-frame bite
const int _fshBiteLen = 3;
// Speed multiplier: all narrative time is u (wrapped % 1.0) so the four
// beats replay k times per loop. The bite is u-space too - see _fshBaitY.
// 2/3 of the reviewed 4x (user cap). u = f*k/n only rewinds cleanly at
// integer k (non-integer k lands mid-story at the loop seam), so the
// candidates <= 2.67 are k=1 or k=2 -> k=2. Every stage's frame budget
// doubles vs 4x: swim-in 10f, reel-up 17f, let-down 14f; the bite stays
// a literal 3 frames (matches the original 1x design exactly).
const int _fshSpeedMult = 2;
const int _fshBiteDrop = 2;
const double _fshReel0 = 0.40; // HOOKED: reel the line up
const double _fshReel1 = 0.68;
const double _fshOff1 = 0.70; // fully off the top edge
const double _fshDown0 = 0.70; // let the EMPTY line back down
const double _fshDown1 = 0.92;
const double _fshFishWin0 = 0.09; // fish present strictly inside (0, 1)
const double _fshFishWin1 = 0.70;

const int _fshBaitY0 = 20; // bait top row at rest
const int _fshYTop = -5; // fully reeled: bait rows -5..-3 off-canvas
const int _fshTravel = 25; // _FSH_BAIT_Y - _FSH_Y_TOP rows

const double _fshBaitAmp = 1.9; // px of pendulum swing
const int _fshBaitCyc = 2; // INTEGER sway cycles per loop
const double _fshBaitPhase = 0.0; // 0 -> cosine extremum at u = 0

const double _fshFishXIn = -6.0; // fully off canvas left
const int _fshFishGrip = 3; // hold column = hook col - 3
const int _fshFishOffY = 22; // fish top row while it is still free
const int _fshDangle = 2; // fish top row = bait row + 2 when hooked


// --- static / positional scenery (identical pixels every frame) ------------
const int _fshRoot = 41; // seaweed roots (row above the sand)

/// (root col, height px, amplitude in WHOLE px, cycles/loop, sign).
const List<(int, int, int, int, int)> _fshWeedSpec = <(int, int, int, int, int)>[
  (0, 4, 1, 1, 1),
  (1, 7, 2, 1, -1),
  (2, 5, 3, 2, 1),
  (3, 8, 2, 2, -1),
  (4, 6, 1, 2, 1),
  (5, 9, 3, 1, -1),
  (6, 5, 2, 1, 1),
  (7, 8, 3, 2, -1),
  (8, 6, 1, 2, 1),
  (9, 7, 2, 2, -1),
  (10, 4, 1, 1, 1),
];

const List<int> _fshSandRows = <int>[42, 43]; // perfectly static seabed

/// pebble gaps in the gravel row: (row, gap cols).
const (int, List<int>) _fshGravel = (42, <int>[1, 4, 7, 10]);

/// static coral lumps on the ledge.
const List<(int, int)> _fshCoral = <(int, int)>[(40, 0), (40, 10)];

/// glints live in (0.06, 0.90) -> dark at BOTH seam ends.
const List<(int, int, double, double)> _fshGlints = <(int, int, double, double)>[
  (6, 1, 0.06, 0.24),
  (9, 5, 0.14, 0.32),
  (12, 9, 0.20, 0.38),
  (7, 3, 0.28, 0.46),
  (14, 7, 0.34, 0.52),
  (10, 2, 0.42, 0.60),
  (16, 6, 0.50, 0.66),
  (8, 8, 0.56, 0.74),
  (13, 4, 0.64, 0.82),
  (18, 10, 0.72, 0.90),
];

/// fish poses (userspace rows are identical for A/B; the tail flips).
const List<String> _fshFishA = <String>[
  '#..####.', // forked tail left -> faces RIGHT
  '########', // silhouette only: no eye hole
  '########',
  '#..####.',
];
const List<String> _fshFishB = <String>[
  '.####..#', // mirror of A: tail flips right
  '########', // the pose swap while dangling
  '########',
  '.####..#',
];

int _fshMax1(int n) => n < 1 ? 1 : n;

/// Pendulum x-offset of the bait.
int _fshBaitDx(int f, int n) {
  final int nn = _fshMax1(n);
  final double u = (f * _fshSpeedMult / nn) % 1.0;
  return fxRound(_fshBaitAmp *
      math.cos(2.0 * math.pi * _fshBaitCyc * u + _fshBaitPhase));
}

/// Bait top row: baseline depth, the one 3-frame bite, reel up, hold
/// off-canvas, let back down.
int _fshBaitY(int f, int n) {
  final int nn = _fshMax1(n);
  final double u = (f * _fshSpeedMult / nn) % 1.0;
  if (u < _fshReel0) {
    // beats 1 + 2: quiet / bite
    int y = _fshBaitY0;
    // P3 - INTEGER-LAP bite test. The u-window form (`u >= 0.30 && u <
    // 0.30+width`) suffocates on float edges: 0.30*nn lands ON the lattice,
    // and double rounding drop-tested laps 3-4 to 1 frame (u(69)=
    // 0.29999999999999982 < 0.30). Lap-local integers sidestep every one of
    // the four observed edge cases and measure exactly _fshBiteLen
    // contiguous frames on all 4 laps: f = 9..11 / 39..41 / 69..71 / 99..101.
    final int lapLen = nn ~/ _fshSpeedMult;
    final int bite0 = fxRound(_fshBiteAt * lapLen);
    if (f % lapLen >= bite0 && f % lapLen < bite0 + _fshBiteLen) {
      y += _fshBiteDrop;
    }
    return y;
  }
  if (u < _fshReel1) {
    // beat 3: reeled UP
    final double t = (u - _fshReel0) / (_fshReel1 - _fshReel0);
    return fxRound(_fshBaitY0 - _fshTravel * t);
  }
  if (u < _fshOff1) {
    // off the top edge
    return _fshYTop;
  }
  if (u < _fshDown1) {
    // beat 4: let down, EMPTY
    final double t = (u - _fshDown0) / (_fshDown1 - _fshDown0);
    return fxRound(_fshYTop + _fshTravel * t);
  }
  return _fshBaitY0; // back at rest
}

/// Fish top row: flat beside the bait while free, hung under the hook
/// once reeled (SAME row at u = 0.40 -> no discontinuity).
int _fshFishTop(int f, int n) {
  if ((f * _fshSpeedMult / _fshMax1(n)) % 1.0 < _fshReel0) {
    return _fshFishOffY;
  }
  return _fshBaitY(f, n) + _fshDangle;
}

/// Top-left column of the fish, or null outside its own window.
double? _fshFishX(int f, int n) {
  final int nn = _fshMax1(n);
  final double u = (f * _fshSpeedMult / nn) % 1.0;
  if (!(u >= _fshFishWin0 && u < _fshFishWin1)) {
    return null;
  }
  final double hold = (_fshAnchor + _fshBaitDx(f, nn) - _fshFishGrip).toDouble();
  if (u >= _fshSwim1) {
    return hold;
  }
  final double t = (u - _fshSwim0) / (_fshSwim1 - _fshSwim0);
  return _fshFishXIn + (hold - _fshFishXIn) * t;
}

/// Signed bend of one seaweed stalk in WHOLE pixels.
int _fshWeedK((int, int, int, int, int) w, double u) {
  final (_, _, amp, cyc, sign) = w;
  return fxRound(sign * amp * math.cos(2.0 * math.pi * cyc * u));
}

/// Paint the sprite with its top-left cell at (round(x0), round(y0));
/// cells off-canvas are skipped.
void _fshDrawFish(
    List<List<bool>> grid, double x0, double y0, List<String> sprite) {
  for (int rr = 0; rr < sprite.length; rr++) {
    final int yi = fxRound(y0) + rr;
    if (!(yi >= 0 && yi < grid.length)) {
      continue;
    }
    for (int cc = 0; cc < sprite[rr].length; cc++) {
      if (sprite[rr][cc] != '#') {
        continue;
      }
      final int xi = fxRound(x0) + cc;
      if (xi >= 0 && xi < grid[0].length) {
        grid[yi][xi] = true;
      }
    }
  }
}

/// Effect helper `fx_fishing` — "[PORTRAIT] 'Hooked': four beats
/// inside one loop (quiet -> bite -> HOOKED & reeled up -> let down empty).
/// Pure math, no RNG.
///
List<List<List<bool>>> fxFishing({required int nFrames, String? text}) {
  final int n = _fshMax1(nFrames);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < n; f++) {
    final double u = (f * _fshSpeedMult / n) % 1.0;

    // --- deep water backdrop: static sand + gravel + coral + swaying weeds
    final List<List<bool>> grid = List<List<bool>>.generate(
        _fshRows, (_) => List<bool>.filled(_fshCols, false));
    for (final int r in _fshSandRows) {
      for (int c = 0; c < _fshCols; c++) {
        grid[r][c] = true;
      }
    }
    for (final int c in _fshGravel.$2) {
      grid[_fshGravel.$1][c] = false; // pebble gaps
    }
    for (final (r, c) in _fshCoral) {
      grid[r][c] = true;
    }
    for (final stalk in _fshWeedSpec) {
      final int wcol = stalk.$1;
      final int wh = stalk.$2;
      final int k = _fshWeedK(stalk, u);
      for (int i = 0; i < wh + 1; i++) {
        final int row = _fshRoot - i;
        final int col = wcol + fxRound(k * (i / wh));
        int cl = col;
        if (cl < 0) cl = 0;
        if (cl > _fshCols - 1) cl = _fshCols - 1;
        grid[row][cl] = true;
      }
    }

    // --- sparse water glints: on only inside their own interior window
    for (final (gr, gc, gs, ge) in _fshGlints) {
      if (gs <= u && u < ge) {
        grid[gr][gc] = true;
      }
    }

    // --- line from the top edge down to the bait (bent by the pendulum)
    final int dx = _fshBaitDx(f, n);
    final int by = _fshBaitY(f, n);
    final int tx = _fshAnchor + dx;
    if (by > 0) {
      // <= 0 -> fully reeled in
      final int limit = by < _fshRows ? by : _fshRows;
      for (int r = 0; r < limit; r++) {
        final double t = r / 20; // float(max(1, _FSH_BAIT_Y))
        final int c = fxRound(_fshAnchor + (tx - _fshAnchor) * t);
        grid[r][c] = true;
      }
    }
    if (by >= 0 && by < _fshRows) {
      grid[by][tx] = true; // knot
    }
    if (by + 1 >= 0 && by + 1 < _fshRows) {
      // bait body
      for (int c = tx - 1; c <= tx + 1; c++) {
        grid[by + 1][c] = true;
      }
    }
    if (by + 2 >= 0 && by + 2 < _fshRows) {
      grid[by + 2][tx] = true; // hook drop
    }

    // --- the fish: in -> bite -> dangled up and off the top edge
    final double? x0 = _fshFishX(f, n);
    if (x0 != null) {
      List<String> sprite = _fshFishA;
      // P5 - lap-local single flip. The raw (f ~/ _fshWiggle) gate flips
      // at a fixed wall-clock rate while the reeled window shrank with the
      // speedup, yielding one flip per lap + a 1-frame pose flicker at the
      // window's edge. Half-a-lap keeps the gate proportional to whatever
      // the lap length is (15 at 4x = the reviewed value; 30 at 2x):
      // one A->B flip per lap, A=24 f / B=12 f, both >= floor.
      final int lapLen = n ~/ _fshSpeedMult;
      final bool wiggleB = u >= _fshReel0 && f % lapLen >= lapLen ~/ 2;
      if (wiggleB) {
        sprite = _fshFishB; // dangling wiggle
      }
      _fshDrawFish(grid, x0, _fshFishTop(f, n).toDouble(), sprite);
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