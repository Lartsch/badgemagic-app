import 'dart:math' as math;

import 'fx_support.dart';

// Canvas, mirroring led_badge.py's module constants (_WP_ROWS = 11,
// _WP_COLS = 44).
const int _wpRows = 11;
const int _wpCols = 44;

// Hinges sit on a VIRTUAL row 11 — one px below the panel.
const List<List<int>> _wpPivots = <List<int>>[
  <int>[11, 14],
  <int>[11, 28],
];
const int _wpLen = 15; // blade reach in px
const int _wpSteps = 120; // stride nodes per loop -> 1 at n = 120
const int _wpHalf = 30; // steps per half stroke (2 * 30 | 120)
// (start, end) degrees, in phase — both blades sweep the same 110 deg fan.
const List<List<double>> _wpSpan = <List<double>>[
  <double>[-55.0, 55.0],
  <double>[-55.0, 55.0],
];

Set<int> _wpBlade(int step) {
  // Cells of BOTH blades at stride node `step` (deduped, clipped, gap-filled).
  // Cell keys encode row * _wpCols + col so two cells can never alias
  // (every blade cell is in bounds by construction).
  final Set<int> out = <int>{};
  final int t = step % (2 * _wpHalf);
  final int ph = t <= _wpHalf ? t : 2 * _wpHalf - t; // 0..30..1 triangle
  for (int p = 0; p < _wpPivots.length; p++) {
    final int pr = _wpPivots[p][0];
    final int pc = _wpPivots[p][1];
    final double a0 = _wpSpan[p][0];
    final double a1 = _wpSpan[p][1];
    final double deg = a0 + (a1 - a0) * (ph / _wpHalf);
    final double rad = deg * (math.pi / 180.0); // math.radians(deg)
    int? lastX;
    int? lastY;
    for (int d = 1; d <= _wpLen; d++) {
      final double yf = pr - d * math.cos(rad); // clip BEFORE rounding
      if (yf < 0) continue; // tip left the window
      final int x = fxRound(pc + d * math.sin(rad));
      final int y = fxRound(yf);
      if (!(y >= 0 && y < _wpRows && x >= 0 && x < _wpCols)) {
        continue; // clipped to the pane
      }
      if (lastX != null && lastY != null) {
        int lx = lastX;
        int ly = lastY;
        final int sx = x > lx ? 1 : (x < lx ? -1 : 0);
        final int sy = y > ly ? 1 : (y < ly ? -1 : 0);
        while (math.max((x - lx).abs(), (y - ly).abs()) > 1) {
          lx += sx;
          ly += sy;
          out.add(ly * _wpCols + lx);
        }
        if ((x - lx).abs() == 1 && (y - ly).abs() == 1) {
          // diagonal step -> insert an elbow so the blade stays 4-connected
          out.add(ly * _wpCols + (lx + sx));
        }
      }
      out.add(y * _wpCols + x);
      lastX = x;
      lastY = y;
    }
  }
  return out;
}

/// Union of all 120 stride steps — the wiper-reachable part of the pane.
Set<int> _wpSwept() {
  final Set<int> swept = <int>{};
  for (int s = 0; s < _wpSteps; s++) {
    swept.addAll(_wpBlade(s));
  }
  return swept;
}

/// xorshift-multiply scramble of an integer (deterministic: no RNG).
///
/// Python ints are arbitrary precision but the result is masked to 32 bits;
/// Dart's `int` is 64-bit two's complement whose multiply wraps mod 2^64, so
/// the low 32 bits after `& 0xFFFFFFFF` are identical.
int _wpMix(int v) {
  int h = (v * 2654435761) & 0xFFFFFFFF;
  h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
  return h;
}

/// 26 falling lanes: hash-irregular columns, mixed locally-unique phases;
/// lanes the blades never reach are dropped.
List<List<int>> _wpRain(Set<int> swept) {
  final List<List<int>> lanes = <List<int>>[];
  int c = 1;
  int prev = -1;
  int h = 0;
  for (int i = 0; i < 26; i++) {
    h = _wpMix(h + i * 7 + 3);
    int ph = h % 13;
    while (ph == prev) {
      // never neighbours in sync
      h = _wpMix(h + 1);
      ph = h % 13;
    }
    lanes.add(<int>[c, ph]);
    prev = ph;
    c += const <int>[1, 1, 2, 2, 2][(h >> 8) % 5]; // irregular 1/2 px ruler
  }
  final List<List<int>> kept = <List<int>>[];
  for (final List<int> lane in lanes) {
    final int lc = lane[0];
    for (int r = 0; r < _wpRows; r++) {
      if (swept.contains(r * _wpCols + lc)) {
        kept.add(lane);
        break;
      }
    }
  }
  return kept;
}

/// Port of `led_badge.py::fx_wipers` — the panel IS the windshield: two
/// blades sweep arcs over falling rain lanes, drops dying on contact.
/// Pure math (deterministic), no RNG.
///
/// Reference: `fx_wipers`, `_wp_blade`, `_wp_swept`, `_wp_mix` and
/// `_wp_rain` in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxWipers({required int nFrames, String? text}) {
  int n = nFrames.toInt();
  if (n < 1) {
    n = 1;
  }
  final Set<int> swept = _wpSwept();
  final List<List<int>> rain = _wpRain(swept);
  final List<Set<int>> wipes = <Set<int>>[
    for (int i = 0; i < n; i++) _wpBlade((i * _wpSteps) ~/ n),
  ];

  final List<List<List<bool>>> out = <List<List<bool>>>[];
  for (int i = 0; i < n; i++) {
    final int stride = (i * _wpSteps) ~/ n;
    final List<List<bool>> f =
        List.generate(_wpRows, (_) => List<bool>.filled(_wpCols, false));
    for (final List<int> lane in rain) {
      final int c = lane[0];
      final int ph = lane[1];
      final int row = fxMod(ph + stride ~/ 3, 13);
      if (row >= _wpRows || !swept.contains(row * _wpCols + c)) {
        continue; // off the pane or outside the sweep arc
      }
      int j = i;
      bool dead = false;
      while (true) {
        // walk THIS drop's lifetime backwards on the circular timeline
        final int qj = ((j * _wpSteps) ~/ n) ~/ 3;
        final int rj = fxMod(ph + qj, 13);
        if (rj < _wpRows && wipes[j].contains(rj * _wpCols + c)) {
          dead = true; // rubber touched THIS drop
          break;
        }
        if (rj == 0) {
          // top of the pane: is this its true BIRTH (12 -> 0)?
          final int jm1 = ((j - 1) % n + n) % n; // (j - 1) % n, Python mod
          final int qp = ((jm1 * _wpSteps) ~/ n) ~/ 3;
          if (fxMod(ph + qp, 13) == 12) {
            break; // nothing before it counts
          }
        }
        j -= 1;
        if (j < 0) {
          j = n - 1; // circular timeline
        }
        if (j == i) {
          break; // degenerate tiny n
        }
      }
      if (!dead) {
        f[row][c] = true; // dead drops never re-enter the pass
      }
    }
    for (final int key in wipes[i]) {
      f[key ~/ _wpCols][key % _wpCols] = true; // blades over everything
    }
    out.add(f);
  }
  return out;
}