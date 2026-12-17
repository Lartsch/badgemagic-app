// ignore_for_file: avoid_print  // a CLI whose product IS stdout output
// Standalone terminal tool for the Badge Magic LED animations.
//
//Same CLI surface the retired python tool offered:
// (list, preview, PNG/GIF export, playlist, flash) but the
// effect core comes from the shared `badge_fx` package - the exact code
// the app bundles - so Python is only needed for flashing, delegated to
// the upstream led-name-badge-ls32 flasher exactly like the old tool did.
//
// Build:  dart compile exe tools/led_badge_cli/bin/led_badge.dart -o dist/led-badge

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:badge_fx/clipart_glyph.dart';
import 'package:badge_fx/font_specs.dart';
import 'package:badge_fx/custom_fx.dart';
import 'package:badge_fx/custom_fx_catalog.dart';
import 'package:badge_fx/pixel_text.dart';

import 'package:led_badge_cli/badge_fonts.dart';
import 'package:glyph_path/glyph_path.dart';
import 'package:badge_protocol/badge_protocol.dart';
import 'package:image/image.dart' as img;
import 'package:led_badge_cli/bluez_transport.dart';
import 'package:led_badge_cli/flash_buffer.dart';
import 'package:led_badge_cli/native_usb.dart';

// Flash constants - mirrors of the Python tool (every slot shares the
// CH582's 8 KB wallet: 66 B/frame + 64 B header, padded to 64).
const int wPhys = 44; // physical visible LEDs
const int wFrame = 48; // firmware byte-aligned frame stride (6 B * 8 bits)
const int rows = 11;
const int bytesPerFrame = (wFrame ~/ 8) * rows; // 66
const int maxFramesSingle = 123; // 123 * 66 = 8118 B, fits 8 KB flash
const int flashHeaderBytes = 64;
const int flashLimit = 8192;

String? firstExisting(List<String?> candidates) {
  for (final c in candidates) {
    if (c != null && File(c).existsSync()) return c;
  }
  return null;
}

/// Picks the python interpreter for the legacy --flash-python mode by
/// PROBING for the flash dependency (`pyusb`) rather than trusting paths:
/// the Python generator venv is long gone, so every candidate gets a real
/// capability check before we fall back.
String resolveFlashPython({String? explicit}) {
  if (explicit != null) return explicit; // --python: trust the user
  final List<String> candidates = [
    if (Platform.environment['LED_BADGE_PYTHON'] != null)
      Platform.environment['LED_BADGE_PYTHON']!,
    'venv/bin/python',
    'python3',
  ];
  for (final py in candidates) {
    final bool flasher;
    try {
      final ProcessResult r = Process.runSync(
          py, ['-c', 'import usb.core'], runInShell: false);
      flasher = r.exitCode == 0;
    } on ProcessException {
      continue; // interpreter not found
    }
    if (flasher) return py;
  }
  // Nothing can import pyusb: explain instead of dying on a traceback.
  stderr.writeln('[!] No python with the flash dependency (pyusb) found.');
  stderr.writeln('    Tried: ${candidates.join(", ")}');
  stderr.writeln('    Fix either: pip install pyusb into one of them,');
  stderr.writeln('    keep the generator venv, or pass --python / set \$LED_BADGE_PYTHON.');
  exit(1);
}

String defaultFlasher() =>
    firstExisting([
      Platform.environment['LED_BADGE_FLASHER'],
      'led-name-badge-ls32/led-badge-11x44.py',
    ]) ??
    'led-name-badge-ls32/led-badge-11x44.py';

Never fail(String msg) {
  stderr.writeln('Error: $msg');
  stderr.writeln('Run with --list to see valid effect names.');
  exit(2);
}

