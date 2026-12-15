import 'dart:math' as math;

import 'fx_support.dart';

// Canvas, mirroring led_badge.py's module constants (_TAN_ROWS = 11,
// _TAN_COLS = 44).
const int _tanRows = 11;
const int _tanCols = 44;

const int _tanX0 = 4; // tank origin column (ships 0..TAN_A)
const int _tanTankA = 2; // tank creep, px over the loop
const int _tanManX0 = 35; // man's home column (sprite 5 wide)
const int _tanManA = 4; // his drift, px over the loop

const List<String> _tanStick = <String>[
  '.###.',
  '.###.',
  '..#..',
  '#####',
  '..#..',
  '.#.#.',
  '.#.#.',
];
const List<String> _tanStickWalk = <String>[
  '.###.',
  '.###.',
  '..#..',
  '#####',
  '..#..',
  '#...#',
  '#...#',
];
const List<String> _tanStickDuck = <String>[
  '.....',
  '.....',
  '.###.',
  '.###.',
  '#####',
  '#...#',
  '.#.#.',
];
const List<String> _tanStickTip = <String>[
  '.....',
  '.....',
  '#....',
  '.#...',
  '..#.#',
  '..###',
  '...##',
];

// Tank sprite: 17 wide x 7 tall, flat-sided hull + turret + dotted track row.
const List<String> _tankLevel = <String>[
  '.......###.......',
  '......###########',
  '......######.....',
  '...#############.',
  '...#############.',
  '...#############.',
  '...#.#.#.#.#.#.#.',
];
const List<String> _tankElevated = <String>[
  '.......###...####',
  '......#########..',
  '......######.....',
  '...#############.',
  '...#############.',
  '...#############.',
  '...#.#.#.#.#.#.#.',
];

const int _tankBurstLen = 5; // explosion phases, fully windowed
const List<List<List<int>>> _tankBurst = <List<List<int>>>[
  <List<int>>[
    <int>[0, 0],
    <int>[-1, 0],
    <int>[1, 0],
    <int>[0, -1],
  ],
  <List<int>>[
    <int>[0, 0],
    <int>[-2, 0],
    <int>[2, 0],
    <int>[-1, -1],
    <int>[1, -1],
  ],
  <List<int>>[
    <int>[-3, 0],
    <int>[3, 0],
    <int>[0, -2],
    <int>[-2, -1],
    <int>[2, -1],
  ],
  <List<int>>[
    <int>[-3, 1],
    <int>[3, 1],
    <int>[-2, -2],
    <int>[2, -2],
  ],
  <List<int>>[
    <int>[-2, -3],
    <int>[2, -3],
  ],
];
const int _tankArc = 3; // apex height

/// OR ASCII art (`#` lit) into [dst] with its top-left corner at (x, y),
/// clipped — mirrors `_TAN_blit`.
void _tanBlit(List<List<bool>> dst, List<String> art, int x, int y) {
  final int h = art.length;
  final int w = art[0].length;
  final int x0 = math.max(0, x);
  final int y0 = math.max(0, y);
  final int x1 = math.min(_tanCols, x + w);
  final int y1 = math.min(_tanRows, y + h);
  if (x0 < x1 && y0 < y1) {
    for (int r = y0; r < y1; r++) {
      for (int c = x0; c < x1; c++) {
        if (art[r - y][c - x] == '#') {
          dst[r][c] = true;
        }
      }
    }
  }
}

/// Man's column: ONE cosine excursion 0.._tanManA (exact at the seam).
int _tanManX(int i, int n) =>
    _tanManX0 +
    fxRound(_tanManA * 0.5 * (1.0 - math.cos(2.0 * math.pi * i / n)));

/// Tank's column: same cosine, half the reach — closes, then eases.
int _tanTankX(int i, int n) =>
    _tanX0 +
    fxRound(_tanTankA * 0.5 * (1.0 - math.cos(2.0 * math.pi * i / n)));

