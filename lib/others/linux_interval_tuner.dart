import 'dart:io';

/// Best-effort, Linux-only LE connection-interval tightening (backlog S5).
///
/// The ATT round trip is dominated by the granted connection interval: the
/// badge's ~125 ms grant measured ~251 ms per write while a ~30 ms grant
/// runs at ~60 ms (same stacks, same code path — CLI vs app comparison).
/// `hcitool lecup` issues an HCI LE Connection Update requesting 7.5–15 ms
/// intervals; the peripheral still has the final say and may negotiate
/// upward, so this can only ever help, never hurt.
///
/// Raw HCI needs root — the desktop permission strategy already is running
/// as root. Missing tools, missing permissions, or a controller/peer that
/// refuses the update are all logged and swallowed: the transfer then
/// simply proceeds at whatever interval it already has.
Future<void> tightenConnectionInterval({
  required String address,
  required void Function(String message) log,
}) async {
  if (!Platform.isLinux) return;
  try {
    final ProcessResult con =
        await Process.run('hcitool', ['con']).timeout(
      const Duration(seconds: 3),
    );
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
      log('interval tune: no connection handle for $address yet — skipped');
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
    log('interval tune $handle rc=${r.exitCode}${out.isEmpty ? "" : ": $out"}');
  } catch (e) {
    log('interval tune skipped: $e');
  }
}