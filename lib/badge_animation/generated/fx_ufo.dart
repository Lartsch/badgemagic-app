import 'dart:math' as math;

import 'np_random.dart';

// Landscape canvas from led_badge.py (_ROWS = 11, _COLS = 44).
const int _rows = 11;
const int _cols = 44;

// _UFO_SEED = 4407 — fixed seed base; the frame index is added to it.
const int _ufoSeed = 4407;

// Static scenery — identical pixels frame to frame.
const List<(int, int)> _ufoStars = <(int, int)>[
  (6, 1),
  (17, 2),
  (25, 1),
  (31, 0),
  (37, 2),
  (42, 1),
  (11, 3),
  (20, 3),
];
const List<(int, int)> _ufoTufts = <(int, int)>[
  (9, 14),
  (9, 20),
  (9, 30),
  (9, 31),
  (9, 32),
  (9, 38),
];

// Cow sprite (anchored left-of-centre, bottom row = row 8 while grazing).
const List<(int, int)> _ufoCowBody = <(int, int)>[
  (0, 1),
  (0, 2),
  (0, 3), // back
  (1, 0),
  (1, 1),
  (1, 2),
  (1, 3),
  (1, 4),
  (1, 5),
  (2, 0),
  (2, 3), // legs
];
const List<(int, int)> _ufoCowHeadDown = <(int, int)>[
  (2, 5),
  (2, 6),
]; // muzzle at the grass, grazing
const List<(int, int)> _ufoCowHeadUp = <(int, int)>[
  (1, 6),
  (0, 6),
]; // head raised (chew cycle)
const int _ufoCowX = 3; // left column of the cow
const int _ufoCowBottom = 9; // rests on ground row 10

// Saucer sprite (11 wide x 5 tall): beacon, stepped dome, hull, taper.
const List<(int, int)> _ufoSaucer = <(int, int)>[
  (0, 5), // beacon / antenna
  (1, 4),
  (1, 5),
  (1, 6), // dome top
  (2, 3),
  (2, 4),
  (2, 5),
  (2, 6),
  (2, 7), // dome base
  (3, 0),
  (3, 1),
  (3, 2),
  (3, 3),
  (3, 4), // hull
  (3, 5),
  (3, 6),
  (3, 7),
  (3, 8),
  (3, 9),
  (3, 10),
  (4, 2),
  (4, 3),
  (4, 4),
  (4, 5), // underside taper
  (4, 6),
  (4, 7),
  (4, 8),
];

const int _ufoGround = 10; // ground = ONE filled row (row 10)
const double _ufoTIn0 = 0.06;
const double _ufoTIn1 = 0.30;
const double _ufoTBeam0 = 0.30;
const double _ufoTBeam1 = 0.56;
const double _ufoTLift0 = 0.30;
const double _ufoTLift1 = 0.54;
const double _ufoTAbs0 = 0.54;
const double _ufoTGone = 0.58;
const double _ufoTOut0 = 0.58;
const double _ufoTOut1 = 0.96;
const double _ufoXStart = -12.0;
const double _ufoXHover = 2.0;
const double _ufoXEnd = 46.0;
const int _ufoLiftRows = 2;
const double _ufoBeamP = 0.55; // per-cell dither probability

