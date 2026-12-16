import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_flythrough2` — gate-seated tunnel: hairline
/// depth rings marching out of a portal. Pure math (set/graph bookkeeping,
/// no RNG).
///
/// Reference: the `fx_flythrough2` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxFlythrough2({required int nFrames, String? text}) {
  const double period = 4.5;
  const int trips = 24;
  const double r0 = 4.5;
  const double r1 = 24.0;
  const double lin = 9.0;
  const double ayMouth = 1.25;
  const double ayBase = 1.55;
  const double ayFlat = 0.35;
  const double thinDeep = 16.0;
  const int seat = 4;
  const double grow = 1.0;
  const double growK = 1.3;
  final double ax = (_wPhys - 1) / 2.0; // 21.5: fixed root, zero sway
  final double ay = (_h - 1) / 2.0; // 5.0
  final (int, int) live = (ax.floor().toInt(), ay.floor().toInt() + seat);

  // 8-cell centre stencil: round-half-up radius-2 ring, corners cut
  final List<(int, int)> rawCells = <(int, int)>[];
  for (int y = 0; y < _h; y++) {
    for (int x = 0; x < _wPhys; x++) {
      final double dx = x - 21.5;
      final double dy = y - 5.5;
      final double hv = math.sqrt(dx * dx + dy * dy);
      if ((hv + 0.5).floorToDouble() == 2.0) {
        rawCells.add((y, x));
      }
    }
  }
  final int rmin =
      rawCells.map((e) => e.$1).reduce((int a, int b) => a < b ? a : b);
  final int rmax =
      rawCells.map((e) => e.$1).reduce((int a, int b) => a > b ? a : b);
  final int cmin =
      rawCells.map((e) => e.$2).reduce((int a, int b) => a < b ? a : b);
  final int cmax =
      rawCells.map((e) => e.$2).reduce((int a, int b) => a > b ? a : b);
  final List<List<bool>> mark = List<List<bool>>.generate(
      _h, (_) => List<bool>.filled(_wPhys, false));
  for (final (er, ec) in rawCells) {
    // center mask: everything EXCEPT the bounding-box corners
    if ((er == rmin || er == rmax) && (ec == cmin || ec == cmax)) {
      continue;
    }
    final int mr = er + live.$2 - 5;
    final int mc = ec + live.$1 - 21;
    if (mr >= 0 && mr < _h && mc >= 0 && mc < _wPhys) {
      mark[mr][mc] = true;
    }
  }

  double mouthAy(double r) {
    if (r <= lin) {
      return ayMouth;
    }
    final double t = (r - lin) / (thinDeep - lin);
    return ayMouth + (t < 1.0 ? t : 1.0) * 0.30;
  }

  double rho(double s) {
    if (s <= lin) {
      return s;
    }
    double u = (s - lin) / (r1 - lin);
    if (u > 1.0) u = 1.0;
    return lin + (r1 - lin) * (u + 0.5 * (0.5 * u - 0.5 * u * u));
  }

  double djOf(int axr, int ayr, double layAy, int y, int x) {
    final double dx = (x - axr).toDouble();
    final double dy = (y - ayr) * layAy;
    return math.sqrt(dx * dx + dy * dy);
  }

  // 8-connected pieces of a cell set
  int solidity(Set<int> cells) {
    final Set<int> seen = <int>{};
    int pieces = 0;
    for (final int c in cells) {
      if (seen.contains(c)) {
        continue;
      }
      pieces += 1;
      final List<int> st = <int>[c];
      seen.add(c);
      while (st.isNotEmpty) {
        final int cell = st.removeLast();
        final int y = cell ~/ _wPhys;
        final int x = cell % _wPhys;
        for (int dy = -1; dy <= 1; dy++) {
          for (int dx = -1; dx <= 1; dx++) {
            final int ty = y + dy;
            final int tx = x + dx;
            final int t = ty * _wPhys + tx;
            if (cells.contains(t) && !seen.contains(t)) {
              seen.add(t);
              st.add(t);
            }
          }
        }
      }
    }
    return pieces;
  }

  // step cells between the closest pair until one piece remains
  Set<int> bridge(Set<int> cells, int axr, int ayr, double layAy, double r) {
    for (int attempt = 0; attempt < 24; attempt++) {
      // Split into 8-connected pieces over the CURRENT cell set.
      final Set<int> seen = <int>{};
      int best = -1;
      int bestA = -1;
      int bestB = -1;
      final List<List<int>> pieces = <List<int>>[];
      for (final int c in cells) {
        if (seen.contains(c)) {
          continue;
        }
        final List<int> st = <int>[c];
        seen.add(c);
        final List<int> piece = <int>[];
        while (st.isNotEmpty) {
          final int cur = st.removeLast();
          piece.add(cur);
          final int y = cur ~/ _wPhys;
          final int x = cur % _wPhys;
          for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
              final int t = (y + dy) * _wPhys + (x + dx);
              if (cells.contains(t) && !seen.contains(t)) {
                seen.add(t);
                st.add(t);
              }
            }
          }
        }
        pieces.add(piece);
      }
      if (pieces.length == 1) {
        break;
      }
      for (int i = 0; i < pieces.length; i++) {
        for (int j = i + 1; j < pieces.length; j++) {
          for (final int a in pieces[i]) {
            final int ay0 = a ~/ _wPhys;
            final int ax0 = a % _wPhys;
            for (final int b in pieces[j]) {
              final int dd = [
                (ay0 - b ~/ _wPhys).abs(),
                (ax0 - b % _wPhys).abs(),
              ].reduce((int p, int q) => p > q ? p : q);
              if (best == -1 || dd < best) {
                best = dd;
                bestA = a;
                bestB = b;
              }
            }
          }
        }
      }
      if (best == -1) {
        break;
      }
      int y = bestA ~/ _wPhys;
      int x = bestA % _wPhys;
      final int goalY = bestB ~/ _wPhys;
      final int goalX = bestB % _wPhys;
      final List<int> steps = <int>[];
      while (y != goalY || x != goalX) {
        y += y == goalY ? 0 : (goalY > y ? 1 : -1);
        x += x == goalX ? 0 : (goalX > x ? 1 : -1);
        steps.add(y * _wPhys + x);
      }
      bool added = false;
      for (final int c in steps) {
        final double dj = djOf(axr, ayr, layAy, c ~/ _wPhys, c % _wPhys);
        if (!cells.contains(c) && dj >= r - 1.0 && dj <= r + 2.0) {
          cells.add(c);
          added = true;
        }
      }
      if (!added) {
        break;
      }
    }
    return cells;
  }

  // one stamped cell per boundary crossing of every column and row:
  // closed, single-cell contour - cannot be thinner than 1 px
  List<List<bool>> imprint(int axr, int ayr, double r, double layAy) {
    final List<List<bool>> m = List<List<bool>>.generate(
        _h, (_) => List<bool>.filled(_wPhys, false));
    final int rr = r.toInt();
    final int xStart = axr - rr - 2 < 0 ? 0 : axr - rr - 2;
    final int xEnd = axr + rr + 3 < _wPhys ? axr + rr + 3 : _wPhys;
    for (int x = xStart; x < xEnd; x++) {
      final double v = r * r - (x - axr) * (x - axr);
      if (v <= 0) {
        continue;
      }
      for (final int sgn in <int>[-1, 1]) {
        final int iy = fxRound(ayr + (sgn * math.sqrt(v)) / layAy);
        if (iy >= 0 && iy < _h) {
          m[iy][x] = true;
        }
      }
    }
    final int rInt = (r / layAy).toInt();
    final int yStart = ayr - rInt - 2 < 0 ? 0 : ayr - rInt - 2;
    final int yEnd = ayr + rInt + 3 < _h ? ayr + rInt + 3 : _h;
    for (int y = yStart; y < yEnd; y++) {
      final double side = (y - ayr) * layAy;
      final double v = r * r - side * side;
      if (v <= 0) {
        continue;
      }
      for (final int sgn in <int>[-1, 1]) {
        final int ix = fxRound(axr + sgn * math.sqrt(v));
        if (ix >= 0 && ix < _wPhys) {
          m[y][ix] = true;
        }
      }
    }
    return m;
  }

  // erode the outer cell of any 2x2 until no stroke exceeds 1 px here
  List<List<bool>> deblock(
      List<List<bool>> lay, int axr, int ayr, double r, double layAy) {
    bool changed = true;
    while (changed) {
      changed = false;
      for (int y = 0; y < _h - 1; y++) {
        for (int x = 0; x < _wPhys - 1; x++) {
          if (lay[y][x] &&
              lay[y + 1][x] &&
              lay[y][x + 1] &&
              lay[y + 1][x + 1]) {
            const List<(int, int)> cands = <(int, int)>[
              (0, 0),
              (0, 1),
              (1, 0),
              (1, 1),
            ];
            int chosenY = -1;
            int chosenX = -1;
            for (final c in cands) {
              if (!lay[y + c.$1][x + c.$2]) {
                continue;
              }
              // strictly greater -> Python's max() keeps the FIRST maximal
              if (chosenY == -1 ||
                  djOf(axr, ayr, layAy, y + c.$1, x + c.$2) >
                      djOf(axr, ayr, layAy, chosenY, chosenX)) {
                chosenY = y + c.$1;
                chosenX = x + c.$2;
              }
            }
            lay[chosenY][chosenX] = false;
            changed = true;
          }
        }
      }
    }
    return lay;
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / (nFrames < 1 ? 1 : nFrames);
    final double adv = trips * period * u;
    final List<List<bool>> g =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int j = -60; j <= 60; j++) {
      final double s = adv - j * period;
      if (!(s >= r0 && s <= r1)) {
        continue;
      }
      final double r = rho(s);
      double kp = (r - lin) / 4.5;
      if (kp < 0.0) kp = 0.0;
      if (kp > 1.0) kp = 1.0;
      double d = (r - lin) / (r1 - lin);
      if (d < 0.0) d = 0.0;
      final int axr = ax.floor().toInt(); // fixed-root axis
      final int ayr = ay.floor().toInt() + seat; // seated at row 9
      List<List<bool>> lay;
      if (r < thinDeep) {
        final double layAy = mouthAy(r);
        lay = imprint(axr, ayr, r, layAy);
        final bool clipped = axr - r < 0 ||
            axr + r >= _wPhys ||
            ayr - r / layAy < 0 ||
            ayr + r / layAy >= _h;
        if (r < lin && !clipped) {
          final Set<int> cells = <int>{};
          for (int y = 0; y < _h; y++) {
            for (int x = 0; x < _wPhys; x++) {
              if (lay[y][x]) {
                cells.add(y * _wPhys + x);
              }
            }
          }
          if (solidity(cells) > 1) {
            final Set<int> reached = bridge(cells, axr, ayr, layAy, r);
            final List<List<bool>> rebuilt = List<List<bool>>.generate(
                _h, (_) => List<bool>.filled(_wPhys, false));
            for (final int c in reached) {
              rebuilt[c ~/ _wPhys][c % _wPhys] = true;
            }
            lay = rebuilt;
          }
        }
      } else {
        final double head = 1.0 + kp * grow * math.pow(d, growK).toDouble();
        final double layAy = ayBase * (1.0 + kp * ayFlat * d);
        lay = List<List<bool>>.generate(_h, (int y) {
          return List<bool>.generate(_wPhys, (int x) {
            final double dj = djOf(axr, ayr, layAy, y, x);
            return dj >= r && dj < r + head;
          });
        });
        if (head < 1.5) {
          lay = deblock(lay, axr, ayr, r, layAy);
        }
      }
      for (int y = 0; y < _h; y++) {
        for (int x = 0; x < _wPhys; x++) {
          if (lay[y][x]) {
            g[y][x] = true;
          }
        }
      }
    }
    final List<List<bool>> out = List<List<bool>>.generate(
        _h,
        (int y) => List<bool>.generate(
            _wPhys, (int x) => g[y][x] || mark[y][x]));
    frames.add(out);
  }
  return frames;
}