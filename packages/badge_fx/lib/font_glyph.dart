import 'dart:math' as math;

import 'package:glyph_path/glyph_path.dart';

/// Pure-Dart rasteriser for the app's selectable font faces (F4: CLI
/// parity - `--font <family>`).
///
/// The CLI downloads/caches its Google Fonts TTFs on demand (mirroring the
/// app's google_fonts runtime fetch - NOTHING is pre-shipped), but it has
/// no Skia/TextPainter. `glyph_path` parses the OpenType outlines and this
/// library scanline-fills them so `[T]` effects render in Roboto & friends
/// instead of falling back to our baked 5x7 table.
///
/// Pinned parity with the app pipeline (`Converters.renderSelectedFontGlyph`):
///
///  * canvas is [fontGlyphRows] tall and `ceil(advance)` wide - what the
///    app's single-char `TextPainter.layout()+width` yields;
///  * the alphabetic baseline lands on row `rows-1` - or `rows-2` for the
///    SAME `ypgqj` descender set the app special-cases: the app computes
///    `offset = baselineRow - computeDistanceToActualBaseline()` and then
///    paints, so the baseline distance CANCELS OUT - only the row
///    assignment matters, not the font's ascent value;
///  * supersampled coverage > 50% == ink (the app's `brightness < 128` on
///    Skia's antialiased raster is equivalent to coverage > 0.5);
///  * then the app's `_trimAndPadCharMatrix`: trim the empty edge columns,
///    append ONE spacer column (3-wide blank matrix when no ink at all).
///
/// Known divergence (shared with the app's own limitation surface): no
/// font FALLBACK chain - a rune the face itself lacks rasterises as
/// .notdef instead of Skia's system fallback. Irrelevant for emoji/clipart
/// (icons7x7 and the `<<id>>` registry always win first, exactly like the
/// app's resolver) and for the Latin charset of the shipped families.

/// Rows of the badge text cell (app: `rows: 11` in renderTextToMatrix).
const int fontGlyphRows = 11;

/// The app's descender special-case (`hasDescender` in Converters): those
/// glyphs get their baseline one row higher so the tail fits in 11 rows.
const String _descenderChars = 'ypgqj'; // ignore: avoid_char_literals

/// Supersampling grid per pixel edge. 6x6 tracks Skia's antialiased
/// coverage closely at these sizes while staying pure Dart and fast.
const int _supersample = 6;

/// Flat polyline of ONE contour in canvas coordinates (x right, y down,
/// baseline already folded in). Closed implicitly (last -> first).
typedef _Polyline = List<math.Point<double>>;

/// Rasterise [char] from [face] - the CLI twin of the app's
/// `Converters.renderSelectedFontGlyph(char)` (module docs pin the parity
/// rules). Returns the READY registry matrix (trimmed + trailing spacer
/// column), so callers drop it straight into the glyph map under the plain
/// char, exactly like the app's `_syncFontGlyphs` does.
List<List<bool>> rasterizeFontGlyph(
  Font face,
  String char, {
  required double fontSize,
  int rows = fontGlyphRows,
  double inkThreshold = 0.5,
}) =>
    _trimAndPad(rasterizeFontGlyphRaw(face, char,
        fontSize: fontSize,
        rows: rows,
        inkThreshold: inkThreshold));

/// Coordinate treatment BEFORE rasterising - the free variables of the
/// Skia-parity calibration sweep (test/zz_font_debug_test.dart).
/// Defaults are the winners of that sweep against the app's pipeline.
enum GlyphSnap { none, floor, round, hint, anchor }

/// The UNTRIMMED canvas raster (public for the parity harness): `rows` x
/// `ceil(advance)`, baseline on row `rows-1` (or `rows-2` for `ypgqj`).
List<List<bool>> rasterizeFontGlyphRaw(
  Font face,
  String char, {
  required double fontSize,
  int rows = fontGlyphRows,
  GlyphSnap snapX = GlyphSnap.none,
  GlyphSnap snapY = GlyphSnap.anchor,
  bool coverageAtLeast = false,
  int supersample = _supersample,
  double plateau = 0.4,
  double hintBeta = 0.30,
  double inkThreshold = 0.5,
}) {
  final bool hasDescender = _descenderChars.contains(char);
  return _rasterMatrix(
    face,
    char,
    fontSize: fontSize,
    rows: rows,
    baselineRow: (hasDescender ? rows - 2 : rows - 1).toDouble(),
    snapX: snapX,
    snapY: snapY,
    coverageAtLeast: coverageAtLeast,
    supersample: supersample,
    plateau: plateau,
    hintBeta: hintBeta,
    inkThreshold: inkThreshold,
  );
}