/// Port of `led_badge.py::fx_tank` — tank versus man on a strictly one-row
/// floor: hunt, duck, hit, rise. Pure math (deterministic), no RNG.
///
/// Reference: `fx_tank` and the `_TAN_*` / `_TANK_*` helpers in
/// `custom-animations/led_badge.py`.
List<List<List<bool>>> fxTank({required int nFrames, String? text}) {
  final int n = nFrames.toInt();

  // Beat boundaries as integer frame index: int(round(frac * n)).
  int fr(double frac) => fxRound(frac * n);

  final int raiseA = fr(0.045);
  final int fireA = fr(0.100);
  final int impA = fr(0.350);
  final int raiseB = fr(0.465);
  final int fireB = fr(0.520);
  final int impB = fr(0.770);
  final int duckLen = math.max(4, n ~/ 15);

  // Shot A bursts short, just in front of the man; shot B is aimed at the
  // head cell he occupies AT IMPACT time (frozen at launch).
  final List<int> landA = <int>[30, 9];
  final List<int> landB = <int>[_tanManX(impB, n) + 2, 4];
  final List<int> muzA = <int>[_tanTankX(fireA, n) + 15, 4];
  final List<int> muzB = <int>[_tanTankX(fireB, n) + 15, 4];

  final List<List<List<bool>>> frames = <List<List<bool>>>[
    for (int i = 0; i < n; i++)
      List.generate(_tanRows, (_) => List<bool>.filled(_tanCols, false)),
  ];

  final int legK = math.max(1, math.min(6, n ~/ 6));

  for (int i = 0; i < n; i++) {
    final List<List<bool>> f = frames[i];

    // floor: the ONLY fixed pixels (row 10 solid, painted every frame).
    for (int c = 0; c < _tanCols; c++) {
      f[_tanRows - 1][c] = true;
    }

    final int tankX = _tanTankX(i, n);
    final int manX = _tanManX(i, n);

    // --- the hunted: runs, ducks at the near miss, tips at the hit --------
    final List<String> art;
    if (impB <= i && i < impB + _tankBurstLen) {
      art = _tanStickTip;
    } else if (impA <= i && i < impA + duckLen) {
      art = _tanStickDuck;
    } else if (math.cos(2.0 * math.pi * legK * i / n) > 0.0) {
      art = _tanStick;
    } else {
      art = _tanStickWalk;
    }
    _tanBlit(f, art, manX, _tanRows - 1 - art.length);

    // --- bursts (air only: anything they drop in row 10 is lit anyway) ----
    for (final (imp, landing)
        in <(int, List<int>)>[(impA, landA), (impB, landB)]) {
      final int e = i - imp;
      if (e >= 0 && e < _tankBurstLen) {
        final int bx = landing[0];
        final int by = landing[1];
        for (final List<int> delta in _tankBurst[e]) {
          final int yy = by + delta[1];
          final int xx = bx + delta[0];
          if (yy >= 0 && yy < _tanRows && xx >= 0 && xx < _tanCols) {
            f[yy][xx] = true;
          }
        }
      }
    }

    // --- muzzle flash (one frame) and drifting smoke (three) --------------
    for (final (fire, muz) in <(int, List<int>)>[(fireA, muzA), (fireB, muzB)]) {
      if (i == fire) {
        final List<List<int>> points = <List<int>>[
          <int>[muz[0] + 1, muz[1]],
          <int>[muz[0] + 2, muz[1] - 1],
        ];
        for (final List<int> p in points) {
          if (p[1] >= 0 && p[1] < _tanRows && p[0] >= 0 && p[0] < _tanCols) {
            f[p[1]][p[0]] = true;
          }
        }
      }
      final int k = i - fire;
      if (k >= 1 && k <= 3) {
        final int sx = muz[0] + k;
        final int sy = muz[1] - k; // rises from row 3
        if (sy >= 0 && sy < _tanRows && sx >= 0 && sx < _tanCols) {
          f[sy][sx] = true;
        }
      }
    }

    // --- shells: one glowing pixel on a real parabola --------------------
    for (final (fi, im, landing, muz)
        in <(int, int, List<int>, List<int>)>[
      (fireA, impA, landA, muzA),
      (fireB, impB, landB, muzB),
    ]) {
      if (fi <= i && i < im) {
        final int span = math.max(2, im - fi);
        final double tq = (i - fi) / (span - 1);
        final double xs = muz[0] + (landing[0] - muz[0]) * tq;
        // (muz[1] + (land[1] - muz[1]) * t - 4 * _TANK_ARC * t * (1.0 - t))
        final double ys = (muz[1] +
            (landing[1] - muz[1]) * tq -
            ((4 * _tankArc) * tq) * (1.0 - tq));
        final int yy = fxRound(ys);
        final int xx = fxRound(xs);
        if (yy >= 0 && yy < _tanRows && xx >= 0 && xx < _tanCols) {
          f[yy][xx] = true;
        }
      }
    }

    // --- hull: elevated while aiming, two-frame recoil --------------------
    final bool elevated =
        (raiseA <= i && i <= fireA) || (raiseB <= i && i <= fireB);
    final bool recoil = (0 <= i - fireA && i - fireA < 2) ||
        (0 <= i - fireB && i - fireB < 2);
    final List<String> hullArt = elevated ? _tankElevated : _tankLevel;
    _tanBlit(f, hullArt, tankX - (recoil ? 1 : 0),
        _tanRows - 1 - hullArt.length);
  }
  return frames;
}