Future<void> main(List<String> argv) async {
  final ArgParser parser = ArgParser()
    ..addFlag('list', abbr: 'l',
        help: 'List all effects, their default speed & descriptions')
    ..addFlag('fonts', negatable: false,
        help: 'List all --font families (downloaded on demand + cached, never pre-shipped)')
    ..addOption('frames',
        valueHelp: 'N',
        help:
            'Frames per effect (default: 120; auto-budgeted across slots for --flash)')
    ..addFlag('playlist',
        help:
            'Combine all selected effects into ONE continuous single-slot animation')
    ..addOption('text',
        abbr: 't',
        valueHelp: 'TEXT',
        help:
            'Custom text for [TEXT] effects. App-style <<id>> inserts bundled clipart (e.g. -t "Hi<<160>>"); unknown ids drop. Each effect has its own length budget; overshooting text is trimmed, never rejected')
    ..addOption('font',
        valueHelp: 'FAMILY',
        help: 'Font family for [TEXT] effects, exactly as the app selector offers: '
            '${badgeFontSpecs.map((BadgeFontSpec f) => f.family).join(", ")}. '
            'Downloaded on demand + cached under \${LED_BADGE_CACHE:-~/.cache/led-badge/fonts} on first use '
            '(never pre-shipped, like the app). Default: Pixel 5x7')
    ..addOption('outdir',
        valueHelp: 'DIR',
        defaultsTo: 'out_badge',
        help: 'Output folder (default: out_badge)')
    ..addFlag('preview',
        negatable: false,
        help:
            'In-place red-LED simulator in terminal (portrait effects drawn upright)')
    ..addOption('fps',
        valueHelp: 'N',
        defaultsTo: '18',
        help: 'FPS for --preview and --gif (default: 18)')
    ..addFlag('gif',
        negatable: false,
        help: 'Export scaled red-LED animated .gif files')
    ..addFlag('rotate-180',
        negatable: false,
        help:
            'Flash every animation rotated 180 degrees (both axes). Flash-only: --preview and --gif always show effects as authored')
    ..addFlag('flash',
        negatable: false,
        help: 'Flash directly to badge over USB (NATIVE: libusb, no python)')
    ..addFlag('flash-python',
        negatable: false,
        help:
            'Flash via the upstream python flasher instead (uses --python / --flasher)')
    ..addFlag('ble',
        negatable: false,
        help:
            'Flash over BLUETOOTH LE instead of USB: scan for the badge, then write (linux/bluez)')
    ..addOption('ble-address',
        valueHelp: 'MAC',
        help: 'Target a specific badge MAC during --ble scanning')
    ..addFlag('ble-fast',
        negatable: false,
        help:
            'Speed mode for --ble: write Write-Without-Response chunks when the badge advertises support for it (falls back to the default acknowledged mode; inter-chunk pacing is off in every mode — see docs/BACKLOG.md S7)')
    ..addFlag('scan',
        negatable: false,
        help:
            'Discover badges over Bluetooth and list them (press the badge discover button when prompted)')
    ..addOption('speed', valueHelp: '1-8', help: 'Override badge playback speed (1-8)')
    ..addOption('python', valueHelp: 'PATH', help: 'Python for --flash-python (venv path), probed for pyusb')
    ..addOption('flasher', valueHelp: 'PATH', help: 'led-badge-11x44.py location for --flash-python')
    ..addFlag('install-udev',
        negatable: false,
        help:
            'Install udev rules granting user access to the badge (needs sudo), then reload udev')
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this help');

  final ArgResults a;
  try {
    a = parser.parse(argv);
  } on ArgParserException catch (e) {
    // The args parser throws BEFORE any fail() path could run - without
    // this catch, a typo'd flag (e.g. --fonts before this round) escaped
    // as an unhandled FormatException + full stack trace. Parse errors
    // point at --help (fail()'s --list hint is effect-name-specific).
    stderr.writeln('Error: ${e.message}');
    stderr.writeln('Run with --help for usage (or --list / --fonts).');
    exit(2);
  }

  if (a['fonts'] as bool) {
    printListedFonts();
    return;
  }

  final int fps = int.tryParse(a['fps'] as String) ?? 0;
  if (fps < 1) fail('--fps must be >= 1');
  final String? framesRaw = a['frames'] as String?;
  final int? framesOpt = framesRaw == null ? null : int.tryParse(framesRaw);
  if (framesRaw != null && (framesOpt == null || framesOpt < 1)) {
    fail('--frames must be >= 1');
  }
  final String? speedRaw = a['speed'] as String?;
  final int? speed = speedRaw == null ? null : int.tryParse(speedRaw);
  if (speedRaw != null && (speed == null || speed < 1 || speed > 8)) {
    fail('--speed must be 1-8');
  }

  if (a['install-udev'] as bool) {
    exit(await installUdev());
  }

  if (a['scan'] as bool) {
    exit(await scanBadgesCli(address: a['ble-address'] as String?));
  }

  if (a['help'] as bool) {
    print('Procedural Demoscene Generator & USB Flasher for 44x11 LED Badges\n');
    print(parser.usage);
    print('''
Examples:
  led-badge flythrough fire fireworks --preview
  led-badge sinescroll typewriter bounce splitflap sparkle -t '38C3 🚀' --preview
  led-badge flythrough twister typewriter glitch -t '38C3 💀' --playlist --flash
  led-badge palm --preview --fps 15     # portrait: rotate the badge 90°
''');
    return;
  }

  final List<String> selected = a.rest;
  if ((a['list'] as bool) || selected.isEmpty) {
    printList();
    return;
  }

  final bool flashNative = a['flash'] as bool;
  final bool flashPython = a['flash-python'] as bool;
  final bool flashBle = a['ble'] as bool;
  if ((flashNative || flashPython) && flashBle) {
    fail('--ble is its own transport - combine it with neither --flash '
        'nor --flash-python.');
  }
  if (flashNative && flashPython) {
    fail('--flash (native) and --flash-python are mutually exclusive.');
  }
  final bool flashing = flashNative || flashPython || flashBle;

  // ---- resolve effects -----------------------------------------------------
  final List<String> resolved = selected.contains('all')
      ? customFxList.map((f) => f.id).toList()
      : List.of(selected);
  for (final name in resolved) {
    if (customFxById(name) == null) {
      fail("Unknown effect '$name'.");
    }
  }
  final bool playlist = a['playlist'] as bool;
  if (flashing && !playlist && resolved.length > 8) {
    fail('Badge holds max 8 slots. Select <= 8 effects or pass --playlist to merge into 1 slot.');
  }

  final String? text = a['text'] as String?;
  // App-style `<<id>>` clipart: expand against the BAKED bundle before
  // dispatch (glyphs ride the compute tuple like the app's registry).
  final Map<String, List<List<bool>>> bakedGlyphs =
      <String, List<List<bool>>>{};
  final String? expandedText =
      text == null ? null : expandBakedPlaceholders(text, bakedGlyphs);
  if (text != null && text.trim().isNotEmpty &&
      (expandedText == null || expandedText.trim().isEmpty)) {
    // e.g. -t '<<9999>>': numeric id, not in the bundle -> dropped ->
    // the effects would fall back to their DEFAULT message with zero
    // feedback (user-trap E2b; non-numeric '<<text>>' stays literal).
    final String oneLine = text.replaceAll(RegExp(r'[\r\n]'), ' ');
    stderr.writeln('[!] --text "$oneLine" has no visible content after <<id>> '
        'expansion - [TEXT] effects fall back to their default message.');
  }

  // F4: app's font selector reproduced CLI-side. Pixel 5x7 (or no --font)
  // keeps our baked font5x7 as the effect face - byte-identical default.
  final String? fontName = a['font'] as String?;
  BadgeFontSpec? spec;
  if (fontName != null) {
    spec = badgeFontSpecByName(fontName);
    if (spec == null) {
      fail('--font must be one of: '
          '${badgeFontSpecs.map((BadgeFontSpec f) => f.family).join(", ")}');
    }
    if (spec.sourceSha256 != null) {
      try {
        final Font face = await loadBadgeFont(spec);
        bakedGlyphs.addAll(buildFontGlyphRegistry(
            face: face, spec: spec, text: expandedText ?? ''));
      } on FontFetchException catch (e) {
        fail('${e.message}\n'
            '  (the app needs the same network access for a cold font cache)');
      }
    }
  }
  if (text != null && text.isNotEmpty) {
    // Font-aware crop REPORT (F3): measures through the LIVE registry
    // (baked clipart + --font glyphs, just like the effects) and prints
    // the real px numbers instead of any 5x7 character estimate.
    registerRuntimeEmojiIcons(bakedGlyphs);
    final String faceTag =
        spec != null && spec.sourceSha256 != null ? '[${spec.family}] ' : '';
    for (final String id in resolved) {
      if (!customFxById(id)!.text) continue;
      final String? notice =
          textClampNotice(id, expandedText ?? '');
      if (notice != null) stderr.writeln('$faceTag$notice');
    }

    final List<String> ignored =
        resolved.where((n) => !customFxById(n)!.text).toList();
    if (ignored.isNotEmpty) {
      stderr.writeln(
          '[!] --text is ignored by: ${ignored.join(", ")} - only the [TEXT] effects consume it.');
    }
  }

  // ---- frame budgeting (python parity) ------------------------------------
  final int framesPerEffect;
  if (framesOpt != null) {
    framesPerEffect = framesOpt;
    if (flashing &&
        framesPerEffect * resolved.length > maxFramesSingle) {
      stderr.writeln(
          '[!] ${framesPerEffect * resolved.length} total frames '
          '(${framesPerEffect * resolved.length * bytesPerFrame} bytes) '
          'exceed the $maxFramesSingle-frame / $flashLimit byte badge flash '
          'limit and the flasher will refuse to write!');
    }
  } else if (flashing) {
    framesPerEffect =
        math.min(120, math.max(1, maxFramesSingle ~/ resolved.length));
    if (resolved.length > 1) {
      print('[*] Auto-budgeted $framesPerEffect frames/effect to fit '
          '$flashLimit byte badge flash across ${resolved.length} effect(s)'
          '${playlist ? ", merged into one playlist slot" : ""}');
    }
  } else {
    framesPerEffect = 120;
  }

  if (flashing && resolved.length > 1) {
    final double lap = framesPerEffect / 15.0;
    stderr.writeln(
        '[!] Flashing ${resolved.length} effects is SUPPORTED but not recommended '
        'for the best display: each is re-rendered at $framesPerEffect frames '
        '(~${lap.toStringAsFixed(1)}s/lap vs ~8.0s solo) - same animation, '
        'visibly coarser motion. Flash fewer effects (or one playlist) for top quality.');
  }

  // ---- generate ------------------------------------------------------------
  final String outdir = a['outdir'] as String;
  Directory(outdir).createSync(recursive: true);
  final List<List<List<bool>>> playlistFrames = [];
  final List<String> pngPaths = [];
  final List<int> flashSpeeds = [];
  final List<Uint8List> slotPayloads = [];
  final List<int> slotFrames = [];
  final List<List<String>> slotHexSegments = [];
  int playlistPortraitCount = 0;

  for (final name in resolved) {
    final CustomFx fx = customFxById(name)!;
    final List<List<List<bool>>> frames = generateFxFrames(
        (name, expandedText, framesPerEffect, bakedGlyphs));

    if ((a['preview'] as bool) && !playlist) {
      await preview(name, frames, fps: fps, portrait: fx.portrait);
    }

    if (playlist) {
      playlistFrames.addAll(frames);
      if (fx.portrait) playlistPortraitCount++;
    } else {
      final String path = '$outdir/$name.png';
      saveSpritesheet(frames, path, rotate180: a['rotate-180'] as bool);
      if (a['gif'] as bool) {
        saveGif(frames, '$outdir/$name.gif',
            fps: fps, portrait: fx.portrait);
      }
      pngPaths.add(path);
      flashSpeeds.add(speed ?? fx.defaultSpeed);
      slotPayloads.add(hexSegmentsToBytes(packCustomFxHex(frames)));
      slotHexSegments.add(packCustomFxHex(frames));
      slotFrames.add(frames.length);
    }
  }

  if (playlist) {
    if (!flashing && playlistFrames.length > maxFramesSingle) {
      stderr.writeln('[!] playlist holds ${playlistFrames.length} frames '
          '(${playlistFrames.length * bytesPerFrame} B payload) - over the '
          '$flashLimit byte badge flash budget. Re-run with --flash to auto-budget, or pass --frames N.');
    }
    // A playlist renders upright only when EVERY effect is portrait.
    final bool allPortrait = playlistPortraitCount != 0 &&
        playlistPortraitCount == resolved.length;
    if (playlistPortraitCount != 0 && !allPortrait) {
      stderr.writeln('[!] playlist mixes $playlistPortraitCount portrait '
          'effect(s) with landscape ones - preview/GIF keep the physical layout '
          '(turn the badge for the portrait parts). Pure portrait / pure '
          'landscape playlists render upright.');
    }
    if (a['preview'] as bool) {
      await preview('playlist', playlistFrames,
          fps: fps, loops: 1, portrait: allPortrait);
    }
    final String path = '$outdir/playlist.png';
    saveSpritesheet(playlistFrames, path, rotate180: a['rotate-180'] as bool);
    if (a['gif'] as bool) {
      saveGif(playlistFrames, '$outdir/playlist.gif',
          fps: fps, portrait: allPortrait);
    }
    pngPaths
      ..clear()
      ..add(path);
    flashSpeeds
      ..clear()
      ..add(speed ?? 8);
    slotPayloads
      ..clear()
      ..add(hexSegmentsToBytes(packCustomFxHex(playlistFrames)));
    slotHexSegments
      ..clear()
      ..add(packCustomFxHex(playlistFrames));
    slotFrames
      ..clear()
      ..add(playlistFrames.length);
  }

  if (flashBle && !playlist && resolved.length > 1) {
    fail('--ble currently supports ONE effect per run (or a --playlist) - '
        'the app-proven BLE message is a single Mode.animation slot.');
  }

  if (flashNative) {
    try {
      await flashNativeBadge(slotPayloads, flashSpeeds, slotFrames);
    } on BadgeUsbException catch (e) {
      stderr.writeln('[!] ${e.message}');
      exit(1);
    }
  } else if (flashBle) {
    await flashOverBle(slotHexSegments, flashSpeeds,
        fast: a['ble-fast'] as bool);
  } else if (flashPython) {
    flashToBadge(pngPaths, flashSpeeds,
        python: resolveFlashPython(explicit: a['python'] as String?),
        flasher: (a['flasher'] as String?) ?? defaultFlasher());
  }
}

