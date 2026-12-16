import 'package:logger/logger.dart';

/// Fallback for platforms without filesystem access (web): console only.
LogOutput? createFileLogOutput() => null;