/// Baked-clipart machinery (test-side: the rasterizer is Flutter-only).
///
/// The CLI can't load SVGs, so every bundled vector's post-pipeline matrix
/// is baked into `packages/badge_fx/lib/generated/clipart_glyphs.dart`.
/// [rasterizeBundle] regenerates the expected content; the drift test
/// compares it against the baked file and fails whenever the rasterizer
/// (or the asset set/id order) moves without a re-bake — sync is ENFORCED,
/// not assumed.
library;

import 'package:badge_fx/generated/clipart_glyphs.dart';
import 'package:badgemagic/others/image_utils.dart';
import 'package:flutter/services.dart';

/// Rasterizes every non-pad bundled vector through THE SAME pipeline the
/// app uses, keyed by its (sorted-manifest) vector id.
Future<Map<int, BakedClipartGlyph>> rasterizeBundle() async {
  final AssetManifest manifest =
      await AssetManifest.loadFromAssetBundle(rootBundle);
  final List<String> paths = manifest
      .listAssets()
      .where((String k) => k.startsWith('assets/vectors/'))
      .toList()
    ..sort();
  final ImageUtils imageUtils = ImageUtils();
  final Map<int, BakedClipartGlyph> out = <int, BakedClipartGlyph>{};
  for (int i = 0; i < paths.length; i++) {
    if (paths[i].contains('/pad_')) continue; // numbering seam only
    final List<List<int>> matrix =
        await imageUtils.generateLedHexMatrix(paths[i]);
    out[i] = BakedClipartGlyph(paths[i], encodeGlyph(matrix));
  }
  return out;
}

/// Rows of '0'/'1' characters — the exact `generateLedHexMatrix` output
/// kept readable and diffable.
List<String> encodeGlyph(List<List<int>> matrix) => <String>[
      for (final List<int> row in matrix)
        row.map((int v) => v == 1 ? '1' : '0').join(),
    ];

/// Content-comparison (paths AND rows) against the baked file.
bool sameBake(Map<int, BakedClipartGlyph> a, Map<int, BakedClipartGlyph> b) {
  if (a.length != b.length) return false;
  for (final MapEntry<int, BakedClipartGlyph> e in a.entries) {
    final BakedClipartGlyph? other = b[e.key];
    if (other == null) return false;
    if (!identicalPaths(other.path, e.value.path)) return false;
    if (other.rows.length != e.value.rows.length) return false;
    for (int r = 0; r < e.value.rows.length; r++) {
      if (other.rows[r] != e.value.rows[r]) return false;
    }
  }
  return true;
}

/// Ids live on sorted positions: a path moving under the same id IS drift.
bool identicalPaths(String a, String b) => a == b;

/// Serializes the full generated file (header + `= {…}` body).
String renderDumpFile(Map<int, BakedClipartGlyph> data) {
  final StringBuffer out = StringBuffer()
    ..writeln('// GENERATED FILE - do not edit by hand.')
    ..writeln('//')
    ..writeln('// Baked clipart matrices for the CLI: every bundled vector')
    ..writeln('// (`assets/vectors/*.svg`, id = sorted-manifest position, pad')
    ..writeln('// seam excluded) as produced by the app\'s own')
    ..writeln('// `generateLedHexMatrix` pipeline.')
    ..writeln('//')
    ..writeln('// Regenerate + drift guard:')
    ..writeln('//   BAKE_CLIPART=1 flutter test test/bake_clipart_dump_test.dart')
    ..writeln('//   flutter test test/bake_clipart_dump_test.dart   (compare-only)')
    ..writeln('//')
    ..writeln('// ignore_for_file: line_length')
    ..writeln()
    ..writeln('/// One baked vector\'s pipeline output (see `bake_clipart_dump_test`).')
    ..writeln('class BakedClipartGlyph {')
    ..writeln('  final String path;')
    ..writeln('  final List<String> rows; // "0"/"1" chars, badge row-major')
    ..writeln('  const BakedClipartGlyph(this.path, this.rows);')
    ..writeln('}')
    ..writeln()
    ..writeln('const Map<int, BakedClipartGlyph> bakedClipartGlyphs = <int, BakedClipartGlyph>{');
  final List<int> keys = data.keys.toList()..sort();
  for (final int k in keys) {
    final BakedClipartGlyph g = data[k]!;
    final String rows = g.rows.map((String r) => "'$r'").join(', ');
    out.writeln("  $k: BakedClipartGlyph('${g.path}', <String>[$rows]),");
  }
  out.writeln('};');
  return out.toString();
}