/// Native flash: protocol buffer over libusb (see lib/flash_buffer.dart
/// and lib/native_usb.dart - byte-parity with lednamebadge.py).
Future<void> flashNativeBadge(List<Uint8List> payloads, List<int> speeds,
    List<int> frameCounts) async {
  final int totalFrames = frameCounts.fold<int>(0, (a, b) => a + b);
  final int payloadBytes = payloads.fold<int>(0, (a, b) => a + b.length);
  final int padded = ((64 + payloadBytes + 63) ~/ 64) * 64;
  print('[*] Flash payload: $totalFrames frames x $bytesPerFrame B = '
      '${totalFrames * bytesPerFrame} B + $flashHeaderBytes B header -> '
      '$padded B of $flashLimit B (${flashLimit - padded} B headroom)');
  if (padded > flashLimit) {
    stderr.writeln('[!] Payload is ${padded - flashLimit} bytes over the 8 KB '
        'flash budget - refusing to write. Re-run with --flash '
        '(auto-budgeting) or fewer/shorter slots.');
    exit(1);
  }
  final Uint8List buf = buildFlashBuffer(
      slotPayloads: payloads,
      speeds: speeds,
      modes: List<int>.filled(payloads.length, 5),
      date: DateTime.now());
  print('[*] Flashing ${payloads.length} slot(s) via USB (native libusb)...');
  final BadgeUsb usb = BadgeUsb.open();
  try {
    usb.writeBuffer(buf, onProgress: (sent, total) {
      if (sent % 16 == 0 || sent == total) {
        stdout.write('\r[*] written $sent/$total chunks ');
      }
    });
    stdout.writeln('');
  } finally {
    usb.close();
  }
  print('[+] Badge flashed successfully!');
}

