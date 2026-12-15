import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

const int _moods = 4;
const int _e1 = 18; // eye columns (close-set)
const int _e2 = 25;
const int _er = 4; // eye row

/// Python: `t - math.floor(t)` (`_frac`).
double _frac(double t) => t - t.floor();

/// Python's `round()` on a double: nearest, ties-to-EVEN (`int(round(x))`
/// in `draw_line`/`outline`). Delegates to the shared port-safe implementation.
int _round(double v) => fxRound(v);

/// Bresenham line segment clipped to (H, W_PHYS) — `draw_line` verbatim.
void _drawLine(List<List<bool>> g, num x0, num y0, num x1, num y1) {
  int x = fxRound(x0.toDouble());
  int y = fxRound(y0.toDouble());
  final int xEnd = fxRound(x1.toDouble());
  final int yEnd = fxRound(y1.toDouble());
  final int dx = (xEnd - x).abs();
  final int dy = (yEnd - y).abs();
  final int sx = x < xEnd ? 1 : -1;
  final int sy = y < yEnd ? 1 : -1;
  int err = dx - dy;
  while (true) {
    if (x >= 0 && x < _wPhys && y >= 0 && y < _h) {
      g[y][x] = true;
    }
    if (x == xEnd && y == yEnd) break;
    final int e2 = 2 * err;
    if (e2 > -dy) {
      err -= dy;
      x += sx;
    }
    if (e2 < dx) {
      err += dx;
      y += sy;
    }
  }
}

/// `outline`: 129 sample points of an ellipse, stroked with draw_line
/// between consecutive points whose y is inside the canvas.
void _outline(List<List<bool>> g, double cx, double cy, double rx,
    double ry) {
  int? prevX;
  int? prevY;
  for (int i = 0; i < 129; i++) {
    final double th = 2 * math.pi * i / 128;
    final int x = _round(cx + rx * math.cos(th));
    final int y = _round(cy + ry * math.sin(th));
    if (prevX != null && prevY != null && y >= 0 && y < _h && prevY >= 0 && prevY < _h) {
      _drawLine(g, prevX.toDouble(), prevY.toDouble(), x.toDouble(),
          y.toDouble());
    }
    prevX = x;
    prevY = y;
  }
}

/// Port of `led_badge.py::fx_moody` — calm portrait face cycling four
/// gentle expressions (smile / soft frown / small O / straight mouth with
/// tongue), with mouth chatter and blinks. Pure math (deterministic), no RNG.
List<List<List<bool>>> fxMoody({required int nFrames, String? text}) {
  final int n = nFrames;
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < n; f++) {
    final int idx = (_moods * f / n).toInt() % _moods; // int(MOODS * f / n)
    final double t = _frac(_moods * f / n);
    final List<List<bool>> g =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final bool blink = t > 0.93 || (f % 17 == 0);
    final int talk = (f ~/ 3) % 2;
    final int mx = 18 + (f % 2); // 1px mouth chatter
    _outline(g, 21.5, 5.0, 12.5, 5.0); // narrow head

    void eyeFilled(int ex) {
      for (final int dy in <int>[-1, 0, 1]) {
        for (final int dx in <int>[-1, 0, 1]) {
          final int y = _er + dy;
          if (y >= 0 && y < _h) {
            g[y][_clamp(ex + dx, 0, _wPhys - 1)] = true;
          }
        }
      }
    }

    void eyeRing(int ex) {
      final List<int> xs = <int>[
        for (final int d in <int>[-1, 0, 1]) _clamp(ex + d, 0, _wPhys - 1)
      ];
      for (final int k in <int>[-1, 1]) {
        if (_er + k >= 0 && _er + k < _h) {
          for (final int x in xs) {
            g[_er + k][x] = true;
          }
        }
      }
      g[_er][xs[0]] = true;
      g[_er][xs[2]] = true; // hollow centre
    }

    for (final int ex in <int>[_e1, _e2]) {
      // brows: kept mild
      if (blink) continue;
      if (idx == 1) {
        // angry: 1px inner dip
        if (ex == _e1) {
          _drawLine(g, ex - 1, 1, ex + 1, 2);
        } else {
          _drawLine(g, ex - 1, 2, ex + 1, 1);
        }
      } else if (idx != 2) {
        // flat bar, well above eye
        _drawLine(g, ex - 1, 1, ex + 1, 1);
      } else {
        // surprised: raised bar
        _drawLine(g, ex - 2, 1, ex + 2, 1);
      }
    }
    for (int iEye = 0; iEye < 2; iEye++) {
      final int ex = iEye == 0 ? _e1 : _e2;
      if (blink) {
        _drawLine(g, ex - 1, _er, ex + 1, _er);
      } else if (idx == 0) {
        eyeFilled(ex); // content round eyes
      } else if (idx == 1) {
        // annoyed narrow eyes
        _drawLine(g, ex - 1, _er, ex + 1, _er);
        g[_er - 1][ex] = true;
      } else if (idx == 2) {
        eyeRing(ex); // surprised open 'O'
        if (f % 10 < 5) {
          g[_er][ex] = true; // quiet pupil glint
        }
      } else if (iEye == 0) {
        // goofy: wink + open eye
        _drawLine(g, ex - 1, _er, ex + 1, _er);
      } else {
        eyeRing(ex);
        g[_er][ex] = true;
      }
    }
    if (idx != 2) {
      // tiny nose
      g[6][21] = true;
      if (talk == 1) {
        g[7][21] = true;
      }
    }
    if (idx == 0) {
      // gentle smile
      _drawLine(g, mx.toDouble(), 7, (mx + 3).toDouble(), 8);
      _drawLine(g, (mx + 3).toDouble(), 8, (mx + 6).toDouble(), 7);
      if (f % 8 < 4) {
        g[7][mx + 3] = true; // faint tooth line
      }
    } else if (idx == 1) {
      // soft frown
      _drawLine(g, mx.toDouble(), 8, (mx + 3).toDouble(), 7);
      _drawLine(g, (mx + 3).toDouble(), 7, (mx + 6).toDouble(), 8);
    } else if (idx == 2) {
      // small mouth 'O'
      _outline(g, 21.5 + (f % 2).toDouble(), 7.5, 2.0, 1.4);
    } else {
      // straight mouth + tip
      _drawLine(g, mx.toDouble(), 7, (mx + 6).toDouble(), 7);
      final int tx = mx + 3 + (f ~/ 4) % 2;
      if (8 < _h) {
        g[8][tx] = true;
      }
      if (9 < _h) {
        g[9][tx] = true;
      }
    }
    frames.add(g);
  }
  return frames;
}

/// Python `max(0, min(W_PHYS - 1, ...))` clamp used by the eye helpers.
int _clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);