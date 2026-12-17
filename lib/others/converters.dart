import 'dart:typed_data';
import 'package:badge_fx/custom_fx.dart' as badge_fx;
import 'dart:ui' as ui;

import 'package:badgemagic/others/byte_array_utils.dart';
import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/clipart_image_processor.dart';
import 'package:badgemagic/others/data_to_bytearray_converter.dart';
import 'package:badgemagic/others/file_helper.dart';
import 'package:badgemagic/others/image_utils.dart';
import 'package:badgemagic/providers/font_provider.dart';
import 'package:badgemagic/providers/inline_image_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

String getFontKey(
    String fontFamily, double fontSize, FontWeight weight, bool italic) {
  return '$fontFamily-${fontSize.round()}-${weight.value}-$italic';
}

/// One whole `<<id>>` placeholder, ANY digit count (the old code sniffed
/// exactly 6 chars, which garbled 3+ digit ids). Anchored: a lone `<`
/// must fall through to plain text.
final RegExp _inlinePlaceholder = RegExp(r'^<<(\d{1,4})>>');

class Converters {
  InlineImageProvider controllerData =
      GetIt.instance.get<InlineImageProvider>();
  DataToByteArrayConverter converter = DataToByteArrayConverter();
  ImageUtils imageUtils = ImageUtils();
  FileHelper fileHelper = FileHelper();

  static final Map<String, List<List<bool>>> _characterCache = {};

  /// 7x7 int matrix for a pixel-emoji menu id (empty when out of range) -
  /// feeds the same `_buildClipartMatrix` path as vector clipart, so
  /// height normalization/margins apply identically.
  static List<List<int>> _pixelEmojiMatrix(int index) {
    final int i = index - pixelEmojiIdBase;
    if (i < 0 || i >= pixelEmojiChars.length) return <List<int>>[];
    final List<int>? icon = icons7x7[pixelEmojiChars[i]];
    if (icon == null) return <List<int>>[];
    return <List<int>>[
      for (int r = 0; r < 7; r++)
        <int>[for (int c = 0; c < 7; c++) (icon[r] >> (6 - c)) & 1],
    ];
  }

  List<List<int>> _buildClipartMatrix(List<List<int>> imageData) {
    imageData = ClipartImageProcessor.normalizeClipartHeight(imageData);
    imageData = ClipartImageProcessor.trimEmptyPadding(imageData);
    if (imageData.isEmpty) return const [];
    return ClipartImageProcessor.addClipartSideMargins(imageData);
  }

  List<List<bool>> _charCodeToBoolMatrix(String hex) {
    return List.generate(11, (r) {
      final byte = int.parse(hex.substring(r * 2, r * 2 + 2), radix: 16);
      return List.generate(8, (c) => ((byte >> (7 - c)) & 1) == 1);
    });
  }

  /// Our own `Pixel 5x7` font as an 11-row char matrix: decode through
  /// `renderPixelText` — the very table the `[T]` animations use, so stock
  /// and custom animations agree pixel-for-pixel — and centre the 7-row
  /// glyph at rows 2..8 of the panel canvas (the effects' text band).
  /// One trailing spacer column keeps character spacing identical to
  /// `_trimAndPadCharMatrix`'s convention.
  List<List<bool>> _pixelFontCharMatrix(String char) {
    final PixelText px = renderPixelText(char);
    return List<List<bool>>.generate(11, (int row) {
      final int src = row - 2;
      final bool inBand = src >= 0 && src < px.rows.length;
      return List<bool>.generate(px.width + 1,
          (int c) => c < px.width && inBand && px.rows[src][c]);
    });
  }

  /// Rasterises ONE character in the currently-selected font through the
  /// same TextPainter pipeline stock animations use (cache-shared), then
  /// trims it exactly like every other char matrix. Lets EmojiTextResolver
  /// hand an exact charset to the `[T]` effects' glyph registry.
  Future<List<List<bool>>> renderSelectedFontGlyph(String char) async {
    final bool hasDescender = "ypgqj".contains(char);
    final Map<String, dynamic> data = await renderTextToMatrix(
      char,
      GetIt.instance<FontProvider>().selectedTextStyle,
      rows: 11,
      hasDescender: hasDescender,
    );
    return _trimAndPadCharMatrix(data['matrix'] as List<List<bool>>);
  }

