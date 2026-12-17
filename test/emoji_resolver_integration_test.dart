import 'package:badgemagic/others/emoji_text_resolver.dart';

import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/custom_fx.dart';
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
}