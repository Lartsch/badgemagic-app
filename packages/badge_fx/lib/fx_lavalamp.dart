import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, module constants defined here
// (_PT_ROWS = 44, _PT_COLS = 11, _PT_CX = 5). Every frame is transposed
// back into the physical (H=11, W_PHYS=44) matrix before it is returned.
const int _ptRows = 44;
const int _ptCols = 11;
const int _ptCx = 5;

// Lamp anatomy. Row 0 = apex of the strip, row 43 = floor.
const int _yTop = 4; // blob centre that merges into the top pool
const int _yBot = 39; // blob centre that emerges from the bottom pool
const int _surfTop = 2; // top pool attaches here (under the cap)
const int _surfBot = 38; // bottom pool wave anchor row

// Three blobs staggered a third of a loop apart -> one morph event every
// 40 frames; size scales differ slightly so the blobs never clone.
const int _nBlobs = 3;
const List<double> _blobOff = <double>[
  0.0,
  0.3333333333333333,
  0.6666666666666666,
];
const List<double> _blobScale = <double>[1.0, 0.86, 1.14];

/// Effect helper `fx_lavalamp` — [PORTRAIT] a lava lamp: two
/// wave-surfaced wax pools, three staggered blobs rising on smoothstep
/// timing with a side sway and per-frame wobble, merging back into the
/// top pool. Pure math, no RNG, seam-exact (all time terms are integer
/// cycles of `f / nFrames`, blob reset happens while hidden inside a
/// pool).
///
List<List<List<bool>>> fxLavalamp({required int nFrames, String? text}) {
  final int nn = math.max(1, nFrames);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nn;
    final List<List<bool>> grid =
        List.generate(_ptRows, (_) => List<bool>.filled(_ptCols, false));

    // --- blobs: pool -> rise/sway -> pool. Drawn BEFORE the pools so
    // the pools clobber each blob end (the p reset happens while the
    // blob is fully submerged - invisible, seam-exact).
    for (int k = 0; k < _nBlobs; k++) {
      final double p = (u + _blobOff[k]) % 1.0;
      final double scale = _blobScale[k];

      // smoothstep glide: lingers at both pools, steady in the middle
      final double ease = p * p * (3.0 - 2.0 * p);
      final double yC = _yBot - (_yBot - _yTop) * ease;

      // radius: ~14f emerge, hold, ~24f shrink back into the wax
      final double r0;
      if (p < 0.12) {
        r0 = 0.5 + 2.1 * (p / 0.12);
      } else if (p <= 0.80) {
        r0 = 2.6;
      } else {
        r0 = 2.6 * (1.0 - (p - 0.80) / 0.20);
      }
      final double r = r0 * scale;
      // vertical stretch peaks mid-rise (classic lava pull)
      final double ext = r * (1.0 + 0.5 * math.sin(math.pi * p));
      // side sway: two gentle serpentines across the climb
      final double xC = _ptCx + 2.0 * math.sin(4.0 * math.pi * p + k * 2.1);

      for (int y = (yC - ext).floor(); y <= (yC + ext).ceil(); y++) {
        if (y < 0 || y >= _ptRows) continue;
        final double t = (y - yC) / ext;
        double half = r * math.sqrt(math.max(0.0, 1.0 - t * t));
        // lava wobble: 2 whole cycles per loop (seam-exact), phase-shifted
        // along the body so the silhouette crawls instead of blinking
        half += 0.45 * math.sin(2.0 * math.pi * (2.0 * u) + y * 0.7 + k);
        final int hw = fxRound(half);
        final int x0 = fxRound(xC);
        for (int x = x0 - hw; x <= x0 + hw; x++) {
          if (x >= 0 && x < _ptCols) {
            grid[y][x] = true;
          }
        }
      }
    }

    // --- pools with travelling waves (1 whole cycle per loop -> seam).
    for (int x = 0; x < _ptCols; x++) {
      final int sB = _surfBot + fxRound(math.sin(2.0 * math.pi * (x / 11 + u)));
      for (int y = sB; y < _ptRows; y++) {
        grid[y][x] = true;
      }
      final int sT =
          5 + fxRound(math.sin(2.0 * math.pi * (x / 11 + u) + math.pi));
      for (int y = _surfTop; y <= sT; y++) {
        grid[y][x] = true;
      }
    }

    // --- metal fittings painted over the wax: tapering crown + plinth
    grid[0][5] = true;
    for (int x = 4; x <= 6; x++) {
      grid[1][x] = true;
    }
    for (int x = 4; x <= 6; x++) {
      grid[41][x] = true;
    }
    for (int x = 3; x <= 7; x++) {
      grid[42][x] = true;
    }
    for (int x = 2; x <= 8; x++) {
      grid[43][x] = true;
    }

    // frames.append(grid.T) — portrait canvas transposed to (H, W_PHYS)
    final List<List<bool>> out =
        List.generate(_ptCols, (_) => List<bool>.filled(_ptRows, false));
    for (int r = 0; r < _ptCols; r++) {
      for (int c = 0; c < _ptRows; c++) {
        out[r][c] = grid[c][r];
      }
    }
    frames.add(out);
  }
  return frames;
}