  List<List<bool>> _trimAndPadCharMatrix(List<List<bool>> matrix) {
    if (matrix.isEmpty || matrix[0].isEmpty) return matrix;
    final int height = matrix.length;
    final int width = matrix[0].length;
    int left = 0;
    while (left < width) {
      bool inked = false;
      for (int r = 0; r < height; r++) {
        if (matrix[r][left]) {
          inked = true;
          break;
        }
      }
      if (inked) break;
      left++;
    }
    if (left == width) {
      return List.generate(height, (_) => List.filled(3, false));
    }
    int right = width - 1;
    while (right > left) {
      bool inked = false;
      for (int r = 0; r < height; r++) {
        if (matrix[r][right]) {
          inked = true;
          break;
        }
      }
      if (inked) break;
      right--;
    }
    return List.generate(
        height, (r) => [...matrix[r].sublist(left, right + 1), false]);
  }

  List<String> _matrixToHex(List<List<bool>> matrix) {
    return List.generate(matrix.length, (i) {
      final binary = matrix[i].map((b) => b ? '1' : '0').join();
      return int.parse(binary, radix: 2).toRadixString(16).padLeft(2, '0');
    });
  }

  Future<Map<String, dynamic>> renderTextToMatrix(
    String message,
    TextStyle textStyle, {
    int rows = 11,
    required bool hasDescender, // for characters like j, g, p, q, y
  }) async {
    final fontKey = getFontKey(
      textStyle.fontFamily ?? 'default',
      textStyle.fontSize ?? 14.0,
      textStyle.fontWeight ?? FontWeight.normal,
      textStyle.fontStyle == FontStyle.italic,
    );
    final cacheKey = '$fontKey-$message';

    if (_characterCache.containsKey(cacheKey)) {
      return {
        'matrix': _characterCache[cacheKey]!,
      };
    }

    int cols = 1;
    int scale = 1;
    TextPainter widthCheckPainter = TextPainter(
      text: TextSpan(
        text: message,
        style: textStyle.copyWith(
            color: Colors.black, fontSize: (textStyle.fontSize ?? 14) * scale),
      ),
      textDirection: TextDirection.ltr,
    );
    widthCheckPainter.layout();
    final rawWidth = widthCheckPainter.width;

    final actualCols = (rawWidth / scale).ceil().clamp(1, 16);

    cols = actualCols;

    final int width = cols * scale;
    final int height = rows * scale;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(
        recorder, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));

