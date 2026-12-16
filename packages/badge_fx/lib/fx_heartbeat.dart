import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Effect helper `fx_heartbeat` — hospital ICU ECG cardiac monitor
/// with a sweeping erase gap and a pulsing heart. Pure math (deterministic
/// index arithmetic), no RNG.
///
const List<int> _ecgCycle = <int>[
  0, 0, -1, -1, 0, 1, -6, 4, -1, 0, 0, -1, -2, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
];
const List<List<int>> _heartBig = <List<int>>[
  <int>[0, 1, 0, 1, 0],
  <int>[1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1],
  <int>[0, 1, 1, 1, 0],
  <int>[0, 0, 1, 0, 0],
];
const List<List<int>> _heartSmall = <List<int>>[
  <int>[0, 0, 0, 0, 0],
  <int>[0, 1, 0, 1, 0],
  <int>[0, 1, 1, 1, 0],
  <int>[0, 0, 1, 0, 0],
  <int>[0, 0, 0, 0, 0],
];

List<List<List<bool>>> fxHeartbeat({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid = List.generate(
        _h, (_) => List<bool>.filled(_wPhys, false));
    // int((f / n_frames) * W_PHYS * 2) % W_PHYS
    // speed: t = f*k; (W*2)*k is an integer -> sweepX still lands on 0 at f=n.
    // 1x -> 4x, user picked the midpoint: 2.5. Seam holds: 88*k must be a
    // multiple of 44 -> 2k integer -> k multiple of 0.5 (2.5 ok, 4 ok).
    const double speedMult = 2.5;
    final int sweepX =
        ((f * speedMult / nFrames) * _wPhys * 2).toInt() % _wPhys;

    int? prevY;
    for (int x = 0; x < _wPhys; x++) {
      final int distAhead = fxMod(x - sweepX, _wPhys);
      if (1 <= distAhead && distAhead <= 4) {
        prevY = null;
        continue;
      }
      final int py =
          math.max(0, math.min(_h - 1, 6 + _ecgCycle[x % _ecgCycle.length]));
      grid[py][x] = true;
      if (prevY != null && (py - prevY).abs() > 1) {
        final int step = py > prevY ? 1 : -1;
        for (int midY = prevY + step; midY != py; midY += step) {
          grid[midY][x] = true;
        }
      }
      prevY = py;
    }

    final int curY = math.max(
        0, math.min(_h - 1, 6 + _ecgCycle[sweepX % _ecgCycle.length]));
    if (curY > 0) {
      grid[curY - 1][sweepX] = true;
    }

    final int beatPhase = sweepX % _ecgCycle.length;
    final List<List<int>> sprite =
        // Sprite-dwell floor: the 5..9 window held only 3 frames at 2.5x
        // (sweepX steps 1-2px/f) while the 1x baseline was 7. Widening to
        // 3..11 measures 5 contiguous frames per puff - floor cleared
        // without a cross-frame latch. Only selects which sprite draws;
        // the ECG trace itself is unaffected.
        (3 <= beatPhase && beatPhase <= 11) ? _heartBig : _heartSmall;
    for (int r = 0; r < 5; r++) {
      for (int c = 0; c < 5; c++) {
        if (sprite[r][c] == 1) {
          grid[r][_wPhys - 6 + c] = true;
        }
      }
    }

    frames.add(grid);
  }
  return frames;
}