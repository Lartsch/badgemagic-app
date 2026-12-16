/// BLE transport for the badge, driven directly by package:bluez
/// (D-Bus -> bluetoothd). Mirrors the app's transfer semantics
/// (lib/communication/write_state.dart): write-with-response, 3 retries
/// per chunk, no inter-chunk pacing (ack-synchronized on both sides since
/// docs/BACKLOG.md S7), 300 ms settle before/after, and a
/// disconnect right after the last chunk counts as success.
library;

import 'dart:async';
import 'dart:io';

import 'package:bluez/bluez.dart';

/// A badge found during a discovery window.
class DiscoveredBadge {
  final String address;
  final String name;
  final int rssi;
  const DiscoveredBadge(
      {required this.address, required this.name, required this.rssi});
}

/// All BLE failures surface as this with an action-oriented message.
class BleTransportException implements Exception {
  final String message;
  BleTransportException(this.message);
  @override
  String toString() => message;
}

/// Friendly wrap for raw D-Bus errors.
String describeBluezError(Object e, String doing) {
  final String s = e.toString();
  if (s.contains('NotReady')) {
    return '$doing failed: Bluetooth adapter not ready '
        '(start it: sudo systemctl start bluetooth / check rfkill).';
  }
  if (s.contains('Failed:')) {
    return '$doing failed: $s - the badge likely left discover mode; '
        'press its discover button again and retry.';
  }
  if (s.contains('AlreadyConnected')) return '$doing: connected already';
  if (s.contains('NoReply') || s.contains('Timeout')) {
    return '$doing timed out waiting for the Bluetooth daemon.';
  }
  return '$doing failed: $s';
}

class BadgeBle {
  final BlueZClient client;
  final BlueZAdapter? _adapter;
  bool _dirty = false; // discovery/connect touched - ensure cleanup

  BadgeBle._(this.client, this._adapter);

  /// Connect to bluetoothd and pick a powered adapter.
  static Future<BadgeBle> open({Duration timeout = const Duration(seconds: 8)}) async {
    final BlueZClient client = BlueZClient();
    try {
      await client.connect().timeout(timeout);
    } catch (e) {
      try {
        await client.close();
      } catch (_) {}
      throw BleTransportException(
          'Cannot reach the Bluetooth daemon (D-Bus org.bluez): $e\n'
          '    Fix: sudo systemctl enable --now bluetooth');
    }
    if (client.adapters.isEmpty) {
      try {
        await client.close();
      } catch (_) {}
      throw BleTransportException(
          'No Bluetooth adapter. Plug/attach one (VM: VM > Removable '
          'Devices > Bluetooth > Connect) and check rfkill.');
    }
    final BlueZAdapter adapter = client.adapters.first;
    if (!adapter.powered) {
      try {
        await client.close();
      } catch (_) {}
      throw BleTransportException(
          'Bluetooth adapter "${adapter.name}" is powered off - '
          'switch it on (bluetoothctl power on).');
    }
    return BadgeBle._(client, adapter);
  }

