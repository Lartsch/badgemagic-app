import 'dart:io';
import 'dart:typed_data';

import 'package:badgemagic/others/converters.dart';
import 'package:badgemagic/others/custom_fx.dart';
import 'package:image/image.dart' as img;

// Test-only spritesheet PNG decoder.
//
// The runtime app no longer bundles any PNGs (`assets/custom_fx/` was
// removed when every effect became a procedural port) — decoding exists
// solely so golden tests can read the Python-produced spritesheets and
// compare them against the Dart generators.
//
// Frame layout: frame i occupies columns `[i*48 .. i*48+44)` of an
// 11-px-high image (4 px firmware padding per frame, always blank).

/// Throws [FormatException] when [pngBytes] is not a valid 11-px-high,
/// 48-aligned spritesheet within the flash budget.
GeneratedCustomFx decodeCustomFxSpritesheet(Uint8List pngBytes) {
  final img.Image? decoded = img.decodeImage(pngBytes);
  if (decoded == null) {
    throw const FormatException('Custom FX: cannot decode spritesheet PNG');
  }
  final img.Image image = decoded;

  if (image.height != customFxHeight) {
    throw FormatException(
        'Custom FX: expected ${customFxHeight}px height, got ${image.height}px');
  }
  if (image.width % customFxFrameStride != 0) {
    throw FormatException(
        'Custom FX: width ${image.width}px is not a multiple of $customFxFrameStride');
  }
  final int frameCount = image.width ~/ customFxFrameStride;
  if (frameCount < 1 || frameCount > customFxMaxFrames) {
    throw FormatException('Custom FX: frame count $frameCount out of range');
  }

  // Full-width grid: rows x (frameCount * 48).
  // 1-bit spritesheets decode as Format.uint1 with luminance on a 0..1
  // scale (ON = 0.299/1.0); 8-bit images stay on the 0..255 scale.
  final bool isBinary = image.format == img.Format.uint1;
  final List<List<int>> fullGrid = List.generate(
    image.height,
    (y) => List.generate(image.width, (x) {
      final num luminance = img.getLuminance(image.getPixel(x, y));
      final bool on = isBinary ? luminance > 0.1 : luminance > 128;
      return on ? 1 : 0;
    }),
  );

  final List<String> segments =
      Converters.convertBitmapToLEDHex(fullGrid, false);

  final int totalBytes =
      customFxHeaderBytes + customFxBytesPerSegment * segments.length;
  if (totalBytes > customFxMaxBytes) {
    throw FormatException(
        'Custom FX: $frameCount frames need $totalBytes bytes (> $customFxMaxBytes)');
  }

  // 44-visible-column frames for preview.
  final List<List<List<bool>>> frames = List.generate(frameCount, (f) {
    final int x0 = f * customFxFrameStride;
    return List.generate(
        image.height,
        (y) => List.generate(customFxFrameStride - 4,
            (x) => fullGrid[y][x0 + x] == 1));
  });

  return GeneratedCustomFx(frames, segments);
}

/// Entry point for decoding on a background isolate (tests that offload).
GeneratedCustomFx decodeCustomFxIsolate(Uint8List pngBytes) =>
    decodeCustomFxSpritesheet(pngBytes);

/// Loads a golden spritesheet off disk (tests run from the project root).
GeneratedCustomFx loadGoldenSpritesheet(String relPath) =>
    decodeCustomFxSpritesheet(File(relPath).readAsBytesSync());