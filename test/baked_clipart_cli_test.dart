import 'package:badge_fx/clipart_glyph.dart';
import 'package:badge_fx/fx_sinescroll.dart';
import 'package:badge_fx/pixel_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// E2 deliverable: the CLI speaks APP-STYLE `<<id>>` through the baked
/// bundle (it can't rasterize SVGs). Parity rules pinned here:
/// known ids -> PUA char + sink entry (the compute-tuple registry shape
/// the app already uses), unknown/pad ids drop, no `:shortcode:` magic.
void main() {
  test('plain text passes through untouched, sink stays empty', () {
    final Map<String, List<List<bool>>> sink =
        <String, List<List<bool>>>{};
    expect(expandBakedPlaceholders('nothing special', sink),
        'nothing special');
    expect(sink, isEmpty);
  });

  test('<<id>> becomes the same PUA char + prepared glyph as the app',
      () {
    final Map<String, List<List<bool>>> sink =
        <String, List<List<bool>>>{};
    final String expanded = expandBakedPlaceholders('Hi<<160>>!', sink);

    expect(expanded.contains('<<'), false);
    expect(expanded.contains('?'), false);
    expect(sink.length, 1, reason: 'one registry entry per resolvable id');
    // Emoji resolver's char scheme: 0xE000 + vector id.
    expect(sink.keys.single, String.fromCharCode(0xE000 + 160));
    final List<List<bool>> glyph = sink.values.single;
    expect(glyph.isNotEmpty, true);
    expect(glyph.any((List<bool> r) => r.any((bool v) => v)), true,
        reason: 'baked rocket must raster real ink');

    // Consumption shape: with the sink registered (as the compute tuple
    // does child-side), a full effect consumes it without '?' fallbacks.
    registerRuntimeEmojiIcons(sink);
    try {
      final PixelText rendered = renderPixelText(expanded);
      expect(_ink(rendered) > 0, true);
      final List<List<List<bool>>> frames =
          fxSinescroll(nFrames: 4, text: expanded);
      expect(frames, hasLength(4));
      bool anyInk = false;
      for (final List<List<bool>> frame in frames) {
        for (final List<bool> row in frame) {
          for (final bool v in row) {
            if (v) anyInk = true;
          }
        }
      }
      expect(anyInk, true);
    } finally {
      registerRuntimeEmojiIcons(<String, List<List<bool>>>{});
    }
  });

    test('MULTI-id line expands char-for-char (user repro: 160+162)', () {
    final Map<String, List<List<bool>>> sink =
        <String, List<List<bool>>>{};
    final String expanded =
        expandBakedPlaceholders('<<160>> <<162>>', sink);
    expect(
        expanded,
        '${String.fromCharCode(0xE000 + 160)} '
        '${String.fromCharCode(0xE000 + 162)}');
    expect(sink.length, 2);
    expect(expanded.trim().isNotEmpty, isTrue,
        reason: 'must NOT look empty - effects treat blank/whitespace '
            'text as "use the default message" (the escaped bug)');
  });

test('pad-seam and out-of-range ids DROP (app parity, no syntax leaks)',
      () {
    final Map<String, List<List<bool>>> sink =
        <String, List<List<bool>>>{};
    // 80 sits inside the reserved 100-id pad seam (never baked);
    // 999/180 are out of the baked set entirely. (id 0 is REAL clipart!)
    expect(expandBakedPlaceholders('A<<80>>B<<999>>C<<180>>D', sink),
        'ABCD');
    expect(sink, isEmpty);
  });

  test('shortcode syntax is dead in the CLI path (E2)', () {
    final Map<String, List<List<bool>>> sink =
        <String, List<List<bool>>>{};
    expect(expandBakedPlaceholders(':rocket:', sink), ':rocket:');
    expect(sink, isEmpty);
    // Raw emoji chars still work — they render via icons7x7, not syntax.
    expect(renderPixelText('\u{1F680}').width, 7);
  });
}

int _ink(PixelText bmp) {
  int n = 0;
  for (final List<bool> row in bmp.rows) {
    for (final bool v in row) {
      if (v) n++;
    }
  }
  return n;
}