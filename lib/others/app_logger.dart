import 'package:logger/logger.dart';
import 'file_log_output_stub.dart'
    if (dart.library.io) 'file_log_output_io.dart';

/// App-wide logger.
///
/// Besides the console it mirrors every line to a file when the platform has
/// a filesystem (`file_log_output_*`): release builds swallow `print` output
/// (verified — a redirected stdout stays empty through a whole BLE transfer),
/// which leaves no way to diagnose transfer failures after the fact.
///
/// An explicit [ProductionFilter] is required: the default DevelopmentFilter
/// gates everything behind `assert()`, which release builds strip — so in
/// release EVERY log line was being dropped before reaching any output.
final LogOutput? _fileLogOutput = createFileLogOutput();

final Logger logger = Logger(
  filter: ProductionFilter(),
  // Timestamps are essential for post-mortems (hung writes show up as gaps).
  printer: SimplePrinter(printTime: true, colors: false),
  output: MultiOutput([ConsoleOutput(), _fileLogOutput]),
);