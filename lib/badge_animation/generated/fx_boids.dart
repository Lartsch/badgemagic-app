import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Python `%` on a double with a positive divisor: a position just below 0
/// wraps up to just under the modulus instead of staying negative.
double _wrap(double v, num mod) => ((v % mod) + mod) % mod;

/// Euclidean norm — Python's `math.hypot(a, b)` for the magnitudes used here.
double _hypot(double a, double b) => math.sqrt(a * a + b * b);

/// Port of `led_badge.py::fx_boids` — flocking boids with per-bird
/// personalities, ping-pong looped (the first half integrates forward, the
/// second half replays the stored frames — seam = 0).
///
/// Reference: the full `fx_boids` body in `custom-animations/led_badge.py`.
List<List<List<bool>>> fxBoids({required int nFrames, String? text}) {
  final int n = nFrames < 1 ? 1 : nFrames;
  final PyRandom rng = PyRandom(99);
  const int nBoids = 11;

  final List<List<double>> pos = List<List<double>>.generate(
    nBoids,
    (_) => <double>[
      rng.uniform(0, _wPhys.toDouble()),
      rng.uniform(0, _h.toDouble()),
    ],
  );
  final List<List<double>> vel = List<List<double>>.generate(
    nBoids,
    (_) => <double>[rng.uniform(-0.9, 0.9), rng.uniform(-0.5, 0.5)],
  );
  final List<double> vmax =
      List<double>.generate(nBoids, (_) => rng.uniform(0.70, 1.00));
  final List<double> vmin =
      List<double>.generate(nBoids, (_) => rng.uniform(0.35, 0.50));
  final List<double> sepR =
      List<double>.generate(nBoids, (_) => rng.uniform(3.0, 4.6));
  final List<double> wAli =
      List<double>.generate(nBoids, (_) => rng.uniform(0.06, 0.15));
  final List<double> wCoh =
      List<double>.generate(nBoids, (_) => rng.uniform(0.015, 0.045));
  final List<double> turn =
      List<double>.generate(nBoids, (_) => rng.uniform(0.22, 0.40));
  final List<double> wAmp =
      List<double>.generate(nBoids, (_) => rng.uniform(0.05, 0.11));
  final List<int> wFrq =
      List<int>.generate(nBoids, (_) => rng.choice(const <int>[1, 2, 3]));
  final List<double> wPha =
      List<double>.generate(nBoids, (_) => rng.uniform(0.0, 2 * math.pi));

  // tail = previous frame's HEAD cell, in the same draw order.
  final List<(int, int)> prevCell = List<(int, int)>.generate(
    nBoids,
    (int i) => (
      fxRound(pos[i][0]) % _wPhys,
      fxRound(pos[i][1]) % _h,
    ),
  );

  final List<List<List<bool>>> traj = <List<List<bool>>>[];
  for (int f = 0; f < (n - 1) ~/ 2 + 1; f++) {
    final double u = f / (n < 1 ? 1 : n);
    final List<List<bool>> grid =
        List<List<bool>>.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int i = 0; i < nBoids; i++) {
      double sepX = 0, sepY = 0, aliX = 0, aliY = 0, cohX = 0, cohY = 0;
      int count = 0;
      for (int j = 0; j < nBoids; j++) {
        if (i == j) continue;
        final double dx =
            _wrap(pos[j][0] - pos[i][0] + _wPhys / 2, _wPhys) - _wPhys / 2;
        final double dy = _wrap(pos[j][1] - pos[i][1] + _h / 2, _h) - _h / 2;
        final double d = _hypot(dx, dy);
        if (d < 9.0) {
          aliX += vel[j][0];
          aliY += vel[j][1];
          cohX += dx;
          cohY += dy;
          count++;
          if (d > 0 && d < sepR[i]) {
            sepX -= dx / d;
            sepY -= dy / d;
          }
        }
      }
      double dvX = 0.0, dvY = 0.0;
      if (count != 0) {
        dvX = (aliX / count - vel[i][0]) * wAli[i] +
            (cohX / count) * wCoh[i] +
            sepX * 0.30;
        dvY = (aliY / count - vel[i][1]) * wAli[i] +
            (cohY / count) * wCoh[i] +
            sepY * 0.30;
      }
      // private wander: nobody's heading stays a straight line
      dvX += wAmp[i] * math.sin(2 * math.pi * wFrq[i] * u + wPha[i]);
      dvY += wAmp[i] *
          math.sin(2 * math.pi * wFrq[i] * u + wPha[i] * 1.7 + 1.1);
      final double dm = _hypot(dvX, dvY); // personal turn cap
      if (dm > turn[i]) {
        dvX = dvX * turn[i] / dm;
        dvY = dvY * turn[i] / dm;
      }
      vel[i][0] += dvX;
      vel[i][1] += dvY;
      final double speedRaw = _hypot(vel[i][0], vel[i][1]);
      final double speed = speedRaw == 0.0 ? 1.0 : speedRaw;
      if (speed > vmax[i]) {
        vel[i][0] = vel[i][0] / speed * vmax[i];
        vel[i][1] = vel[i][1] / speed * vmax[i];
      } else if (speed < vmin[i]) {
        vel[i][0] = vel[i][0] / speed * vmin[i];
        vel[i][1] = vel[i][1] / speed * vmin[i];
      }

      pos[i][0] = _wrap(pos[i][0] + vel[i][0], _wPhys);
      pos[i][1] = _wrap(pos[i][1] + vel[i][1], _h);

      // 2-CELL arrow: head + tail = THIS bird's previous head cell
      final int hx = fxRound(pos[i][0]) % _wPhys;
      final int hy = fxRound(pos[i][1]) % _h;
      grid[hy][hx] = true; // head
      final (int tx, int ty) = prevCell[i];
      prevCell[i] = (hx, hy);
      grid[ty][tx] = true; // wake = where it was
    }
    traj.add(grid);
  }

  // Ping-pong replay: frames[i] == frames[n-1-i], each a fresh copy.
  return List<List<List<bool>>>.generate(
    n,
    (int i) => traj[i <= n - 1 - i ? i : n - 1 - i]
        .map((List<bool> row) => List<bool>.from(row))
        .toList(),
  );
}