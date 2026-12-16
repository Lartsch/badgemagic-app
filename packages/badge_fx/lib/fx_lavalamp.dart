import 'dart:math' as math;

import 'fx_support.dart';

// Portrait canvas, module constants defined here
// (_PT_ROWS = 44, _PT_COLS = 11, _ptCx = 5). Every frame is transposed
// back into the physical (H=11, W_PHYS=44) matrix before it is returned.
//
// The display edge IS the lamp (user: no drawn cap/base - the whole
// strip is the vessel). Wax pools touch row 0 / row 43, every element
// lives inside them. Ceiling kept SHALLOW (baseline 2, depth 2..4 rows
// after the user's "reduce ceiling height").
const int _ptRows = 44;
const int _ptCols = 11;
const int _ptCx = 5;

const int _yTop = 1; // merge target: always inside the shallow ceiling
const int _yBot = 41; // emergence row: always inside the bottom pool
const int _surfTop = 2; // ceiling depth anchor: depth = 2..4 rows
const int _surfBot = 39; // bottom pool baseline / wave anchor

// Detail #2 - neck pinch: a 1px wax thread keeps a young blob tied to
// the pool it left until the stretch exceeds these rows, then it snaps
// (pool recoil is still settling at the same moment, p ~ 0.3).
const int _neckMaxGap = 3;
const double _neckWindow = 0.32; // never neck beyond this journey phase

// Four blobs, deliberately UNIFORM rhythms broken up: two climb speeds,
// two journey shapes:
//   k0 - 1 trip / loop, majestic full rise, squashes and is absorbed
//   k1 - 2 trips / loop, quick small climber
//   k2 - 1 trip / loop, FAILED climb: labored rise, hangs at 2/3, then
//        sinks back quicker - the classic lamp behaviour
//   k3 - 2 trips / loop, second quick climber on a different lane, so
//        it periodically overlaps the slow blobs = fusing looks
const int _nBlobs = 4;
const List<double> _blobOff = <double>[0.0, 0.35, 0.5, 0.7];
const List<int> _blobTrips = <int>[1, 2, 1, 2];
const List<double> _blobScale = <double>[1.0, 0.8, 0.95, 0.88];
const List<double> _blobPhase = <double>[0.0, 1.7, 3.1, 4.6];

