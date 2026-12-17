import 'dart:io';
import 'dart:typed_data';

import 'package:badgemagic/others/custom_fx.dart';
import 'package:led_badge_cli/flash_buffer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/spritesheet_decoder.dart';

/// Byte-parity of the NATIVE flash buffer against the upstream python
/// implementation (`lednamebadge.py::LedNameBadge.header` +
/// `SimpleTextAndIcons.bitmap_img`), generated with a pinned date into
/// `test/fixtures/native_flash_reference.txt`.
///
/// Payload side: decoding a golden and packing it reproduces `bitmap_img`
/// byte-for-byte (proven separately in custom_fx_test), so this test pins
/// header fields, per-slot lengths/speeds/modes, the 64-byte padding and
/// the total assembly for single- and multi-slot buffers.
void main() {
  final String raw =
      File('test/fixtures/native_flash_reference.txt').readAsStringSync();
  String hexOf(String key) => raw
      .split('\n')
      .firstWhere((l) => l.startsWith('$key='))
      .substring(key.length + 1);
  int lenOf(String key) => int.parse(raw
      .split('\n')
      .firstWhere((l) => l.startsWith('${key}_len='))
      .split('=')
      .last);

  final DateTime pinned = DateTime(2026, 1, 1, 12, 34, 56);

  /// Payload source for `payloadOf`. NOTE: `marquee` here is the PINNED
  /// python-era payload (`custom-animations/previews/png/marquee.png`) that
  /// `native_flash_reference.txt` was generated from — the marquee EFFECT
  /// has since been removed from the catalog (stock app features cover it),
  /// but this sprite survives as pure test data because every reference
  /// byte is tied to it.
  Uint8List payloadOf(String golden, {int? byteCols}) {
    final GeneratedCustomFx sheet = decodeCustomFxSpritesheet(
        File('test/fixtures/sprites/$golden.png').readAsBytesSync());
    Uint8List bytes = hexSegmentsToBytes(sheet.hexSegments);
    if (byteCols != null) bytes = bytes.sublist(0, 11 * byteCols);
    return bytes;
  }

  String bufHex(List<int> b) =>
      b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  group('native flash buffer == python lednamebadge buffer', () {
    test('case1: single slot, marquee, speed 8, mode 5', () {
      final buf = buildFlashBuffer(
        slotPayloads: [payloadOf('marquee')],
        speeds: [8],
        modes: [5],
        date: pinned,
      );
      expect(buf.length, lenOf('case1_single_slot_marquee_speed8'));
      expect(bufHex(buf), hexOf('case1'));
    });

    test('case2: two slots (100 byte-columns each), speeds 8/6', () {
      final buf = buildFlashBuffer(
        slotPayloads: [
          payloadOf('marquee', byteCols: 100),
          payloadOf('plasma', byteCols: 100),
        ],
        speeds: [8, 6],
        modes: [5, 5],
        date: pinned,
      );
      expect(buf.length, lenOf('case2_two_slots_100cols_speeds8_6'));
      expect(bufHex(buf), hexOf('case2'));
    });

    test('case3: brightness 75 quantisation + speed 3', () {
      final buf = buildFlashBuffer(
        slotPayloads: [payloadOf('marquee')],
        speeds: [3],
        modes: [5],
        brightness: 75,
        date: pinned,
      );
      expect(buf.length, lenOf('case3_bright75_speed3'));
      expect(bufHex(buf), hexOf('case3'));
    });

    test('buffers are 64-byte aligned and refuse > 8 KB', () {
      final buf = buildFlashBuffer(
        slotPayloads: [payloadOf('marquee')],
        speeds: [8],
        modes: [5],
        date: pinned,
      );
      expect(buf.length % 64, 0);
      expect(() => buildFlashBuffer(
            slotPayloads: [
              payloadOf('marquee'),
              payloadOf('plasma'),
            ],
            speeds: [8, 8],
            modes: [5, 5],
            date: pinned,
          ), throwsA(isA<FlashBudgetExceeded>()));
    });
  });
}