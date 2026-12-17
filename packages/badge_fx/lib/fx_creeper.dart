import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, module constants defined here (_pRows = 44,
// _pCols = 11, center col 5). Every frame is transposed back into the
// physical (H=11, W_PHYS=44) matrix before it is returned.
//
// A Minecraft creeper, front-on, built on the canonical 8x8 face grid
// scaled to an 11x11 head (the face IS square, so portrait orientation
// keeps the icon true - user let us pick the orientation):
//   eyes  2x2 -> 3x3 at (rows 6..8, c1..c3 / c7..c9), 2-col gap scaled
//         to 3, margins of 1
//   mouth 4 rows [2][4][4][2 legs] -> [3][5][5][2] at rows 10..13,
//         all centered on c5
//   head  rows 4..14 full width, body rows 15..30 (7 wide, c2..c8),
//   feet  rows 31..35, two 5-wide columns (c0..c4 / c6..c10) flush to
//         both display edges, 1-col centre gap
//
// Story beats (u windows; f=119 state == f=0 state, so the seam is a
// plain state match - walk parity at u=0 is the same "planted" shape
// every later beat and the reform wipe completes at .96):
//   [0,.30)   walk: feet alternate a +-1 row step every 8 frames
//   [.30,.44) HISS: silhouette flickers solid <-> face every 4 frames
//             (the in-game white-out before the blast)
//   [.44,.50) BOOM: white disc grows from the face out to full frame
//             (full whiteout ~6 frames)
//   [.50,.56) disc collapses back to dark - the creeper is gone
//   [.56,.80) fallout: 12 sparks rain down through the frame
//   [.80,.96) reform: top-down row wipe rebuilds the creeper
//   [.96,1)   idle = frame 0
// Pure math (no RNG - spark paths are closed formulas of f), seam-exact.
const int _pRows = 44;
const int _pCols = 11;
const int _pCx = 5;

const double _hiss0 = 0.30;
const double _hiss1 = 0.44;
const double _boom0 = 0.44;
const double _white0 = 0.50;
const double _boom1 = 0.56;
const double _fall0 = 0.56;
const double _fall1 = 0.80;
const double _form0 = 0.80;
const double _form1 = 0.96;

const int _headR0 = 4; // head = rows 4..14, full width
const int _bodyR0 = 15;
const int _bodyR1 = 30;
const int _footR0 = 31;

// Blast origin = centre of the face.
const int _boomRow = 9;
const double _boomRad = 35.0; // clears the far corner (34.4) -> full white

/// Effect helper `fx_creeper` — [PORTRAIT] a Minecraft creeper stands
/// and steps, hisses (solid silhouette flicker), detonates into a
/// full-frame whiteout, rains fallout sparks, then wipes itself back
/// into existence top-down. Pure math, no RNG, seam-exact.
///
List<List<List<bool>>> fxCreeper({required int nFrames, String? text}) {
  final int nn = math.max(1, nFrames);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nn;
    final List<List<bool>> grid =
        List.generate(_pRows, (_) => List<bool>.filled(_pCols, false));

    final bool hiss = u >= _hiss0 && u < _hiss1;
    final bool boom = u >= _boom0 && u < _boom1;
    final bool fall = u >= _fall0 && u < _fall1;
    final bool form = u >= _form0 && u < _form1;

    // --- the creeper body itself
    final bool solid = hiss && (f ~/ 4) % 2 == 0; // white-out flicker
    final int wipe =
        form ? fxRound((u - _form0) / (_form1 - _form0) * (_pRows + 1)) : _pRows;
    final bool show = (!boom && !fall) || (boom && u < _white0);
    if (show) {
      void paint(int r, int c) {
        if (r >= 0 && r < _pRows && c >= 0 && c < _pCols && r < wipe) {
          grid[r][c] = true;
        }
      }

      // head block (holes kept dark unless white-out solid flicker)
      for (int r = _headR0; r <= _headR0 + 10; r++) {
        for (int c = 0; c < _pCols; c++) {
          paint(r, c);
        }
      }
      if (!solid) {
        // carve the canonical face (kill cells back to dark)
        void carve(int r, int c) {
          if (r >= 0 && r < _pRows && c >= 0 && c < _pCols) grid[r][c] = false;
        }

        for (int dr = 0; dr <= 2; dr++) {
          for (int dc = 0; dc <= 2; dc++) {
            carve(6 + dr, 1 + dc); // left eye
            carve(6 + dr, 7 + dc); // right eye
          }
        }
        for (int c = 4; c <= 6; c++) {
          carve(10, c); // mouth top, 3 wide
        }
        for (int c = 3; c <= 7; c++) {
          carve(11, c); // mouth body, 5 wide
          carve(12, c);
        }
        carve(13, 3); // the two single leg squares
        carve(13, 7);
      }
      // body - widened 5 -> 7 cols so it carries the 11-wide head
      // (user: "body/legs too slim for the size of the head")
      for (int r = _bodyR0; r <= _bodyR1; r++) {
        for (int c = 2; c <= 8; c++) {
          paint(r, c);
        }
      }
      // feet: walk parity every 8 frames (f119 lands on parity 0, and
      // parity 0 IS the planted shape every other beat uses)
      final int step = (f ~/ 8) % 2;
      final int leftLen = step == 1 ? 4 : 5; // lifted foot shrinks 1
      final int rightLen = step == 1 ? 6 : 5; // planted foot extends 1
      for (int c = 0; c <= 4; c++) {
        for (int r = _footR0; r < _footR0 + leftLen; r++) {
          paint(r, c);
        }
      }
      for (int c = 6; c <= 10; c++) {
        for (int r = _footR0; r < _footR0 + rightLen; r++) {
          paint(r, c);
        }
      }
    }

    // --- explosion disc (grows during its first half, collapses after
    // the whiteout; drawn over whatever is left of the scene)
    if (boom) {
      final double k = u < _white0
          ? (u - _boom0) / (_white0 - _boom0)
          : 1.0 - (u - _white0) / (_boom1 - _white0);
      final double r = _boomRad * k;
      final double r2 = r * r;
      for (int rI = 0; rI < _pRows; rI++) {
        final double dy = (rI - _boomRow).toDouble();
        for (int c = 0; c < _pCols; c++) {
          final double dx = (c - _pCx).toDouble();
          if (dx * dx + dy * dy <= r2) grid[rI][c] = true;
        }
      }
    }

    // --- fallout: 12 sparks on closed-form paths (enter top, exit
    // bottom; only exist inside the window, so seam-safe by masking)
    if (fall) {
      final int fallStart = fxRound(_fall0 * nn);
      for (int i = 0; i < 12; i++) {
        final int x = fxMod(3 * i + 2, _pCols);
        final int speed = 1 + i % 3;
        final int base = fxMod(7 * i * i + 3 * i, _pRows);
        final int y = fxMod(base + speed * (f - fallStart), _pRows);
        grid[y][x] = true;
      }
    }

    // frames.append(grid.T) - portrait canvas transposed to (H, W_PHYS)
    final List<List<bool>> out =
        List.generate(_pCols, (_) => List<bool>.filled(_pRows, false));
    for (int r = 0; r < _pCols; r++) {
      for (int c = 0; c < _pRows; c++) {
        out[r][c] = grid[c][r];
      }
    }
    frames.add(out);
  }
  return frames;
}