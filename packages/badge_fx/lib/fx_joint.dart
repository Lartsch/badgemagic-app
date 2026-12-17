import 'dart:math' as math;

import 'fx_support.dart';
import 'np_random.dart';

// Landscape canvas, module constants defined here (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

// The face: FRONT-FACING head, MIRROR-SYMMETRIC about col c5 (r8's
// bottom-right gap and two mid-right notches were leftovers of old
// anti-merge columns; user: "make it look like the other side").
// Nose sits r4 (moved back 1px up), row r5 full between nose and
// mouth so they can never fuse.
// Mouth states (punch after the bitmap, driven by the hit window):
//   pull-in -> CIRCLE r6..r7 x c4..c6 (pursed)
//   other   -> FLAT LINE r7 dark c3..c7, closed by lip c8
// The line/circle hole is centered on c5, which makes it read
// symmetric against the straight edge columns (left c1 / right c9).
const List<String> _face = <String>[
  '...#####...', // r0 skull top c3..c7   L3+R7=10
  '..#######..', // r1 forehead c2..c8    L2+R8=10
  '.##..#..##.', // r2 EYES holes c3,c4 | c6,c7, bridge c5   L1+R9=10
  '.#########.', // r3 under-eyes         L1+R9=10
  '.####.####.', // r4 NOSE hole c5 (moved 1px up again)      L1+R9=10
  '.#########.', // r5 cheeks - c9 gap restored to left-mirror
  '.#########.', // r6 cheeks - c8 inner hole removed (was a
                 //    leftover asymmetry; left side has no hole here)
  '.##.....##.', // r7 MOUTH LINE c3..c7 + lip c8 AND the user-ringed
                 //    (7,9): now face-owned so it's lit in ALL beats
                 //    (bar root only covered it while home); also
                 //    completes the mirror (c1<->c9)
  '.#########.', // r8 chin to c9 - closes the bottom-right gap
  '..#######..', // r9 jaw c2..c8         L2+R8=10
  '...#####...', // r10 neck c3..c7       L3+R7=10
];
// Every row now satisfies L+R=10 against the c5 axis - right edge is
// one straight c9 column (rows 2..8) sitting on the same line as the
// joint root, exactly like the left edge. The root's rows 6..7 join
// the cheek seamlessly (user asked for the gaps to go away: symmetry
// beats the old 1px separation columns; only the CENTERED mouth hole
// separates white at the joint junction now).

// The joint: rooted at cheek height (rows 6,7) whose straight edge
// (c9) continues the face's mirrored edge column - no gap columns
// remain between face and root (symmetry per user); the joint reads
// as held AT the mouth corner via the centered mouth hole + lip.
// CONE DIRECTION: narrow at the mouth, blooming toward the lit end,
// and SYMMETRIC about its center line (v5 grew only downward - "one
// side flat, one isn't"). Ladder, rows relative to top=mouth-2:
//   i<7    rows +2,+3   slim root (h2, rows 6,7)
//   i<17   rows +1..+4  body (h4, rows 5..8 - grows UP and down)
//   else   rows +0..+4  EMBER knob (rows 4..8 = exactly one row above
//          the body, none below); dense ash checker idle, GLITTERS on
//          the pull (base area full <-> checker, nothing outside it).
const int _jointLen = 21; // c9..c29 = 21 of 44 cols (half display)
const int _bloomAt = 7;
const int _emberAt = 17;
const int _mouthRow = 6;
const int _mouthCol = 9; // first free col of the cavity

// Story beats (u windows; all constants, so the seam is a state match:
// the joint is back home at u>=0.94 and NOTHING else is u-dependent at
// f=0 - frames[119] == frames[0]):
//   present [0,.09) -> HIT glitter [.09,.30) -> put away (down off the
//   bottom) [.30,.44) -> exhale smoke right [.44,.78) -> return
//   [.78,.94) -> home [.94,1).
// present pause cut 0.18 -> 0.09: user said the break between joint
// resting in the mouth and the start of the pull was too long.
const double _hit0 = 0.09;
const double _hit1 = 0.30;
const double _down0 = 0.30;
const double _down1 = 0.44;
const double _puff0 = 0.44;
const double _puff1 = 0.78;
const double _back0 = 0.78;
const double _back1 = 0.94;

