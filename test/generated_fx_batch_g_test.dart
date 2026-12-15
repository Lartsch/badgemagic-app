import 'dart:io';
import 'dart:typed_data';

import 'package:badgemagic/badge_animation/generated/fx_boids.dart';
import 'package:badgemagic/badge_animation/generated/fx_equalizer.dart';
import 'package:badgemagic/badge_animation/generated/fx_fire.dart';
import 'package:badgemagic/badge_animation/generated/fx_matrix.dart';
import 'package:badgemagic/badge_animation/generated/fx_raindrops.dart';
import 'package:badgemagic/badge_animation/generated/fx_snake.dart';
import 'package:badgemagic/badge_animation/generated/fx_starfield2.dart';
import 'package:badgemagic/badge_animation/generated/fx_warp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Load a bundled spritesheet asset off disk (tests run from the project root).
Uint8List loadAsset(String relPath) => File(relPath).readAsBytesSync();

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
    decodeCustomFxSpritesheet(loadAsset(relPath)).frames;

void main() {
  const int nFrames = 120;

  test('fx_boids matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_boids',
      fxBoids(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/boids.png'),
    );
  });

  test('fx_equalizer matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_equalizer',
      fxEqualizer(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/equalizer.png'),
    );
  });

  test('fx_fire matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_fire',
      fxFire(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/fire.png'),
    );
  });

  test('fx_matrix matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_matrix',
      fxMatrix(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/matrix.png'),
    );
  });

  test('fx_raindrops matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_raindrops',
      fxRaindrops(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/raindrops.png'),
    );
  });

  test('fx_snake matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_snake',
      fxSnake(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/snake.png'),
    );
  });

  test('fx_starfield2 matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_starfield2',
      fxStarfield2(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/starfield2.png'),
    );
  });

  test('fx_warp matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_warp',
      fxWarp(nFrames: nFrames),
      goldenFrames('test/fixtures/sprites/warp.png'),
    );
  });
}