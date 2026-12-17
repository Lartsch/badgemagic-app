import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/byte_array_utils.dart';
import 'package:badgemagic/others/file_helper.dart';
import 'package:badgemagic/others/image_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class InlineImageProvider extends ChangeNotifier {
  Future<void> reloadSavedBadgeCache() async {
    final directory = await getApplicationDocumentsDirectory();
    final files = directory.listSync();
    final badgeFiles = files
        .whereType<File>()
        .where((file) =>
            file.path.endsWith('.json') &&
            !file.path.endsWith('badge_original_texts.json'))
        .toList();
    List<MapEntry<String, Map<String, dynamic>>> badgeList = [];
    for (final file in badgeFiles) {
      final contents = await file.readAsString();
      try {
        final data = json.decode(contents) as Map<String, dynamic>;
        badgeList.add(MapEntry(file.uri.pathSegments.last, data));
      } catch (_) {}
    }
    savedBadgeCache = badgeList;
    notifyListeners();
  }

  bool isCacheInitialized = false;

  List<MapEntry<String, Map<String, dynamic>>> savedBadgeCache = [];

  Set<int> availableKeys = {};

  bool isBackSpacePressed = false;

  void setBackSpacePressed(bool value) {
    isBackSpacePressed = value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  bool isSavedBadgeData = false;

  List<String> vectors = [];

  Map<String, List<List<int>>?> clipartsCache = {};

  void setIsSavedBadgeData(bool value) {
    isSavedBadgeData = value;
    notifyListeners();
  }

  bool getIsSavedBadgeData() => isSavedBadgeData;

  Future<void> initVectors() async {
    vectors.clear();
    try {
      final manifestContent =
          await AssetManifest.loadFromAssetBundle(rootBundle);
      final vectorAssets = manifestContent
          .listAssets()
          .where((key) => key.startsWith('assets/vectors/'))
          .toList();
      vectors.addAll(vectorAssets);
      notifyListeners();
    } catch (e) {
      logger.e('Error loading asset manifest: $e');
    }
  }

  int controllerLength = 0;

  ImageUtils imageUtils = ImageUtils();

  TextEditingController message = TextEditingController();

  TextEditingController? activeFrameController;

  String? savedMultiFrameText;

  int? savedActiveFrameIndex;

  TextEditingController getController() => message;

  late int selectedVector;

  BuildContext? context;

  void setContext(BuildContext context) {
    this.context = context;
  }

  BuildContext? get getContext => context;

  Map<Object, Uint8List?> imageCache = {};

  void notify() {
    notifyListeners();
  }

  void removeFromCache(String filename) {
    imageCache.removeWhere(
      (key, value) => key is List && key.isNotEmpty && key[0] == filename,
    );
    logger.d('Removed from cache: $filename');
    notifyListeners();
  }

  Future<void> generateImageCache() async {
    imageCache.clear();
    FileHelper fileHelper = FileHelper();
    await initVectors();
    for (int x = 0; x < vectors.length; x++) {
      ui.Image image = await imageUtils.generateImageView(vectors[x]);
      ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      var unit8List = byteData!.buffer.asUint8List();
      imageCache[x] = unit8List;
    }
    // Pixel emojis from the merged menu get the SAME treatment as vector
    // clipart: a PNG per icons7x7 entry keyed under pixelEmojiIdBase+i, so
    // the input bar's InlineImage span (imageCache lookup by key) shows
    // them instead of falling back to the raw `<<1019>>` text.
    for (int i = 0; i < pixelEmojiChars.length; i++) {
      final Uint8List? png =
          await _pixelEmojiPng(icons7x7[pixelEmojiChars[i]]);
      if (png != null) imageCache[pixelEmojiIdBase + i] = png;
    }
    await fileHelper.loadImageCacheFromFiles();
    notifyListeners();
  }

  /// Renders one 7x7 [icons7x7] glyph to PNG bytes (transparent background,
  /// black LEDs) for the input bar's inline ImageSpan.
  Future<Uint8List?> _pixelEmojiPng(List<int>? icon) async {
    if (icon == null) return null;
    const int px = 7;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    final ui.Paint ink = ui.Paint()..color = const ui.Color(0xFF000000);
    for (int r = 0; r < px; r++) {
      for (int c = 0; c < px; c++) {
        if (((icon[r] >> (6 - c)) & 1) == 1) {
          canvas.drawRect(
            ui.Rect.fromLTWH(c.toDouble(), r.toDouble(), 1, 1),
            ink,
          );
        }
      }
    }
    final ui.Image image =
        await recorder.endRecording().toImage(px, px);
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes?.buffer.asUint8List();
  }

  void insertInlineImage(Object key) {
    int index = 0;
    if (key is int) {
      index = key;
    } else if (key is List) {
      index = key[1];
    }
    logger.d('Inserting image at index: $index');
    String placeholder = index < 10 ? '<<0$index>>' : '<<$index>>';
    final target = activeFrameController ?? message;
    int cursorPos =
        target.selection.baseOffset == -1 ? 0 : target.selection.baseOffset;
    String beforeCursor = target.text.substring(0, cursorPos);
    String afterCursor = target.text.substring(cursorPos);
    target.text = beforeCursor + placeholder + afterCursor;
    target.selection = TextSelection.fromPosition(
        TextPosition(offset: cursorPos + placeholder.length));
  }
}
