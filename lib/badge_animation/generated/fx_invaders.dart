// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

const List<List<int>> _alienA = <List<int>>[
  <int>[0, 1, 0, 1, 0],
  <int>[1, 1, 1, 1, 1],
  <int>[1, 0, 1, 0, 1],
  <int>[0, 1, 0, 1, 0],
];
const List<List<int>> _alienB = <List<int>>[
  <int>[0, 1, 0, 1, 0],
  <int>[1, 1, 1, 1, 1],
  <int>[0, 1, 1, 1, 0],
  <int>[1, 0, 0, 0, 1],
];

/// Port of `led_badge.py::fx_invaders` — Space Invaders marching formation
/// & bottom laser defense. Pure math (deterministic index arithmetic), no RNG.
///
/// Reference: the `fx_invaders` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxInvaders({required int nFrames, String? text}) {
  final List<int> aliens = <int>[for (int i = 0; i < 5; i++) 7 * i];
  final List<bool> alive = List<bool>.filled(5, true);
  int shiftX = 1;
  int direction = 1;
  int shipX = 22;
  final List<List<int>> bolts = <List<int>>[];

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    if (!alive.any((bool e) => e)) {
      for (int i = 0; i < 5; i++) {
        alive[i] = true;
      }
    }

    if (f % 4 == 0) {
      shiftX += direction;
      if (shiftX >= 10 || shiftX <= 0) {
        direction = -direction;
      }
    }

    final List<List<int>> sprite = (f ~/ 4) % 2 == 0 ? _alienA : _alienB;
    int? targetX;
    for (int idx = 0; idx < 5; idx++) {
      if (!alive[idx]) {
        continue;
      }
      final int ax = aliens[idx] + shiftX;
      targetX ??= ax + 2;
      for (int r = 0; r < 4; r++) {
        for (int c = 0; c < 5; c++) {
          if (sprite[r][c] == 1 && ax + c >= 0 && ax + c < _wPhys) {
            grid[r][ax + c] = true;
          }
        }
      }
    }

    if (targetX != null) {
      if (shipX < targetX) {
        shipX += 1;
      } else if (shipX > targetX) {
        shipX -= 1;
      }
      if (f % 7 == 0) {
        bolts.add(<int>[shipX, _h - 3]);
      }
    }

    for (final int dc in <int>[-1, 0, 1]) {
      if (shipX + dc >= 0 && shipX + dc < _wPhys) {
        grid[_h - 1][shipX + dc] = true;
      }
    }
    grid[_h - 2][shipX] = true;

    final List<List<int>> nextBolts = <List<int>>[];
    for (final List<int> bolt in bolts) {
      final int bx = bolt[0];
      int by = bolt[1] - 1;
      bool hit = false;
      if (by >= 0 && by <= 3) {
        for (int idx = 0; idx < 5; idx++) {
          if (alive[idx] &&
              (aliens[idx] + shiftX) <= bx &&
              bx <= (aliens[idx] + shiftX + 4)) {
            alive[idx] = false;
            hit = true;
            for (final (er, ec) in <(int, int)>[
              (by, bx),
              (by - 1, bx - 1),
              (by - 1, bx + 1),
              (by + 1, bx - 1),
              (by + 1, bx + 1),
            ]) {
              if (er >= 0 && er < _h && ec >= 0 && ec < _wPhys) {
                grid[er][ec] = true;
              }
            }
            break;
          }
        }
      }
      if (!hit && by >= 0) {
        grid[by][bx] = true;
        nextBolts.add(<int>[bx, by]);
      }
    }
    bolts
      ..clear()
      ..addAll(nextBolts);
    frames.add(grid);
  }
  return frames;
}