  /// Scan for badges advertising the transfer service.
  ///
  /// The badge only advertises for ~10 s after its discover button is
  /// pressed, so this completes EARLY on first match instead of waiting
  /// out the window. Matching POLLS the device list (BlueZ fills the
  /// advertisement's service UUIDs a moment after object creation - a
  /// pure deviceAdded check races against that) plus reacts to
  /// deviceAdded events immediately.
  Future<DiscoveredBadge> scanForBadge({
    Duration window = const Duration(seconds: 25),
    void Function()? onWindowOpen,
    String? address,
  }) async {
    final BlueZAdapter adapter = _adapter!;
    _dirty = true;
    final completer = Completer<DiscoveredBadge>();
    DiscoveredBadge badgeOf(BlueZDevice d) => DiscoveredBadge(
        address: d.address, name: d.name, rssi: d.rssi);
    bool matches(BlueZDevice d) {
      if (address != null && d.address.toLowerCase() != address.toLowerCase()) {
        return false;
      }
      final List<String> uu =
          d.uuids.map((u) => u.toString().toLowerCase()).toList();
      // fee0 ONLY: writeChunks() seizes a fee0/fee1 characteristic below, so
      // completing on `LSLED` name alone (or on a f055-only cache entry) can
      // hand it a device the seize loop can never use — the stale-cache
      // phantom match the app fixed in ScanState (docs/BACKLOG.md T2).
      return uu.any((u) => u.contains('fee0'));
    }

    // LIVE-ADVERTISE evidence: BlueZ re-emits known devices' cached
    // properties (name, fee0 services) when discovery starts, and our own
    // 250 ms poll re-counts that same stale device forever — a report
    // counter forges its own proof. Only one thing cannot be faked from
    // cache: the RSSI value MOVING (fresh radio packets). rssi == 0 is
    // BlueZ's "never measured this session" — never live. Field note:
    // a phantom match once connected a silent badge and timed out.
    final Map<String, int> firstRssi = <String, int>{};
    bool liveAdvertisement(BlueZDevice d) {
      final int r = d.rssi;
      // Record 0 as the "unmeasured" baseline: the 0 -> value transition IS
      // the movement, and forgetting the 0 anchored the baseline to the
      // first live reading itself (self-comparison, match never fired).
      final int baseline = firstRssi.putIfAbsent(d.address, () => r);
      if (r == 0) return false; // never measured: cache-only, not live
      return r != baseline;
    }

    void tryComplete() {
      if (completer.isCompleted) return;
      for (final d in client.devices) {
        if (matches(d) && liveAdvertisement(d)) {
          completer.complete(badgeOf(d));
          return;
        }
      }
    }

    final Set<String> reported = <String>{};
    void report(BlueZDevice d) {
      if (reported.add(d.address)) {
        final List<String> uu =
            d.uuids.map((u) => u.toString().toLowerCase()).toList();
        stdout.writeln(
            '[scan] seen ${d.address} name="${d.name}" uuids=$uu'
            '${matches(d) ? "  -> MATCH" : ""}');
      }
    }

    final StreamSubscription<BlueZDevice> sub =
        client.deviceAdded.listen((d) {
      report(d);
      tryComplete();
    });

    onWindowOpen?.call();
    // startDiscovery lives INSIDE the try so a failure (e.g. bluez
    // "In Progress") still reaches the finally that cancels `sub` — the
    // throw below used to leak the deviceAdded listener.
    try {
      try {
        await adapter.startDiscovery();
        stdout.writeln(
            '[scan] discovery started (discovering=${adapter.discovering})');
      } catch (e) {
        if (!completer.isCompleted) {
          throw BleTransportException(describeBluezError(e, 'startDiscovery'));
        }
      }
      final DateTime deadline = DateTime.now().add(window);
      final Map<String, int> lastSeenRssi = <String, int>{};
      while (!completer.isCompleted &&
          DateTime.now().isBefore(deadline)) {
        for (final d in client.devices) {
          report(d);
          // Diagnostic trace: does BlueZ actually move the RSSI property
          // for the fee0 candidate while it advertises? Prints only when
          // the value changes (or first sighting).
          if (matches(d) && lastSeenRssi[d.address] != d.rssi) {
            lastSeenRssi[d.address] = d.rssi;
            stdout.writeln('[scan] ${d.address} rssi=${d.rssi} '
                '(base=${firstRssi[d.address] ?? "<unset>"})');
          }
        }
        tryComplete();
        if (completer.isCompleted) break;
        await Future.delayed(const Duration(milliseconds: 250));
      }
      if (!completer.isCompleted) {
        stdout.writeln('[scan] window closed; ${reported.length} device(s) '
            'observed, none matched');
        throw BleTransportException(
            'No badge found in ${window.inSeconds}s. Power the badge, press '
            'its discover button while scanning, and retry.');
      }
      return await completer.future;
    } finally {
      await sub.cancel();
      try {
        await adapter.stopDiscovery();
      } catch (_) {}
    }
  }

