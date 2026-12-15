import 'dart:io';

import 'package:badgemagic/badge_animation/generated/fx_fireworks.dart';
import 'package:badgemagic/badge_animation/generated/fx_fireworks_portrait.dart';
import 'package:badgemagic/badge_animation/generated/fx_fishing.dart';
import 'package:badgemagic/badge_animation/generated/fx_flythrough.dart';
import 'package:badgemagic/badge_animation/generated/fx_flythrough2.dart';
import 'package:badgemagic/badge_animation/generated/fx_gum.dart';
import 'package:badgemagic/badge_animation/generated/fx_heart_balloons.dart';
import 'package:badgemagic/badge_animation/generated/fx_invaders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Compare [actual] against the golden [expected] frames pixel-for-pixel.
/// Reports effect id, frame, row, col (expected vs actual) on the first
/// mismatch.
void verifyAgainstGolden(String effectId, List<List<List<bool>>> actual,
    List<List<List<bool>>> expected) {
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
              'expected ${want[row][col]}, actual ${got[row][col]}');
        }
      }
    }
  }
}

/// Decode a golden spritesheet PNG off disk into 11x44 frames.
List<List<List<bool>>> goldenFrames(String relPath) =>
    decodeCustomFxSpritesheet(File(relPath).readAsBytesSync()).frames;

void main() {
  test('fx_fireworks matches Python golden (120 frames)', () {
    verifyAgainstGolden('fireworks', fxFireworks(nFrames: 120),
        goldenFrames('test/fixtures/sprites/fireworks.png'));
  });

  test('fx_fireworks_portrait matches Python golden (120 frames)', () {
    verifyAgainstGolden(
        'fireworks-portrait',
        fxFireworksPortrait(nFrames: 120),
        goldenFrames('test/fixtures/sprites/fireworks-portrait.png'));
  });

  test('fx_fishing matches Python golden (120 frames)', () {
    verifyAgainstGolden('fishing', fxFishing(nFrames: 120),
        goldenFrames('test/fixtures/sprites/fishing.png'));
  });

  test('fx_flythrough matches Python golden (120 frames)', () {
    verifyAgainstGolden('flythrough', fxFlythrough(nFrames: 120),
        goldenFrames('test/fixtures/sprites/flythrough.png'));
  });

  test('fx_flythrough2 matches Python golden (120 frames)', () {
    verifyAgainstGolden('flythrough2', fxFlythrough2(nFrames: 120),
        goldenFrames('test/fixtures/sprites/flythrough2.png'));
  });

  test('fx_gum matches Python golden (120 frames)', () {
    verifyAgainstGolden(
        'gum', fxGum(nFrames: 120), goldenFrames('test/fixtures/sprites/gum.png'));
  });

  test('fx_heart_balloons matches Python golden (120 frames)', () {
    verifyAgainstGolden(
        'heart-balloons',
        fxHeartBalloons(nFrames: 120),
        goldenFrames('test/fixtures/sprites/heart-balloons.png'));
  });

  test('fx_invaders matches Python golden (120 frames)', () {
    verifyAgainstGolden('invaders', fxInvaders(nFrames: 120),
        goldenFrames('test/fixtures/sprites/invaders.png'));
  });
}