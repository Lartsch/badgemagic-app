import 'package:crypto/crypto.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:badge_fx/font_glyph.dart';
import 'package:badge_fx/font_specs.dart';
import 'package:badge_fx/pixel_text.dart';
import 'package:glyph_path/glyph_path.dart';

/// On-demand Google Fonts fetch + cache for the CLI - the exact behavioural
/// mirror of what the APP does via google_fonts: no TTF is pre-shipped
/// anywhere, the first `--font` run downloads the family once, every later
/// run reads the local cache (F4).
///
/// Flow (EXACT same bytes as the app - google_fonts' content-addressed
/// source, sha256 pinned in badge_fx/font_specs.dart):
///   1. cache probe: <cache>/led-badge/fonts/<family>_w<weight>.ttf
///      (validated: length + sha256 against the shared pin)
///   2. GET https://fonts.gstatic.com/s/a/<sha256>.ttf + digest verify
///   3. verified bytes -> cache write -> parse
///
/// Offline with a warm cache: works. Offline with a cold cache: throws a
/// [FontFetchException] the CLI reports as a clean failure (the app shows
/// the same class of "couldn't fetch font" today).

class FontFetchException implements Exception {
  FontFetchException(this.message);
  final String message;
  @override
  String toString() => 'FontFetchException: $message';
}

/// `<cache>/led-badge/fonts` - `$LED_BADGE_CACHE` wins (test seam +
/// portable override), else `$XDG_CACHE_HOME`, else `$HOME/.cache`.
String defaultFontCacheDir() {
  final Map<String, String> env = Platform.environment;
  final String? override = env['LED_BADGE_CACHE'];
  if (override != null && override.isNotEmpty) return override;
  final String xdg = env['XDG_CACHE_HOME'] ?? '';
  final String home = env['HOME'] ?? '';
  if (xdg.isNotEmpty) return '$xdg/led-badge/fonts';
  if (home.isNotEmpty) return '$home/.cache/led-badge/fonts';
  return '${Directory.systemTemp.path}/led-badge-fonts';
}

/// Cache filename: stable, filesystem-safe, weight-qualified.
String fontCacheFileName(BadgeFontSpec spec) =>
    '${spec.family.replaceAll(' ', '_')}_w${spec.weight}.ttf';


