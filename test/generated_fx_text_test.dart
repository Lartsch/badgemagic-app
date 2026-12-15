import 'dart:io';

import 'package:badgemagic/badge_animation/generated/fx_bounce.dart';
import 'package:badgemagic/badge_animation/generated/fx_marquee.dart';
import 'package:badgemagic/badge_animation/generated/fx_sinescroll.dart';
import 'package:badgemagic/badge_animation/generated/fx_typewriter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Compare [actual] against the golden [expected] frames pixel-for-pixel.
/// On the first mismatch, report effect id, frame, row, col (expected vs
/// actual) and fail.
void verifyAgainstGolden(
    String effectId, List<List<List<bool>>> actual, List<List<List<bool>>> expected) {
  if (actual.length != expected.length) {
    fail('$effectId: frame count ${actual.length} != golden ${expected.length}');
  }
  for (int f = 0; f < expected.length; f++) {
    final List<List<bool>> got = actual[f];
    final List<List<bool>> want = expected[f];
    if (got.length != want.length) {
      fail('$effectId frame $f: row count ${got.length} != golden ${want.length}');
    }
    for (int row = 0; row < want.length; row++) {
      if (got[row].length != want[row].length) {
        fail('$effectId frame $f row $row: col count ${got[row].length} != '
            'golden ${want[row].length}');
      }
      for (int col = 0; col < want[row].length; col++) {
        if (got[row][col] != want[row][col]) {
          fail('$effectId mismatch: frame $f, row $row, col $col — '
              'expected ${want[row][col] ? 1 : 0}, '
              'actual ${got[row][col] ? 1 : 0}');
        }
      }
    }
  }
}

/// Decode a golden PNG into 11x44 frames.
List<List<List<bool>>> goldenFrames(String relPath) =>
    decodeCustomFxSpritesheet(File(relPath).readAsBytesSync()).frames;

void main() {
  // All four text effects are pinned with their Python DEFAULT text
  // (led_badge.py's `text if text else "..."` branch), 120 frames.
  test('fx_sinescroll matches Python golden (120 frames, default text)', () {
    verifyAgainstGolden(
      'sinescroll',
      fxSinescroll(nFrames: 120, text: null),
      goldenFrames('test/fixtures/sprites/sinescroll.png'),
    );
  });

  test('fx_marquee matches Python golden (120 frames, default text)', () {
    verifyAgainstGolden(
      'marquee',
      fxMarquee(nFrames: 120, text: null),
      goldenFrames('test/fixtures/sprites/marquee.png'),
    );
  });

  test('fx_typewriter matches Python golden (120 frames, default text)', () {
    verifyAgainstGolden(
      'typewriter',
      fxTypewriter(nFrames: 120, text: null),
      goldenFrames('test/fixtures/sprites/typewriter.png'),
    );
  });

  test('fx_bounce matches Python golden (120 frames, default text)', () {
    verifyAgainstGolden(
      'bounce',
      fxBounce(nFrames: 120, text: null),
      goldenFrames('test/fixtures/sprites/bounce.png'),
    );
  });
}