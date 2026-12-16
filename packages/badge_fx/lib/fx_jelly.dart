import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (_ROWS = 11, _COLS = 44 — the canvas fx_jelly draws on).
const int _rows = 11;
const int _cols = 44;

// Module constants lifted verbatim from `led_badge.py` (fx_jelly section).
const int _kJellyFloor = 10; // solid sea floor (never blank, never flickers)
const double _kJellyLag = 0.04; // tentacle phase lag behind the bell

// Bell half widths per row (4 rows), open vs contracted pulse state.
const List<int> _kJellyOpenHw = <int>[1, 3, 4, 3]; // wide dome
const List<int> _kJellyShutHw = <int>[1, 2, 3, 2]; // pinched dome
const List<int> _kJellyStrands = <int>[-2, 0, 2]; // tentacle roots rel. centre
const int _kJellyTailLenOpen = 4;
const int _kJellyTailLenShut = 3;

/// (col, phase row, spacing rows, travel px/loop) per bubble ladder.
const List<List<int>> _kJellyBubbles = <List<int>>[
  <int>[9, 8, 3, 12],
  <int>[27, 7, 4, 12],
  <int>[40, 6, 6, 12],
];

const int _kJellyBubTop = 1; // rows a bubble may occupy
const int _kJellyBubBot = 9;

/// One jellyfish: centre col at u=0, bell top row, travel px/loop, travel
/// direction, integer pulse cycle count k and phase phi.
class _JellySpec {
  const _JellySpec({
    required this.x0,
    required this.y0,
    required this.travel,
    required this.dir,
    required this.k,
    this.phi = 0.0,
  });

  final int x0;
  final int y0;
  final int travel;
  final int dir;
  final int k;
  final double phi;
}

const _JellySpec _kJellyA = _JellySpec(
    x0: 8, y0: 1, travel: 44, dir: 1, k: 3, phi: 0.0);
const _JellySpec _kJellyB = _JellySpec(
    x0: 30, y0: 2, travel: 44, dir: 1, k: 2, phi: math.pi);

/// Python: `cos(2.0 * pi * k * u + phi) > 0.0` — integer-cycle sign test.
bool _jellyOn(double u, int k, double phi) =>
    math.cos(2.0 * math.pi * k * u + phi) > 0.0;

/// Smoothstep on [0,1] (`_jelly_smooth`).
double _jellySmooth(double t) {
  if (t <= 0.0) return 0.0;
  if (t >= 1.0) return 1.0;
  return t * t * (3.0 - 2.0 * t);
}

/// Python: `int(math.floor(x + 0.5))` (`_jelly_round`, NOT ties-to-even).
int _jellyRound(double x) => (x + 0.5).floor();

/// Draw one jellyfish (bell + trailing tentacles) at centre column cx.
void _jellyPaint(List<List<bool>> g, int cx, int cy, bool openBell,
    int tailLen, int tailShift) {
  final List<int> hw = openBell ? _kJellyOpenHw : _kJellyShutHw;
  for (int r = 0; r < hw.length; r++) {
    final int w = hw[r];
    for (int dx = -w; dx <= w; dx++) {
      final int rr = cy + r;
      final int cc = cx + dx;
      if (rr >= 0 && rr < _rows && cc >= 0 && cc < _cols) {
        g[rr][cc] = true;
      }
    }
  }
  for (final int st in _kJellyStrands) {
    for (int t = 0; t < tailLen; t++) {
      final int rr = cy + 4 + t;
      final int cc = cx + st + (t % 2 == 0 ? tailShift : 0);
      if (rr >= 0 && rr < _rows && cc >= 0 && cc < _cols) {
        g[rr][cc] = true;
      }
    }
  }
}

/// Port of `led_badge.py::fx_jelly` — jellyfish drift: two jellies pulsing
/// while wrapping the edges over a solid sea floor with rising bubble
/// ladders. Pure math (deterministic), no RNG.
List<List<List<bool>>> fxJelly({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int i = 0; i < nFrames; i++) {
    final double u = i / nFrames;
    final List<List<bool>> g =
        List.generate(_rows, (_) => List<bool>.filled(_cols, false));

    // --- static sea floor (steady, never flickers) ------------------------
    for (int c = 0; c < _cols; c++) {
      g[_kJellyFloor][c] = true;
    }

    // --- rising bubble ladders: every cell shifts exactly one row ---------
    for (final List<int> bubble in _kJellyBubbles) {
      final int cxb = bubble[0];
      final int r0 = bubble[1];
      final int spacing = bubble[2];
      final int travel = bubble[3];
      // (r0 - _jelly_round(travel * u) % spacing) % spacing  (Python %)
      final int phase = fxMod(r0 - (_jellyRound(travel * u) % spacing),
          spacing);
      for (int rr = _kJellyBubTop; rr <= _kJellyBubBot; rr++) {
        if (rr % spacing == phase) {
          g[rr][cxb] = true;
        }
      }
    }

    // --- the two jellyfish ------------------------------------------------
    const List<(_JellySpec, double)> jellies = <(_JellySpec, double)>[
      (_kJellyA, 0.0),
      (_kJellyB, _kJellyLag),
    ];
    for (final (_JellySpec s, double lag) in jellies) {
      // toroidal drift: travel of exactly 44 px per loop stitches back on
      // itself.
      final int cx = s.x0 + _jellyRound(s.travel * _jellySmooth(u));
      final int bob = _jellyOn(u, 1, s.phi) ? 0 : -1;
      final int cy = s.y0 + bob;

      final bool openBell = _jellyOn(u, s.k, s.phi);
      final bool lagOpen = _jellyOn(u - lag, s.k, s.phi);
      final int tailLen = lagOpen ? _kJellyTailLenOpen : _kJellyTailLenShut;
      final int tailShift = lagOpen ? 0 : -s.dir;

      for (int m = -1; m <= 1; m++) {
        _jellyPaint(g, cx + m * _cols, cy, openBell, tailLen, tailShift);
      }
    }

    frames.add(g);
  }
  return frames;
}