/// Fetch a family's TTF bytes: disk-cache first, network second.
/// Pure [Uint8List]-level (no parse) so tests can drive it offline.
Future<Uint8List> fetchFontBytes(
  BadgeFontSpec spec, {
  String? cacheDirOverride,
  bool allowCache = true,
  HttpClient? client, // test seam; closes itself when it created one
}) async {
  if (spec.sourceSha256 == null) {
    throw ArgumentError('${spec.family} has no downloadable face');
  }
  final String cacheDir = cacheDirOverride ?? defaultFontCacheDir();
  final File cached = File(
      '$cacheDir/${fontCacheFileName(spec)}'.replaceAll(' ', '_'));
  if (allowCache && cached.existsSync()) {
    final Uint8List bytes = cached.readAsBytesSync();
    if (fontBytesMatchSpec(spec, bytes)) return bytes;
    // Stale/poison/from-other-source cache: heal below.
    cached.deleteSync();
  }

  final HttpClient http = client ?? HttpClient();
  final bool own = client == null;
  try {
    http.connectionTimeout = const Duration(seconds: 15);
    final String url = googleFontFileUrl(spec);
    final HttpClientRequest req = await http.getUrl(Uri.parse(url));
    final HttpClientResponse res = await req.close();
    if (res.statusCode != 200) {
      throw FontFetchException('$url -> HTTP ${res.statusCode}');
    }
    final Uint8List bytes = Uint8List.fromList(await res.toList()
        .then((List<List<int>> chunks) => chunks.expand((List<int> c) => c).toList()));
    if (!fontBytesMatchSpec(spec, bytes)) {
      throw FontFetchException(
          '${spec.family}: digest/length mismatch for ${url.substring(0, 48)}... '
          '(got ${bytes.length}B sha ${sha256.convert(bytes).toString().substring(0, 16)}...)');
    }

    // Cache only VERIFIED bytes (all-or-nothing like google_fonts).
    final Directory dir = Directory(cacheDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    cached.writeAsBytesSync(bytes);
    return bytes;
  } finally {
    if (own) http.close(force: true);
  }
}

/// Length + sha256 against the spec's pinned google_fonts manifest entry
/// (public = the test seam proving foreign payloads get rejected).
bool fontBytesMatchSpec(BadgeFontSpec spec, List<int> bytes) {
  if (spec.sourceLength != null && bytes.length != spec.sourceLength) {
    return false;
  }
  return sha256.convert(bytes).toString() == spec.sourceSha256;
}

/// True only for OpenType/TrueType container magics glyph_path accepts.
/// Catches poison caches (EOT from a mis-detected UA, woff2, HTML error
/// pages) BEFORE they are trusted forever.
bool looksLikeFontBytes(List<int> b) {
  if (b.length < 4) return false;
  final List<int> head = b.sublist(0, 4);
  const List<List<int>> ok = <List<int>>[
    <int>[0x00, 0x01, 0x00, 0x00], // TTF
    <int>[0x74, 0x72, 0x75, 0x65], // 'true'
    <int>[0x4f, 0x54, 0x54, 0x4f], // OTTO (CFF)
    <int>[0x74, 0x79, 0x70, 0x31], // typ1
  ];
  return ok.any((List<int> m) =>
      head[0] == m[0] && head[1] == m[1] && head[2] == m[2] && head[3] == m[3]);
}

/// Fully-loaded face for [spec] (cache -> network -> parse). A cache file
/// that fails validation is DELETED and re-fetched once (poison heals).
Future<Font> loadBadgeFont(BadgeFontSpec spec, {String? cacheDirOverride}) async {
  Uint8List bytes =
      await fetchFontBytes(spec, cacheDirOverride: cacheDirOverride);
  if (!looksLikeFontBytes(bytes)) {
    // Cache read poisoned (or endpoint sent a foreign format): heal.
    final String cacheDir = cacheDirOverride ?? defaultFontCacheDir();
    final File poison = File('$cacheDir/${fontCacheFileName(spec)}');
    if (poison.existsSync()) poison.deleteSync();
    bytes = await fetchFontBytes(spec,
        cacheDirOverride: cacheDirOverride, allowCache: false);
    if (!looksLikeFontBytes(bytes)) {
      throw FontFetchException(
          '${spec.family}: downloaded payload is not OpenType/TrueType '
          '(magic ${bytes.isEmpty ? '<empty>' : bytes.sublist(0, 4)}) - '
          'endpoint/UA mismatch?');
    }
  }
  try {
    return Font.parse(bytes);
  } on Exception catch (e) {
    throw FontFetchException('${spec.family} failed to parse: $e');
  }
}

/// The app-parity glyph registry for ONE font selection: every char the
/// effects may draw in the selected face -> its rasterised 11-row matrix
/// under the PLAIN char (exactly how `EmojiTextResolver._syncFontGlyphs`
/// fills the app's shared icons map).
///
/// Space and `?` + splitflap's scramble alphabet always rasterise even if
/// untyped (stock/unlocked fx paths need them); emoji and clipart PUA keys
/// skip (baked tables win first in renderPixelText - same order as app).
Map<String, List<List<bool>>> buildFontGlyphRegistry({
  required Font face,
  required BadgeFontSpec spec,
  required String text,
}) {
  final Set<String> needed = neededFontGlyphs(text, (String ch) {
    // icons7x7 wins for emoji; PUA chars belong to the clipart registry
    // (same skip order as the app's _syncFontGlyphs).
    if (icons7x7.containsKey(ch)) return true;
    final int rune = ch.codeUnitAt(0);
    return rune >= 0xE000 && rune <= 0xF8FF;
  });
  final Map<String, List<List<bool>>> registry =
      <String, List<List<bool>>>{};
  for (final String ch in needed) {
    try {
      final List<List<bool>> glyph = rasterizeFontGlyph(face, ch,
          fontSize: spec.fontSize);
      if (glyph.isEmpty) continue;
      registry[ch] = glyph;
    } on Exception {
      // .notdef/parse hiccup: leave the char out, renderPixelText falls
      // back to font5x7 exactly like the app's failed-lookup path does.
    }
  }
  return registry;
}