/// Shared, effect-agnostic helpers for the Python `led_badge.py` ports in
/// this directory.
///
/// Everything here mirrors general Python semantics used by the reference
/// generators — no effect-specific logic lives here.
library;

/// Python's `%` on integers with a positive divisor: the result is always
/// in `[0, [mod])`, even when [a] is negative (Python uses Euclidean
/// modulo for `int`, Dart's `%` follows the sign of the dividend).
int fxMod(int a, int mod) => ((a % mod) + mod) % mod;

/// Python's built-in `round()` on a double: nearest integer, ties broken
/// toward even (`round(0.5) == 0`, `round(1.5) == 2`, `round(2.5) == 2`).
///
/// Dart's [double.round] rounds half away from zero instead, which would
/// diverge on exact `.x5` values, so the port re-implements Python's rule.
int fxRound(double v) {
  final int floor = v.floor();
  // For the magnitudes used by the generators this subtraction is exact;
  // `frac` is then compared against 0.5 to detect Python's ties-to-even.
  final double frac = v - floor;
  if (frac > 0.5) return floor + 1;
  if (frac < 0.5) return floor;
  return floor.isEven ? floor : floor + 1;
}