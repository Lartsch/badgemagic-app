// Physical grid, mirroring led_badge.py's module constants
// (W_PHYS = 44, H = 11).
const int _wPhys = 44;
const int _h = 11;

/// 13-frame Nyan-cat source strip baked in (roundtrip-verified against the
/// provided sprite: 572x11 = 13 frames of 44x11). Each frame is 11 rows x
/// 12 hex chars: 44 art bits + 4 pad bits per row, MSB first — the blob
/// starts at index 0, decodable directly. Exactly `led_badge.py`'s
/// `_NYAN_HEX` concatenation, cut at the frame boundaries (132 hex chars
/// per frame, as `_nyan_source` slices it).
const String _nyanHex =
    '00007FF000000000800800000000850A0000000C828D0000000E86F90000000F920100000007824500000001'
        '8B0300000001810200000002FFFC00000003B0CC0000'
        '00007FF000000000800800000000858900000000814B0000000C813D0000000F95018000000F812280000007'
        '8881800000008081000000017FFE00000001986C0000'
        '0000000000000000FFE0000000010010000000014112000000010A950000000F22790000001F020100000019'
        '428500000001010200000001FFFE0000000168A40000'
        '0000000000000000FFE0000000010010000000010112000000010ACD0000000F22310000001F020100000019'
        '428500000001010200000001FFFE0000000168A40000'
        '0000000000000000FFE0000000010010000000010112000000010ACD0000000122310000000F02010000001F'
        '428500000019210200000003FFFE0000000290900000'
        '0000000000000000FFE00000000100140000000101140000000F0A8A0000001F22720000001B0A0200000003'
        '429200000003010C00000007FFFC00000005A0800000'
        '0000000000000000FFE00000000101040000000102CA000000090A720000001F22020000001F040200000007'
        '451600000003060400000005FFF800000005A0800000'
        '0000FFE000000001001000000001031600000001029A0000001702720000001F26020000000F448400000003'
        '150200000003030600000002FFFC0000000320D00000'
        '0000FFE00000000100100000000110100000000103D70000001902390000001F22010000000F424900000007'
        '138300000001010200000002FFFC0000000330C80000'
        '0000000000000000FFE0000000010010000000010193000000010A5D0000000122310000000702010000001F'
        '42450000001D030100000001FFFF0000000168A40000'
        '0000000000000000FFE0000000010010000000010312000000010ADD0000000122310000000F02010000001F'
        '424500000019030100000003FFFE0000000290100000'
        '0000000000000000FFE0000000010010000000010314000000010A9A0000001F227A00000013040200000003'
        '448A00000003020200000007FFFC00000005A0800000'
        '0000000000000000FFE00000000101140000000102CA000000090A720000001F26020000000F049200000007'
        '440600000003020C00000005FFF000000005A0800000';

/// Number of baked source frames (132 hex chars per frame == 11 rows x 12).
const int _nyanFrameCount = 13;

/// Decode `_nyanHex` -> 13 bool grids of (H, W_PHYS) (`_nyan_source`). For
/// each row: `format(int(blk[y*12:(y+1)*12], 16), "048b")[:W_PHYS]`.
List<List<List<bool>>> _nyanSource() {
  final List<List<List<bool>>> grids = <List<List<bool>>>[];
  for (int k = 0; k < _nyanFrameCount; k++) {
    final String blk =
        _nyanHex.substring(k * 132, (k + 1) * 132);
    final List<List<bool>> g =
        List.generate(_h, (_) => List<bool>.filled(_wPhys, false));
    for (int y = 0; y < _h; y++) {
      final String rowHex = blk.substring(y * 12, (y + 1) * 12);
      final int value = int.parse(rowHex, radix: 16);
      final String bits = value.toRadixString(2).padLeft(48, '0');
      for (int c = 0; c < _wPhys; c++) {
        g[y][c] = bits[c] == '1';
      }
    }
    grids.add(g);
  }
  return grids;
}

/// Port of `led_badge.py::fx_nyan_cat` — the 13-frame pixel-art loop
/// embedded as hex; every output frame advances the art ONE step
/// (k = f % 13). Pure table data (deterministic), no RNG.
List<List<List<bool>>> fxNyanCat({required int nFrames, String? text}) {
  final List<List<List<bool>>> src = _nyanSource();
  final List<List<List<bool>>> out = <List<List<bool>>>[];
  for (int f = 0; f < nFrames; f++) {
    // src[f % len(src)].copy()
    final List<List<bool>> frame = src[f % src.length];
    out.add(List<List<bool>>.generate(
        _h,
        (int r) => List<bool>.from(frame[r], growable: false),
        growable: false));
  }
  return out;
}