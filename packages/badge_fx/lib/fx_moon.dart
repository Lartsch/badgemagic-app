import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (_MON_ROWS = 11, _MON_COLS = 44).
const int _monRows = 11;
const int _monCols = 44;

/// `int(round(float(frac) * int(n)))` — ties-to-even via [fxRound].
int _monFr(double frac, int n) => fxRound(frac * n);

/// Python's `int(round(...))` (ties-to-even) for the moon trajectory.
int _round(double v) => fxRound(v);

/// Parse a '#'/'.' ASCII sprite into a bool grid (`_MON_sprite`).
List<bool> _monSpriteGrid(List<String> art, int w) => List<bool>.generate(
    art.length * w,
    (int i) => art[i ~/ w][i % w] == '#',
    growable: false);

/// OR-blit of an [h] x [w] row-major sprite into [dst] at (x, y), clipped to
/// the canvas (`_MON_blit`).
void _monBlit(List<List<bool>> dst, List<bool> sprite, int h, int w, int x,
    int y) {
  final int x0 = x > 0 ? x : 0;
  final int y0 = y > 0 ? y : 0;
  final int x1 = math.min(_monCols, x + w);
  final int y1 = math.min(_monRows, y + h);
  if (x0 < x1 && y0 < y1) {
    for (int yy = y0; yy < y1; yy++) {
      for (int xx = x0; xx < x1; xx++) {
        dst[yy][xx] = dst[yy][xx] || sprite[(yy - y) * w + (xx - x)];
      }
    }
  }
}

// Floor: STRICTLY row 10, one filled row.
const int _monFloor = _monRows - 1;

// Three distinct static trees standing on the floor line, irregular gaps
// (cols 0-5 .. 15-19 .. 39-43), 8 / 5 / 6 px tall.
const List<String> _monTreeRound = <String>[
  '..####',
  '.#####',
  '######',
  '#####.',
  '..###.',
  '..#...',
  '..#...',
  '..#...',
];
const List<String> _monTreePine = <String>[
  '..#..',
  '.###.',
  '#####',
  '.###.',
  '..#..',
];
const List<String> _monTreeBush = <String>[
  '.###.',
  '#####',
  '####.',
  '.###.',
  '..#..',
  '..#..',
];

/// (sprite, left column) triples, mirroring `_MON_TREES`.
const List<(List<String>, int)> _monTrees = <(List<String>, int)>[
  (_monTreeRound, 0),
  (_monTreePine, 15),
  (_monTreeBush, 39),
];

// Stars: (x, y, cycles, phase, shape-kind) — integer cycles per loop.
const List<(int, int, int, double, int)> _monStars =
    <(int, int, int, double, int)>[
  (2, 1, 1, 0.10, 0),
  (11, 2, 1, 0.45, 1),
  (17, 0, 1, 0.85, 0),
  (27, 1, 2, 0.30, 2),
  (35, 1, 1, 0.60, 0),
  (42, 2, 1, 0.20, 1),
];

// Shapes: 0 = 1 px, 1 = 2 px pair, 2 = tiny 5 px plus. Entries are (dy, dx).
const List<List<(int, int)>> _monStarShapes = <List<(int, int)>>[
  <(int, int)>[(0, 0)],
  <(int, int)>[(0, 0), (0, 1)],
  <(int, int)>[(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)],
];

// Moon: y0 = 12 blits rows 10..14 -> fully hidden behind the floor line at
// both window ends; arc of 10 px lifts the disc to rows 0..4 mid-loop.
const double _moonArc = 10;
const double _moonY0 = 12;

const List<String> _moonDisc = <String>[
  '.###.',
  '#.###',
  '#####',
  '###.#',
  '.###.',
];
const List<String> _monWolfSit = <String>[
  '....#.#',
  '....###',
  '....###',
  '...####',
  '#######',
  '#######',
];
const List<String> _monWolfStand = <String>[
  '....#.#',
  '....###',
  '#######',
  '######.',
  '#.#..#.',
  '#.#..#.',
];
const List<String> _monWolfHowl = <String>[
  '.....##',
  '....###',
  '...####',
  '..####.',
  '#######',
  '#######',
];
const List<double> _monWolfPoses = <double>[0.30, 0.45, 0.72];