// =============================================================================
// --scan / --ble (bluez transport, lib/bluez_transport.dart)
// =============================================================================

/// `led-badge --scan`: list badges advertising the transfer service.
Future<int> scanBadgesCli({String? address}) async {
  print('[*] Opening Bluetooth (bluetoothd/bluez)...');
  BadgeBle ble;
  try {
    ble = await BadgeBle.open();
  } on BleTransportException catch (e) {
    stderr.writeln('[!] $e');
    return 1;
  }
  try {
    print('[*] Scanning for badges (service fee0)...');
    late final Future<DiscoveredBadge> found;
    found = ble.scanForBadge(
      address: address,
      onWindowOpen: () => print(
          '[*] Window open (25s). Press the badge\'s discover button NOW...'),
    );
    final DiscoveredBadge badge = await found;
    print('[+] Found: ${badge.name.isEmpty ? "(unnamed)" : badge.name}  '
        '${badge.address}  rssi=${badge.rssi}');
    print('[+] Flash it with: led-badge <effect> --ble  '
        '(press discover again when prompted)');
    return 0;
  } on BleTransportException catch (e) {
    stderr.writeln('[!] $e');
    return 1;
  } finally {
    await ble.close();
  }
}

/// `led-badge <effect> --ble`: app-proven message format
/// (Message -> Data -> 16-byte chunks) written over GATT.
Future<void> flashOverBle(List<List<String>> slotHex, List<int> speeds,
    {bool fast = false}) async {
  print('[*] Opening Bluetooth (bluetoothd/bluez)...');
  BadgeBle ble;
  try {
    ble = await BadgeBle.open();
  } on BleTransportException catch (e) {
    stderr.writeln('[!] $e');
    exit(1);
  }
  try {
    final Future<DiscoveredBadge> pending = ble.scanForBadge(
      onWindowOpen: () => print('[*] Scanning - press the badge\'s '
          'discover button NOW (advertising comes in bursts)'),
    );
    final DiscoveredBadge badge = await pending;
    print('[+] Found: ${badge.name.isEmpty ? "(unnamed)" : badge.name} '
        '${badge.address} (rssi ${badge.rssi})');

    // Build the exact message the app sends: one Mode.animation message
    // per slot, packed by the shared badge_protocol converter.
    final List<Message> messages = <Message>[];
    for (int i = 0; i < slotHex.length; i++) {
      final int lvl = (speeds[i]).clamp(1, 8);
      messages.add(Message(
        text: slotHex[i],
        mode: Mode.animation,
        speed: Speed.values[lvl - 1],
        flash: false,
        marquee: false,
      ));
    }
    final List<List<int>> chunks =
        DataToByteArrayConverter().convert(Data(messages: messages));
    print('[*] Flashing ${slotHex.length} slot(s) over BLE: '
        '${chunks.length} chunks x 16 B '
        '(${chunks.length * 16} B total)...');

    await ble.writeChunks(
      badge,
      chunks: chunks,
      fast: fast,
      onProgress: (sent, total) {
        if (sent % 16 == 0 || sent == total) {
          stdout.write('\r[*] written $sent/$total chunks ');
        }
      },
    );
    stdout.writeln('');
    print('[+] Badge flashed successfully over BLE!');
  } on BleTransportException catch (e) {
    stderr.writeln('[!] $e');
    exit(1);
  } catch (e) {
    stderr.writeln('[!] BLE transfer failed: $e');
    exit(1);
  } finally {
    await ble.close();
  }
}

