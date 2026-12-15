import 'dart:io';

import 'package:badgemagic/badge_animation/generated/fx_pacman.dart';
import 'package:badgemagic/badge_animation/generated/fx_palm.dart';
import 'package:badgemagic/badge_animation/generated/fx_peekaboo.dart';
import 'package:badgemagic/badge_animation/generated/fx_periscope.dart';
import 'package:badgemagic/badge_animation/generated/fx_pong.dart';
import 'package:badgemagic/badge_animation/generated/fx_pulse.dart';
import 'package:badgemagic/badge_animation/generated/fx_pulse2.dart';
import 'package:badgemagic/badge_animation/generated/fx_pulse_portrait.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/spritesheet_decoder.dart';

/// Batch D: pacman, palm, peekaboo, periscope, pong, pulse, pulse2,
/// pulse-portrait — every frame of the 120-frame Python golden spritesheet,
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
  test('fx_pacman matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'pacman',
      fxPacman(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/pacman.png'),
    );
  });

  test('fx_palm matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'palm',
      fxPalm(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/palm.png'),
    );
  });

  test('fx_peekaboo matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'peekaboo',
      fxPeekaboo(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/peekaboo.png'),
    );
  });

  test('fx_periscope matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'periscope',
      fxPeriscope(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/periscope.png'),
    );
  });

  test('fx_pong matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'pong',
      fxPong(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/pong.png'),
    );
  });

  test('fx_pulse matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'pulse',
      fxPulse(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/pulse.png'),
    );
  });

  test('fx_pulse2 matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'pulse2',
      fxPulse2(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/pulse2.png'),
    );
  });

  test('fx_pulse_portrait matches Python golden (120 frames)', () {
    verifyAgainstGolden(
      'pulse-portrait',
      fxPulsePortrait(nFrames: _nFrames),
      goldenFrames('test/fixtures/sprites/pulse-portrait.png'),
    );
  });
}