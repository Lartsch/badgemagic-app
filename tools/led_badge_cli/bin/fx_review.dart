/// fx_review — render badge animations as GIFs for HUMAN review, plus
/// numeric before/after deltas as a sanity check.
///
/// YOU are the reviewer; this tool is the transport. Typical loop:
///
///   # 1. snapshot the CURRENT (baseline) frames for an effect
///   dart run led_badge_cli:fx_review.dart snap fire
///   #    -> out_review/fire.base.gif   (the "before" you'll be shown)
///
///   # 2. edit the generator (speed it up), then compare:
///   dart run led_badge_cli:fx_review.dart diff fire
///   #    -> out_review/fire.ab.gif     (top = before, bottom = after)
///   #    -> prints lit/motion/jerk/dupes/seam deltas
///
///   # render many at once for a review sweep:
///   dart run led_badge_cli:fx_review.dart sweep
///
/// GIFs are the primary artifact (visual truth); the numbers only flag
/// regressions you might not see at a glance (stutter, broken loop, dimming).
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:badge_fx/custom_fx.dart';
import 'package:badge_fx/custom_fx_catalog.dart';
import 'package:image/image.dart' as img;

/// Effects under active speed work — the review sweep renders these by default.
const List<String> reviewTargets = <String>[
  'matrix',
  'fire',
  'heartbeat',
  'equalizer',
  'raindrops',
  'fireworks',
  'wavecurl',
  'rocket',
  'fishing',
];

const String outDir = 'out_review';
const int _stride = 48; // 44 visible + 4 pad (mirrors the golden format)

void main(List<String> argv) {
  if (argv.isEmpty || argv.first == '--help' || argv.first == '-h') {
    _usage();
    return;
  }
  final String cmd = argv.first;
  final List<String> rest = argv.sublist(1);
  switch (cmd) {
    case 'snap':
      return _snap(_id(rest));
    case 'diff':
      return _diff(_id(rest), _flag(rest, '--against'));
    case 'render':
      return _render(_id(rest), fps: _intFlag(rest, '--fps'));
    case 'sweep':
      return _sweep();
    case 'bless':
      return _bless(_id(rest));
    default:
      stderr.writeln('unknown command: $cmd');
      _usage();
      exitCode = 64;
  }
}

void _usage() {
  stdout.writeln('''
fx_review — animation review (GIF first, numbers second)

  snap  <effect>                  baseline GIF + lossless frame snapshot
  diff  <effect> [--against PNG]  side-by-side before/after GIF + deltas
  render <effect> [--fps N]       single effect GIF at its effective speed
  sweep                           GIFs for all review-target effects
  bless <effect>                  pin test/fixtures/sprites/<id>.png from
                                  CURRENT app code (golden = our own output)

Outputs land in $outDir/.''');
}

String _id(List<String> rest) {
  final String? id = rest.where((a) => !a.startsWith('-')).firstOrNull;
  if (id == null) {
    stderr.writeln('missing <effect-id>');
    exit(64);
  }
  return id;
}

String? _flag(List<String> rest, String name) {
  final int i = rest.indexOf(name);
  return i >= 0 && i + 1 < rest.length ? rest[i + 1] : null;
}

int? _intFlag(List<String> rest, String name) =>
    int.tryParse(_flag(rest, name) ?? '');

// --------------------------------------------------------------------------
// generation + timing
// --------------------------------------------------------------------------

List<List<List<bool>>> _gen(String id, {int frames = 120}) {
  try {
    // Python's exact dispatch call site: fn(n_frames, text=clamp(...)).
    final List<List<List<bool>>> f =
        generateFxFrames((id, null, frames, <String, List<List<bool>>>{}));
    if (f.isNotEmpty) return f;
  } catch (e) {
    stderr.writeln('cannot generate "$id": $e');
    exit(64);
  }
  stderr.writeln('unknown effect: $id (try `list`)');
  exit(64);
}