// =============================================================================
// --install-udev
// =============================================================================

/// Upstream rules file (led-name-badge-ls32/99-led-badge-44x11.rules),
/// embedded so the command works even outside a source checkout.
/// Byte-identical to upstream - deliberately NOT edited; the desktop
/// app's HID permission strategy is "run as root" for now (upstream's
/// own FIXME on the hidraw line applies).
const String _kUdevRulesFallback = '''
#
# Debian/Ubuntu:
# Drop this file into /lib/udev/rules.d and unplug and re-plug your device.
# This should change the permissions so that sudo is no longer needed.
#
# MODE="0666" is not recommended for multi-user systems.

SUBSYSTEM=="usb",  ATTRS{idVendor}=="0416", ATTRS{idProduct}=="5020", MODE="0666"
# FIXME: the following line is not sufficient for pyhidapi.
KERNEL=="hidraw*", ATTRS{idVendor}=="0416", ATTRS{idProduct}=="5020", ATTRS{busnum}=="1", MODE="0666"
''';

/// Writes /etc/udev/rules.d/99-led-badge-44x11.rules (via sudo, prompt
/// passed straight to your terminal), reloads udev and triggers the USB
/// subsystem so a re-plug is not strictly required.
Future<int> installUdev() async {
  const String dest = '/etc/udev/rules.d/99-led-badge-44x11.rules';
  // Fully self-contained: the embedded copy below IS the source of truth
  // (byte-identical to the upstream flasher repo's file) - installing the
  // tool never depends on a source checkout being present.
  final File tmp =
      File('${Directory.systemTemp.path}/led-badge-udev.rules');
  tmp.writeAsStringSync(_kUdevRulesFallback);
  print('[*] Writing embedded udev rules to $dest (sudo may prompt)...');

  // One shell so a single sudo password covers tee + udevadm; stdio
  // inherited so the prompt reaches your terminal.
  final Process proc = await Process.start(
    'sh',
    <String>[
      '-c',
      'sudo tee "\$1" < "\$2" >/dev/null && '
          'sudo udevadm control --reload-rules && '
          'sudo udevadm trigger --subsystem-match=usb && '
          'sudo udevadm trigger --subsystem-match=hidraw',
      'sh',
      dest,
      tmp.path,
    ],
    mode: ProcessStartMode.inheritStdio,
  );
  final int rc = await proc.exitCode;
  try {
    tmp.deleteSync();
  } catch (_) {}
  if (rc != 0) {
    stderr.writeln('[!] sudo/udevadm failed (exit $rc). Manual setup:');
    stderr.writeln('    sudo tee $dest < ${tmp.path}  (rules shown above)');
    stderr.writeln('    sudo udevadm control --reload-rules');
    stderr.writeln('    sudo udevadm trigger --subsystem-match=usb');
    return 1;
  }
  print('[+] udev rules installed and reloaded.');
  print('[+] Re-plug the badge once; from now on --flash works without root.');
  return 0;
}

