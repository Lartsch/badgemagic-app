import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// 7 rows x 11 cols bitmap of "hi" — `render_pixel_text("hi")` in Python
/// (5x7 font, H + I glyphs, one blank separator column between them).
const List<String> _hi = <String>[
  '10001001110',
  '10001000100',
  '10001000100',
  '11111000100',
  '10001000100',
  '10001000100',
  '10001001110',
];

const double _inEnd = 0.25;
const double _holdEnd = 0.63;
const int _linePx = 4;

/// (edge, full-depth origin row, origin col, dr, dc, depth, "hi" row,
/// "hi" col, speech line row, dot columns) — the four peeks of the tour.
const List<(String, int, int, int, int, int, int, int, int, List<int>)>
    _peeks = <(String, int, int, int, int, int, int, int, int, List<int>)>[
  ('left', 3, 0, 0, -1, 8, 2, 21, 6, <int>[11, 13, 15, 17]),
  ('top', 0, 29, -1, 0, 8, 1, 5, 4, <int>[25, 23, 21, 19]),
  ('right', 4, 36, 0, 1, 8, 4, 12, 7, <int>[32, 30, 28, 26]),
  ('bottom', 5, 4, 1, 0, 6, 1, 25, 5, <int>[15, 17, 19, 21]),
];

/// Slide-in / bob / slide-out profile of the head depth for phase [q].
int _depthOf(double q, int dmax) {
  if (q < _inEnd) {
    return 1 + ((dmax - 1) * (q / _inEnd) + 0.5).toInt();
  }
  if (q < _holdEnd) {
    return dmax - (((q - _inEnd) / (_holdEnd - _inEnd) * 4).toInt() % 2);
  }
  return 1 + ((dmax - 1) * ((1.0 - q) / (1.0 - _holdEnd)) + 0.5).toInt();
}

/// (connector dots drawn, 'hi' shown) for the hold phase [q].
(int, bool) _speechSeq(double q, int nFrames, int nPeeks) {
  if (!(q >= _inEnd && q < _holdEnd)) {
    return (0, false);
  }
  final double holdLen = (_holdEnd - _inEnd) * nFrames / nPeeks;
  if (holdLen < 5) {
    return (_linePx, true);
  }
  final int k = (((q - _inEnd) / (_holdEnd - _inEnd)) * holdLen).toInt();
  return (k + 1 < _linePx ? k + 1 : _linePx, k >= _linePx);
}

int _flashC(int nFrames) {
  int c = math.max(15, nFrames ~/ 2);
  final double uEnd = 1.0 - 1.0 / math.max(2, nFrames);
  while (((uEnd * c).toInt()) % 2 != 0) {
    c += 1;
  }
  return c;
}

/// Port of `led_badge.py::fx_peekaboo` — [GAG] a cute robot pops in from
/// four panel edges, bobs, talks ("hi" + strobed connector) and withdraws,
/// touring all four sides. Pure math/table driven, no RNG.
///
/// Reference: the full `fx_peekaboo` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPeekaboo({required int nFrames, String? text}) {
  const int nPeeks = 4;
  final int flashC = _flashC(nFrames);
  final double uEnd = 1.0 - 1.0 / math.max(2, nFrames);

  // Seam search: first offset whose two seam frames share one state.
  final double need =
      _holdEnd + nPeeks / math.max(2, nFrames) + 0.001;
  double off = need;
  for (int i = 0; i < 700; i++) {
    final double cand = need + i * 0.0005;
    if (cand > 0.97) break;
    if (_phaseState(0.0, cand, flashC, nFrames) ==
        _phaseState(uEnd, cand, flashC, nFrames)) {
      off = cand;
      break;
    }
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    final double t = u * nPeeks + off;
    final double q = t - t.floor();
    final (String edge, int fr0, int fc0, int dr, int dc, int dmax, int hr,
        int hc, int lrow, List<int> lcols) =
        _peeks[t.floor().toInt() % nPeeks];
    final int d = _depthOf(q, dmax);

    final int r0 = fr0 + (dmax - d) * dr;
    final int c0 = fc0 + (dmax - d) * dc;

    final Set<(int, int)> cells = <(int, int)>{};

    // 8x6 outline head; the ceiling peek flips the face rows.
    int eyeR = 2;
    int mouR = 3;
    if (edge == 'top') {
      eyeR = 3;
      mouR = 2;
    }
    for (int cc = 0; cc < 8; cc++) {
      cells.add((r0, c0 + cc));
      cells.add((r0 + 5, c0 + cc));
    }
    for (final int rr in const <int>[1, 2, 3, 4]) {
      cells.add((r0 + rr, c0));
      cells.add((r0 + rr, c0 + 7));
    }
    // Face: steady eyes, mouth chatters every other frame.
    final bool flash = (u * flashC).toInt() % 2 == 0;
    cells.add((r0 + eyeR, c0 + 2));
    cells.add((r0 + eyeR, c0 + 5));
    if (flash) {
      cells.add((r0 + mouR, c0 + 3));
      cells.add((r0 + mouR, c0 + 4));
    }
    // Antenna stud + tip: above the head (below on the ceiling).
    if (edge == 'top') {
      cells.add((r0 + 6, c0 + 3));
      cells.add((r0 + 7, c0 + 3));
    } else {
      cells.add((r0 - 1, c0 + 3));
      cells.add((r0 - 2, c0 + 3));
    }
    // Gripping hands on the floor/ceiling edge line.
    if (d >= dmax - 1 && (edge == 'top' || edge == 'bottom')) {
      final int edgeRow = edge == 'top' ? 0 : _h - 1;
      for (final int gx in <int>[c0 - 3, c0 - 2, c0 + 9, c0 + 10]) {
        cells.add((edgeRow, gx));
      }
    }

    // Speech beat: strobed stroke grows 1px/frame, then "hi" stays steady.
    final (int spN, bool hiOn) = _speechSeq(q, nFrames, nPeeks);
    for (int i = 0; i < spN; i++) {
      cells.add((lrow, lcols[i]));
    }
    if (hiOn) {
      for (int rr = 0; rr < _hi.length; rr++) {
        for (int cc = 0; cc < _hi[rr].length; cc++) {
          if (_hi[rr][cc] == '1') {
            cells.add((hr + rr, hc + cc));
          }
        }
      }
    }

    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (final (int r, int c) in cells) {
      if (0 <= r && r < _h && 0 <= c && c < _wPhys) {
        grid[r][c] = true;
      }
    }
    frames.add(grid);
  }
  return frames;
}

/// Everything that draws the LEFT peek, as one seam-comparable tuple —
/// `phase_state` in Python (always evaluated at the left peek's depth).
(int, int, bool, (int, bool)) _phaseState(
    double u, double off, int flashC, int nFrames) {
  const int dmax = 8;
  final double t = u * _peeks.length + off;
  final double q = t - t.floor();
  return (
    t.floor().toInt() % _peeks.length,
    _depthOf(q, dmax),
    (u * flashC).toInt() % 2 == 0,
    _speechSeq(q, nFrames, _peeks.length),
  );
}