/// Playback fps for an effect = its catalog speed level -> hardware rate
/// (instructions.txt: 8->15, 7->7.5, 6->4.5 ... 1->1.2 fps).
const List<double> _levelFps = <double>[1.2, 1.3, 2.0, 2.4, 2.8, 4.5, 7.5, 15];

double _fpsOf(String id) {
  final int? level =
      customFxList.where((f) => f.id == id).firstOrNull?.defaultSpeed;
  if (level == null) return 8;
  return _levelFps[(level.clamp(1, 8) - 1)];
}

// --------------------------------------------------------------------------
// metrics — only the deltas a viewer could miss
// ---------------------------------------------------------------------------

class M {
  double lit = 0, motion = 0, jerk = 0, seam = 0;
  int dupes = 0, frames = 0, cells = 0, maxStep = 0;
}

/// Dimensionless quality report. `seam`/`jerk` in raw pixels inflate
/// trivially when an effect is sped up (a bigger per-frame move steps on
/// more pixels) - so they lie about quality. These normalize them:
///   wrap - last->first jump / typical jump; ~1 = seamless loop, >>1 = snap
///   cv   - variation of step sizes; low = even/flowing, high = stutter
///   peak - worst step / mean step; high = strobe (temporal aliasing)
String quality(M m) {
  final double mean = m.motion;
  if (mean <= 0) return 'step=0 (static)';
  final double wrap = m.seam * m.cells / mean;
  final double cv = math.sqrt(m.jerk) / mean;
  final double peak = m.maxStep / mean;
  return 'step=${(mean / m.cells).toStringAsFixed(4)} '
      'wrap=${wrap.toStringAsFixed(2)} '
      'cv=${cv.toStringAsFixed(3)} '
      'peak=${peak.toStringAsFixed(2)} '
      'dupes=${m.dupes}';
}

int _countDiff(List<List<bool>> a, List<List<bool>> b) {
  int n = 0;
  for (int y = 0; y < a.length; y++) {
    for (int x = 0; x < a[y].length; x++) {
      if (a[y][x] != b[y][x]) n++;
    }
  }
  return n;
}

M _metrics(List<List<List<bool>>> fr) {
  final M m = M()..frames = fr.length;
  if (fr.isEmpty) return m;
  final int cells = fr[0].length * fr[0][0].length;
  int total = 0;
  final List<int> diffs = <int>[];
  for (int i = 0; i < fr.length; i++) {
    int lit = 0;
    for (final List<bool> row in fr[i]) {
      for (final bool p in row) {
        if (p) lit++;
      }
    }
    total += lit;
    if (i > 0) diffs.add(_countDiff(fr[i - 1], fr[i]));
  }
  m.lit = total / fr.length / cells;
  m.cells = cells;
  if (diffs.isNotEmpty) {
    final double mean = diffs.reduce((a, b) => a + b) / diffs.length;
    m.motion = mean;
    m.maxStep = diffs.reduce((a, b) => a > b ? a : b);
    m.jerk =
        diffs.map((d) => (d - mean) * (d - mean)).reduce((a, b) => a + b) /
            diffs.length;
    m.dupes = diffs.where((d) => d == 0).length;
  }
  m.seam = _countDiff(fr.last, fr.first) / cells;
  return m;
}

String _row(String label, M m) => '  ${label.padRight(6)} '
    'frames=${m.frames} lit=${m.lit.toStringAsFixed(3)} '
    'motion=${m.motion.toStringAsFixed(1)} jerk=${m.jerk.toStringAsFixed(1)} '
    'dupes=${m.dupes} seam=${m.seam.toStringAsFixed(3)}\n'
    '           ${quality(m)}';

// --------------------------------------------------------------------------
// spritesheet snapshot (lossless, byte-diffable — an exact frame record)
// --------------------------------------------------------------------------

void _writeSnapshot(String id, List<List<List<bool>>> fr) {
  final img.Image im = img.Image(width: fr.length * _stride, height: fr[0].length);
  for (int f = 0; f < fr.length; f++) {
    for (int y = 0; y < fr[0].length; y++) {
      for (int x = 0; x < 44; x++) {
        final int v = fr[f][y][x] ? 255 : 0;
        im.setPixelRgb(f * _stride + x, y, v, v, v);
      }
    }
  }
  File('$outDir/$id.snap.png').writeAsBytesSync(img.encodePng(im));
}

