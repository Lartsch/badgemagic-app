import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/file_helper.dart';
import 'package:badgemagic/others/image_utils.dart';
import 'package:badgemagic/providers/inline_image_provider.dart';
import 'package:get_it/get_it.dart';

/// Resolves the app's own shortcode style `<<id>>` into glyphs that the
/// custom `[T]` animations can render, right before `generateCustomFx`:
///
///   * `id < pixelEmojiIdBase`   - original clipart (SVG vectors), run
///     through the existing badge-native `generateLedHexMatrix` pipeline
///     (the SVGs are already built from 44x11 LED pixel rects), trimmed of
///     empty borders and registered under a private-use char `0xE000+id`.
///     Width stays natural (clipart may be wider than the 7x7 emoji slot)
///     and so does height: art taller than the 7-row band rides the full-
///     height companion layer (`PixelText.tall`) instead of being squashed.
///     [textPx]/[fitText] inside the effects pick this up through the
///     single renderPixelText catch point, so per-effect pixel budgets and
///     glyph-boundary cropping stay exact.
///
///   * `id >= pixelEmojiIdBase`  - the port's pixel emojis: id maps to
///     [pixelEmojiChars]. THE GAP between the id spaces keeps the two
///     families unmixable. These render through the baked `icons7x7` table
///     (which already contains every emoji the animations embed as their
///     own defaults: rocket/skull/invader/fire/penguin/star), so no
///     registration is needed for them.
///
///   * `:shortcode:` input keeps working everywhere - `renderPixelText`
///     expands it (CLI compatibility untouched).
///
/// Placeholders the app cannot resolve (unknown/oversized ids) are dropped
/// rather than printed as literal `<<..>>` inside effects.
class EmojiTextResolver {
  EmojiTextResolver._();

  static final RegExp _placeholder = RegExp(r'<<(\d{1,4})>>');

  /// Shared runtime registry handed to badge_fx once per expand; mutated
  /// as clipart glyphs are rasterized (register keeps the reference).
  static final Map<String, List<List<bool>>> icons =
      <String, List<List<bool>>>{};

  static final Map<int, List<List<bool>>> _clipartCache =
      <int, List<List<bool>>>{};
  static final Map<int, Future<void>> _pending = <int, Future<void>>{};

  /// Glyph key for a clipart id: private-use area, far away from any
  /// typed/shortcode character.
  static String _clipartChar(int id) => String.fromCharCode(0xE000 + id);

  /// Expands every `<<id>>` in [raw]. Async only because clipart still has
  /// to be rasterized on a cache miss; repeated calls are memoized.
  static Future<String> expand(String raw) async {
    if (!raw.contains('<<')) {
      registerRuntimeEmojiIcons(icons);
      return raw;
    }
    final StringBuffer out = StringBuffer();
    int last = 0;
    for (final Match m in _placeholder.allMatches(raw)) {
      final String head = raw.substring(last, m.start);
      final int id = int.parse(m.group(1)!);
      last = m.end;

      String? replacement;
      if (id >= pixelEmojiIdBase) {
        final int idx = id - pixelEmojiIdBase;
        if (idx >= 0 && idx < pixelEmojiChars.length) {
          replacement = pixelEmojiChars[idx];
        }
      } else {
        await _ensureVectorGlyph(id);
        if (icons.containsKey(_clipartChar(id))) {
          replacement = _clipartChar(id);
        }
      }
      out.write(head);
      if (replacement != null) out.write(replacement);
    }
    out.write(raw.substring(last));
    registerRuntimeEmojiIcons(icons);
    return out.toString();
  }

  /// Rasterizes and caches the clipart glyph for [id] once.
  static Future<void> _ensureVectorGlyph(int id) async {
    if (_clipartCache.containsKey(id)) return;
    final Future<void>? inflight = _pending[id];
    if (inflight != null) return inflight;
    final Future<void> work = _rasterize(id);
    _pending[id] = work;
    await work;
    _pending.remove(id);
  }

  static Future<void> _rasterize(int id) async {
    if (_clipartCache.containsKey(id)) return;
    try {
      final InlineImageProvider provider =
          GetIt.instance.get<InlineImageProvider>();
      final List<List<int>> matrix;
      // Saved clipart FIRST, exactly like the Converters lookup (its key
      // is [filename, id] and wins over any vector with the same int);
      // otherwise the original SVG vector on the badge-native pipeline.
      final Object savedKey = provider.imageCache.keys.firstWhere(
        (Object k) => k is List && k.length > 1 && k[1] == id,
        orElse: () => -1,
      );
      if (savedKey is List) {
        final dynamic data =
            await FileHelper().readFromFile(savedKey[0] as String);
        if (data == null) return;
        final List<List<dynamic>> image = data as List<List<dynamic>>;
        matrix = image.map((List<dynamic> row) => row.cast<int>()).toList();
      } else {
        if (provider.vectors.isEmpty) await provider.initVectors();
        if (id < 0 || id >= provider.vectors.length) return;
        matrix =
            await ImageUtils().generateLedHexMatrix(provider.vectors[id]);
      }
      final List<List<bool>> glyph = _prepareGlyph(matrix);
      if (glyph.isEmpty || glyph[0].isEmpty) return;
      _clipartCache[id] = glyph;
      icons[_clipartChar(id)] = glyph;
    } catch (_) {
      // Malformed/unsupported asset: drop the placeholder instead of
      // breaking effect generation.
    }
  }

  /// Trim empty border rows/cols. Heights up to the panel's 11 rows are
  /// kept at NATURAL size (taller-than-band art rides the effects' full-
  /// height companion layer — no squash, no stretch); only taller-than-
  /// the-panel input gets centre-cropped, and art fitting the 7-row band
  /// is centre-padded into it exactly like before.
  static List<List<bool>> _prepareGlyph(List<List<int>> matrix) {
    if (matrix.isEmpty || matrix[0].isEmpty) return <List<bool>>[];
    final int h = matrix.length;
    final int w = matrix[0].length;

    int top = -1, bottom = -1, left = -1, right = -1;
    for (int r = 0; r < h; r++) {
      for (int c = 0; c < w; c++) {
        if (matrix[r][c] == 1) {
          if (top < 0) top = r;
          bottom = r;
          if (left < 0 || c < left) left = c;
          if (c > right) right = c;
        }
      }
    }
    if (top < 0) return <List<bool>>[];

    int ch = bottom - top + 1;
    final int cw = right - left + 1;
    const int slotRows = 7;
    const int panelRows = 11;

    // Taller than the panel: centre-crop (the only place art can't keep
    // its natural size — the panel simply has no rows to spare).
    int cropTop = 0;
    if (ch > panelRows) {
      cropTop = (ch - panelRows) ~/ 2;
      bottom -= ch - panelRows;
      ch = panelRows;
    }

    if (ch > slotRows) {
      // Full-height companion: natural rows, trimmed cols only.
      return <List<bool>>[
        for (int r = 0; r < ch; r++)
          <bool>[
            for (int c = 0; c < cw; c++) matrix[top + cropTop + r][left + c] == 1
          ],
      ];
    }

    // Fits the band: centre-pad into exactly 7 rows (unchanged behaviour).
    final int padTop = (slotRows - ch) ~/ 2;
    return <List<bool>>[
      for (int r = 0; r < slotRows; r++)
        <bool>[
          for (int c = 0; c < cw; c++)
            (r - padTop >= 0 &&
                r - padTop < ch &&
                matrix[top + cropTop + r - padTop][left + c] == 1)
        ],
    ];
  }
}