    final Paint bgPaint = Paint()..color = Colors.white;
    canvas.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), bgPaint);

    final TextPainter textPainter = TextPainter(
      text: TextSpan(
        text: message,
        style: textStyle.copyWith(
            color: Colors.black, fontSize: (textStyle.fontSize ?? 14) * scale),
      ),
      textDirection: TextDirection.ltr,
    );

    textPainter.layout(maxWidth: width.toDouble());
    Offset offset;
    if (hasDescender) {
      final baselinePosition = height - 2;
      offset = Offset(
        0,
        baselinePosition -
            textPainter
                .computeDistanceToActualBaseline(TextBaseline.alphabetic),
      );
    } else {
      offset = Offset(
        0,
        (height - 1) -
            textPainter
                .computeDistanceToActualBaseline(TextBaseline.alphabetic),
      );
    }

    textPainter.paint(canvas, offset);

    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(width, height);
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.rawRgba);

    if (byteData == null) {
      throw Exception("Failed to convert image to byte data.");
    }
    final Uint8List data = byteData.buffer.asUint8List();

    List<List<bool>> matrix =
        List.generate(rows, (_) => List.generate(cols, (_) => false));
    for (int row = 0; row < rows; row++) {
      for (int col = 0; col < cols; col++) {
        final int pixelIndex = (row * width + col) * 4;

        if (pixelIndex + 3 < data.length) {
          final int r = data[pixelIndex];
          final int g = data[pixelIndex + 1];
          final int b = data[pixelIndex + 2];
          final int brightness = ((r + g + b) / 3).round();

          matrix[row][col] = brightness < 128;
        }
      }
    }

    _characterCache[cacheKey] = matrix;
    return {'matrix': matrix};
  }

  Future<List<String>> _processCustomFontMessage(
      String text, TextStyle style) async {
    try {
      List<Map<String, dynamic>> segments = [];
      String currentText = '';
      int i = 0;
      while (i < text.length) {
        if (text[i] == '<') {
          final Match? ph = _inlinePlaceholder.firstMatch(text.substring(i));
          if (ph == null) {
            currentText += text[i];
            i++;
          } else {
            if (currentText.isNotEmpty) {
              segments.add({'type': 'text', 'content': currentText});
              currentText = '';
            }
            segments.add({
              'type': 'image',
              'index': int.parse(ph.group(1)!),
            });
            i += ph.end;
          }
        } else if (text[i] == '|') {
          if (currentText.trim().isNotEmpty) {
            segments.add({'type': 'text', 'content': currentText.trim()});
            currentText = '';
          }
          segments.add({'type': 'frame_break'});
          i++;
        } else {
          currentText += text[i];
          i++;
        }
      }
      if (currentText.isNotEmpty) {
        String content = text.contains('|') ? currentText.trim() : currentText;
        if (content.isNotEmpty) {
          segments.add({'type': 'text', 'content': content});
        }
      }

      final bool hasFrameBreak =
          segments.any((s) => s['type'] == 'frame_break');
      // `Pixel 5x7` (our own font in the selector) skips TextPainter: its
      // glyphs come from the same badge_fx table the `[T]` animations use.
      final bool usePixelFont =
          GetIt.instance<FontProvider>().selectedFont == pixel5x7Font;
      List<List<bool>> combinedMatrix = List.generate(11, (_) => []);
      int frameStartCol = 0;

      for (var segment in segments) {
        if (segment['type'] == 'frame_break') {
          _padMatrixToNextFrame(combinedMatrix);
          frameStartCol = combinedMatrix[0].length;
        } else if (segment['type'] == 'text') {
          String text = segment['content'];
          for (int i = 0; i < text.length; i++) {
            String char = text[i];
            List<List<bool>> charMatrix;
            if (usePixelFont) {
              // Our own 5x7 table: decode exactly like the `[T]` effects
              // do, centred into the 11-row panel canvas.
              charMatrix = _pixelFontCharMatrix(char);
            } else {
              bool hasDescender = "ypgqj".contains(char);
              final matrixData = await renderTextToMatrix(char, style,
                  rows: 11, hasDescender: hasDescender);
              charMatrix = _trimAndPadCharMatrix(matrixData['matrix']);
            }
            final charWidth = charMatrix.isNotEmpty ? charMatrix[0].length : 0;
            if (hasFrameBreak &&
                combinedMatrix[0].length - frameStartCol + charWidth > 44) {
              _padMatrixToNextFrame(combinedMatrix);
              frameStartCol = combinedMatrix[0].length;
            }
            for (int row = 0; row < 11; row++) {
              combinedMatrix[row].addAll(charMatrix[row]);
            }
          }
        } else if (segment['type'] == 'image') {
          int index = segment['index'];
          List<List<int>> imageData;
          if (index >= pixelEmojiIdBase) {
            // Pixel-emoji menu id -> baked 7x7 glyph on the shared path.
            imageData = _pixelEmojiMatrix(index);
            if (imageData.isEmpty) continue;
          } else {
            // Value semantics — the SAME lookup the input bar's InlineImage
            // does (insertInlineImage writes `key` / `key[1]`, never a
            // positional ordinal), so what you see is what converts.
            final Object key = controllerData.imageCache.keys.firstWhere(
              (Object k) =>
                  k == index ||
                  (k is List && k.length > 1 && k[1] == index),
              orElse: () => index,
            );
            if (key is List) {
              String filename = key[0] as String;
              final List<dynamic>? decodedData =
                  await fileHelper.readFromFile(filename);
              if (decodedData == null) continue; // file gone: drop
              final List<List<dynamic>> image =
                  decodedData.cast<List<dynamic>>();
              imageData = image.map((list) => list.cast<int>()).toList();
            } else if (index >= 0 && index < controllerData.vectors.length) {
              imageData = await imageUtils
                  .generateLedHexMatrix(controllerData.vectors[index]);
            } else {
              // Stale/unknown id (deleted clipart): drop, don't crash.
              continue;
            }
          }
          final clipartMatrix = _buildClipartMatrix(imageData);
          if (clipartMatrix.isEmpty) continue;
          for (int row = 0; row < 11; row++) {
            combinedMatrix[row].addAll(clipartMatrix[row].map((v) => v == 1));
          }
        }
      }

      if (hasFrameBreak) {
        _padMatrixToNextFrame(combinedMatrix);
      }

      int totalColumns =
          combinedMatrix.isNotEmpty ? combinedMatrix[0].length : 0;
      if (totalColumns % 8 != 0) {
        int paddingNeeded = 8 - (totalColumns % 8);
        final padding = List.filled(paddingNeeded, false);
        for (var row in combinedMatrix) {
          row.addAll(padding);
        }
      }

      List<String> allHexStrings = [];
      int segmentsCount =
          combinedMatrix.isNotEmpty ? combinedMatrix[0].length ~/ 8 : 0;

      for (int seg = 0; seg < segmentsCount; seg++) {
        final startCol = seg * 8;
        final endCol = startCol + 8;
        final segmentMatrix = List.generate(
            11, (row) => combinedMatrix[row].sublist(startCol, endCol));

        final List<String> hexBytes = _matrixToHex(segmentMatrix);
        final String segmentHex = hexBytes.join();
        allHexStrings.add(segmentHex);
      }

      return allHexStrings;
    } catch (e, stacktrace) {
      logger.e("Error processing custom font message",
          error: e, stackTrace: stacktrace);
      return [];
    }
  }

  Future<List<String>> messageTohex(String message, bool isInverted) async {
    if (message.isEmpty) return [];

    final fontProvider = GetIt.instance<FontProvider>();
    final usingCustomFont = fontProvider.selectedFont != null;

    List<String> hexStrings = usingCustomFont
        ? await _processCustomFontMessage(
            message, fontProvider.selectedTextStyle)
        : await _processDefaultFont(message);

    if (isInverted) {
      return _processInversion(hexStrings);
    }

    return hexStrings;
  }

  void _padMatrixToNextFrame(
    List<List<bool>> combinedMatrix, {
    int badgeScreenWidth = 48,
  }) {
    if (combinedMatrix.isEmpty) return;
    final currentWidth = combinedMatrix[0].length;

    int paddingNeeded;
    if (currentWidth == 0) {
      paddingNeeded = badgeScreenWidth;
    } else if (currentWidth % badgeScreenWidth == 0) {
      paddingNeeded = 0;
    } else {
      paddingNeeded = badgeScreenWidth - (currentWidth % badgeScreenWidth);
    }
    if (paddingNeeded == 0) return;

    final emptyCol = List<bool>.filled(11, false);
    for (int p = 0; p < paddingNeeded; p++) {
      for (int row = 0; row < 11; row++) {
        combinedMatrix[row].add(emptyCol[row]);
      }
    }
  }

  Future<List<String>> _processDefaultFont(String text) async {
    List<Map<String, dynamic>> segments = [];
    String currentText = '';

    int i = 0;
    while (i < text.length) {
      if (text[i] == '<') {
        final Match? ph = _inlinePlaceholder.firstMatch(text.substring(i));
        if (ph == null) {
          currentText += text[i];
          i++;
        } else {
          if (currentText.isNotEmpty) {
            segments.add({'type': 'text', 'content': currentText});
            currentText = '';
          }
          segments.add({
            'type': 'image',
            'index': int.parse(ph.group(1)!),
          });
          i += ph.end;
        }
      } else if (text[i] == '|') {
        if (currentText.trim().isNotEmpty) {
          segments.add({'type': 'text', 'content': currentText.trim()});
          currentText = '';
        }
        segments.add({'type': 'frame_break'});
        i++;
      } else {
        currentText += text[i];
        i++;
      }
    }
    if (currentText.isNotEmpty) {
      String content = text.contains('|') ? currentText.trim() : currentText;
      if (content.isNotEmpty) {
        segments.add({'type': 'text', 'content': content});
      }
    }

    final bool hasFrameBreak = segments.any((s) => s['type'] == 'frame_break');
    List<List<bool>> combinedMatrix = List.generate(11, (_) => []);
    int frameStartCol = 0;

    for (var segment in segments) {
      if (segment['type'] == 'frame_break') {
        _padMatrixToNextFrame(combinedMatrix);
        frameStartCol = combinedMatrix[0].length;
      } else if (segment['type'] == 'text') {
        String segmentText = segment['content'];
        for (final char in segmentText.split('')) {
          if (!converter.charCodes.containsKey(char)) continue;
          final charMatrix = _trimAndPadCharMatrix(
              _charCodeToBoolMatrix(converter.charCodes[char]!));
          final charWidth = charMatrix.isNotEmpty ? charMatrix[0].length : 0;
          if (hasFrameBreak &&
              combinedMatrix[0].length - frameStartCol + charWidth > 44) {
            _padMatrixToNextFrame(combinedMatrix);
            frameStartCol = combinedMatrix[0].length;
          }
          for (int row = 0; row < 11; row++) {
            combinedMatrix[row].addAll(charMatrix[row]);
          }
        }
      } else if (segment['type'] == 'image') {
        int index = segment['index'];
        List<List<int>> imageData;
        if (index >= pixelEmojiIdBase) {
          // Pixel-emoji menu id -> baked 7x7 glyph on the shared path.
          imageData = _pixelEmojiMatrix(index);
          if (imageData.isEmpty) continue;
        } else {
          final key = controllerData.imageCache.keys.firstWhere(
            (cacheKey) =>
                cacheKey == index ||
                (cacheKey is List &&
                    cacheKey.length > 1 &&
                    cacheKey[1] == index),
            orElse: () => index,
          );
          if (key is List) {
            String filename = key[0];
            List<dynamic>? decodedData = await fileHelper.readFromFile(filename);
            if (decodedData == null) continue; // file gone: drop, don't crash
            final List<List<dynamic>> image = decodedData.cast<List<dynamic>>();
            imageData = image.map((list) => list.cast<int>()).toList();
          } else if (index >= 0 && index < controllerData.vectors.length) {
            imageData = await imageUtils
                .generateLedHexMatrix(controllerData.vectors[index]);
          } else {
            // Stale/unknown id (deleted clipart): drop the placeholder
            // instead of throwing out of messageTohex.
            continue;
          }
        }
        final clipartMatrix = _buildClipartMatrix(imageData);
        if (clipartMatrix.isEmpty) continue;
        for (int row = 0; row < 11; row++) {
          combinedMatrix[row].addAll(clipartMatrix[row].map((v) => v == 1));
        }
      }
    }

    if (hasFrameBreak) {
      _padMatrixToNextFrame(combinedMatrix);
    }

    if (combinedMatrix[0].isEmpty) return const [];
    final width = combinedMatrix[0].length;
    if (width % 8 != 0) {
      final pad = List<bool>.filled(8 - width % 8, false);
      for (final row in combinedMatrix) {
        row.addAll(pad);
      }
    }

    final segmentsCount = combinedMatrix[0].length ~/ 8;
    return List.generate(segmentsCount, (seg) {
      final segmentMatrix = List.generate(
          11, (row) => combinedMatrix[row].sublist(seg * 8, seg * 8 + 8));
      return _matrixToHex(segmentMatrix).join();
    });
  }

  List<String> _processInversion(List<String> hexStrings) {
    final inverted = invertHex(hexStrings.join()).split('');
    return padHexString(inverted);
  }

  static List<String> convertBitmapToLEDHex(List<List<int>> image,
      bool trim) => badge_fx.convertBitmapToLEDHex(image, trim);

  static String invertHex(String hex) {
    StringBuffer invertedHex = StringBuffer();
    for (int i = 0; i < hex.length; i++) {
      String invertedHexDigit =
          (~int.parse(hex[i], radix: 16) & 0xF).toRadixString(16).toUpperCase();
      invertedHex.write(invertedHexDigit);
    }
    return invertedHex.toString();
  }

  List<String> padHexString(List<String> hexString) {
    List<List<int>> hexArray = hexStringToBool(hexString.join()).map((e) {
      return e.map((e) => e ? 1 : 0).toList();
    }).toList();

    for (int i = 0; i < hexArray.length; i++) {
      hexArray[i].insert(0, 1);
      hexArray[i].add(1);
    }

    return convertBitmapToLEDHex(hexArray, true);
  }
}