// =============================================================================
// --list
// =============================================================================
/// --fonts: the font picker's discoverable mirror (users reach for this
/// exactly like -l for effects).
void printListedFonts() {
  print('\nFonts for --font - the SAME families the app selector offers,');
  print('downloaded on demand and cached (never pre-shipped):\n');
  for (final BadgeFontSpec f in badgeFontSpecs) {
    final String meta = f.sourceSha256 == null
        ? '(baked 5x7 table - no download; DEFAULT)'
        : 'w${f.weight} @${f.fontSize.toStringAsFixed(0)}px - '
            'google_fonts bytes sha:${f.sourceSha256!.substring(0, 12)}';
    print('  ${f.family.padRight(12)} $meta');
  }
  print('\nCache: ${defaultFontCacheDir()}');
  print('Usage: led-badge typewriter -t "Hi!" --font Roboto');
}

void printList() {
  print('Available demoscene, retro & text effects (${customFxList.length}):\n');
  for (final fx in customFxList) {
    final String tag = fx.text ? '[TEXT]' : '      ';
    final String pro = fx.portrait ? '  [portrait]' : '';
    print('  ${fx.id.padRight(13)} $tag (speed ${fx.defaultSpeed}) - ${fx.description}$pro');
  }
  final List<String> portraits =
      customFxList.where((f) => f.portrait).map((f) => f.id).toList();
  print('\nPortrait effects - badge held VERTICALLY, drawn 11 wide x 44 tall;');
  print('--preview and --gif rotate them upright (flash layout is unchanged):\n');
  print('  ${portraits.join(", ")}');
  print('\nPer-effect --text budgets, measured in RENDERED pixels for the');
  print('face you pick - no character math; a run prints a real notice per');
  print('effect whenever the chosen face overflows a budget (cropped to fit,');
  print('never rejected):\n');
  print('  sinescroll/sparkle  220px  (ticker: one lap per loop)');
  print('  typewriter            76px  (whole line within the hold)');
  print('  splitflap/glitch      44px  (strict screen width)');
  print('  bounce                42px  (own fitText cap, no scrolling)');
  print('\nNote: badge speed 1..8 plays at roughly 1.2, 1.3, 2.0, 2.4, 2.8, 4.5, 7.5 and 15 FPS,');
  print('so --preview/--gif at 18 FPS runs a little faster than the hardware will.');
  print('\nExamples:');
  print("  led-badge flythrough fire fireworks --preview");
  print(
      "  led-badge sinescroll typewriter bounce splitflap sparkle --text '38C3 🚀' --preview");
  print(
      "  led-badge flythrough twister typewriter glitch --text '38C3 💀' --playlist --flash");
  print('  led-badge palm --preview --fps 15     # portrait: rotate the badge 90°');
}

// =============================================================================
// Export (python save_spritesheet / save_gif ports)
// =============================================================================

/// Spritesheet PNG = the bitmap the badge receives when flashing.
/// [rotate180] turns every frame upside-down AND mirrored (flash-only).
void saveSpritesheet(List<List<List<bool>>> frames, String path,
    {required bool rotate180}) {
  final img.Image image =
      img.Image(width: wFrame * frames.length, height: rows);
  for (int f = 0; f < frames.length; f++) {
    List<List<bool>> frame = frames[f];
    if (rotate180) frame = rotateFxFrame(frame);
    for (int y = 0; y < rows; y++) {
      for (int x = 0; x < wPhys; x++) {
        final int v = frame[y][x] ? 255 : 0;
        image.setPixelRgba(f * wFrame + x, y, v, v, v, 255);
      }
      // Columns wPhys..wFrame-1 are the 4-col firmware padding: black.
    }
  }
  File(path).writeAsBytesSync(img.encodePng(image));
  final double kb = (frames.length * bytesPerFrame) / 1024;
  print('[+] Saved ${path.padRight(28)} (${image.width}x${image.height}, '
      '${frames.length} frames, ${kb.toStringAsFixed(1)} KB payload)');
}

/// Animated preview GIF: portrait effects upright, scaled x8, red LEDs.
void saveGif(List<List<List<bool>>> frames, String path,
    {required int fps, required bool portrait}) {
  final img.GifEncoder enc = img.GifEncoder(repeat: 0);
  final int ms = math.max(1, 1000 ~/ fps);
  for (final source in frames) {
    final List<List<bool>> grid = portrait ? transpose(source) : source;
    final int gh = grid.length;
    final int gw = grid[0].length;
    const int scale = 8;
    final img.Image im = img.Image(width: gw * scale, height: gh * scale);
    for (int y = 0; y < gh * scale; y++) {
      for (int x = 0; x < gw * scale; x++) {
        final bool on = grid[y ~/ scale][x ~/ scale];
        im.setPixelRgba(x, y, on ? 255 : 28, on ? 30 : 4, on ? 30 : 4, 255);
      }
    }
    enc.addFrame(im, duration: ms);
  }
  File(path).writeAsBytesSync(enc.finish()!);
  print('[+] Saved GIF preview: $path');
}

List<List<bool>> transpose(List<List<bool>> g) {
  final int h = g.length, w = g[0].length;
  return List.generate(w, (y) => List.generate(h, (x) => g[x][y]));
}

