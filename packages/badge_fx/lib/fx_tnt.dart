import 'dart:math' as math;

import 'fx_support.dart';

// Landscape canvas (W_PHYS = 44, H = 11).
//
// User spec: "a line of redstone triggered by a lever":
//   lever (base rows 7..10 x c0..c3 = 4x4; handle 4px both states
//          around a fixed pivot (6,1) attached to the base: upright
//          c1/r3..6 at rest, diagonal (6,1)->(3,4) up-right INTO the
//          display on the pull - pixel positions per user)
//   redstone line (row 9, c5..c31): dotted dust from f0; on the pull
//          the power CRAWLS L->R filling the gap cells one at a time
//          over [.15,.44] (replacing v2's simultaneous blink) - the
//          crawl's arrival at c31 IS the TNT prime trigger. The blast
//          halves the line the moment its radius crosses the midpoint
//          (_blastHalf), it repairs with the cube at .88 and returns
//          to idle dashes at .90.
//   TNT block (c33..c43, rows 0..10): full-height 11x11 cube riding
//          the top and bottom display edge (v1 wasted a row above the
//          block on fuse sparks); "T N T" is now 7 rows tall (rows
//          2..8): full-width T bars, long stems and an N with a
//          centred diagonal bridge
//
// Story beats (u windows; everything back to idle by .96 ->
// frames[119] == frames[0]):
//   [0,.15)   idle: lever up, dotted dust, block with letters
//   [.15,.30) lever thrown; redstone CRAWL fills gaps L->R at 2x the
//             old pace; c30's last gap lands on f36 = prime trigger
//   [.30,.48) PRIMED: block flashes solid <-> letters every 4 frames
//             + fuse crackle: dark notches flicker over the top row
//   [.48,.54) BOOM: disc from the block centre (row5,c38), whiteout
//             on exactly 60/120 = .50, collapses; line pre-halved at
//             _blastHalf so the reveal shows a broken line
//   [.54,.74) debris rains over the broken line
//   [.74,.82) cube wipes itself back top-down
//   [.82,.96) lever pops back (power cut) AND the redstone's right
//             half regains 1-by-1, every cell its own threshold
//             tick - the transition the faster crawl paid for
// Pure math, no RNG, seam-exact.
const int _wPhys = 44;
const int _h = 11;

const double _lever0 = 0.15;
const double _leverBack = 0.82; // power cuts exactly as the rebuild
//    begins - the freed crawl time funds the slow regain below
const double _primes0 = 0.30; // crawl 2x speed (was .44): f36 = the
//    arrival frame AND the prime trigger (user: gain -> rebuild time)
const double _boom0 = 0.48;
const double _white0 = 0.50; // 60/120 exactly -> sampled whiteout frame
const double _blastHalf = 0.4905; // growth disc radius crosses the
//    line midpoint (c18, dist sqrt(20^2+4^2) = 20.4 of 39 = k .523)
//    => .48 + .523 * .02: right half must be GONE from here, else the
//    collapsing ball reveals a full line for a few frames.
const double _boom1 = 0.54;
const double _debris0 = 0.54;
const double _debris1 = 0.74;
const double _form0 = 0.74;
const double _form1 = 0.82;
// Redstone rebuild (the 0.14 the faster crawl banked): dust cells of
// the destroyed half pop back ONE BY ONE, c18..c31, left to right.
const double _repair0 = 0.82;
const double _repair1 = 0.96;

// The TNT block: full-height cube, 11 wide (c33..c43) x 11 rows (0..10).
const int _tntC0 = 33;
const int _tntC1 = 43;
const int _tntR0 = 0;
const int _tntR1 = 10;
// Letters: 7 rows tall (rows 2..8), T(3) gap N(3) gap T(3) = 11.
const int _letterR0 = 2;
const int _letterTop = 2; // T top bars - one row
const int _letterBar = 5; // N diagonal bridge - centre of rows 2..8

const int _leverC0 = 0;
const int _leverC1 = 3;
const int _leverR0 = 7;
const int _leverR1 = 10;

// Boom origin = cube centre; r clears the far display corner (38.3).
const int _boomRow = 5;
const int _boomCol = 38;
const double _boomRad = 39.0;

const int _lineRow = 9;
const int _lineC0 = 5; // endpoints trimmed 1px each side per user
const int _lineC1 = 31;
const int _lineC1Half = 17; // line survives only up to here after the
//    blast - half the dust (the 7 cells nearer the TNT) is destroyed