/// Effect helper `fx_joint` — [LANDSCAPE] a frontal cartoon face takes
/// a hit
/// off a coned joint whose ember glitters, pockets it under the screen,
/// exhales a big cloud to the right, and brings the joint back. Pure
/// math except a seeded scatter for the smoke's texture (NpRandomState,
/// seam-safe: the cloud only exists mid-loop).
///
List<List<List<bool>>> fxJoint({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    // --- face (static, full height)
    for (int r = 0; r < _face.length; r++) {
      final String row = _face[r];
      for (int c = 0; c < row.length; c++) {
        if (row[c] == '#') grid[r][c] = true;
      }
    }

    // --- joint: down-offset from the staged travel
    double dy = 0.0;
    if (u >= _down0 && u < _down1) {
      dy = (u - _down0) / (_down1 - _down0) * (_h + 1); // sinks away
    } else if (u >= _down1 && u < _back0) {
      dy = _h + 1; // fully put away across the whole exhale
    } else if (u >= _back0 && u < _back1) {
      dy = (1.0 - (u - _back0) / (_back1 - _back0)) * (_h + 1); // rising
    }
    final bool hit = u >= _hit0 && u < _hit1;

    // mouth animation (user spec): line at rest/exhale, CIRCLE on the
    // pull. Circle = r6..r7 x c4..c6: open the upper lip row r6 and
    // pull the line's ends in (light c3,c7 at r7). Lip c8 at r7 stays
    // lit = the joint keeps its single grab row in both states.
    if (hit) {
      grid[6][4] = false;
      grid[6][5] = false;
      grid[6][6] = false;
      grid[7][3] = true;
      grid[7][7] = true;
    }
    if (dy < _h) {
      final int top = _mouthRow - 2 + fxRound(dy); // centerline rows 6.5
      for (int i = 0; i < _jointLen; i++) {
        final int c = _mouthCol + i;
        if (c < 0 || c >= _wPhys) continue;
        final bool ember = i >= _emberAt;
        if (ember) {
          // Ember vs body: body = top+1..top+4; ember = top+0..top+4
          // -> EXACTLY one row beyond the body upward, none downward.
          // (v9's `dr = -1` resolved to top-1 = row 3 = TWO rows above
          // the body - user caught it; my probe checked a single column
          // where the checker pixel happened to be off.)
          final bool full = hit && (f ~/ 4) % 2 == 0;
          for (int dr = 0; dr <= 4; dr++) {
            final int r = top + dr;
            if (r < 0 || r >= _h) continue;
            grid[r][c] = full || (r + c) % 2 == 0;
          }
          continue;
        }
        final List<int> rows = i < _bloomAt
            ? const <int>[2, 3] // root h2 (rows 6,7) at the mouth
            : const <int>[1, 2, 3, 4]; // body h4 (rows 5..8) - BOTH sides
        for (final int dr in rows) {
          final int r = top + dr;
          if (r >= 0 && r < _h) grid[r][c] = true;
        }
      }
    }

    // --- exhale: BIG cloud leaving the mouth and crossing to the right
    if (u >= _puff0 && u < _puff1) {
      final double k = (u - _puff0) / (_puff1 - _puff0);
      final double cx = _mouthCol + 4 + k * (_wPhys + 8);
      final double cy = _mouthRow - 3.0 * k; // drifts up a touch
      final double rx = 3.5 + 6.0 * math.sin(math.pi * math.min(1.0, k * 1.4));
      final double ry = 2.2 + 3.0 * k;
      final double density = 0.62;
      if (cx - rx < _wPhys) {
        final NpRandomState rn = NpRandomState(f);
        for (int r = 0; r < _h; r++) {
          for (int c = 0; c < _wPhys; c++) {
            final double dx = (c - cx) / rx;
            final double dyv = (r - cy) / ry;
            if (dx * dx + dyv * dyv <= 1.0 && rn.randomSample() < density) {
              grid[r][c] = true;
            }
          }
        }
      }
    }

    frames.add(grid);
  }
  return frames;
}