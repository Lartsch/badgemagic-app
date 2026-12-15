import 'dart:io';

import 'package:badgemagic/badge_animation/generated/fx_beam.dart';
import 'package:badgemagic/badge_animation/generated/fx_life.dart';
import 'package:badgemagic/badge_animation/generated/fx_rocket.dart';
import 'package:badgemagic/badge_animation/generated/fx_ufo.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/spritesheet_decoder.dart';

/// Compare [actual] against the golden [expected] frames pixel-for-pixel.
/// Reports effect id, frame, row, col (expected vs actual) on the first
/// mismatch and fails.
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
  const int nFrames = 120;

  test('fx_life matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_life',
      fxLife(nFrames: nFrames, text: null),
      goldenFrames('test/fixtures/sprites/life.png'),
    );
  });

  test('fx_rocket matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_rocket',
      fxRocket(nFrames: nFrames, text: null),
      goldenFrames('test/fixtures/sprites/rocket.png'),
    );
  });

  test('fx_beam matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_beam',
      fxBeam(nFrames: nFrames, text: null),
      goldenFrames('test/fixtures/sprites/beam.png'),
    );
  });

  test('fx_ufo matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_ufo',
      fxUfo(nFrames: nFrames, text: null),
      goldenFrames('test/fixtures/sprites/ufo.png'),
    );
  });
}