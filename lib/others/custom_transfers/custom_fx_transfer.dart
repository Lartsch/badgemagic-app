import 'package:badgemagic/communication/datagenerator.dart';
import 'package:badgemagic/models/data.dart';
import 'package:badgemagic/models/messages.dart';
import 'package:badgemagic/models/mode.dart';
import 'package:badgemagic/models/speed.dart';
import 'package:logger/logger.dart';

/// Transfers a bundled custom animation (custom-fx) to the badge as a
/// SINGLE `Mode.animation` (0x05) message carrying every frame.
///
/// This mirrors how the Python reference flasher sends animations:
/// one message whose length field counts all byte-columns of the
/// spritesheet (48 px stride per frame), so N-frame effects survive
/// intact instead of being resampled to the 8-frame split used by the
/// Mode.fixed preset/GIF transfers.
///
/// [hexSegments] must be packed by [packCustomFxHex] (48 px stride, blank
/// 4-px padding baked in) so the bytes match `lednamebadge.bitmap_img`
/// byte-for-byte. Golden tests cross-check that against the Python
/// reference packer; PNG decoding lives in test-only helpers.
Future<void> customTransferFxAnimation(
  Future<void> Function(DataTransferManager) transferData,
  List<String> hexSegments,
  int speedLevel, {
  bool skipAdapterCheck = false,
}) async {
  if (!skipAdapterCheck && !await checkAdapterState()) return;

  final Speed speed = Speed.values[(speedLevel.clamp(1, 8) - 1)];
  final Message message = Message(
    text: hexSegments,
    mode: Mode.animation,
    speed: speed,
    flash: false,
    marquee: false,
  );

  final Data data = Data(messages: [message]);
  final DataTransferManager manager = DataTransferManager(data);

  final logger = Logger();
  logger.i('Starting custom FX transfer '
      '(${hexSegments.length ~/ 6} frames, ${hexSegments.length} byte-columns)...');

  await transferData(manager);
  logger.i('Custom FX animation transfer completed successfully!');
}