import 'dart:math' as math;

import 'fx_support.dart';
import 'py_random.dart';

// Physical grid, module constants defined here
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Profile curve used while building the per-beat target arrays. May consume
/// the shared RNG (mode 5 draws 1–2 values), so call order matters — the port
/// preserves Python's order: jitter first, then `prof` per band.
double _prof(int mode, double x, PyRandom rng) {
  if (mode == 0) {
    return 1.5 + 9.5 * x;
  }
  if (mode == 1) {
    return 11.0 - 9.5 * x;
  }
  if (mode == 2) {
    return 1.5 + 9.5 * math.sin(math.pi * x);
  }
  if (mode == 3) {
    return 2.0 +
        8.5 *
            math.max(
                math.exp(-math.pow((x - 0.28) / 0.13, 2).toDouble()),
                math.exp(-math.pow((x - 0.72) / 0.13, 2).toDouble()));
  }
  if (mode == 4) {
    return 1.5 + 9.0 * math.exp(-math.pow(x / 0.20, 2).toDouble());
  }
  // (4.0 + 6.0 * rng.random()) if rng.random() < 0.35 else (2.0 + 2.0 * x)
  // — the condition draw happens first, the body draw only when taken.
  return (rng.random() < 0.35) ? 4.0 + 6.0 * rng.random() : 2.0 + 2.0 * x;
}

/// Effect helper `fx_equalizer` — 22-band spectrum with meter
/// ballistics. The Python loop runs `n_frames * 2` iterations and keeps only
/// the second half (the `history` list), exactly like `fx_cylon`.
///
List<List<List<bool>>> fxEqualizer({required int nFrames, String? text}) {
  final PyRandom rng = PyRandom(38);
  const int bands = 22;
  final int nBeats = math.max(2, fxRound(nFrames / 15)); // round(n_frames / 15)
  final int bp = math.max(4, nFrames ~/ nBeats); // n_frames // n_beats

  // targets[], built in Python RNG order: jitter uniform, then prof per band.
  final List<List<double>> targets = <List<double>>[];
  for (int j = 0; j < nBeats + 2; j++) {
    final int mode = (j * 5 + (j ~/ 6)) % 6;
    final double jitter = rng.uniform(0.86, 1.05);
    targets.add(List<double>.generate(
      bands,
      (int b) => math.max(
        1.0,
        math.min(11.0, jitter * _prof(mode, b / (bands - 1), rng)),
      ),
    ));
  }

  final List<double> xb =
      List<double>.generate(bands, (int b) => b / (bands - 1));
  final List<double> fall =
      List<double>.generate(bands, (int i) => 0.45 + 0.75 * xb[i] * xb[i]);
  // Meter attack: one attack frame per beat must out-climb the free-fall
  // (~2.75 frames of `fall[b]` between attacks). The profile kick
  // (3.5 - 1.5x) does that on the left (net = 3.5 - 2.75*0.45 = 2.2625/beat
  // for b=0) but nets ZERO-to-negative from b=16 rightwards (b=21: 2.0 -
  // 2.75*1.2 = -1.3/beat), so that quarter of the meter could never rise at
  // 4x no matter how high the target went - it sat pinned at ~1-2px while
  // the left climbed to ~6. Fix: bands 16..21 get their decay compensated
  // exactly, so their net equals b0's net - they climb at precisely the
  // same per-beat rate as the left side (in tune with it), as a block of
  // six rather than a lone column. Everything left of column 32 keeps the
  // original kick byte-for-byte (verified: zero height delta on b=0..15);
  // `min(t, ...)` still caps low-target beats as before.
  final List<double> kickRate = List<double>.generate(
      bands,
      (int i) =>
          i >= 16 ? 2.2625 + 2.75 * fall[i] : 3.5 - 1.5 * xb[i]);
  final int mid = bp ~/ 2;

  final List<double> heights = List<double>.filled(bands, 2.0);
  final List<double> peaks = List<double>.filled(bands, 2.0);
  final List<List<List<bool>>> history = <List<List<bool>>>[];

  for (int f = 0; f < nFrames * 2; f++) {
    final List<List<bool>> grid =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    const int speedMult = 4;
    // narrative-time = f*k; bp*nBeats == nFrames so the loop still closes
    // on a whole beat, and attack/hat keep their duty fraction.
    final int bf = f * speedMult;
    final int beatIdx = (bf ~/ bp) % nBeats;
    final int phase = bf % bp;
    final double gain = 0.55 +
        0.45 * (0.5 + 0.5 * math.sin(2 * math.pi * 2 * bf / nFrames));
    final List<double> tgt = targets[beatIdx];
    for (int b = 0; b < bands; b++) {
      double h = heights[b];
      final double t = math.max(1.0, gain * tgt[b]);
      if (phase < 4) {
        if (h < t) {
          h = math.min(t, h + kickRate[b]); // 4-frame attack then free-fall
        }
      } else if (phase == mid && xb[b] >= 0.5) {
        if (h < t * 0.6) {
          h = math.min(t * 0.6, h + 1.2); // offbeat hat
        }
      }
      if (h > 1.0) {
        h = math.max(1.0, h - fall[b]); // always falling
      }
      heights[b] = h;
      peaks[b] = math.max(h, peaks[b] - 0.22);

      final int barH = fxRound(h); // int(round(h))
      final int peakR =
          _h - 1 - math.min(_h - 1, fxRound(peaks[b]));
      final int c0 = b * 2;
      for (int k = 0; k < barH; k++) {
        final bool on = (k % 3 != 2) || (k >= barH - 2);
        if (on) {
          grid[_h - 1 - k][c0] = true;
        }
      }
      grid[peakR][c0] = true;
    }
    if (f >= nFrames) {
      history.add(grid);
    }
  }
  return history;
}