import 'dart:io';

import 'package:badgemagic/badge_animation/generated/fx_oscilloscope.dart';
import 'package:badgemagic/badge_animation/generated/fx_subwoofer.dart';
import 'package:badgemagic/badge_animation/generated/fx_tank.dart';
import 'package:badgemagic/badge_animation/generated/fx_twister.dart';
import 'package:badgemagic/badge_animation/generated/fx_wavecurl.dart';
import 'package:badgemagic/badge_animation/generated/fx_wipers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Batch F: oscilloscope, subwoofer, tank, twister, wavecurl, wipers —
/// every frame of the 120-frame Python golden spritesheet, pixel for pixel.

/// Local compare helper: reports effect id, frame, row and col of the first
/// mismatch (expected vs actual, 1 = on) before failing.
void verifyAgainstGolden(
  String effectId,
  List<List<List<bool>>> actual,
  List<List<List<bool>>> expected,
) {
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

/// Decode a golden spritesheet (frame i at columns [i*48, i*48+44), 11 rows).
List<List<List<bool>>> goldenFrames(String relPath) =>
    decodeCustomFxSpritesheet(File(relPath).readAsBytesSync()).frames;

const int _nFrames = 120;

void main() {
  test('fx_oscilloscope matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'oscilloscope',
      fxOscilloscope(nFrames: _nFrames, text: null),
      goldenFrames('test/fixtures/sprites/oscilloscope.png'),
    );
  });

  test('fx_subwoofer matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'subwoofer',
      fxSubwoofer(nFrames: _nFrames, text: null),
      goldenFrames('test/fixtures/sprites/subwoofer.png'),
    );
  });

  test('fx_tank matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'tank',
      fxTank(nFrames: _nFrames, text: null),
      goldenFrames('test/fixtures/sprites/tank.png'),
    );
  });

  test('fx_twister matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'twister',
      fxTwister(nFrames: _nFrames, text: null),
      goldenFrames('test/fixtures/sprites/twister.png'),
    );
  });

  test('fx_wavecurl matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'wavecurl',
      fxWavecurl(nFrames: _nFrames, text: null),
      goldenFrames('test/fixtures/sprites/wavecurl.png'),
    );
  });

  test('fx_wipers matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'wipers',
      fxWipers(nFrames: _nFrames, text: null),
      goldenFrames('test/fixtures/sprites/wipers.png'),
    );
  });
}