/// Effect helper `fx_tnt` — [LANDSCAPE] a big lever snaps, the
/// pre-laid redstone dust line blinks its dash pattern into an
/// 11x11 TNT cube, the cube white-flashes its prime (letters blink
/// out), detonates full frame, rains debris and wipes back together.
/// Pure math, no RNG, seam-exact.
///
List<List<List<bool>>> fxTnt({required int nFrames, String? text}) {
  final int nn = math.max(1, nFrames);
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / nn;
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    final bool primed = u >= _primes0 && u < _boom0;
    final bool boom = u >= _boom0 && u < _boom1;
    final bool debris = u >= _debris0 && u < _debris1;
    final bool form = u >= _form0 && u < _form1;
    final bool thrown = u >= _lever0 && u < _leverBack;

    // --- lever: 4x4 base + 3px handle, upright at rest / thrown right
    for (int r = _leverR0; r <= _leverR1; r++) {
      for (int c = _leverC0; c <= _leverC1; c++) {
        grid[r][c] = true;
      }
    }
    if (thrown) {
      // pulled arm: 4px DIAGONAL pivoting on (6,1) - lowest pixel
      // never moves (user), the rest swing: up-right INTO the display
      // interior, never touching the col-0 border
      grid[6][1] = true;
      grid[5][2] = true;
      grid[4][3] = true;
      grid[3][4] = true;
    } else {
      // straight arm: 4px upright from the same pivot (6,1) - matches
      // the pulled state's length (user: "4px tall in straight state
      // too")
      grid[3][1] = true;
      grid[4][1] = true;
      grid[5][1] = true;
      grid[6][1] = true;
    }

    // --- redstone CRAWL: dashes visible from f0; on the pull the
    // power fills gap cells one after another L->R over exactly
    // [_lever0, _primes0] = 2x the old crawl speed - the last gap
    // lands on the PRIME frame. The blast halves the line mid-flight;
    // the destroyed half regains cell-by-cell (c18..c31, each cell
    // owns a threshold tick over [_repair0,_repair1]) = the 1-by-1
    // rebuild the faster crawl paid for. Power ends at .82 = repair
    // start, so everything is idle dashes from .96 -> f119 == f0.
    final bool powered = u >= _lever0 && u < _leverBack;
    double p = 0;
    if (u >= _lever0 && u < _primes0) {
      p = (u - _lever0) / (_primes0 - _lever0);
    } else if (u >= _primes0 && u < _leverBack) {
      p = 1.0;
    }
    final int reach =
        _lineC0 + fxRound(p * (_lineC1 - _lineC0 - 1)); // last gap (c30)
    //    must fill exactly at p=1 = _primes0 = the prime trigger
    final int rightSpan = _lineC1 - _lineC1Half;
    for (int c = _lineC0; c <= _lineC1; c++) {
      if (c <= _lineC1Half) {
        if ((c - _lineC0) % 2 == 0 || (powered && c <= reach)) {
          grid[_lineRow][c] = true;
        }
      } else {
        // destroyed half, regained 1-by-1: alive pre-blast, gone
        // [_blastHalf, at_k), back dot-by-dot from its own threshold
        final int k = c - _lineC1Half; // 1..14
        final double at =
            _repair0 + (k / rightSpan) * (_repair1 - _repair0);
        final bool alive = u < _blastHalf || u >= at;
        if (alive &&
            ((c - _lineC0) % 2 == 0 || (powered && c <= reach))) {
          grid[_lineRow][c] = true;
        }
      }
    }

    // --- TNT cube (shown through the grow half of the blast so the
    // disc eats it outward; wipes back top-down in reform; fully
    // present from .96 = f0 state for the seam)
    final bool showBlock = form || u >= _form1 || u < _white0;
    if (showBlock) {
      final int wipe = form
          ? fxRound((u - _form0) / (_form1 - _form0) * (_tntR1 + 1))
          : _tntR1 + 1;
      final bool solid = primed && (f ~/ 4) % 2 == 0; // whiteout flash
      for (int r = _tntR0; r <= _tntR1; r++) {
        if (r > wipe) continue;
        for (int c = _tntC0; c <= _tntC1; c++) {
          grid[r][c] = true;
        }
      }
      // carve "T N T", 7 rows tall (rows 2..8)
      if (!solid) {
        void drill(int r, int c) {
          if (r >= _tntR0 && r <= _tntR1 && c >= _tntC0 && c <= _tntC1) {
            grid[r][c] = false;
          }
        }

        for (int r = _letterR0; r <= _letterR0 + 6; r++) {
          final int dr = r - _letterR0;
          if (dr == _letterTop - _letterR0) {
            // T bars across the top (T-left c33..35, T-right c41..43)
            for (int dc = 0; dc <= 2; dc++) {
              drill(r, _tntC0 + dc);
              drill(r, _tntC0 + 8 + dc);
            }
          } else {
            drill(r, _tntC0 + 1); // T stems
            drill(r, _tntC0 + 9);
          }
          drill(r, _tntC0 + 4); // N stems
          drill(r, _tntC0 + 6);
          if (r == 4 || r == _letterBar) {
            drill(r, _tntC0 + 5); // N diagonal bridge, centred
          }
        }
        // fuse crackle: dark notches flicker across the top row while
        // in the letters phase - gated by [primed], otherwise the
        // f-dependent pattern would seam-break idle vs f119
        if (primed) {
          for (int dc = 1; dc <= 7; dc++) {
            if ((f ~/ 2 + dc) % 5 == 0) {
              grid[0][_tntC0 + dc] = false;
            }
          }
        }
      }
    }

    // --- explosion disc (grows, whiteout, collapses)
    if (boom) {
      final double k = u < _white0
          ? (u - _boom0) / (_white0 - _boom0)
          : 1.0 - (u - _white0) / (_boom1 - _white0);
      final double rr = _boomRad * k;
      final double rr2 = rr * rr;
      for (int r = 0; r < _h; r++) {
        final double dy = (r - _boomRow).toDouble();
        for (int c = 0; c < _wPhys; c++) {
          final double dx = (c - _boomCol).toDouble();
          if (dx * dx + dy * dy <= rr2) grid[r][c] = true;
        }
      }
    }

    // --- debris rain (closed-form paths, window-masked -> seam-safe)
    if (debris) {
      final int dStart = fxRound(_debris0 * nn);
      for (int i = 0; i < 14; i++) {
        final int x = fxMod(5 * i + 3, _wPhys);
        final int speed = 1 + i % 3;
        final int base = fxMod(9 * i + 4 * i * i, _h);
        final int y = fxMod(base + speed * (f - dStart), _h);
        grid[y][x] = true;
      }
    }

    frames.add(grid);
  }
  return frames;
}