List<List<List<bool>>> _readSnapshot(String path) {
  final img.Image? im = img.decodeImage(File(path).readAsBytesSync());
  if (im == null) {
    stderr.writeln('cannot decode: $path');
    exit(66);
  }
  final int n = im.width ~/ _stride;
  // 1-bit spritesheets decode as Format.uint1 with luminance on a 0..1
  // scale (ON = 0.299/1.0); 8-bit PNGs stay on 0..255. Mirrors the test
  // decoder in test/helpers/spritesheet_decoder.dart.
  final bool isBinary = im.format == img.Format.uint1;
  return List.generate(n, (f) => List.generate(
      im.height,
      (y) => List.generate(44, (x) {
        final num lum = img.getLuminance(im.getPixel(f * _stride + x, y));
        return isBinary ? lum > 0.1 : lum > 128;
      })));
}

// --------------------------------------------------------------------------
// gif writers
// --------------------------------------------------------------------------

img.Image _toImage(List<List<bool>> g, int scale) {
  final img.Image im =
      img.Image(width: g[0].length * scale, height: g.length * scale);
  for (int y = 0; y < g.length; y++) {
    for (int x = 0; x < g[y].length; x++) {
      final bool on = g[y][x];
      for (int dy = 0; dy < scale; dy++) {
        for (int dx = 0; dx < scale; dx++) {
          im.setPixelRgb(x * scale + dx, y * scale + dy,
              on ? 255 : 28, on ? 30 : 4, on ? 30 : 4);
        }
      }
    }
  }
  return im;
}

void _writeGif(String path, List<List<List<bool>>> fr, double fps,
    {List<List<List<bool>>>? under}) {
  final int ms = math.max(40, (1000 / fps).round());
  final img.GifEncoder enc = img.GifEncoder(repeat: 0);
  final int n = under == null ? fr.length : math.min(fr.length, under.length);
  for (int i = 0; i < n; i++) {
    if (under == null) {
      enc.addFrame(_toImage(fr[i], 6), duration: ms);
    } else {
      // stacked: BEFORE over AFTER, 2px rule between, same scale.
      const int s = 5, rule = 2;
      final int w = 44 * s, h = 11 * s * 2 + rule;
      final img.Image im = img.Image(width: w, height: h);
      final img.Image top = _toImage(under[i], s);
      final img.Image bot = _toImage(fr[i], s);
      img.compositeImage(im, top, dstX: 0, dstY: 0);
      for (int y = 11 * s; y < 11 * s + rule; y++) {
        for (int x = 0; x < w; x++) {
          im.setPixelRgb(x, y, 70, 70, 70);
        }
      }
      img.compositeImage(im, bot, dstX: 0, dstY: 11 * s + rule);
      enc.addFrame(im, duration: ms);
    }
  }
  File(path).writeAsBytesSync(enc.finish()!);
}

// --------------------------------------------------------------------------
// commands
// --------------------------------------------------------------------------

void _snap(String id) {
  Directory(outDir).createSync(recursive: true);
  final List<List<List<bool>>> fr = _gen(id);
  _writeSnapshot(id, fr);
  _writeGif('$outDir/$id.base.gif', fr, _fpsOf(id));
  stdout.writeln(_row(id, _metrics(fr)));
  stdout.writeln('  -> $outDir/$id.base.gif   + $outDir/$id.snap.png');
}

void _render(String id, {int? fps}) {
  Directory(outDir).createSync(recursive: true);
  final List<List<List<bool>>> fr = _gen(id);
  _writeGif('$outDir/$id.gif', fr, (fps ?? _fpsOf(id)).toDouble());
  stdout.writeln(_row(id, _metrics(fr)));
  stdout.writeln('  -> $outDir/$id.gif');
}

