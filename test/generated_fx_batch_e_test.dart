import 'dart:io';

import 'package:badgemagic/badge_animation/generated/fx_radar.dart';
import 'package:badgemagic/badge_animation/generated/fx_rain.dart';
import 'package:badgemagic/badge_animation/generated/fx_rasterbars.dart';
import 'package:badgemagic/badge_animation/generated/fx_raypulse.dart';
import 'package:badgemagic/badge_animation/generated/fx_satellite.dart';
import 'package:badgemagic/badge_animation/generated/fx_signal.dart';
import 'package:badgemagic/badge_animation/generated/fx_splat.dart';
import 'package:badgemagic/badge_animation/generated/fx_starfield.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Batch E: radar, rain, rasterbars, raypulse, satellite, signal, splat,
/// starfield — every frame of the 120-frame Python golden spritesheet,
/// pixel for pixel.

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
  test('fx_radar matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'radar',
      fxRadar(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/radar.png'),
    );
  });

  test('fx_rain matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'rain',
      fxRain(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/rain.png'),
    );
  });

  test('fx_rasterbars matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'rasterbars',
      fxRasterbars(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/rasterbars.png'),
    );
  });

  test('fx_raypulse matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'raypulse',
      fxRaypulse(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/raypulse.png'),
    );
  });

  test('fx_satellite matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'satellite',
      fxSatellite(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/satellite.png'),
    );
  });

  test('fx_signal matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'signal',
      fxSignal(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/signal.png'),
    );
  });

  test('fx_splat matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'splat',
      fxSplat(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/splat.png'),
    );
  });

  test('fx_starfield matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'starfield',
      fxStarfield(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/starfield.png'),
    );
  });
}