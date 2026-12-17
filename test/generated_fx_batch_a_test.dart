import 'dart:io';

import 'package:badge_fx/fx_boing.dart';
import 'package:badge_fx/fx_breakout.dart';
import 'package:badge_fx/fx_cat_mouse.dart';
import 'package:badge_fx/fx_coffee.dart';
import 'package:badge_fx/fx_creeper.dart';
import 'package:badge_fx/fx_cylon.dart';
import 'package:badge_fx/fx_diver.dart';
import 'package:badge_fx/fx_dna.dart';
import 'package:badge_fx/fx_drive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Load a bundled spritesheet asset off disk (tests run from the project root).
List<List<List<bool>>> goldenFrames(String effectId) =>
    decodeCustomFxSpritesheet(File('test/fixtures/sprites/$effectId').readAsBytesSync())
        .frames;

/// Compare [actual] against the golden [expected] frames pixel-for-pixel.
/// On the first mismatch, report effect id, frame, row, col (expected vs
/// actual) and fail.
void verifyAgainstGolden(
    String effectId,
    List<List<List<bool>>> actual,
    List<List<List<bool>>> expected) {
  expect(actual.length, expected.length,
      reason: '$effectId: frame count mismatch');
  for (int f = 0; f < expected.length; f++) {
    final List<List<bool>> got = actual[f];
    final List<List<bool>> want = expected[f];
    expect(got.length, want.length,
        reason: '$effectId frame $f: row count mismatch');
    for (int row = 0; row < want.length; row++) {
      expect(got[row].length, want[row].length,
          reason: '$effectId frame $f row $row: col count mismatch');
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

void main() {
  group('generated fxs (batch A) match golden fixtures (120 frames)', () {
    test('fx_boing matches test/fixtures/sprites/boing.png', () {
      verifyAgainstGolden('boing', fxBoing(nFrames: 120),
          goldenFrames('boing.png'));
    });

    test('fx_breakout matches test/fixtures/sprites/breakout.png', () {
      verifyAgainstGolden('breakout', fxBreakout(nFrames: 120),
          goldenFrames('breakout.png'));
    });

    test('fx_cat_mouse matches test/fixtures/sprites/cat-mouse.png', () {
      verifyAgainstGolden('cat_mouse', fxCatMouse(nFrames: 120),
          goldenFrames('cat-mouse.png'));
    });

    test('fx_coffee matches test/fixtures/sprites/coffee.png', () {
      verifyAgainstGolden('coffee', fxCoffee(nFrames: 120),
          goldenFrames('coffee.png'));
    });

    test('fx_creeper matches test/fixtures/sprites/creeper.png', () {
      verifyAgainstGolden('creeper', fxCreeper(nFrames: 120),
          goldenFrames('creeper.png'));
    });

    test('fx_cylon matches test/fixtures/sprites/cylon.png', () {
      verifyAgainstGolden('cylon', fxCylon(nFrames: 120),
          goldenFrames('cylon.png'));
    });

    test('fx_diver matches test/fixtures/sprites/diver.png', () {
      verifyAgainstGolden('diver', fxDiver(nFrames: 120),
          goldenFrames('diver.png'));
    });

    test('fx_dna matches test/fixtures/sprites/dna.png', () {
      verifyAgainstGolden('dna', fxDna(nFrames: 120),
          goldenFrames('dna.png'));
    });

    test('fx_drive matches test/fixtures/sprites/drive.png', () {
      verifyAgainstGolden('drive', fxDrive(nFrames: 120),
          goldenFrames('drive.png'));
    });
  });
}