/// Port of `led_badge.py::fx_moon` — moonrise over a one-row night floor
/// with three static trees and six twinkling stars; while the moon is up a
/// wolf at bottom-centre morphs sit -> stand -> howl -> sit. Pure math and
/// tables (deterministic), no RNG.
List<List<List<bool>>> fxMoon({required int nFrames, String? text}) {
  final int n = nFrames;
  // _MON_frames(n): n blank (11, 44) frames.
  final List<List<List<bool>>> frames = List.generate(
      n,
      (_) => List.generate(
          _monRows, (_) => List<bool>.filled(_monCols, false),
          growable: false),
      growable: false);
  final int ms = _monFr(0.10, n);
  final int me = _monFr(0.90, n);
  final int span = math.max(1, me - ms);

  final List<List<bool>> ground = List.generate(
      _monRows, (int r) => List<bool>.filled(_monCols, r == _monFloor));
  final List<List<bool>> greenery = List.generate(
      _monRows, (_) => List<bool>.filled(_monCols, false));
  for (final (List<String> art, int tx) in _monTrees) {
    final int h = art.length;
    final int w = art[0].length;
    _monBlit(greenery, _monSpriteGrid(art, w), h, w, tx, _monRows - 1 - h);
  }

  final int discSize = _moonDisc.length;
  final List<bool> disc =
      _monSpriteGrid(_moonDisc, _moonDisc[0].length);

  // Parsed pose sprites, parsed once (Python re-parses per blit; the grids
  // are identical).
  final (List<bool>, int, int) poseSit =
      (_monSpriteGrid(_monWolfSit, _monWolfSit[0].length),
          _monWolfSit.length, _monWolfSit[0].length);
  final (List<bool>, int, int) poseStand =
      (_monSpriteGrid(_monWolfStand, _monWolfStand[0].length),
          _monWolfStand.length, _monWolfStand[0].length);
  final (List<bool>, int, int) poseHowl =
      (_monSpriteGrid(_monWolfHowl, _monWolfHowl[0].length),
          _monWolfHowl.length, _monWolfHowl[0].length);

  for (int i = 0; i < n; i++) {
    final double u = i / n;
    final List<List<bool>> f = frames[i];

    for (final (int sx, int sy, int cyc, double ph, int kind)
        in _monStars) {
      if ((u * cyc + ph) % 1.0 < 0.5) {
        for (final (int dy, int dx) in _monStarShapes[kind]) {
          final int yy = sy + dy;
          final int xx = sx + dx;
          if (yy >= 0 && yy < _monRows && xx >= 0 && xx < _monCols) {
            f[yy][xx] = true;
          }
        }
      }
    }

    if (i >= ms && i <= me) {
      // moonrise window
      final double t = (i - ms) / span;
      final int cx = _round(4 + 36 * t);
      final int cy = _round(_moonY0 - 4 * _moonArc * t * (1.0 - t));
      _monBlit(f, disc, discSize, _moonDisc[0].length, cx - 2, cy - 2);
    }

    for (int r = 0; r < _monRows; r++) {
      for (int c = 0; c < _monCols; c++) {
        if (ground[r][c] || greenery[r][c]) {
          f[r][c] = true;
        }
      }
    }

    final (List<bool> pose, int poseH, int poseW) = u < _monWolfPoses[0]
        ? poseSit
        : u < _monWolfPoses[1]
            ? poseStand
            : u < _monWolfPoses[2]
                ? poseHowl
                : poseSit;
    _monBlit(f, pose, poseH, poseW, 21, _monRows - 1 - poseH);
  }
  return frames;
}