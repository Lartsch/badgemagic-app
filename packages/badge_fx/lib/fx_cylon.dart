import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_cylon` — Battlestar Galactica / K.I.T.T.
/// sweeping scanner eye (seamless). Pure math, no RNG.
///
/// Reference: the full `fx_cylon` body in `custom-animations/led_badge.py`.
/// The Python loop runs `n_frames * 2` iterations and renders only the
/// second half, using the accumulated 10-entry `history` trail.
List<List<List<bool>>> fxCylon({required int nFrames, String? text}) {
  final List<double> history = <double>[];
  final List<List<List<bool>>> frames = <List<List<bool>>>[];

  for (int f = 0; f < nFrames * 2; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final double cx = 21.5 + 20.0 * math.sin(t);
    history.add(cx);
    if (history.length > 10) {
      history.removeAt(0); // history.pop(0)
    }

    if (f >= nFrames) {
      final List<List<bool>> grid =
          List.generate(_h, (_) => List<bool>.filled(_wPhys, false));

      // Trail: all history entries except the newest (history[:-1]).
      final int trailLen = history.length - 1;
      for (int age = 0; age < trailLen; age++) {
        final int col = fxRound(history[age]); // int(round(hx))
        final int halfH = math.max(1, (age + 1) ~/ 3); // (age + 1) // 3
        for (int r = 5 - halfH; r < 6 + halfH; r++) {
          if (r >= 0 &&
              r < _h &&
              col >= 0 &&
              col < _wPhys &&
              (r + col) % 2 == 0) {
            grid[r][col] = true;
          }
        }
      }

      // Head: newest entry lights a solid 3-column eye.
      final int cNow = fxRound(history[history.length - 1]);
      for (final int dc in const <int>[-1, 0, 1]) {
        final int col = cNow + dc;
        if (col >= 0 && col < _wPhys) {
          final int rSpan = dc == 0 ? 5 : 2;
          for (int r = math.max(0, 5 - rSpan); r < math.min(_h, 6 + rSpan); r++) {
            grid[r][col] = true;
          }
        }
      }

      frames.add(grid);
    }
  }
  return frames;
}