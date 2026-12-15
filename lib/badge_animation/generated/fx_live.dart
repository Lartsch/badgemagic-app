import 'fx_support.dart';

// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// The four glyphs of the (hard-coded) "LIVE" banner, one byte per column
/// (bit 0 = top row) from `FONT_5X7` in `led_badge.py`. fx_live renders
/// this fixed string only, so the font table is ported down to exactly what
/// it needs (no emoji/shortcode table involved).
const Map<String, List<int>> _liveFont = <String, List<int>>{
  'L': <int>[0x7F, 0x40, 0x40, 0x40, 0x40],
  'I': <int>[0x00, 0x41, 0x7F, 0x41, 0x00],
  'V': <int>[0x1F, 0x20, 0x40, 0x20, 0x1F],
  'E': <int>[0x7F, 0x49, 0x49, 0x49, 0x41],
};

/// Port of `led_badge.py::render_pixel_text` for plain ASCII glyphs: 5x7
/// font with one blank separator column between glyphs (dropped after the
/// last one) -> (rows, cols) row-major bool bitmap, bit 0 = top row.
List<List<bool>> _renderLiveText(String text) {
  final List<List<int>> cols = <List<int>>[];
  for (final String ch in text.split('')) {
    final List<int> glyph = _liveFont[ch.toUpperCase()]!;
    for (final int byte in glyph) {
      cols.add(<int>[for (int bit = 0; bit < 7; bit++) (byte >> bit) & 1]);
    }
    cols.add(List<int>.filled(7, 0));
  }
  if (cols.isEmpty) {
    return List.generate(7, (_) => List<bool>.filled(1, false));
  }
  cols.removeLast(); // np.array(cols).T pop() drops trailing separator
  return List.generate(
      7, (int r) => List<bool>.generate(cols.length, (int c) => cols[c][r] == 1));
}

/// Port of `led_badge.py::fx_live` — the classic REC indicator: a filled
/// recording dot blinking on the left (75% on / 25% off, one beat per 15
/// frames, phase-searched so the seam never lands on an on/off flip) with
/// a static "LIVE" banner on the right. Pure math (deterministic), no RNG.
List<List<List<bool>>> fxLive({required int nFrames, String? text}) {
  final List<List<bool>> banner = _renderLiveText('LIVE');
  final int th = banner.length;
  final int tw = banner[0].length;
  final int total = 7 + 3 + tw; // 7px dot + 3px gap + text
  final int x0 = (_wPhys - total) ~/ 2;
  final int cx = x0 + 3;
  final int cy = _h ~/ 2; // dot centre
  final int tx = x0 + 10; // text starts after gap
  final int ty = (_h - th) ~/ 2;
  // ~7x7 filled disc: dx*dx + dy*dy <= 10
  final Set<(int, int)> dot = <(int, int)>{};
  for (int dy = -3; dy <= 3; dy++) {
    for (int dx = -3; dx <= 3; dx++) {
      if (dx * dx + dy * dy <= 10) {
        dot.add((cy + dy, cx + dx));
      }
    }
  }
  final int n = nFrames;
  // C = max(2, int(round(n_frames / 15.0))): one beat = 15 frames real-time.
  final int c =
      _max(2, fxRound(n / 15.0)); // fxRound == Python's round() here

  bool recOn(double u, double ph) =>
      (u * c + ph) % 1.0 < 0.75; // 75% on, 25% off = 1Hz REC

  final double uEnd = 1.0 - 1.0 / _max(2, n); // max(2, n_frames)
  double ph = 0.0;
  for (int i = 0; i < 100; i++) {
    final double cand = i / 100.0;
    if (recOn(0.0, cand) == recOn(uEnd, cand)) {
      ph = cand;
      break;
    }
  }

  final List<List<List<bool>>> frames = <List<List<bool>>>[];
  for (int f = 0; f < n; f++) {
    final List<List<bool>> g =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int r = 0; r < th; r++) {
      for (int col = 0; col < tw; col++) {
        if (banner[r][col]) {
          g[ty + r][tx + col] = true;
        }
      }
    }
    if (recOn(f / _max(1, n), ph)) {
      for (final (int r, int cCol) in dot) {
        if (r >= 0 && r < _h && cCol >= 0 && cCol < _wPhys) {
          g[r][cCol] = true;
        }
      }
    }
    frames.add(g);
  }
  return frames;
}

/// Python's built-in `max()` for ints (kept top-level so this file does not
/// touch shared helpers).
int _max(int a, int b) => a > b ? a : b;