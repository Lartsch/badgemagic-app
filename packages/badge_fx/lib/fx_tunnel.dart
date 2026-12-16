import 'dart:math' as math;

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// Port of `led_badge.py::fx_tunnel` — seamless zooming & swaying XOR
/// demoscene wormhole. Pure math, no RNG.
///
/// Reference:
/// ```python
/// def fx_tunnel(n_frames, **_):
///     y, x = np.mgrid[0:H, 0:W_PHYS]
///     frames = []
///     for f in range(n_frames):
///         t = 2 * math.pi * f / n_frames
///         cx = 21.5 + 5.5 * math.sin(t)
///         cy = 5.0 + 1.5 * math.cos(t * 2)
///         dx = x - cx
///         dy = y - cy
///         dist = np.hypot(dx, dy)
///         angle = np.arctan2(dy, dx)
///         u = np.floor(9.0 / (dist + 1.5) + (f / n_frames) * 6.0).astype(int)
///         v = np.floor((angle / math.pi) * 4.0 + math.sin(t) * 1.5).astype(int)
///         frames.append(((u ^ v) & 1) == 1)
///     return frames
/// ```
List<List<List<bool>>> fxTunnel({required int nFrames, String? text}) {
  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    final double t = 2 * math.pi * f / nFrames;
    final double cx = 21.5 + 5.5 * math.sin(t);
    final double cy = 5.0 + 1.5 * math.cos(t * 2);
    final double zoomPhase = (f / nFrames) * 6.0;
    final double vShift = math.sin(t) * 1.5;
    frames.add(List<List<bool>>.generate(_h, (int y) {
      final double dy = y - cy;
      return List<bool>.generate(_wPhys, (int x) {
        final double dx = x - cx;
        // math.hypot(dx, dy) == sqrt(dx*dx + dy*dy) for these magnitudes.
        final double dist = math.sqrt(dx * dx + dy * dy);
        final int u = (9.0 / (dist + 1.5) + zoomPhase).floor();
        final double angle = math.atan2(dy, dx);
        final int v = ((angle / math.pi) * 4.0 + vShift).floor();
        // `(u ^ v) & 1` matches Python even for negative v: both use
        // two's-complement bit 0 semantics.
        return ((u ^ v) & 1) == 1;
      });
    }));
  }
  return frames;
}