// Re-export: the implementation lives in the pure badge_protocol package
// (shared with the standalone CLI tool). See packages/badge_protocol/.
export 'package:badge_protocol/byte_array_utils.dart';
// Historical passthrough: app code has always gotten `logger` (app_logger)
// through this import. badge_protocol must stay Flutter-free, so the
// chain is re-linked here at the app boundary instead.
export 'package:badgemagic/others/app_logger.dart';