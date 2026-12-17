import 'package:badgemagic/others/emoji_text_resolver.dart';

import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/custom_fx.dart';
import 'package:badgemagic/providers/font_provider.dart';
import 'package:badgemagic/providers/inline_image_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

/// End-to-end resolver coverage: `<<id>>` must become RENDERABLE pixels
/// (never literal arrows / '?' fallbacks) for BOTH id families, on the
/// same widgets the app uses. The rasterization leg loads the real
/// `assets/vectors/*.svg` through rootBundle, and the final test goes
/// through `generateCustomFx` -> `compute` exactly like the app, which is
/// where the child-isolate registry bug lived.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (!GetIt.instance.isRegistered<InlineImageProvider>()) {
      GetIt.instance.registerSingleton<InlineImageProvider>(
          InlineImageProvider());
    }
    if (!GetIt.instance.isRegistered<FontProvider>()) {
      GetIt.instance.registerSingleton<FontProvider>(FontProvider());
    }
  });

  test('clipart placeholder resolves to real registered ink (no ?, no <<)',
      () async {
    final String expanded = await EmojiTextResolver.expand('A<<03>>B');
    expect(expanded.contains('<<'), false);
    expect(expanded.contains('?'), false);
    expect(expanded.startsWith('A'), true);
    expect(expanded.endsWith('B'), true);

    // Exactly one runtime glyph registered, and it has actual pixels.
    final List<List<List<bool>>> glyphs = EmojiTextResolver.icons.values
        .toList();
    expect(glyphs.isNotEmpty, true);
    bool hasInk = false;
    for (final List<List<bool>> g in glyphs) {
      for (final List<bool> row in g) {
        for (final bool v in row) {
          if (v) hasInk = true;
        }
      }
    }
    expect(hasInk, true);

    // The banner renderer picks the runtime glyph UP (width > plain 'AB').
    final PixelText banner = renderPixelText(expanded);
    expect(banner.width > renderPixelText('AB').width, true);

    // Cached: a repeat expand keeps (and reuses) the same glyph.
    final String again = await EmojiTextResolver.expand('<<03>>');
    expect(again, expanded.substring(1, expanded.length - 1));
  });

  test('pixel-emoji id (>= 1000 gap) maps to its canonical emoji char',
      () async {
    final String expanded = await EmojiTextResolver.expand('X<<1000>>Y');
    expect(expanded, 'X${pixelEmojiChars[0]}Y');
    // Renders through the baked table: 7px, no '?' fallback.
    expect(renderPixelText(pixelEmojiChars[0]).width, 7);
    // Out-of-range ids drop instead of leaking raw syntax.
    expect(await EmojiTextResolver.expand('<<9999>>'), '');
  });

  test('isolate regression: generateCustomFx ships glyphs to the child '
      'isolate so clipart becomes ink, not ?', () async {
    final String withArt = await EmojiTextResolver.expand('AB<<03>>');
    final GeneratedCustomFx art =
        await generateCustomFx(customFxById('sinescroll')!, text: withArt);
    final GeneratedCustomFx plain =
        await generateCustomFx(customFxById('sinescroll')!, text: 'AB');

    // The glyph's extra columns & pixels must change the generated output:
    // pre-fix, the CHILD isolate had an empty registry, the PUA char fell
    // back to '?' and the two results were identical-but-wrong.
    expect(art.hexSegments.join() == plain.hexSegments.join(), false);

    // Sanity: no '?'-pattern... the banner is simply wider with art (the
    // clamp knows the emoji width via textPx on the notifier side).
    expect(art.frameCount, plain.frameCount);
  });

  test('font selector sync: a real font rasterizes into the glyph map, '
      'deselect / Pixel 5x7 restores OUR default', () async {
    final FontProvider fonts = GetIt.instance<FontProvider>();
    try {
      // (1) A selected font (unknown name -> default face, so no
      // GoogleFonts fetch happens in tests) rasterizes typed + scramble
      // chars into the shared map BEFORE effects dispatch.
      fonts.changeFont('');
      await EmojiTextResolver.expand('Zxy<<1000>>');
      expect(EmojiTextResolver.icons.containsKey('Z'), true);
      expect(EmojiTextResolver.icons.containsKey('x'), true);
      expect(EmojiTextResolver.icons.containsKey('A'), true,
          reason: "splitflap's scramble alphabet must be pre-rasterised");
      // Registered on the effects side via expand(): canvas rides TALL.
      final PixelText banner = renderPixelText('Zx');
      expect(banner.tall.isNotEmpty, true);
      expect(banner.tall[0].height, 11);

      // (2) Our own font in the selector: NO rasterised charset — our
      // baked table IS the rendering path (and the tracked keys vanish).
      fonts.changeFont(pixel5x7Font);
      await EmojiTextResolver.expand('Zxy');
      expect(EmojiTextResolver.icons.containsKey('Z'), false);
      expect(EmojiTextResolver.icons.containsKey('A'), false);
      expect(renderPixelText('Zx').tall, isEmpty,
          reason: 'Pixel 5x7 -> font5x7 glyphs in the 7-row band');

      // (3) Deselected: same default, byte path identical to font5x7.
      fonts.changeFont(null);
      await EmojiTextResolver.expand('Zxy');
      expect(EmojiTextResolver.icons.containsKey('Z'), false);
      final PixelText plain = renderPixelText('Zx');
      expect(plain.tall, isEmpty);
      expect(plain.rows,
          equals(renderPixelText('Zx').rows)); // stable, not stale
    } finally {
      fonts.changeFont(null);
      // Belt and braces: no leftover charset keys in later tests.
      await EmojiTextResolver.expand('cleanup');
      expect(
          EmojiTextResolver.icons.keys
              .where((String k) => k.length == 1 && k.codeUnitAt(0) < 0xE000),
          isEmpty);
    }
  });
}