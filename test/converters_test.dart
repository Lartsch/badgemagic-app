import 'package:badgemagic/others/converters.dart';
import 'package:badgemagic/providers/font_provider.dart';
import 'package:badgemagic/providers/service_locator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

/// GetIt throws on double-registration; register once per test isolate.
void _ensureLocator() {
  if (!GetIt.instance.isRegistered<FontProvider>()) setupLocator();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Message to hex function should be able to generate the hex with skipping invalid characters',
      () async {
    setupLocator();
    Converters converters = Converters();
    const String message = "Hii!";
    List<String> result = await converters.messageTohex(message, false);
    List<String> expected = [
      "00c6c6c6c6fec6c6c6c600",
      "00636300e763636363f700",
      "00183c3c3c181800189800"
    ];
    expect(result, expected);
  });

  test('Converts a simple 2x2 bitmap to LED hex', () {
    List<List<int>> image = [
      [1, 0],
      [0, 1]
    ];

    List<String> result = Converters.convertBitmapToLEDHex(image, true);

    expect(result, ["1008"]);
  });

  test(
      'default font: 4-digit pixel ids parse as images, unknown ids drop '
      '(regression: the old 6-char sniff missed them)', () async {
    _ensureLocator();
    final Converters converters = Converters();
    final List<String> plain = await converters.messageTohex('AB', false);
    final List<String> fixed =
        await converters.messageTohex('AB<<160>>', false);
    final List<String> literal = await converters.messageTohex('AB1000', false);
    final List<String> unknown =
        await converters.messageTohex('AB<<999>>', false);

    // Pre-fix, `<<1000>>` never matched the fixed-width sniff → the input
    // was rendered as literal characters: exactly this `literal` shape.
    expect(fixed, isNot(equals(literal)));
    // pixelEmojiIds[0] = rocket: its own 7x7 ink must land as a real strip.
    // Bytes [0x08,0x1c,0x3e,0x3e,0x7f,0x1c,0x22] = icons7x7['rocket'],
    // one LED byte per row, pad column either side.
    expect(fixed, contains('0000081c3e3e7f1c220000'));
    // Unknown clipart id (deleted asset / cold cache): dropped, never a
    // RangeError out of messageTohex — output identical to plain text.
    expect(unknown, equals(plain));
  });

  test('custom font path: placeholder parses, unknown ids drop instead of '
      'crashing the transfer builder', () async {
    _ensureLocator();
    final FontProvider fonts = GetIt.instance<FontProvider>();
    // Non-null font (unknown name -> default style, so no GoogleFonts
    // fetch in tests) routes through _processCustomFontMessage.
    fonts.changeFont('');
    try {
      final Converters converters = Converters();
      final List<String> plain = await converters.messageTohex('AB', false);
      final List<String> fixed =
          await converters.messageTohex('AB<<160>>', false);
      final List<String> literal =
          await converters.messageTohex('AB1000', false);
      final List<String> unknown =
          await converters.messageTohex('AB<<999>>', false);

      expect(fixed, isNot(equals(plain))); // the emoji added real columns
      expect(fixed, isNot(equals(literal))); // ...not as literal text
      expect(unknown, equals(plain)); // stale id: drop, don't throw
    } finally {
      fonts.changeFont(null);
    }
  });

  test('Pixel 5x7 in the normal selector drives stock default animations '
      'from OUR table (distinct from charCodes and TextPainter)', () async {
    _ensureLocator();
    final FontProvider fonts = GetIt.instance<FontProvider>();
    final Converters converters = Converters();

    fonts.changeFont(null);
    final List<String> charCodes = await converters.messageTohex('AB', false);
    fonts.changeFont('');
    final List<String> painted = await converters.messageTohex('AB', false);
    fonts.changeFont(pixel5x7Font);
    try {
      final List<String> ours = await converters.messageTohex('AB', false);
      final List<String> withEmoji =
          await converters.messageTohex('AB<<160>>', false);

      expect(ours, isNotEmpty);
      expect(ours, isNot(equals(charCodes)), // stock badge table
          reason: 'Pixel 5x7 must decode our own glyphs');
      expect(ours, isNot(equals(painted))); // TextPainter face
      // `<<id>>` image segments still parse beside our-font text: they
      // add real columns (exact rocket bytes are pinned on the
      // default-font path test above; here the strip offset differs).
      expect(withEmoji, isNot(equals(ours)));
    } finally {
      fonts.changeFont(null);
    }
  });
}
