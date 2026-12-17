import 'generated_fx.dart';
import 'pixel_text.dart';

/// Generation + packing helpers for custom animations (custom-fx).
///
/// Every effect is generated procedurally in-app by the ported
/// local generators (see `generatedFxRegistry`); nothing is
/// decoded from bundled assets anymore. Mirroring the original design's
/// dispatch line
///
///     frames = fn(frames_per_effect, text=clamp_text_for_effect(name, text))
///
/// [generateFxFrames] applies the text clamp at the dispatch layer before
/// invoking a generator — the two products of a generation are:
///  * [GeneratedCustomFx.frames]      - 44-wide frames, for on-screen preview
///  * [GeneratedCustomFx.hexSegments] - 48-px-stride padding baked in and
///    packed into byte-columns. The 4 right-hand pad columns make the
///    width (48 % 8 == 0) a pass-through in
///    [Converters.convertBitmapToLEDHex], which keeps the bytes identical
///    to the Python reference packer `lednamebadge.bitmap_img`.

/// Pixel stride of one frame slot (44 visible LED columns + 4 columns of
/// firmware padding) — also the golden-spritesheet frame stride.
const int customFxFrameStride = 48;

const int customFxHeight = 11;

/// Hardware slot budget: the mascot `wang` header allows at most 8192 bytes
/// total (64-byte header + 66 bytes per frame), i.e. 123 frames.
const int customFxMaxFrames = 123;
const int customFxHeaderBytes = 64;
const int customFxMaxBytes = 8192;
const int customFxBytesPerSegment = 11; // 11 rows, one byte each per 8-px column

/// Preview playback interval (ms) per badge speed 1..8, matching the
/// hardware frame rates documented in led-name-badge-ls32/doc/instructions.txt
/// (1.2, 1.3, 2.0, 2.4, 2.8, 4.5, 7.5, 15 fps).
const List<int> _customFxPreviewIntervalsMs = <int>[
  833,
  769,
  500,
  417,
  357,
  222,
  133,
  67,
];

/// Preview interval that mirrors how fast the badge itself would play this
/// effect at its default speed.
int customFxPreviewIntervalMs(int badgeSpeed) =>
    _customFxPreviewIntervalsMs[(badgeSpeed.clamp(1, 8) - 1)];

class GeneratedCustomFx {
  /// Frames sized for the on-screen badge (11 x 44).
  final List<List<List<bool>>> frames;

  /// Packed byte-columns (48 px per frame) to be sent as a single
  /// Mode.animation message.
  final List<String> hexSegments;

  const GeneratedCustomFx(this.frames, this.hexSegments);

  int get frameCount => frames.length;
}

/// The dispatch call every effect goes through before rendering:
/// `fn(n_frames, text=clamp_text_for_effect(name, text))`. Top-level so it
/// can run on a background isolate. Empty text maps to `null` — mirroring
/// Python's `text if text else default` fallthrough — so an effect with no
/// typed text renders its built-in default.
///
/// The optional 4th record field carries the app's runtime emoji glyph
/// registry: `compute` runs this on a CHILD ISOLATE where top-level state
/// starts empty, so clipart glyphs resolved on the main isolate must ride
/// along here or every runtime glyph would fall back to `?`.
List<List<List<bool>>> generateFxFrames(
    (String id, String? text, int frames,
            Map<String, List<List<bool>>> glyphs)
        request) {
  if (request.$4.isNotEmpty) {
    registerRuntimeEmojiIcons(request.$4);
  }
  final String id = request.$1;
  final FxGenerator? generator = generatedFxRegistry[id];
  if (generator == null) {
    throw StateError('no generated port for custom fx "$id"');
  }
  final String? text =
      request.$2 == null || request.$2!.trim().isEmpty ? null : request.$2;
  return generator(
    nFrames: request.$3,
    text: clampTextForEffect(id, text),
  );
}

// ------------------------------------------------------------------
// Byte packing shared with the app: extracted verbatim from the app's
// Converters.convertBitmapToLEDHex - static, argument-only, Flutter-free.
// ------------------------------------------------------------------

List<String> convertBitmapToLEDHex(List<List<int>> image, bool trim) {
  int height = image.length;
  int width = image.isNotEmpty ? image[0].length : 0;

  int finalSum = 0;

  for (int j = 0; j < width; j++) {
    int sum = 0;
    for (int i = 0; i < height; i++) {
      sum += image[i][j];
    }
    if (sum == 0 && trim) {
      for (int i = 0; i < height; i++) {
        image[i][j] = -1;
      }
    } else {
      finalSum += j;
      break;
    }
  }

  for (int j = width - 1; j >= 0; j--) {
    int sum = 0;
    for (int i = 0; i < height; i++) {
      sum += image[i][j];
    }
    if (sum == 0 && trim) {
      for (int i = 0; i < height; i++) {
        image[i][j] = -1;
      }
    } else {
      finalSum += (height - j - 1);
      break;
    }
  }

  int diff = 0;
  if ((height - finalSum) % 8 > 0) {
    diff = 8 - (height - finalSum) % 8;
  }

  int rOff = (diff / 2).floor();
  int lOff = (diff / 2).ceil();

  List<List<int>> list =
      List.generate(height, (i) => List.filled(width + rOff + lOff, 0));

  for (int i = 0; i < height; i++) {
    int k = 0;
    for (int j = 0; j < rOff; j++) {
      list[i][k++] = 0;
    }
    for (int j = 0; j < width; j++) {
      if (image[i][j] != -1) {
        list[i][k++] = image[i][j];
      }
    }
    for (int j = 0; j < lOff; j++) {
      list[i][k++] = 0;
    }
  }

  List<String> allHexs = [];
  for (int i = 0; i < list[0].length ~/ 8; i++) {
    StringBuffer lineHex = StringBuffer();

    for (int k = 0; k < height; k++) {
      StringBuffer stBuilder = StringBuffer();

      for (int j = i * 8; j < i * 8 + 8; j++) {
        stBuilder.write(list[k][j]);
      }

      String hex = int.parse(stBuilder.toString(), radix: 2)
          .toRadixString(16)
          .padLeft(2, '0');
      lineHex.write(hex);
    }

    allHexs.add(lineHex.toString());
  }
  return allHexs;
}

/// Rotates a single frame 180° (both axes reversed) — identical to the
/// generator script's `--rotate-180` flash option.
List<List<bool>> rotateFxFrame(List<List<bool>> frame) {
  final int rows = frame.length;
  final int cols = rows > 0 ? frame[0].length : 0;
  return [
    for (int y = rows - 1; y >= 0; y--)
      [for (int x = cols - 1; x >= 0; x--) frame[y][x]],
  ];
}

/// Rotates every frame of an effect 180°.
List<List<List<bool>>> rotateFxFrames(List<List<List<bool>>> frames) =>
    frames.map(rotateFxFrame).toList();

/// Packs 44-wide frames into the transfer byte-columns: each frame is
/// padded to the 48 px stride with 4 blank right-hand columns (the
/// generator's spritesheet layout), so the bytes match `bitmap_img`.
List<String> packCustomFxHex(List<List<List<bool>>> frames) {
  final List<String> segments = [];
  for (final frame in frames) {
    final List<List<int>> wide = [
      for (final row in frame)
        [...row.map((on) => on ? 1 : 0), 0, 0, 0, 0],
    ];
    segments.addAll(convertBitmapToLEDHex(wide, false));
  }
  return segments;
}