/// Port of `led_badge.py::fx_ufo` — landscape abduction gag: a saucer beams
/// up a grazing cow and leaves.
///
/// The dithered beam uses a FRESH `np.random.default_rng(_UFO_SEED + i)` per
/// frame (`4407 + i`) → [Pcg64.forSeed], filling its `(11, 44)` matrix
/// row-major with sequential `.random()` draws. `text` mirrors the Python
/// `**_` catch-all and is unused.
List<List<List<bool>>> fxUfo({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int i = 0; i < nFrames; i++) {
    final double u = i / nFrames;
    final List<List<bool>> g = List<List<bool>>.generate(
        _rows, (_) => List<bool>.filled(_cols, false));

    // --- static scenery ---------------------------------------------------
    for (final (int c, int r) in _ufoStars) {
      g[r][c] = true;
    }
    for (int c = 0; c < _cols; c++) {
      g[_ufoGround][c] = true; // g[_UFO_GROUND:, :]
    }
    for (final (int r, int c) in _ufoTufts) {
      g[r][c] = true;
    }

    // --- saucer path (off screen at both ends of the loop) ----------------
    final double sxRaw;
    if (u < _ufoTIn0) {
      sxRaw = _ufoXStart;
    } else if (u < _ufoTIn1) {
      // entry, ease-out
      final double k = (u - _ufoTIn0) / (_ufoTIn1 - _ufoTIn0);
      sxRaw = _ufoXStart +
          (k * k * (3.0 - 2.0 * k)) * (_ufoXHover - _ufoXStart);
    } else if (u < _ufoTOut0) {
      sxRaw = _ufoXHover; // hover / abduct
    } else if (u < _ufoTOut1) {
      // exit, linear sprint
      final double k = (u - _ufoTOut0) / (_ufoTOut1 - _ufoTOut0);
      sxRaw = _ufoXHover + k * (_ufoXEnd - _ufoXHover);
    } else {
      sxRaw = _ufoXEnd; // gone for good
    }
    final int sx = _ufoRound(sxRaw);
    final int sy = 0; // constant altitude

    // --- dithered beam cone (randomised per frame) ------------------------
    if (u >= _ufoTBeam0 && u < _ufoTBeam1) {
      final Pcg64 rng = Pcg64.forSeed(_ufoSeed + i);
      final int top = sy + 5; // hugs hull underside
      final int depth = (_ufoGround - 1) - top; // rows 5..9 are air
      // rng.random((_ROWS, _COLS)) fills row-major; consumed for every cell
      // of the matrix whether or not the cone covers it.
      for (int r = 0; r < _rows; r++) {
        // cone = (rows >= top) & (rows < _UFO_GROUND) &
        //        (abs(cols - (sx + 5)) <= 1.5 + 2.5 * (rows - top) / depth)
        final bool coneRow = r >= top && r < _ufoGround;
        for (int c = 0; c < _cols; c++) {
          final double v = rng.random();
          if (coneRow &&
              (c - (sx + 5)).abs() <=
                  1.5 + 2.5 * (r - top) / depth &&
              v < _ufoBeamP) {
            g[r][c] = true;
          }
        }
      }
    }

    // --- the cow ----------------------------------------------------------
    if (u < _ufoTGone) {
      final List<(int, int)> head =
          math.cos(4.0 * math.pi * u) > 0.0
              ? _ufoCowHeadDown
              : _ufoCowHeadUp;
      final List<(int, int)> cells = <(int, int)>[
        ..._ufoCowBody,
        ...head,
      ];
      // lift: 0 rows, then up to 2 rows between u = 0.30 and u = 0.54
      final int lift;
      if (u <= _ufoTLift0) {
        lift = 0;
      } else if (u >= _ufoTLift1) {
        lift = _ufoLiftRows;
      } else {
        final double k = (u - _ufoTLift0) / (_ufoTLift1 - _ufoTLift0);
        lift = _ufoRound(_ufoLiftRows * (k * k * (3.0 - 2.0 * k)));
      }
      // absorb: cells removed from the top row down, over [0.54, 0.58)
      final int keep;
      if (u >= _ufoTAbs0) {
        final double k = (u - _ufoTAbs0) / (_ufoTGone - _ufoTAbs0);
        keep = (cells.length * (1.0 - math.min(1.0, math.max(0.0, k))))
            .ceil();
      } else {
        keep = cells.length;
      }
      final int bottom = _ufoCowBottom - lift;
      // sorted(cells, key=lambda rc: -rc[0])[:keep] — stable descending by
      // row offset (ties keep the original cell order).
      final List<int> order = List<int>.generate(cells.length, (int j) => j)
        ..sort((int a, int b) {
          final int d = cells[b].$1 - cells[a].$1;
          return d != 0 ? d : a - b;
        });
      final int take = keep < order.length ? keep : order.length;
      for (int j = 0; j < take; j++) {
        final (int dr, int dc) = cells[order[j]];
        final int rr = bottom - 2 + dr;
        final int cc = _ufoCowX + dc;
        if (rr >= 0 && rr < _rows && cc >= 0 && cc < _cols) {
          g[rr][cc] = true;
        }
      }
    }

    // --- saucer on top ----------------------------------------------------
    if (sx > -11 && sx < _cols) {
      final bool beacon = math.cos(6.0 * math.pi * u) > 0.0;
      for (final (int dr, int dc) in _ufoSaucer) {
        if (dr == 0 && dc == 4 && !beacon) continue;
        final int rr = sy + dr;
        final int cc = sx + dc;
        if (rr >= 0 && rr < _rows && cc >= 0 && cc < _cols) {
          g[rr][cc] = true;
        }
      }
    }

    frames.add(g);
  }
  return frames;
}

/// `_ufo_round(x)` = `int(math.floor(x + 0.5))`.
int _ufoRound(double x) => (x + 0.5).floor();