// =============================================================================
// In-place terminal simulator (python terminal_preview() port)
// =============================================================================
const String _redOn = '\x1b[38;2;255;45;45m';
const String _redOff = '\x1b[38;2;45;10;10m';
const String _bgOff = '\x1b[48;2;20;4;4m';
const String _reset = '\x1b[0m';
const String _hideCursor = '\x1b[?25l';
const String _showCursor = '\x1b[?25h';

/// Non-blocking single-key reader for preview controls.
class _Keys {
  final Queue<int> _q = Queue<int>();
  StreamSubscription<List<int>>? _sub;
  Completer<bool>? _signal;
  bool _savedModes = false;
  bool _prevLine = true;
  bool _prevEcho = true;

  /// Opens the keyboard in cbreak mode (mirrors what python's terminal_preview
  /// does with termios: clear ICANON so single keys arrive without Enter,
  /// clear ECHO so presses don't pollute the drawing; ISIG stays on so
  /// Ctrl+C still raises SIGINT).  Returns null when stdin is not a tty.
  static _Keys? open() {
    if (!stdin.hasTerminal) return null;
    final _Keys k = _Keys();
    try {
      k._prevLine = stdin.lineMode;
      k._prevEcho = stdin.echoMode;
      k._savedModes = true;
      stdin.lineMode = false;
      stdin.echoMode = false;
      k._sub = stdin.listen((bytes) {
        k._q.addAll(bytes);
        k._notify();
      });
    } catch (_) {
      k.restore();
      return null;
    }
    return k;
  }

  void _notify() {
    final Completer<bool>? c = _signal;
    if (c != null && !c.isCompleted) c.complete(true);
  }

  /// Puts the terminal back exactly as it was found.
  void restore() {
    if (!_savedModes) return;
    _savedModes = false;
    try {
      stdin.lineMode = _prevLine;
    } catch (_) {}
    try {
      stdin.echoMode = _prevEcho;
    } catch (_) {}
  }

  /// Event-driven single-key wait.  Every wait MUST yield to the event loop
  /// (a synchronous sleep() would starve it and the stdin stream events could
  /// never be delivered - that is exactly why the first control-key attempt
  /// "did nothing").
  Future<int?> next({Duration? timeout}) async {
    if (_q.isNotEmpty) return _q.removeFirst();
    final Completer<bool> c = Completer<bool>();
    _signal = c;
    Timer? t;
    if (timeout != null) {
      t = Timer(timeout, () {
        if (!c.isCompleted) c.complete(true);
      });
    }
    await c.future;
    t?.cancel();
    if (_signal == c) _signal = null;
    return _q.isEmpty ? null : _q.removeFirst();
  }

  Future<void> close() async => _sub?.cancel();
}

/// True when stdout is (or behaves like) an interactive terminal.
/// Dart's [Stdout.hasTerminal] reports false under some pty harnesses
/// (verified against `pty.fork()`), so fall back to /proc on Linux.
bool _stdoutIsTty() {
  if (stdout.hasTerminal) return true;
  try {
    final String link =
        File('/proc/self/fd/1').resolveSymbolicLinksSync();
    return link.startsWith('/dev/pts') || link == '/dev/tty';
  } catch (_) {
    return false;
  }
}

