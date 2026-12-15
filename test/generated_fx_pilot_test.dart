import 'dart:io';
import 'dart:typed_data';

import 'package:badgemagic/badge_animation/generated/fx_heartbeat.dart';
import 'package:badgemagic/badge_animation/generated/fx_plasma.dart';
import 'package:badgemagic/badge_animation/generated/fx_tunnel.dart';
import 'package:badgemagic/badge_animation/generated/fx_wave.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Load a bundled spritesheet asset off disk (tests run from the project root).
Uint8List loadAsset(String relPath) => File(relPath).readAsBytesSync();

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
              'expected ${want[row][col]} (1=on), '
              'actual ${got[row][col]} (1=on)');
        }
      }
    }
  }
}

/// Decode a golden PNG into 11x44 frames.
List<List<List<bool>>> goldenFrames(String relPath) =>
    decodeCustomFxSpritesheet(loadAsset(relPath)).frames;

void main() {
  test('fx_plasma matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_plasma',
      fxPlasma(nFrames: 120),
      goldenFrames('test/fixtures/sprites/plasma.png'),
    );
  });

  test('fx_wave matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_wave',
      fxWave(nFrames: 120),
      goldenFrames('test/fixtures/sprites/wave.png'),
    );
  });

  test('fx_tunnel matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_tunnel',
      fxTunnel(nFrames: 120),
      goldenFrames('test/fixtures/sprites/tunnel.png'),
    );
  });

  test('fx_heartbeat matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'fx_heartbeat',
      fxHeartbeat(nFrames: 120),
      goldenFrames('test/fixtures/sprites/heartbeat.png'),
    );
  });
}