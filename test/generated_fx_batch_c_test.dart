import 'dart:io';
import 'dart:typed_data';

import 'package:badge_fx/fx_jelly.dart';
import 'package:badge_fx/fx_joint.dart';
import 'package:badge_fx/fx_lavalamp.dart';
import 'package:badge_fx/fx_lissajous.dart';
import 'package:badge_fx/fx_live.dart';
import 'package:badge_fx/fx_metaballs.dart';
import 'package:badge_fx/fx_moody.dart';
import 'package:badge_fx/fx_moon.dart';
import 'package:badge_fx/fx_newton.dart';
import 'package:badge_fx/fx_newton_big.dart';
import 'package:badge_fx/fx_nyan_cat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Load a bundled spritesheet asset off disk (tests run from the project root).
Uint8List loadAsset(String relPath) => File(relPath).readAsBytesSync();

/// Decode a golden PNG into 11x44 frames (frame i at columns [i*48, i*48+44)).
List<List<List<bool>>> goldenFrames(String relPath) =>
    decodeCustomFxSpritesheet(loadAsset(relPath)).frames;

/// Compare [actual] against the golden [expected] frames pixel-for-pixel.
/// On the first mismatch, report effect id, frame, row, col (expected vs
/// actual) and fail.
void verifyAgainstGolden(String effectId,
    List<List<List<bool>>> actual, List<List<List<bool>>> expected) {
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

/// Which golden spritesheets belong to each effect id in batch C:
/// jelly, joint, lavalamp, lissajous, live, metaballs, moody, moon,
/// newton, nyan-cat.

void main() {
  const int n = 120;

  test('fx_jelly matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_jelly',
      fxJelly(nFrames: n),
      goldenFrames('test/fixtures/sprites/jelly.png'),
    );
  });

  test('fx_joint matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_joint',
      fxJoint(nFrames: n),
      goldenFrames('test/fixtures/sprites/joint.png'),
    );
  });

  test('fx_lavalamp matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_lavalamp',
      fxLavalamp(nFrames: n),
      goldenFrames('test/fixtures/sprites/lavalamp.png'),
    );
  });

  test('fx_lissajous matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_lissajous',
      fxLissajous(nFrames: n),
      goldenFrames('test/fixtures/sprites/lissajous.png'),
    );
  });

  test('fx_live matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_live',
      fxLive(nFrames: n),
      goldenFrames('test/fixtures/sprites/live.png'),
    );
  });

  test('fx_metaballs matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_metaballs',
      fxMetaballs(nFrames: n),
      goldenFrames('test/fixtures/sprites/metaballs.png'),
    );
  });

  test('fx_moody matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_moody',
      fxMoody(nFrames: n),
      goldenFrames('test/fixtures/sprites/moody.png'),
    );
  });

  test('fx_moon matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_moon',
      fxMoon(nFrames: n),
      goldenFrames('test/fixtures/sprites/moon.png'),
    );
  });

  test('fx_newton matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_newton',
      fxNewton(nFrames: n),
      goldenFrames('test/fixtures/sprites/newton.png'),
    );
  });

  test('fx_newton_big matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_newton_big',
      fxNewtonBig(nFrames: n),
      goldenFrames('test/fixtures/sprites/newton-big.png'),
    );
  });

  test('fx_nyan_cat matches golden fixtures (120 frames)', () {
    verifyAgainstGolden(
      'fx_nyan_cat',
      fxNyanCat(nFrames: n),
      goldenFrames('test/fixtures/sprites/nyan-cat.png'),
    );
  });
}