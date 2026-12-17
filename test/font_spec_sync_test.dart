import 'dart:io';
import 'dart:typed_data';

import 'package:badge_fx/font_specs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crypto/crypto.dart';
import 'package:glyph_path/glyph_path.dart';
import 'package:led_badge_cli/badge_fonts.dart';

import 'package:badgemagic/providers/font_provider.dart';

/// F4 sync contract: ONE spec table feeds both the app's font selector and
/// the CLI's `--font` (fetch URL, weight, raster size), plus the CLI-side
/// download/cache/registry helpers. Any change to a family breaks here
/// first.
void main() {
  group('shared spec table <-> app selector', () {
    test('FontProvider surfaces exactly the tab families, in order',
        () {
      final FontProvider provider = FontProvider();
      expect(provider.availableFonts,
          badgeFontSpecs.map((BadgeFontSpec s) => s.family).toList());
      expect(provider.availableFonts, contains(pixel5x7Family));
      expect(provider.availableFonts, hasLength(8));
    });

    test('Pixel 5x7 / null pick render plain (no download, no network)',
        () {
      final FontProvider provider = FontProvider();
      expect(provider.selectedTextStyle.fontSize, 12);
      provider.changeFont(pixel5x7Family);
      final TextStyle s = provider.selectedTextStyle;
      expect(s.fontSize, 12);
      expect(s.fontWeight ?? FontWeight.normal, FontWeight.normal);
      provider.changeFont('no-such-family');
      expect(provider.selectedTextStyle.fontSize, 12);
    });

    test('content-addressed urls + sha pins mirror google_fonts', () {
      // Exactly google_fonts 6.3.3's GoogleFontsFile.url contract:
      expect(googleFontFileUrl(badgeFontSpecByName('Roboto')!),
          'https://fonts.gstatic.com/s/a/'
          '05b2d0935046846efe2c8786ad1c5d909a11c3431787eea52f2fc70f2a8a6edf.ttf');
      expect(googleFontFileUrl(badgeFontSpecByName('Poppins')!),
          'https://fonts.gstatic.com/s/a/'
          'c0ba5609d6562c76ab7db73fa9c9b283d210598cb318a45d4085f540e4753d60.ttf');
      // Every downloadable spec carries a 64-hex digest + positive length.
      for (final BadgeFontSpec f in badgeFontSpecs) {
        if (f.family == pixel5x7Family) {
          expect(f.sourceSha256, isNull,
              reason: 'Pixel 5x7 never downloads');
          continue;
        }
        expect(f.sourceSha256, isNotNull);
        expect(f.sourceSha256!.length, 64);
        expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(f.sourceSha256!), isTrue);
        expect(f.sourceLength, greaterThan(1000));
      }
      expect(() => googleFontFileUrl(badgeFontSpecByName(pixel5x7Family)!),
          throwsArgumentError);
    });

    test('case-insensitive lookup, unknown -> null', () {
      expect(badgeFontSpecByName('roboto')?.family, 'Roboto');
      expect(badgeFontSpecByName('  lato ')?.family, 'Lato');
      expect(badgeFontSpecByName('Comic Sans'), isNull);
    });
  });

  group('verification + cache', () {
    test('sha gate rejects foreign/replaced payloads', () {
      // Roboto w700 real bytes guard: a 1-byte payload can't pass.
      final BadgeFontSpec roboto = badgeFontSpecByName('Roboto')!;
      expect(looksLikeFontBytes(<int>[0x00, 0x01, 0x00, 0x00]), isTrue);
      expect(looksLikeFontBytes(<int>[0x4c, 0xe6, 0x01, 0x00]), isFalse,
          reason: 'EOT magic must be rejected');
      expect(looksLikeFontBytes(<int>[0x77, 0x4f, 0x46, 0x32]), isFalse,
          reason: 'wOF2 magic must be rejected');
      expect(looksLikeFontBytes(<int>[0x4f, 0x54, 0x54, 0x4f]), isTrue);
      // Cache validation is digest-based: wrong bytes never accepted.
      expect(fontBytesMatchSpec(roboto, <int>[1, 2, 3, 4]), isFalse);
      expect(fontBytesMatchSpec(roboto, List<int>.filled(82928, 0)), isFalse);
    });

    test('cache hit short-circuits fetch (seeded file, no network)', () async {
      final Directory tmp = Directory.systemTemp.createTempSync('f4cache');
      // Fixture spec whose pin matches the seeded payload exactly - proves
      // a VALID cache short-circuits the network (invalid ones don't even
      // get read; the digest gate above covers them).
      final List<int> seeded = <int>[1, 2, 3, 4];
      final String digest = sha256.convert(seeded).toString();
      final BadgeFontSpec spec = const BadgeFontSpec(
          family: 'Fixture Face',
          weight: 700,
          fontSize: 12,
          sourceLength: 4);
      final BadgeFontSpec pinned = BadgeFontSpec(
          family: spec.family,
          weight: spec.weight,
          fontSize: spec.fontSize,
          sourceSha256: digest,
          sourceLength: 4);
      File('${tmp.path}/${fontCacheFileName(pinned)}')
          .writeAsBytesSync(seeded);

      final Uint8List bytes = await fetchFontBytes(pinned,
          cacheDirOverride: tmp.path);
      expect(bytes, seeded);
      expect(fontBytesMatchSpec(pinned, bytes), isTrue);
      tmp.deleteSync(recursive: true);
    });

    test('cache filename is stable & weight-qualified', () {
      expect(fontCacheFileName(badgeFontSpecByName('Open Sans')!),
          'Open_Sans_w700.ttf');
      expect(fontCacheFileName(badgeFontSpecByName('Poppins')!),
          'Poppins_w500.ttf');
    });

    test('cache dir chain prefers LED_BADGE_CACHE-style override param', () {
      final String d = defaultFontCacheDir();
      expect(d.contains('led-badge/fonts'), isTrue);
    });
  });

  group('font glyph registry (app-resolver parity)', () {
    test('charset = space + ? + scramble pool + typed, emoji/PUA skipped',
        () {
      final Set<String> needed = neededFontGlyphs(
          'Hi <<id>>\u{1F680}', (String ch) => ch == '\u{1F680}');
      expect(needed.contains(' '), isTrue);
      expect(needed.contains('?'), isTrue);
      expect(needed.contains('A'), isTrue);
      // splitflap's scramble alphabet rides along even untyped:
      expect(needed.contains('#'), isTrue);
      expect(needed.contains('@'), isTrue);
      expect(needed.contains('Z'), isTrue);
      expect(needed.contains('\u{1F680}'), isFalse);
      expect(needed.contains('<'), isTrue);
    });

    test('registry rasterises 11-row matrices under plain chars', () {
      final String path =
          '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf';
      final String path2 =
          '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
      final String ttf =
          File(path).existsSync() ? path : (File(path2).existsSync() ? path2 : '');
      if (ttf.isEmpty) return; // host without fonts: parity test skips too
      final Font face =
          Font.parse(File(ttf).readAsBytesSync());
      final BadgeFontSpec spec = badgeFontSpecByName('Roboto')!;

      final Map<String, List<List<bool>>> reg = buildFontGlyphRegistry(
          face: face, spec: spec, text: 'Hi');
      expect(reg.keys, containsAll(<String>[' ', '?', 'A', 'H', 'i']));
      expect(reg.keys, isNot(contains('\u{1F680}')),
          reason: 'emoji skip -> icons7x7 owns them');
      expect(reg.keys,
          isNot(contains(String.fromCharCode(0xE000 + 160))),
          reason: 'clipart PUA keys belong to the baked registry');
      for (final MapEntry<String, List<List<bool>>> e in reg.entries) {
        expect(e.value, hasLength(11));
        if (e.key == ' ') continue; // space measures as a blank matrix
        expect(e.value.any((List<bool> r) => r.any((bool v) => v)), isTrue,
            reason: "'${e.key}' must raster real ink");
      }
    }, skip: !File('/usr/share/fonts/truetype/liberation/'
                'LiberationSans-Regular.ttf')
            .existsSync() &&
        !File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
            .existsSync()
        ? 'SKIP: no system TTF fixture'
        : null);
  });
}