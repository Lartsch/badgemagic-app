import 'dart:io';

import 'package:badge_fx/generated/clipart_glyphs.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/clipart_bake.dart';

/// Drift guard for the CLI's baked clipart (E2/F4 sync machinery).
///
/// Compare mode (default): regenerates every bundled vector through the
/// app's GIF-free raster pipeline and requires byte-equality with the
/// baked file — if ANY asset or the rasterizer changes, this fails until
/// a conscious re-bake, so CLI and app can't silently diverge.
///
/// Re-bake:  `BAKE_CLIPART=1 flutter test test/bake_clipart_dump_test.dart`
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bool regen = bool.fromEnvironment('BAKE_CLIPART');
  const String path =
      'packages/badge_fx/lib/generated/clipart_glyphs.dart';

  test(regen ? 'REBAKE clipart dump' : 'clipart dump == live rasterizer',
      () async {
    final Map<int, BakedClipartGlyph> fresh = await rasterizeBundle();
    expect(fresh.length, greaterThanOrEqualTo(80),
        reason: 'upstream(60) + emoji(20) at least must rasterize');

    if (regen) {
      File(path).writeAsStringSync(renderDumpFile(fresh));
      expect(File(path).readAsStringSync().contains('bakedClipartGlyphs'),
          true);
      return;
    }

    expect(
        sameBake(fresh, bakedClipartGlyphs), true,
        reason: 'BAKED CLIPART DRIFT: the rasterizer or the asset set/id '
            'order changed. Re-bake deliberately with:  BAKE_CLIPART=1 '
            'flutter test test/bake_clipart_dump_test.dart — then re-verify '
            'CLI rendering of <<id>> against the app.');
  });
}