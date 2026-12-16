import 'dart:io';

import 'package:logger/logger.dart';

/// First writable directory wins: the session tmpdir (used for the root-run
/// desktop app), then the system temp directory as a portable last resort.
///
/// The probe opens the EXACT target file for append, not just the directory:
/// the root-run app owns its log as root, and a directory-valid probe used to
/// let AdvancedFileOutput crash on EACCES afterwards (took down a test run).
/// Unit tests are excluded outright — they have no use for a shared log file.
LogOutput? createFileLogOutput() {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return null;

  final systemTemp = Directory.systemTemp.path;
  for (final dir in <String>['/tmp/opencode', '/tmp', systemTemp]) {
    try {
      final File logFile = File('$dir/badgemagic.log');
      // Opens (creating when missing) AND validates write access; throws
      // PathAccessException for e.g. root-owned files when running unprivileged.
      logFile.openSync(mode: FileMode.append).closeSync();

      return AdvancedFileOutput(
        path: '$dir/badgemagic.log',
        overrideExisting: false,
        // Disable rotation: a single growing file is easiest to inspect.
        maxFileSizeKB: -1,
        maxDelay: const Duration(milliseconds: 250),
        writeImmediately: [
          Level.trace,
          Level.debug,
          Level.info,
          Level.warning,
          Level.error,
          Level.fatal,
        ],
      );
    } catch (_) {
      // Try the next candidate directory.
    }
  }
  return null;
}