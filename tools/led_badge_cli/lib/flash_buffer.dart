import 'dart:typed_data';

/// Build the flash payload exactly like `lednamebadge.py` does:
///
///   buf  = LedNameBadge.header(lengths, speeds, modes, blinks, ants,
///                               brightness, date)
///       + `<bitmap byte-columns, 11 bytes each>`  (one part per slot)
///       + zero padding to the next 64-byte block (max 8192 bytes)
///
/// Protocol reference: jnweiger/led-name-badge-ls32 `lednamebadge.py`
/// (header template "wang", fields documented in [buildHeader]).

/// The `_protocol_header_template` from lednamebadge.py - 64 bytes.
const List<int> kHeaderTemplate = <int>[
  0x77, 0x61, 0x6e, 0x67, 0x00, 0x00, 0x00, 0x00, // "wang" + 4 spare
  0x40, 0x40, 0x40, 0x40, 0x40, 0x40, 0x40, 0x40, // speed/mode defaults
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // lengths[0..3]
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // lengths[4..7]
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
];

const int bytesPerByteColumn = 11; // one byte per LED row per 8-px column
const int flashLimitBytes = 8192;
const int flashPaddingBlock = 64;

/// Replicates `LedNameBadge.header(lengths, speeds, modes, blinks, ants,
/// brightness, date)`:
///
///  * [speeds] come in 1..8, stored minus one (0..7)
///  * [modes] 0..8 (5 = animation), last element repeats to 8 slots
///  * [lengths] byte-column counts per slot (payload bytes / 11)
///  * [brightness] quantised to 25/50/75/100 -> 0x40/0x20/0x10/0x00
///  * [date] written as YY MM DD hh mm ss at offset 38 (device does not
///    display it; kept for byte-parity with the python tool)
///
/// Returns exactly 64 bytes (python writes the template un-padded; the
/// 64-byte template already fills the padding block).
Uint8List buildHeader({
  required List<int> lengths,
  required List<int> speeds,
  required List<int> modes,
  List<int> blinks = const [0],
  List<int> ants = const [0],
  int brightness = 100,
  DateTime? date,
}) {
  final DateTime when = date ?? DateTime.now();
  final List<int> h = List<int>.of(kHeaderTemplate);

  if (brightness <= 25) {
    h[5] = 0x40;
  } else if (brightness <= 50) {
    h[5] = 0x20;
  } else if (brightness <= 75) {
    h[5] = 0x10;
  } // else keep 0x00 == 100%

  // python: repeat the last element to 8 entries, clamp to 0..1
  final List<int> bl = _prepare(blinks, 0, 1);
  final List<int> an = _prepare(ants, 0, 1);
  final List<int> sp = _prepare(speeds, 1, 8);
  final List<int> md = _prepare(modes, 0, 8);

  for (int i = 0; i < 8; i++) {
    h[6] += bl[i] << i;
    h[7] += an[i] << i;
  }
  for (int i = 0; i < 8; i++) {
    h[8 + i] = 16 * (sp[i] - 1) + md[i];
  }
  for (int i = 0; i < lengths.length; i++) {
    h[16 + 2 * i] = lengths[i] ~/ 256; // h[17 + 2i - 1]
    h[17 + 2 * i] = lengths[i] % 256;
  }
  h[38] = when.year % 100;
  h[39] = when.month;
  h[40] = when.day;
  h[41] = when.hour;
  h[42] = when.minute;
  h[43] = when.second;

  if (h.length != 64) {
    throw StateError('header template must be 64 bytes, got ${h.length}');
  }
  return Uint8List.fromList(h);
}

List<int> _prepare(List<int> xs, int min, int max) {
  final List<int> clamped =
      xs.map((x) => x < min ? min : (x > max ? max : x)).toList();
  if (clamped.isEmpty) {
    throw ArgumentError('Please give a list with at least one number');
  }
  while (clamped.length < 8) {
    clamped.add(clamped.last);
  }
  return clamped;
}

/// Flattens already-packed hex segments (as produced by
/// `packCustomFxHex`, byte-equal to the python reference packer) into
/// the raw payload byte stream - 6 byte-columns per 44-LED frame plus
/// the 4-column firmware stride (8 byte-columns = 66 bytes per frame).
Uint8List hexSegmentsToBytes(List<String> hexSegments) {
  final int byteCount = hexSegments.fold<int>(0, (sum, s) => sum + s.length ~/ 2);
  final Uint8List out = Uint8List(byteCount);
  int i = 0;
  for (final String seg in hexSegments) {
    for (int c = 0; c < seg.length; c += 2) {
      out[i++] = int.parse(seg.substring(c, c + 2), radix: 16);
    }
  }
  return out;
}

/// Assembles one message buffer: header + all slot payloads + zero padding
/// to the next 64-byte block. Mirrors `write()` (padding + 8 KB check).
/// Throws [FlashBudgetExceeded] the way python aborts before writing.
class FlashBudgetExceeded implements Exception {
  FlashBudgetExceeded(this.bytes);
  final int bytes;
  @override
  String toString() => 'Writing more than $flashLimitBytes bytes damages the '
      'display! Nothing written. (got $bytes)';
}

Uint8List buildFlashBuffer({
  required List<Uint8List> slotPayloads,
  required List<int> speeds,
  required List<int> modes,
  int brightness = 100,
  DateTime? date,
}) {
  final List<int> lengths = slotPayloads
      .map((p) => p.length ~/ bytesPerByteColumn)
      .toList();
  for (final p in slotPayloads) {
    if (p.length % bytesPerByteColumn != 0) {
      throw ArgumentError(
          'slot payload ${p.length} B is not a multiple of 11');
    }
  }
  final Uint8List header = buildHeader(
    lengths: lengths,
    speeds: speeds,
    modes: modes,
    brightness: brightness,
    date: date,
  );

  final int bodyLen =
      slotPayloads.fold<int>(header.length, (sum, p) => sum + p.length);
  final int padded =
      ((bodyLen + flashPaddingBlock - 1) ~/ flashPaddingBlock) *
          flashPaddingBlock;
  if (padded > flashLimitBytes) {
    throw FlashBudgetExceeded(padded);
  }

  final Uint8List buf = Uint8List(padded);
  buf.setAll(0, header);
  int at = header.length;
  for (final p in slotPayloads) {
    buf.setAll(at, p);
    at += p.length;
  }
  return buf;
}