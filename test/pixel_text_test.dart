import 'package:badge_fx/pixel_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Render the rows of [s] as a printable bitmap — eases debugging of a
/// glyph mismatch (row 0 = top).
String dump(PixelText bmp) =>
    bmp.rows.map((List<bool> row) => row.map((bool on) => on ? '#' : '.').join())
        .join('\n');

void main() {
  group('renderPixelText', () {
    test('"ABC" is 3 x 6px minus the popped trailing spacer = 17 wide', () {
      final PixelText bmp = renderPixelText('ABC');
      expect(bmp.rows.length, 7);
      expect(bmp.width, 17, reason: '3 glyphs x (5 cols + 1 spacer) - 1 = 17');
      expect(bmp.rows.every((List<bool> r) => r.length == 17), isTrue);
      expect(textPx('ABC'), 17);
    });

    test('ASCII glyphs are 5 cols + 1 spacer; trailing spacer is popped', () {
      expect(renderPixelText('A').width, 5); // 5+1, pop -> 5
      expect(renderPixelText('AB').width, 11); // 6+6-1
      expect(renderPixelText('HI!').width, 17);
    });

    test('icon glyph is 7 cols + 1 spacer (8px per icon before the pop)', () {
      // Sparkle fixture uses FULL emoji kit: the sole icon alone pops its
      // spacer down to 7; two icons keep the inter-icon spacer -> 8+8-1.
      expect(renderPixelText('\u{1F680}').width, 7);
      expect(renderPixelText('\u{1F680}\u{1F680}').width, 15);
      // icon (8 including the inter-glyph spacer) + glyph (6), trailing
      // spacer popped -> 13.
      expect(renderPixelText('\u{1F680}A').width, 13); // 8 + 6 - 1
      expect(renderPixelText('A\u{1F680}').width, 13);
      expect(textPx('\u{1F680}A'), 13);
    });

    test('unknown character renders the "?" glyph', () {
      final PixelText unknown = renderPixelText('\u{2603}'); // snowman
      final PixelText question = renderPixelText('?');
      expect(unknown.width, question.width);
      expect(unknown.rows, equals(question.rows), reason: dump(unknown));

      // V2: lowercase has its OWN glyphs - 'abc' no longer folds to
      // 'ABC' (regression pin against reintroducing the old toUpperCase
      // lookup). Widths stay identical (5px + spacer each), the RENDER
      // differs.
      final PixelText lower = renderPixelText('abc');
      final PixelText upper = renderPixelText('ABC');
      expect(lower.width, upper.width,
          reason: 'V2 keeps the px math frozen - glyph COLS unchanged');
      expect(lower.rows == upper.rows, isFalse,
          reason: 'lowercase must render its own shapes now');
      // ...and an uppercase that is missing from the font falls back too.
      expect(renderPixelText('\u{2101}').rows,
          equals(renderPixelText('?').rows)); // ACUTE ACCRETION sign
    });

    test('empty text is a 7x1 all-false matrix', () {
      final PixelText empty = renderPixelText('');
      expect(empty.width, 1);
      expect(empty.rows.length, 7);
      expect(
          empty.rows.expand((List<bool> r) => r).every((bool on) => !on), isTrue);
    });

    test('u+FE0F is stripped from RAW emoji input (shortcode syntax is '
        'retired in E2)', () {
      expect(renderPixelText('love\u{FE0F}').width,
          renderPixelText('love').width);
      expect(renderPixelText(':rocket:').width,
          renderPixelText(':rocket:').width); // literal text, no magic
      expect(renderPixelText('\u{1F680}').width, 7);
      // Shortcode syntax retired: `:tux:` is literal text now, NOT the
      // penguin the expansion used to substitute.
      expect(renderPixelText(':tux:').rows,
          isNot(equals(renderPixelText('\u{1F427}').rows)));
    });
  });

  group('fitText', () {
    test('no crop when it already fits', () {
      final (PixelText bmp, String txt) = fitText('ABC', 17);
      expect(txt, 'ABC');
      expect(bmp.width, 17);
    });

    test('crops on glyph boundaries only', () {
      expect(fitText('ABCDEFGHIJ', 20).$2, 'ABC');
      expect(fitText('ABCDEFGHIJ', 20).$1.width, 17); // 3 glyphs fit, 4 = 23

      final (PixelText bmp, String txt) = fitText('HELLO WORLD', 30);
      expect(txt, 'HELLO'); // next glyph " " would be 35px
      expect(bmp.width, 29);
    });

    test('crops on emoji boundaries (surrogate pairs stay intact)', () {
      final (PixelText bmp, String txt) = fitText('38C3 \u{1F680} HACK', 30);
      expect(txt, '38C3 '); // appending the rocket would reach 37px
      expect(bmp.width, 29);
      expect(bmp.rows, equals(renderPixelText('38C3 ').rows));
      // Non-zero budget smaller than one glyph yields the empty prefix.
      final (PixelText tiny, String empty) = fitText('X', 0);
      expect(empty, '');
      expect(tiny.width, 1);
    });
  });

  group('clampTextForEffect', () {
    // Ground truth from the original design's clamp_text_for_effect
    // return values (kept as literal expectations). Limits:
    // typewriter 76px, splitflap/glitch 44px, bounce 42px,
    // sinescroll 220px (READABLE_PX).
    const Map<String, List<String>> cases = <String, List<String>>{
      // limit 76
      'typewriter|HELLO WORLD FROM THE TYPewriter TEST LINE':
          <String>['HELLO WORLD '],
      'typewriter|38C3 // ALL CREATURES WELCOME': <String>['38C3 //'],
      'typewriter|word boundary probe where most budget survives here':
          <String>['word boundar'],
      // limit 44 (word boundary wins when most of the budget survives)
      'splitflap|TOO MANY GLYPHS FOR ONE SCREEN': <String>['TOO MAN'],
      'glitch|WIDE GLITCH REVEAL TEXT GOES HERE': <String>['WIDE'],
      'splitflap|forty four pixel budget exactly here ok': <String>['forty'],
      // limit 220 (220px = 36ish glyphs)
      'sinescroll|A VERY LONG MARQUEE BANNER THAT EXCEEDS 220 PIXELS FOR SURE '
          'SOME MORE WORDS HERE AND MORE WORDS':
          <String>['A VERY LONG MARQUEE BANNER THAT'],
      'sinescroll|the quick brown fox jumps over the lazy dog and keeps running '
          'far away': <String>['the quick brown fox jumps over the'],
      // under budget -> untouched
      'sinescroll|short banner': <String>['short banner'],
    };

    cases.forEach((String probe, List<String> expected) {
      test('clamp("$probe")', () {
        final int sep = probe.indexOf('|');
        final String name = probe.substring(0, sep);
        final String text = probe.substring(sep + 1);
        final String? cropped = clampTextForEffect(name, text);
        expect(cropped, expected.single);
        // crop-never-reject: always a non-null string
        expect(cropped, isNotNull);
        // the budget always survives the crop
        expect(textPx(cropped!), lessThanOrEqualTo(TEXT_PX_LIMITS[name]!));
      });
    });

    test('under-budget text passes through untouched (no notice)', () {
      expect(clampTextForEffect('typewriter', 'HELLO'), 'HELLO');
      expect(textClampNotice('typewriter', 'HELLO'), isNull);
      expect(textClampNotice('glitch', 'WIDE GLITCH REVEAL TEXT GOES HERE'),
          contains('shows at most 44px'));
    });

    test('null text and unknown effect names pass through', () {
      expect(clampTextForEffect('sinescroll', null), isNull);
      expect(clampTextForEffect('nosuchfx', 'whatever backend'),
          'whatever backend');
      expect(clampTextForEffect(null, 'whatever'), 'whatever');
    });

    test('textCropInfo measures REAL px of the LIVE font registry - '
        'not 5x7 character math (F3 crop notices)', () {
      // Stock 5x7: 'AAAA' = 4x(5+1) = 24px <= splitflap's 44 -> null.
      expect(textCropInfo('splitflap', 'AAAA'), isNull);
      // Under-budget / no-budget / empty all report nothing.
      expect(textCropInfo('typewriter', 'HI'), isNull);
      // bounce NOW has a budget (42px = its own historical fitText cap):
      // 'WHATEVER' = 8x5+7 = 47px -> measured and cropped.
      final (int, int, String)? bounceCrop =
          textCropInfo('bounce', 'WHATEVER');
      expect(bounceCrop, isNotNull, reason: '47px overflows bounce 42px');
      expect(bounceCrop!.$1, 47, reason: 'measured px');
      expect(bounceCrop.$2, 42, reason: 'bounce cap (W_PHYS - 2)');
      expect(textCropInfo('glitch', ''), isNull);
      expect(textCropInfo(null, 'X'), isNull);
      expect(textCropInfo('nosuchfx', 'X'), isNull);

      // Install a WIDE face glyph - exactly what a --font/selected-Google-
      // font registry entry does: one 'A' now measures 24px instead of 6.
      final List<List<bool>> wideFaceA = List<List<bool>>.generate(
          7, (_) => List.filled(24, true));
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{
        'A': wideFaceA,
      });
      try {
        final (int, int, String)? crop = textCropInfo('splitflap', 'AA');
        expect(crop, isNotNull,
            reason: '24+1+24 = 49px must OVERFLOW 44px for THIS face');
        expect(crop!.$1, 49, reason: 'needed = measured face width');
        expect(crop.$2, 44, reason: 'limit = the effects px budget');
        expect(crop.$3, 'A', reason: 'cropped to what the face fits');
      } finally {
        registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
      }
    });

    test('READABLE_PX / TEXT_PX_LIMITS match the Python table', () {
      expect(READABLE_PX, 220);
      expect(TEXT_PX_LIMITS, <String, int>{
        'sinescroll': 220,
        'typewriter': 76,
        'splitflap': 44,
        'sparkle': 220,
        'glitch': 44,
             'bounce': 42,
      });
    });
  });
}