void _diff(String id, String? against) {
  Directory(outDir).createSync(recursive: true);
  final List<List<List<bool>>> now = _gen(id);
  final String? base = against ?? _defaultBaseline(id);
  if (base == null || !File(base).existsSync()) {
    stdout.writeln('no baseline for "$id" — run `snap $id` first.');
    return;
  }
  final List<List<List<bool>>> before = _readSnapshot(base);
  final M mb = _metrics(before), mn = _metrics(now);
  stdout.writeln(_row('before', mb));
  stdout.writeln(_row('now', mn));
  stdout.writeln('  delta(d=now-before): lit=${(mn.lit - mb.lit).toStringAsFixed(3)} '
      'motion=${(mn.motion - mb.motion).toStringAsFixed(1)} '
      'jerk=${(mn.jerk - mb.jerk).toStringAsFixed(1)} '
      'dupes=${mn.dupes - mb.dupes} '
      'seam=${(mn.seam - mb.seam).toStringAsFixed(3)}');
  final String path = '$outDir/$id.ab.gif';
  _writeGif(path, now, _fpsOf(id), under: before);
  stdout.writeln('  -> $path  (top=before, bottom=now)');
}

/// Baseline preference: explicit snap (ours) -> golden fixture (Python).
String? _defaultBaseline(String id) {
  final String snap = '$outDir/$id.snap.png';
  if (File(snap).existsSync()) return snap;
  final String golden = 'test/fixtures/sprites/$id.png';
  if (File(golden).existsSync()) return golden;
  return null;
}

/// Pin the golden fixture from CURRENT app code. The app is the source of
/// truth now, so a golden is just "the frames we shipped at the moment this
/// was blessed" — call it only AFTER you've eyeballed the diff GIF and the
/// change is approved.
void _bless(String id) {
  final String path = 'test/fixtures/sprites/$id.png';
  final List<List<List<bool>>> fr = _gen(id);
  final img.Image im =
      img.Image(width: fr.length * _stride, height: fr[0].length);
  for (int f = 0; f < fr.length; f++) {
    for (int y = 0; y < fr[0].length; y++) {
      for (int x = 0; x < 44; x++) {
        final int v = fr[f][y][x] ? 255 : 0;
        im.setPixelRgb(f * _stride + x, y, v, v, v);
      }
    }
  }
  final String? prev = File(path).existsSync() ? path : null;
  final String oldHash = prev != null ? _sha256(prev) : '<none>';
  File(path).writeAsBytesSync(img.encodePng(im));
  final String newHash = _sha256(path);
  final bool unchanged = oldHash == newHash;
  stdout.writeln('${unchanged ? "=" : "*"} blessed $path');
  stdout.writeln('    $oldHash');
  stdout.writeln('    $newHash');
  if (unchanged) {
    stdout.writeln('    (identical — fixture already matches app output)');
  }
}

/// Hex digest of a file, computed in-process (no subprocess for `sha256sum`).
String _sha256(String path) {
  final List<int> bytes = File(path).readAsBytesSync();
  // Local reimplementation is overkill; use the CLI helper only when present.
  try {
    final ProcessResult r = Process.runSync(
        'sha256sum', [path], stdoutEncoding: SystemEncoding(),
        stderrEncoding: SystemEncoding());
    final String out = r.stdout.toString().trim();
    return out.isEmpty ? '' : out.split(RegExp(r'\s+')).first;
  } catch (_) {
    // Fall back to a length/prefix digest if sha256sum is unavailable.
    return 'len=${bytes.length} crc=${bytes.fold<int>(0, (a, b) => (a * 31 + b) & 0xffffffff)}';
  }
}

void _sweep() {
  Directory(outDir).createSync(recursive: true);
  stdout.writeln('review sweep (${reviewTargets.length} effects):');
  for (final String id in reviewTargets) {
    final String? base = _defaultBaseline(id);
    if (base != null && File(base).existsSync()) {
      _diff(id, base);
    } else {
      _snap(id);
    }
  }
  stdout.writeln('\nGIFs in $outDir/ — show them to the reviewer.');
}