Future<void> preview(String name, List<List<List<bool>>> frames,
    {required int fps, int loops = 2, required bool portrait}) async {
  if (!_stdoutIsTty()) {
    stderr.writeln('[!] --preview needs an interactive terminal; skipping '
        '[$name] (stdout is redirected). Use --gif for a viewable preview.');
    return;
  }
  if (frames.isEmpty) return;

  // View grid: portrait effects transposed so they stand upright.
  List<List<bool>> view(int i) => portrait ? transpose(frames[i]) : frames[i];
  final int gh = view(0).length;
  final int gw = view(0)[0].length;
  final int termRows = (gh + 1) ~/ 2; // 2 terminal rows per LED row pair
  final int boxHeight = termRows + 2;
  final String border = '+${'-' * gw}+';

  int termLines = 0;
  try {
    termLines = stdout.terminalLines;
  } catch (_) {
    termLines = 0; // unknown - skip the scroll hint
  }
  if (termLines > 0 && boxHeight + 2 > termLines) {
    stderr.writeln('[!] Preview needs ${boxHeight + 2} terminal lines, this '
        'one has $termLines - [$name] will scroll. Enlarge the '
        'terminal or use --gif for a rotatable preview.');
  }

  final _Keys? keys = _Keys.open();
  // Ctrl+C cancels the whole preview run: restore the terminal first.
  final StreamSubscription<ProcessSignal> sigint =
      ProcessSignal.sigint.watch().listen((_) {
    keys?.restore();
    stdout.write('$_reset$_showCursor\n[!] Preview cancelled.');
    try {
      stdout.flush();
    } on StateError {
      // sink already bound/closed - bytes still forwarded
    }
    exit(130);
  });

  bool paused = false;
  final String hint = keys != null
      ? 'SPACE pause · n/b step · q next effect · Ctrl+C cancel all'
      : 'Ctrl+C cancel all';
  final String orientation =
      portrait ? ' · portrait, hold badge vertically' : '';
  print('\n=== [$name] (${frames.length} frames @ $fps FPS$orientation) — $hint ===');
  stdout.write(_hideCursor + '\n' * boxHeight);

  void draw(int idx) {
    final String pauseTag = paused ? '  [PAUSED]' : '';
    final List<String> lines = <String>[
      '\x1b[${boxHeight}F$border  $name [${idx + 1}/${frames.length}]$pauseTag'
    ];
    final List<List<bool>> grid = view(idx);
    for (int r = 0; r < gh; r += 2) {
      final StringBuffer out = StringBuffer();
      final bool lastOdd = (r + 1) >= gh;
      for (int c = 0; c < gw; c++) {
        final bool top = grid[r][c];
        if (lastOdd) {
          out.write('$_reset${top ? _redOn : _redOff}▀');
        } else {
          final bool bot = grid[r + 1][c];
          if (top && bot) {
            out.write('$_redOn█');
          } else if (top && !bot) {
            out.write('$_redOn$_bgOff▀');
          } else if (!top && bot) {
            out.write('$_redOn$_bgOff▄');
          } else {
            out.write('$_redOff$_bgOff·');
          }
        }
      }
      lines.add('|$out$_reset|');
    }
    lines.add(border);
    stdout.write('${lines.join("\n")}\n');
    // NOTE: deliberately NO flush() here (nor anywhere in the frame loop):
    // IOSink.write() forwards to the TTY immediately, while flush() binds
    // the sink until its future completes - any write racing that window
    // throws "StreamSink is bound to a stream" (the original preview
    // crash). Flush only when nothing else will ever write again.
  }

  final int frameMs = math.max(1, 1000 ~/ fps);

  try {
    for (int loop = 0; loop < loops; loop++) {
      int idx = 0;
      while (idx < frames.length) {
        draw(idx);
        if (keys == null) {
          // Async delay (never sleep(): it would block the event loop and
          // prevent even SIGINT/stdin delivery between frames).
          await Future<void>.delayed(Duration(milliseconds: frameMs));
          idx++;
          continue;
        }
        if (!paused) {
          // Frame period, waking early on a key press - event-driven so the
          // stdin stream actually gets pumped while waiting.
          final int? key = await keys.next(
              timeout: Duration(milliseconds: frameMs));
          if (key == 32 /* space */) {
            paused = true;
            continue; // freeze: same frame stays on screen
          }
          if (key == 113 /* q */) {
            return;
          }
          idx++;
        } else {
          final int key = await keys.next() ?? 0;
          if (key == 32) {
            paused = false;
          } else if (key == 110 || key == 46 || key == 13) {
            // n . \r - step forward
            idx = math.min(idx + 1, frames.length - 1);
          } else if (key == 98 || key == 44) {
            // b , - step back
            idx = math.max(idx - 1, 0);
          } else if (key == 113) {
            return;
          }
        }
      }
    }
  } finally {
    await sigint.cancel();
    keys?.restore();
    await keys?.close();
    stdout.write('$_reset$_showCursor');
    try {
      await stdout.flush();
    } on StateError {
      // sink already bound/closed - the reset bytes were still forwarded
    }
  }
}

// =============================================================================
// USB flashing - delegation to the upstream lednamebadge flasher
// =============================================================================
void flashToBadge(
    List<String> pngPaths, List<int> speeds, {required String python, required String flasher}) {
  if (!File(flasher).existsSync()) {
    stderr.writeln('[!] Flasher script not found at: $flasher');
    stderr.writeln('    Setup: git clone https://github.com/fossasia/led-name-badge-ls32');
    stderr.writeln('    next to this repo (or inside it), or pass --flasher '
        '/path/to/led-badge-11x44.py / set \$LED_BADGE_FLASHER.');
    exit(1);
  }
  final String modesArg = List.filled(pngPaths.length, '5').join(',');
  final String speedsArg = speeds.join(',');

  // Report real flash usage: 66 B per frame + 64 B header, padded to 64.
  int totalFrames = 0;
  for (final p in pngPaths) {
    final img.Image? im = img.decodeImage(File(p).readAsBytesSync());
    if (im == null || im.height != rows) {
      stderr.writeln('[!] $p is ${im?.height ?? '?'}px tall, expected $rows');
      exit(1);
    }
    totalFrames += im.width ~/ wFrame;
  }
  final int payload = totalFrames * bytesPerFrame;
  final int padded = ((payload + flashHeaderBytes + 63) ~/ 64) * 64;
  final int headroom = flashLimit - padded;
  print('[*] Flash payload: $totalFrames frames x $bytesPerFrame B = $payload B '
      '+ $flashHeaderBytes B header -> $padded B of $flashLimit B ($headroom B headroom)');
  if (headroom < 0) {
    stderr.writeln('[!] Payload is ${-headroom} bytes over the 8 KB flash '
        'budget - the flasher will refuse to write. Re-run with --flash '
        '(auto-budgeting) or fewer/shorter slots.');
  }

  final List<String> cmd = [
    python,
    flasher,
    '-m',
    modesArg,
    '-s',
    speedsArg,
    ...pngPaths.map((p) => ':${File(p).absolute.path}:'),
  ];
  print('[*] Flashing ${pngPaths.length} slot(s) via USB:\n    ${cmd.join(' ')}');
  final ProcessResult r = Process.runSync(cmd.first, cmd.sublist(1));
  stdout.write(r.stdout);
  stderr.write(r.stderr);
  if (r.exitCode != 0) {
    stderr.writeln(
        '[!] Flasher exited with code ${r.exitCode} - badge NOT written.');
    exit(r.exitCode);
  }
  print('[+] Badge flashed successfully!');
}