/// Raw canvas raster before trimming: `rows` x `ceil(advance)` (min 1).
List<List<bool>> _rasterMatrix(
  Font face,
  String char, {
  required double fontSize,
  required int rows,
  required double baselineRow,
  required GlyphSnap snapX,
  required GlyphSnap snapY,
  required bool coverageAtLeast,
  required int supersample,
  required double plateau,
  required double hintBeta,
  required double inkThreshold,
}) {
  final TextMeasurement measure = face.measureText(char, fontSize: fontSize);
  final int cols = measure.width.ceil().clamp(1, 16);

  final List<_Polyline> outlines = char.isEmpty
      ? const <_Polyline>[]
      : _flatten(
          face.generateGlyphPaths(char, fontSize: fontSize),
          baselineRow,
          snapX,
          snapY,
          plateau,
          hintBeta,
        );

  // Supersample each pixel: cov/S^2 > 0.5 == ink (app: brightness < 128).
  final int s = supersample;
  final double total = (s * s).toDouble();
  return List<List<bool>>.generate(rows, (int r) {
    return List<bool>.generate(cols, (int c) {
      int hits = 0;
      for (int sy = 0; sy < s; sy++) {
        // Contours are already canvas-space (y down, baseline folded in),
        // so the sample row is the literal canvas y.
        final double py = r + (sy + 0.5) / s;
        for (int sx = 0; sx < s; sx++) {
          final double px = c + (sx + 0.5) / s;
          if (_inside(outlines, px, py)) hits++;
        }
      }
      final double cov = hits / total;
      return coverageAtLeast
          ? cov >= inkThreshold
          : cov > inkThreshold;
    });
  });
}

/// Flatten Move/Line/Quad/Cubic contours into polylines (de Casteljau
/// subdivision), converting font-space (y up) to canvas-space (y down)
/// around the baseline row. One [Contour] = one closed subpath (the
/// package emits exactly one MoveTo + one ClosePath each).
///
/// Snap handling lives in _pt/_anchorY - see GlyphSnap docs there: the
/// calibrated model is "keep everything subpixel except flat/extremal
/// y-edges, which get the FreeType light-hint grid fit round(y - 0.30)
List<_Polyline> _flatten(TextPathResult path, double baselineRow,
    GlyphSnap snapX, GlyphSnap snapY, double plateau, double hintBeta) {
  final List<_Polyline> out = <_Polyline>[];
  for (final GlyphPathResult glyph in path.glyphs) {
    for (final Contour contour in glyph.contours) {
      final _Polyline pts = <math.Point<double>>[];
      math.Point<double>? cursor;
      for (final PathCommand cmd in contour.commands) {
        switch (cmd) {
          case MoveTo(:final x, :final y):
            cursor = _pt(x, baselineRow - y, snapX, snapY);
            pts.add(cursor);
          case LineTo(:final x, :final y):
            cursor = _pt(x, baselineRow - y, snapX, snapY);
            pts.add(cursor);
          case QuadTo(:final controlX, :final controlY, :final x, :final y):
            final math.Point<double> from = cursor!;
            final math.Point<double> to =
                _pt(x, baselineRow - y, snapX, snapY);
            final math.Point<double> ctrl = _pt(
                controlX, baselineRow - controlY, snapX, snapY);
            _pushQuad(pts, from, ctrl, to, snapX, snapY);
            cursor = to;
          case CubicTo(
                :final control1X,
                :final control1Y,
                :final control2X,
                :final control2Y,
                :final x,
                :final y
              ):
            final math.Point<double> from = cursor!;
            final math.Point<double> to =
                _pt(x, baselineRow - y, snapX, snapY);
            final math.Point<double> c1 = _pt(
                control1X, baselineRow - control1Y, snapX, snapY);
            final math.Point<double> c2 = _pt(
                control2X, baselineRow - control2Y, snapX, snapY);
            _pushCubic(pts, from, c1, c2, to, snapX, snapY);
            cursor = to;
          case ClosePath():
            cursor = null; // subpath closes implicitly in _inside()
        }
      }
      if (pts.length >= 3) {
        if (snapY == GlyphSnap.anchor) {
          _anchorY(pts, plateau, hintBeta);
        }
        out.add(pts);
      }
    }
  }
  return out;
}

double _apply(double v, GlyphSnap snap) {
  switch (snap) {
    case GlyphSnap.none:
      return v;
    case GlyphSnap.floor:
      return v.floorToDouble();
    case GlyphSnap.round:
      return v.roundToDouble();
    case GlyphSnap.hint:
      // FreeType light-hinting emulation (grid fit of text glyphs):
      // round(v - beta) with the CALIBRATED beta of 0.30 - chosen by an
      // exhaustive sweep against the app's Skia pipeline (this file's
      // parity test): endpoint bands solve to beta in [0.25, 0.5] from
      // hard features (T bar top -> row 1, stem foot -> row 10, i
      // x-height -> row 3, O/a round extrema) and the empirical cell
      // minimum sits at 0.30 (201/4884 diff cells on the harness).
      return (v - 0.5).roundToDouble();
    case GlyphSnap.anchor:
      // Pass-through: construction keeps every point subpixel; only the
      // _anchorY post-pass (flat runs & extrema) applies the grid fit.
      // Snapping here too would snap EVERYTHING and then rounds twice.
      return v;
  }
}

