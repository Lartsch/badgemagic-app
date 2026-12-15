import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_pong` — autonomous retro Pong rally with
/// predictive AI paddles. Deterministic float state machine, no RNG.
///
/// Reference: the full `fx_pong` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPong({required int nFrames, String? text}) {
  double bx = 22.0;
  double by = 5.0;
  double vx = 1.15;
  double vy = 0.55;
  double pLeft = 5.0;
  double pRight = 5.0;
  int flash = 0;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int r = 0; r < _h; r += 2) {
      grid[r][_wPhys ~/ 2] = true;
    }

    final double targetL =
        vx < 0 ? by : 5.0 + 2.0 * math.sin(f * 0.15);
    final double targetR =
        vx > 0 ? by : 5.0 + 2.0 * math.cos(f * 0.15);
    pLeft += math.max(-0.75, math.min(0.75, targetL - pLeft));
    pRight += math.max(-0.75, math.min(0.75, targetR - pRight));

    bx += vx;
    by += vy;
    if (by <= 0.0) {
      by = 0.0;
      vy = vy.abs();
    } else if (by >= _h - 1) {
      by = (_h - 1).toDouble();
      vy = -vy.abs();
    }

    if (bx <= 2.0 && vx < 0) {
      if ((by - pLeft).abs() <= 2.1) {
        bx = 2.0;
        vx = math.min(1.65, vx.abs() * 1.04);
        vy += (by - pLeft) * 0.22;
      } else if (bx < 0) {
        bx = 22.0;
        by = 5.0;
        vx = 1.1;
        vy = 0.5;
        flash = 3;
      }
    }

    if (bx >= _wPhys - 3.0 && vx > 0) {
      if ((by - pRight).abs() <= 2.1) {
        bx = (_wPhys - 3).toDouble();
        vx = -math.min(1.65, vx.abs() * 1.04);
        vy += (by - pRight) * 0.22;
      } else if (bx >= _wPhys) {
        bx = 22.0;
        by = 5.0;
        vx = -1.1;
        vy = -0.5;
        flash = 3;
      }
    }

    for (final int dr in const <int>[-1, 0, 1]) {
      final int rl =
          math.max(0, math.min(_h - 1, fxRound(pLeft) + dr));
      final int rr =
          math.max(0, math.min(_h - 1, fxRound(pRight) + dr));
      grid[rl][1] = true;
      grid[rr][_wPhys - 2] = true;
    }

    final int ix = math.max(0, math.min(_wPhys - 1, fxRound(bx)));
    final int iy = math.max(0, math.min(_h - 1, fxRound(by)));
    grid[iy][ix] = true;

    if (flash > 0) {
      for (int c = 0; c < _wPhys; c++) {
        grid[0][c] = true;
        grid[_h - 1][c] = true;
      }
      flash -= 1;
    }
    frames.add(grid);
  }
  return frames;
}