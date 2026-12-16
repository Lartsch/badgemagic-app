import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python float `%` with a positive divisor: Euclidean result in [0, b).
double _modPos(double a, double b) {
  final double m = a % b;
  return m < 0 ? m + b : m;
}

/// The classic 2-stage pulse beat (SMALL/TINY), `_PULSE_STAGES` in Python.
const List<(double, String, int)> _pulseStages = <(double, String, int)>[
  (0.15, 'TINY', 2),
  (0.32, 'SMALL', 1),
  (0.48, 'TINY', 2),
  (0.65, 'SMALL', 1),
  (1.0, 'TINY', 2),
];

/// Port of `led_badge.py::_pulse_frames` with `fx_pulse`'s arguments —
/// small beating heart over a heart-shaped ripple distance field.
///
/// The sprite palette (BIG/SMALL/TINY) mirrors Python's `SPRITES` dict.
List<List<List<bool>>> _pulseFrames(
  int nFrames, {
  required int heartTop,
  required List<String> peak,
  required List<(double, String, int)> stages,
  required int rings,
  required double head,
}) {
  const int beats = 4; // heart pulses per loop
  const double period = 6.0; // ring spacing, in pixels of heart-distance
  final double advance = period * rings; // whole periods per loop
  const Map<String, List<String>> sprites = <String, List<String>>{
    'BIG': <String>[
      '.##...##.',
      '####.####',
      '#########',
      '.#######.',
      '..#####..',
      '...###...',
      '....#....',
    ],
    'SMALL': <String>[
      '.##.##.',
      '#######',
      '.#####.',
      '..###..',
      '...#...',
    ],
    'TINY': <String>['##.##', '#####', '.###.', '..#..'],
  };

  // Distance field: min over every lit cell of the seed silhouette.
  final List<int> seedY = <int>[];
  final List<int> seedX = <int>[];
  final int x0 = (_wPhys - peak[0].length) ~/ 2;
  for (int r = 0; r < peak.length; r++) {
    for (int c = 0; c < peak[r].length; c++) {
      if (peak[r][c] == '#') {
        seedY.add(heartTop + r);
        seedX.add(x0 + c);
      }
    }
  }
  final List<List<double>> dist = List.generate(
      _h, (_) => List<double>.filled(_wPhys, 1e9));
  for (int i = 0; i < seedY.length; i++) {
    final int sy = seedY[i];
    final int sx = seedX[i];
    for (int yy = 0; yy < _h; yy++) {
      for (int xx = 0; xx < _wPhys; xx++) {
        final double dx = (xx - sx).toDouble();
        final double dy = (yy - sy).toDouble();
        final double d = math.sqrt(dx * dx + dy * dy);
        if (d < dist[yy][xx]) {
          dist[yy][xx] = d;
        }
      }
    }
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double u = f / math.max(1, nFrames);
    // dist == 0 cells ARE the seed silhouette: rings are born just outside it.
    final List<List<bool>> grid = List.generate(
        _h,
        (int yy) => List<bool>.generate(
            _wPhys,
            (int xx) =>
                _modPos(dist[yy][xx] - u * advance, period) < head &&
                dist[yy][xx] > 0.0));

    // Beat: first stage whose bound the phase is under.
    final double phase = (u * beats) % 1.0;
    String key = stages.last.$2;
    int rowOff = stages.last.$3;
    for (final (double bound, String k, int off) in stages) {
      if (phase < bound) {
        key = k;
        rowOff = off;
        break;
      }
    }
    final List<String> sprite = sprites[key]!;
    final int top = heartTop + rowOff;
    final int sx0 = (_wPhys - sprite[0].length) ~/ 2;
    for (int r = 0; r < sprite.length; r++) {
      for (int c = 0; c < sprite[r].length; c++) {
        if (sprite[r][c] == '#') {
          grid[top + r][sx0 + c] = true;
        }
      }
    }
    frames.add(grid);
  }
  return frames;
}

/// Port of `led_badge.py::fx_pulse` — pulsating centered heart (rows 2..8)
/// sending heart-shaped ripples to all four panel edges. Pure math, no RNG.
///
/// Reference: `fx_pulse` / `_pulse_frames` in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxPulse({required int nFrames, String? text}) {
  return _pulseFrames(
    nFrames,
    heartTop: 2,
    peak: const <String>[
      '.##...##.',
      '#########',
      '#########',
      '.#######.',
      '..#####..',
      '...###...',
      '....#....',
    ],
    stages: _pulseStages,
    rings: 10,
    head: 1.5,
  );
}