math.Point<double> _pt(double x, double y, GlyphSnap sx, GlyphSnap sy) =>
    math.Point<double>(_apply(x, sx), _apply(y, sy));

const int _quadSteps = 12;
const int _cubicSteps = 16;

void _pushQuad(_Polyline pts, math.Point<double> p0,
    math.Point<double> cp, math.Point<double> p1, GlyphSnap sx, GlyphSnap sy) {
  for (int i = 1; i <= _quadSteps; i++) {
    final double t = i / _quadSteps;
    final double u = 1 - t;
    pts.add(_pt(
      u * u * p0.x + 2 * u * t * cp.x + t * t * p1.x,
      u * u * p0.y + 2 * u * t * cp.y + t * t * p1.y,
      sx,
      sy,
    ));
  }
}

void _pushCubic(_Polyline pts, math.Point<double> p0, math.Point<double> c1,
    math.Point<double> c2, math.Point<double> p1, GlyphSnap sx,
    GlyphSnap sy) {
  for (int i = 1; i <= _cubicSteps; i++) {
    final double t = i / _cubicSteps;
    final double u = 1 - t;
    pts.add(_pt(
      u * u * u * p0.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x +
          t * t * t * p1.x,
      u * u * u * p0.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y +
          t * t * t * p1.y,
      sx,
      sy,
    ));
  }
}

/// TrueType-style grid fit at the level it actually operates: snap the y
/// of FLAT horizontal runs and local vertical extremas (stem tops/bottoms,
/// arc apexes) onto round(v - 0.5); every other point keeps its subpixel
/// position so diagonals/curves stay antialiased exactly like Skia's.
/// `eps` keeps collinear test for runs; extremas must not be steep.
void _anchorY(_Polyline pts, double plateau, double hintBeta) {
  if (pts.length < 3) return;
  final int n = pts.length;
  // Snapshot originals (a snapped point may serve as both center and
  // neighbor in the loop - compute from the ORIGINAL y values).
  final List<double> origY = pts.map((math.Point<double> p) => p.y).toList();
  for (int i = 0; i < n; i++) {
    final int ip = (i - 1 + n) % n;
    final int inx = (i + 1) % n;
    final double dy1 = origY[i] - origY[ip];
    final double dy2 = origY[inx] - origY[i];
    // Either neighbor runs horizontally (corner of a flat crossbar /
    // stem foot: only ONE adjacent segment is flat there), or BOTH
    // neighbors are shallow - the Shallow-plateau/C-apex case: FreeType
    // light-hinting flattens the whole low-gradient span of an arc top,
    // not just its single turning point (truth's C carries a 3px plateau
    // at r1 where a one-point snap leaves a 1px spike).
    final bool flat = dy1.abs() < 0.01 || dy2.abs() < 0.01;
    final bool extremum =
        dy1.abs() < plateau && dy2.abs() < plateau;
    if (flat || extremum) {
      pts[i] = math.Point<double>(
          pts[i].x, (origY[i] - hintBeta).roundToDouble());
    }
  }
}

/// Non-zero winding point-in-path test over the flattened contours.
bool _inside(List<_Polyline> contours, double x, double y) {
  int w = 0;
  for (final _Polyline c in contours) {
    for (int i = 0; i < c.length; i++) {
      final math.Point<double> a = c[i];
      final math.Point<double> b = c[(i + 1) % c.length];
      if (a.y <= y && b.y > y) {
        if (_cross(a, b, x, y) > 0) w++;
      } else if (b.y <= y && a.y > y) {
        if (_cross(a, b, x, y) < 0) w--;
      }
    }
  }
  return w != 0;
}

double _cross(
    math.Point<double> a, math.Point<double> b, double x, double y) {
  return (b.x - a.x) * (y - a.y) - (x - a.x) * (b.y - a.y);
}

/// Converters._trimAndPadCharMatrix, ported verbatim: crop the empty edge
/// columns, append ONE trailing spacer column (3-wide all-false matrix
/// when the glyph has no ink at all - space etc.).
List<List<bool>> _trimAndPad(List<List<bool>> matrix) {
  if (matrix.isEmpty || matrix[0].isEmpty) return matrix;
  final int height = matrix.length;
  final int width = matrix[0].length;
  int left = 0;
  while (left < width) {
    bool inked = false;
    for (int r = 0; r < height; r++) {
      if (matrix[r][left]) {
        inked = true;
        break;
      }
    }
    if (inked) break;
    left++;
  }
  if (left == width) {
    return List.generate(height, (_) => List.filled(3, false));
  }
  int right = width - 1;
  while (right > left) {
    bool inked = false;
    for (int r = 0; r < height; r++) {
      if (matrix[r][right]) {
        inked = true;
        break;
      }
    }
    if (inked) break;
    right--;
  }
  return List.generate(
      height, (r) => [...matrix[r].sublist(left, right + 1), false]);
}