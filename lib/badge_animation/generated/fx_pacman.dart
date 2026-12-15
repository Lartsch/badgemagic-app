import 'dart:math' as math;

import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

const List<List<int>> _pacOpenR = <List<int>>[
  <int>[0, 1, 1, 1, 1, 0, 0],
  <int>[1, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 0, 0, 0],
  <int>[1, 1, 1, 0, 0, 0, 0],
  <int>[1, 1, 1, 1, 0, 0, 0],
  <int>[1, 1, 1, 1, 1, 1, 0],
  <int>[0, 1, 1, 1, 1, 0, 0],
];
const List<List<int>> _pacClosed = <List<int>>[
  <int>[0, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[0, 1, 1, 1, 1, 1, 0],
];
const List<List<int>> _ghost = <List<int>>[
  <int>[0, 1, 1, 1, 1, 1, 0],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 0, 1, 1, 0, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 1, 1, 1, 1, 1, 1],
  <int>[1, 0, 1, 0, 1, 0, 1],
];
const List<int> _pellets = <int>[5, 11, 17, 23, 29, 35, 41];

/// Paints a 7x7 sprite at (x0, y0), clipping to the panel. Cells are read
/// at column `6 - c` when [flipX] (mirrored), but the destination column is
/// always `x0 + c` — mirrors `blit()` in the Python generator.
void _blit(List<List<bool>> grid, List<List<int>> sprite, int x0, int y0,
    {required bool flipX}) {
  for (int r = 0; r < 7; r++) {
    for (int c = 0; c < 7; c++) {
      final int sc = flipX ? 6 - c : c;
      if (sprite[r][sc] == 1 &&
          0 <= y0 + r &&
          y0 + r < _h &&
          0 <= x0 + c &&
          x0 + c < _wPhys) {
        grid[y0 + r][x0 + c] = true;
      }
    }
  }
}

/// Port of `led_badge.py::fx_pacman` — arcade Pac-Man eating pellets,
/// grabbing a power pellet and chasing a ghost. Pure math/table driven
/// (deterministic ping-pong sweep), no RNG.
///
/// Reference: the full `fx_pacman` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPacman({required int nFrames, String? text}) {
  const int pacXStart = -6;
  const int pacXEnd = 55;
  final int span = pacXEnd - pacXStart;
  final int half = math.max(1, nFrames ~/ 2);

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    final bool mouthOpen = (f ~/ 3) % 2 == 0;
    final bool returning = f >= half;

    final double u;
    final int pacX;
    if (returning) {
      u = (f - half) / math.max(1, nFrames - half);
      pacX = fxRound(pacXEnd - u * span);
    } else {
      u = f / half;
      pacX = fxRound(pacXStart + u * span);
    }
    final int ghostX = pacX - 12;

    // A pellet is lit while Pac is more than its mouth-width away from it.
    for (final int px in _pellets) {
      if (px > pacX + 4) {
        if (px == 41) {
          if (f % 2 == 0) {
            for (int r = 4; r < 7; r++) {
              for (int c = 41; c < 43; c++) {
                grid[r][c] = true;
              }
            }
          }
        } else {
          grid[5][px] = true;
        }
      }
    }

    _blit(grid, mouthOpen ? _pacOpenR : _pacClosed, pacX, 2,
        flipX: returning);
    _blit(grid, _ghost, ghostX, 2, flipX: returning);

    frames.add(grid);
  }
  return frames;
}