  /// Connect to [device], verify the transfer service, write [chunks]
  /// (16-byte pieces, write-with-response) and disconnect.
  Future<void> writeChunks(
    DiscoveredBadge badge, {
    required List<List<int>> chunks,
    void Function(int sent, int total)? onProgress,
    Duration connectTimeout = const Duration(seconds: 8),
    bool fast = false,
  }) async {
    _dirty = true;
    // Resolve a live BlueZDevice handle for the address.
    BlueZDevice? device;
    for (final d in client.devices) {
      if (d.address.toLowerCase() == badge.address.toLowerCase()) {
        device = d;
        break;
      }
    }
    if (device == null) {
      throw BleTransportException(
          'Badge ${badge.address} no longer known to BlueZ - rescan.');
    }

    // The badge can reject an immediate re-connect after a previous
    // disconnect window (le-connection-abort-by-local) - back off and
    int connectAttempt = 0;
    while (true) {
      connectAttempt++;
      try {
        await device.connect().timeout(connectTimeout);
        break;
      } catch (e) {
        // BlueZ keeps retrying behind our timeout (observed: our 8s wrapper
        // threw while the link appeared seconds later), and the badge
        // advertises in bursts with 3.7-15.5s gaps — so treat timeouts as
        // transient and cover several burst windows. If the deferred
        // connection lands between attempts, accept it.
        if (device.connected) break;
        final String err = e.toString();
        final bool transient = err.contains('le-connection-abort-by-local') ||
            err.toLowerCase().contains('timeout');
        if (transient && connectAttempt < 4) {
          stdout.writeln('[*] connect attempt $connectAttempt did not land — '
              'advertising comes in bursts; retrying in 2s '
              '(keep the discover button pressed)');
          await Future.delayed(const Duration(seconds: 2));
          if (device.connected) break;
          continue;
        }
        throw BleTransportException(
            '${describeBluezError(e, "Connecting to ${badge.name} (${badge.address})")}'
            '\n    The badge advertises in bursts — press its discover button '
            'again (keep it pressed) and re-run.');
      }
    }

    try {
      // Wait for GATT resolution. Observed on CH583 badge + Intel AX211:
      // the first Exchange-MTU response can be lost to an ACL framing
      // quirk around the LE 2M PHY switch, and bluez only recovers via
      // its ~30 s ATT transaction retry - after which the link tends to
      // drop within seconds, so poll fast and seize immediately.
      final DateTime resolveDeadline =
          DateTime.now().add(const Duration(seconds: 45));
      while (!device.servicesResolved &&
          DateTime.now().isBefore(resolveDeadline)) {
        if (!device.connected) {
          throw BleTransportException(
              'Connection dropped before service resolution - retry with '
              'the badge freshly in discover mode.');
        }
        await Future.delayed(const Duration(milliseconds: 150));
      }
      BlueZGattCharacteristic? characteristic;
      final DateTime seizeDeadline =
          DateTime.now().add(const Duration(seconds: 3));
      while (characteristic == null && DateTime.now().isBefore(seizeDeadline)) {
        for (final s in device.gattServices) {
          if (s.uuid.toString().toLowerCase().contains('fee0')) {
            for (final c in s.characteristics) {
              if (c.uuid.toString().toLowerCase().contains('fee1')) {
                characteristic = c;
              }
            }
          }
        }
        if (characteristic == null) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }
      if (characteristic == null) {
        throw BleTransportException(
            'Connected, but service fee0/fee1 never materialized '
            '(resolution ${device.servicesResolved ? "flagged" : "never flagged"}). '
            'Retry with the badge in discover mode, or use USB --flash.');
      }

      // like the app's WriteState: settle before the first write
      await Future.delayed(const Duration(milliseconds: 300));

      // Best-effort LE interval nudge (docs/BACKLOG.md S5): the granted
      // connection interval dominates write latency. Non-root runs fail
      // with a one-line note and proceed unchanged; tuning happens before
      // the stopwatch so it is never counted as transfer time.
      await tightenConnectionInterval(
          address: badge.address, log: stdout.writeln);

      // Write-Without-Response only when requested (--ble-fast) AND the
      // badge advertises it — currently it does NOT, so every run uses
      // with-response writes, which are self-throttling by the ack.
      // Inter-chunk pacing was removed entirely (S7): same as the app
      // default now; measured loop turnaround is 1-2 ms either way.
      final bool wwr = characteristic.flags
          .contains(BlueZGattCharacteristicFlag.writeWithoutResponse);
      final bool useWwr = fast && wwr;
      final BlueZGattCharacteristicWriteType type = useWwr
          ? BlueZGattCharacteristicWriteType.command
          : BlueZGattCharacteristicWriteType.request;
      stdout.writeln('[*] write mode: '
          '${useWwr ? "withOUT response (fastest)" : "with-response, no pacing"}'
          ' | char supports write-without-response: $wwr');

      final DateTime streamStart = DateTime.now();
      final int total = chunks.length;
      int sent = 0;
      for (final List<int> chunk in chunks) {
        bool written = false;
        for (int attempt = 1; attempt <= 3 && !written; attempt++) {
          try {
            // No timeout here meant a hung bluez WriteValue blocked the CLI
            // forever — the exact wedge the app's write watchdog fixed
            // (docs/BACKLOG.md T3).
            await characteristic
                .writeValue(chunk, type: type)
                .timeout(const Duration(seconds: 10));
            written = true;
          } catch (e) {
            final String err = e.toString();
            if (e is TimeoutException) {
              // Teardown BEFORE the retry ladder: a stalled D-Bus
              // WriteValue stays stalled, so drop the link first. The next
              // attempt then fails fast with NotConnected/Disconnected and
              // keeps the existing last-chunk tolerance semantics below.
              stdout.writeln('[!] write attempt $attempt timed out on chunk '
                  '${sent + 1}/$total - disconnecting to unwedge the stack');
              try {
                await device.disconnect().timeout(const Duration(seconds: 4));
              } catch (_) {}
            }
            final bool hardDisconnect = err.contains('Disconnected') ||
                err.contains('NotConnected') ||
                err.contains('Host is down');
            if (hardDisconnect) {
              if (sent + 1 >= total) {
                // badge acknowledges the last chunk by power-cycling
                // its display - same tolerance as the app
                written = true;
                break;
              }
              throw BleTransportException(
                  'Badge disconnected during transfer '
                  '(${sent + 1}/$total chunks). Press discover and retry.');
            }
            if (attempt == 3) {
              throw BleTransportException(
                  'Write failed after 3 attempts (${sent + 1}/$total): $e');
            }
            await Future.delayed(const Duration(milliseconds: 200));
          }
        }
        sent++;
        onProgress?.call(sent, total);
        // Inter-chunk pacing removed (S7): with-response writes already
        // synchronize on the badge's ATT ack — flooding is impossible, and
        // the 120 ms delay tripled wall-clock (app default is unpaced too).
      }
      final int ms = DateTime.now().difference(streamStart).inMilliseconds;
      stdout.writeln('[*] streamed $total chunks in '
          '${(ms / 1000).toStringAsFixed(1)} s '
          '(${(ms / total).round()} ms/chunk)');
      await Future.delayed(const Duration(milliseconds: 300));
    } finally {
      try {
        await device.disconnect().timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
  }

  /// Always close or the D-Bus socket keeps the process alive.
  Future<void> close() async {
    if (_dirty) {
      try {
        final BlueZAdapter? adapter = _adapter;
        if (adapter != null && adapter.discovering) {
          await adapter.stopDiscovery();
        }
      } catch (_) {}
    }
    try {
      await client.close();
    } catch (_) {}
  }
}
/// Best-effort LE connection-interval nudge (docs/BACKLOG.md S5; mirrors
/// lib/others/linux_interval_tuner.dart in the app).
///
/// The granted connection interval dominates write latency: a ~125 ms
/// grant measured ~251 ms/chunk while a ~30 ms grant runs at ~60 ms.
/// `hcitool lecup` asks for 7.5-15 ms via HCI LE Connection Update; the
/// peripheral has the final say, so a refusal can never hurt. Raw HCI
/// typically needs root — failures are a single log line and the transfer
/// proceeds at the interval it already has.
Future<void> tightenConnectionInterval({
  required String address,
  required void Function(String message) log,
}) async {
  if (!Platform.isLinux) return;
  try {
    final ProcessResult con = await Process.run('hcitool', ['con'])
        .timeout(const Duration(seconds: 3));
    String? handle;
    for (final String line in con.stdout.toString().split('\n')) {
      if (line.toUpperCase().contains(address.toUpperCase())) {
        // hcitool prints decimal without 0x ("handle 65"); normalize to 0x.
        final RegExpMatch? m =
            RegExp(r'handle\s+(0x[0-9A-Fa-f]+|\d+)').firstMatch(line);
        if (m != null) {
          final String raw = m.group(1)!;
          handle = raw.startsWith('0x') || raw.startsWith('0X')
              ? '0x${raw.substring(2).padLeft(4, '0')}'
              : '0x${int.parse(raw).toRadixString(16).padLeft(4, '0')}';
        }
      }
    }
    if (handle == null) {
      log('[*] interval tune: no connection handle for $address — skipped');
      return;
    }
    // Units are 1.25 ms. Ask inside the range the badge ITSELF advertises
    // in its scan response (25-125 ms, btmon-captured): proposing below
    // 25 ms invites a peer-side rejection. 0x0014 (25 ms) - 0x0019 (~31 ms)
    // targets the fast end of what the badge accepts.
    // Supervision units are 10 ms: 0x0064=1 s (> 6 x max interval).
    final ProcessResult r = await Process.run('hcitool', [
      'lecup',
      '--handle=$handle',
      '--min=0x0014',
      '--max=0x0019',
      '--latency=0',
      '--timeout=0x0064',
    ]).timeout(const Duration(seconds: 5));
    final String out = '${r.stdout}\n${r.stderr}'.trim();
    log('[*] interval tune $handle rc=${r.exitCode}'
        '${out.isEmpty ? "" : ": ${out.split("\n").last}"}');
  } catch (e) {
    log('[*] interval tune skipped: $e');
  }
}
