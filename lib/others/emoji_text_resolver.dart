import 'package:badge_fx/pixel_text.dart';
import 'package:badgemagic/others/converters.dart';
import 'package:badgemagic/others/file_helper.dart';
import 'package:badgemagic/others/image_utils.dart';
import 'package:badgemagic/providers/font_provider.dart';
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

  /// Which font the currently-rasterised charset in [icons] belongs to,
  /// plus which keys it occupies (so a font switch can clear exactly those
  /// and nothing else — clipart PUA keys live in the same map).
  static String? _glyphsFont;
  static final Set<String> _fontGlyphKeys = <String>{};

  /// Splitflap replaces unlocked chars from this fixed alphabet — those
  /// must exist in the selected font even when the user never typed them.
  static const String _scramblePool =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#\$%&*@';

  /// Keeps [icons] in sync with the app's font selector BEFORE the effects
  /// dispatch (the glyphs ride the same map across the isolate boundary):
  ///
  ///  * no font selected, or `Pixel 5x7` chosen -> the charset keys are
  ///    REMOVED so `renderPixelText` falls back to our baked [font5x7]
  ///    table — **our own font stays the default of our animations** and
  ///    behaviour is byte-identical to before this feature;
  ///  * a real font selected -> its glyphs (typed runes + splitflap's
  ///    scramble alphabet + '?') are rasterised once through the app's own
  ///    TextPainter pipeline (cache-shared with stock animations) and put
  ///    into [icons] under plain chars.
  static Future<void> _syncFontGlyphs(String text) async {
    String? selected;
    try {
      if (GetIt.instance.isRegistered<FontProvider>()) {
        selected = GetIt.instance<FontProvider>().selectedFont;
      }
    } catch (_) {
      selected = null;
    }
    final bool followSelection = selected != null && selected != pixel5x7Font;

    if (!followSelection || _glyphsFont != selected) {
      // Deselected or switched: drop the old charset (tracked keys only).
      for (final String key in _fontGlyphKeys) {
        icons.remove(key);
      }
      _fontGlyphKeys.clear();
      _glyphsFont = followSelection ? selected : null;
    }
    if (!followSelection) return;

    final Set<String> needed = <String>{' ', '?'};
    for (final int rune in _scramblePool.runes) {
      needed.add(String.fromCharCode(rune));
    }
    for (final int rune in text.runes) {
      final String ch = String.fromCharCode(rune);
      if (icons7x7.containsKey(ch)) continue; // emoji: baked table wins
      if (rune >= 0xE000 && rune <= 0xF8FF) continue; // clipart PUA key
      needed.add(ch);
    }

    final Converters converter = Converters();
    for (final String ch in needed) {
      if (_fontGlyphKeys.contains(ch) || icons.containsKey(ch)) continue;
      try {
        final List<List<bool>> matrix =
            await converter.renderSelectedFontGlyph(ch);
        if (matrix.isEmpty || matrix[0].isEmpty) continue;
        icons[ch] = matrix;
        _fontGlyphKeys.add(ch);
      } catch (_) {
        // Font face unavailable offline: that glyph keeps falling back to
        // our baked table instead of breaking effect generation.
      }
    }
  }

  /// Glyph key for a clipart id: private-use area, far away from any
  /// typed/shortcode character.
  static String _clipartChar(int id) => String.fromCharCode(0xE000 + id);

  /// Expands every `<<id>>` in [raw] and keeps the selected-font charset
  /// fresh in the shared glyph map. Async only because clipart still has
  /// to be rasterized on a cache miss; repeated calls are memoized.
  static Future<String> expand(String raw) async {
    String resolved = raw;
    if (raw.contains('<<')) {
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
      resolved = out.toString();
    }
    // Both paths sync: even a placeholder-free message must follow the
    // font selector (and a deselection must CLEAR the charset).
    await _syncFontGlyphs(resolved);
    registerRuntimeEmojiIcons(icons);
    return resolved;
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