/// Effect helper `fx_lavalamp` — [PORTRAIT] the display itself is the
/// lava lamp: breathing wax pools flush with both ends of the strip and
/// a shallow ceiling, four multi-speed blobs whose climbs surge and
/// wander instead of gliding, squash into the ceiling or bounce back,
/// and periodically overlap into fusing masses. Pure math, no RNG,
/// seam-exact (all time terms are integer cycles of f/nFrames, every
/// per-journey reset happens while submerged in a pool).
///
List<List<List<bool>>> fxLavalamp({required int nFrames, String? text}) {
  final int nn = math.max(1, nFrames);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nn;
    final List<List<bool>> grid =
        List.generate(_ptRows, (_) => List<bool>.filled(_ptCols, false));

    // --- surface rows first: wave + breathing + #1 detach recoil.
    // Journey-local (p), so seam-exact; computed before the blobs so the
    // #2 neck can measure its gap against the real surface underneath.
    final double breath = 0.7 * math.sin(4.0 * math.pi * u);
    final List<double> pOf = <double>[];
    for (int k = 0; k < _nBlobs; k++) {
      pOf.add(((u * _blobTrips[k] + _blobOff[k]) % 1.0 + 1.0) % 1.0);
    }
    final List<int> sB = List<int>.filled(_ptCols, 0);
    final List<int> sT = List<int>.filled(_ptCols, 0);
    for (int x = 0; x < _ptCols; x++) {
      double adjust = 0.0;
      for (int k = 0; k < _nBlobs; k++) {
        final double p = pOf[k];
        final double xc = _ptCx +
            1.9 * math.sin(2.0 * math.pi * p + _blobPhase[k]) +
            0.55 * math.sin(6.0 * math.pi * p + 2.0 * _blobPhase[k]);
        final double dx = (x - xc).abs();
        // Detail #1 - detach recoil: crater under the departing blob
        if (p < 0.30) {
          final double d = 1.5 *
              math.exp(-9.0 * p) *
              math.cos(2.0 * math.pi * 1.8 * p);
          if (d > 0.0 && dx <= 2.0) {
            adjust += d * (1.0 - dx / 2.6);
          }
        }
        // Detail #5 - surface mound: wax SURGES UP right behind the
        // crater while the blob is still in the first two rows (the
        // audit showed .12..0.40 and 0.06..0.26 both smother #2's
        // daylighted thread - the thread needs p >= .14 plain) -> the
        // sequence is crater -> crest -> daylighted thread -> snap.
        if (p >= 0.04 && p < 0.14) {
          final double m =
              1.7 * math.sin(math.pi * (p - 0.04) / 0.10);
          if (m > 0.0 && dx <= 2.5) {
            adjust -= m * (1.0 - dx / 2.8);
          }
        }
      }
      final double w1 = 1.0 * math.sin(2.0 * math.pi * (x / 11 + u));
      sB[x] = _surfBot + fxRound(w1 + breath) + fxRound(adjust);
      sT[x] = _surfTop +
          fxRound(
              math.sin(2.0 * math.pi * (x / 11 + u) + math.pi) + 0.7 * breath);
    }

    // --- blobs (drawn BEFORE the pools so pool ink clobbers each
    // per-journey reset while the blob is still submerged)
    for (int k = 0; k < _nBlobs; k++) {
      final double p = pOf[k];
      final double scale = _blobScale[k];
      final double ph = _blobPhase[k];

      final double yC;
      final double r0;
      final double stretch;
      if (k == 2) {
        // failed climb, asymmetric on purpose (user: "more natural"):
        // labored rise (smoothstep over [0,.42]) -> apex hang with a
        // slight sag [.42,.55] -> quicker sink (.^1.4 ease-in) back in.
        final double g;
        if (p < 0.42) {
          final double t = p / 0.42;
          g = t * t * (3.0 - 2.0 * t);
        } else if (p < 0.55) {
          g = 1.0 - 0.05 * ((p - 0.42) / 0.13); // hang + slow sag
        } else {
          final double t = (p - 0.55) / 0.45;
          g = math.max(0.0, 1.0 - math.pow(t, 1.4).toDouble());
        }
        yC = _yBot -
            0.68 * (_yBot - _yTop) * g +
            // Detail #4 - apex quiver: visible strain-shimmy through the
            // hang window [.42,.55] (3Hz, 1.5 rows - v1 at 0.7 rows
            // was invisible on device), sine-enveloped to zero at both
            // edges so the climb itself stays exactly continuous
            // (integer cycle count -> seam-exact).
            ((p > 0.42 && p < 0.55)
                ? 1.5 *
                    math.sin(math.pi * (p - 0.42) / 0.13) *
                    math.sin(2.0 * math.pi * (24.0 * u) + ph)
                : 0.0);
        r0 = 0.5 + 1.9 * g; // mass follows the climb
        stretch = 1.05 + 0.25 * g;
      } else {
        // smoothstep glide PLUS a surge: envelope-wobbled so the climb
        // sticks, slips and gulps instead of tracking a perfect curve
        // (envelope sin(pi p) is 0 at both ends -> reset stays exact).
        final double ss = p * p * (3.0 - 2.0 * p);
        final double surge =
            0.055 * math.sin(math.pi * p) * math.sin(6.0 * math.pi * p + ph);
        final double ease = math.max(0.0, math.min(1.0, ss + surge));
        yC = _yBot - (_yBot - _yTop) * ease;
        if (p < 0.12) {
          r0 = 0.5 + 1.9 * (p / 0.12);
        } else if (p <= 0.78) {
          r0 = 2.4;
        } else if (p < 0.96) {
          r0 = 2.4 * (1.0 - (p - 0.78) / 0.18); // melt into the wax
        } else {
          r0 = 0.0; // fully absorbed
        }
        // contact squash: press, STICK, then a partial elastic rebound
        // (#3 rubber ceiling) before the final draw-in
        double squash = 1.0;
        if (p > 0.78 && p < 0.96) {
          final double t = (p - 0.78) / 0.18;
          if (t < 0.55) {
            squash = 1.0 - 0.55 * (t / 0.55); // press flat 1.0 -> 0.45
          } else if (t < 0.75) {
            squash = 0.45 + 0.23 * ((t - 0.55) / 0.20); // rebound -> 0.68
          } else {
            squash = 0.68 - 0.28 * ((t - 0.75) / 0.25); // final draw-in
          }
        }
        stretch = (1.0 + 0.5 * math.sin(math.pi * math.min(p / 0.78, 1.0))) *
            squash;
      }
      final double r = r0 * scale;
      if (r0 <= 0.0) continue;
      final double ext = r * stretch;
      // asymmetric wander: 1x sine + 3x harmonic = irregular drift
      // instead of a metronomatic side-to-side sweep
      final double xC = _ptCx +
          1.9 * math.sin(2.0 * math.pi * p + ph) +
          0.55 * math.sin(6.0 * math.pi * p + 2.0 * ph);
      final int x0 = fxRound(xC);

      // Detail #3 - rubber ceiling: while a riser presses the top pool,
      // the pool surface itself dips locally up to 2 rows under it and
      // levels back out on release (sin envelope: zero at contact and at
      // full absorption) - the ceiling bounces instead of just sticking.
      if (k != 2 && p > 0.78 && p < 0.96) {
        final double t = (p - 0.78) / 0.18;
        final double press = math.sin(math.pi * t) * 1.8;
        for (int x = 0; x < _ptCols; x++) {
          final double dx = (x - xC).abs();
          if (dx <= 2.0) {
            sT[x] += fxRound(press * (1.0 - dx / 2.6));
          }
        }
      }

      final double wav =
          0.45 * (0.5 + 0.5 * math.sin(math.pi * math.min(p / 0.78, 1.0)));
      for (int y = (yC - ext).floor(); y <= (yC + ext).ceil(); y++) {
        if (y < 0 || y >= _ptRows) continue;
        final double t = (y - yC) / ext;
        double half = r * math.sqrt(math.max(0.0, 1.0 - t * t));
        // lava wobble: 2 whole cycles per loop (seam-exact), calm near
        // the pools and lively mid-rise (envelope by journey phase)
        half += wav * math.sin(2.0 * math.pi * (2.0 * u) + y * 0.7 + k);
        final int hw = fxRound(half);
        for (int x = x0 - hw; x <= x0 + hw; x++) {
          if (x >= 0 && x < _ptCols) {
            grid[y][x] = true;
          }
        }
      }

      // Detail #2 - neck: while the gap between blob underside and the
      // pool it left is still tiny, keep a 1px thread between them; once
      // the stretch exceeds _neckMaxGap rows the thread snaps (and the
      // recoil from #1 has just settled). Journey-local -> seam-exact.
      final int blobBottom = (yC + ext).ceil();
      final int surf = sB[x0];
      final int gap = surf - blobBottom;
      if (p < _neckWindow && gap > 0 && gap <= _neckMaxGap && x0 >= 0) {
        for (int y = blobBottom; y < surf; y++) {
          if (y >= 0 && y < _ptRows) {
            grid[y][x0] = true;
          }
        }
      }
    }

    // --- pools painted last (clobbers submerged resets; necks already
    // accounted for the live surface rows above).
    for (int x = 0; x < _ptCols; x++) {
      for (int y = sB[x]; y < _ptRows; y++) {
        grid[y][x] = true;
      }
      for (int y = 0; y <= sT[x]; y++) {
        grid[y][x] = true;
      }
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