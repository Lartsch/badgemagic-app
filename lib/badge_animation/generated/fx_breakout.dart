import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_breakout` — autonomous Atari Breakout with
/// destructible bricks and an AI paddle. Pure math, no RNG.
///
/// Reference: the full `fx_breakout` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxBreakout({required int nFrames, String? text}) {
  // bricks = np.ones((3, 11), dtype=bool)
  List<List<bool>> bricks = List.generate(
      3, (_) => List<bool>.filled(11, true));
  double bx = 22.0;
  double by = 8.0;
  double vx = 0.85;
  double vy = -0.75;
  double paddleX = 22.0;

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int frame = 0; frame < nFrames; frame++) {
    // if not bricks.any(): bricks = reset_bricks()
    bool anyBrick = false;
    for (final List<bool> row in bricks) {
      for (final bool b in row) {
        if (b) {
          anyBrick = true;
          break;
        }
      }
      if (anyBrick) break;
    }
    if (!anyBrick) {
      bricks = List.generate(3, (_) => List<bool>.filled(11, true));
    }

    bx += vx;
    by += vy;
    if (bx <= 0.0) {
      bx = 0.0;
      vx = vx.abs(); // vx, err: bx, vx = 0.0, abs(vx)
    } else if (bx >= _wPhys - 1) {
      bx = (_wPhys - 1).toDouble(); // float(W_PHYS - 1)
      vx = -vx.abs();
    }
    if (by <= 0.0) {
      by = 0.0;
      vy = vy.abs();
    }

    final int ir = fxRound(by); // int(round(by))
    final int ic = fxRound(bx); // int(round(bx))
    if (ir >= 0 && ir < 3) {
      final int bCol = ic ~/ 4; // b_col = ic // 4
      if (bCol >= 0 &&
          bCol < 11 &&
          ic % 4 < 3 &&
          bricks[ir][bCol]) {
        bricks[ir][bCol] = false;
        vy = -vy;
      }
    }

    // paddle_x += max(-1.2, min(1.2, bx - paddle_x))
    paddleX += _max(-1.2, _min(1.2, bx - paddleX));
    // paddle_x = max(2.0, min(W_PHYS - 3.0, paddle_x))
    paddleX = _max(2.0, _min(_wPhys - 3.0, paddleX));
    if (by >= _h - 2 && vy > 0) {
      if ((bx - paddleX).abs() <= 3.0) {
        by = (_h - 2).toDouble(); // float(H - 2)
        vy = -vy.abs();
        // vx = max(-1.25, min(1.25, vx + (bx - paddle_x) * 0.18))
        vx = _max(-1.25, _min(1.25, vx + (bx - paddleX) * 0.18));
      } else if (by >= _h - 1) {
        bx = paddleX;
        by = 8.0;
        vx = 0.8;
        vy = -0.75;
      }
    }

    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

    // Bricks: 3-wide cells on rows 0..2.
    for (int r = 0; r < 3; r++) {
      for (int c = 0; c < 11; c++) {
        if (bricks[r][c]) {
          for (int x = c * 4; x < c * 4 + 3; x++) {
            grid[r][x] = true;
          }
        }
      }
    }

    // Paddle on the bottom row.
    final int px0 = fxRound(paddleX) - 2; // int(round(paddle_x)) - 2
    final int paddleFrom = math.max(0, px0);
    final int paddleTo = math.min(_wPhys, px0 + 5);
    for (int x = paddleFrom; x < paddleTo; x++) {
      grid[_h - 1][x] = true;
    }

    // Ball pixel.
    final int ballRow = math.max(0, math.min(_h - 1, fxRound(by)));
    final int ballCol = math.max(0, math.min(_wPhys - 1, fxRound(bx)));
    grid[ballRow][ballCol] = true;

    frames.add(grid);
  }
  return frames;
}

// Python's built-in min/max, restricted to the two-argument float forms used
// by fxBreakout (kept private to this file).
double _min(double a, double b) => a < b ? a : b;
double _max(double a, double b) => a > b ? a : b;