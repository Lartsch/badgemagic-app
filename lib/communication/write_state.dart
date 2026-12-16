import 'dart:async';
import 'dart:typed_data';
import 'package:badgemagic/communication/datagenerator.dart';
import 'package:get_it/get_it.dart';
import 'package:badgemagic/others/app_logger.dart';
import 'package:badgemagic/others/linux_interval_tuner.dart';
import 'package:badgemagic/others/localization_service.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog_controller.dart';
import 'package:universal_ble/universal_ble.dart';
import 'package:badgemagic/others/globals.dart';
import 'base_ble_state.dart';
import 'transfer_cancellation.dart';
import 'completed_state.dart';

class WriteState extends NormalBleState {
  final BleDevice device;
  final DataTransferManager manager;
  final bleDialogController = GetIt.instance<BleDialogController>();
  final l10n = GetIt.instance.get<LocalizationService>().l10n;

  final TransferCancellation cancellation;
  static const int _maxRetries = 3;
  static const Duration _retryDelay = Duration(milliseconds: 200);
  /// Fast mode: drop the inter-chunk pacing delay.
  ///
  /// `UniversalBle.write(withoutResponse: false)` is flow-controlled by the
  /// ATT Write-Response itself — the future resolves only once the badge
  /// acks — so the belt-and-braces delay below adds pure wall-clock. Measured
  /// on the same hardware/link via the CLI (`--ble-fast`): 500 chunks in
  /// 30.2 s (60 ms/chunk) unpaced vs. minutes paced, zero failed writes.
  /// The badge does not advertise Write-Without-Response, so responses stay
  /// on. Set this to false for the old conservative cadence if a device ever
  /// misbehaves; bytes are identical either way.
  static const bool _fastMode = true;
  static const Duration _chunkDelay = Duration(milliseconds: 120);
  Duration get _interChunkDelay =>
      _fastMode ? Duration.zero : _chunkDelay;
  static const Duration _initialDelay = Duration(milliseconds: 300);
  static const Duration _disconnectTimeout = Duration(seconds: 2);
  static const Duration _postDisconnectDelay = Duration(milliseconds: 500);

  bool verifiedNextGen = false;
  int _lastRenderedPercent = -1;

  /// Consecutive timed-out writes since the last successful one. universal_ble
  /// bounds each write (40 s here); bluez retries a lost ATT Write for ~30 s on
  /// its own, so ONE timeout can still be a legitimately slow write and gets a
  /// free retry. A SECOND one means the stack is wedged like the 12:45 hang
  /// (docs/BACKLOG.md T3) — clearQueue + forced disconnect, then fail fast.
  int _consecutiveWriteTimeouts = 0;

  WriteState({
    required this.manager,
    required this.device,
    required this.cancellation,
  });

  static Future<void> cancelTransfer() async {
    TransferCancellation.cancelActive();
  }

  static bool isDisconnectAcceptable({
    required int chunkIndex,
    required int totalChunks,
  }) {
    return chunkIndex >= totalChunks;
  }

  BleState? _handleAbortedState() {
    return CompletedState(
      isSuccess: false,
      message: l10n.transferAborted,
    );
  }

  @override
  Future<BleState?> processState() async {
    final List<List<int>> dataChunks = await manager.generateDataChunk();
    logger.d("Data to write: $dataChunks");

    final String deviceId = device.deviceId;
    final int totalChunks = dataChunks.length;
    int currentChunkIndex = 0;

    double displayedProgress = 0.0;
    double targetProgress = 0.0;
    // 0.01/tick was 2 %/s — the bar was still visibly short when the success
    // flip landed. 0.1/tick (20 %/s) keeps the crawl look while landing next
    // to 100 % as the transfer ends; the last chunk snaps instead (below).
    const double smoothingStep = 0.1;
    // Rebuilding the dialog ~60x/s (16 ms tick) even when text and bar were
    // unchanged was pure wasted work; an experiment with 500 ms ticks proved
    // it was NOT the write-latency cause (RTT stayed ~250 ms either way).
    // Kept anyway: only integer percent was ever visible, so notifying on
    // change alone looks identical while rebuilding ~100x per transfer
    // instead of ~7,500. Bytes are untouched either way.
    const Duration tickInterval = Duration(milliseconds: 500);

    final Timer progressTimer = Timer.periodic(tickInterval, (_) {
      if (displayedProgress < targetProgress) {
        displayedProgress =
            (displayedProgress + smoothingStep).clamp(0.0, targetProgress);

        final int displayedPercent = (displayedProgress * 100).round();
        if (displayedPercent == _lastRenderedPercent) return;
        _lastRenderedPercent = displayedPercent;

        bleDialogController.update(
          BleDialogStatus.transferring,
          l10n.writingInProgress(displayedPercent.toString()),
          newProgress: displayedProgress,
        );
      }
    });

    // Only a clean exit (all chunks acked) keeps the connection open; failure
    // and cancel paths must tear the NG link down too (docs/BACKLOG.md T4).
    bool completedSuccessfully = false;

    try {
      await Future.delayed(_initialDelay);
      if (cancellation.isCancelled) return _handleAbortedState();

      // Linux service resolution legitimately takes up to 45 s on slow
      // controllers — the 10 s queue default produced false
      // `noBLEServiceFound` failures there.
      List<BleService> discoveredServices = await UniversalBle.discoverServices(
          deviceId,
          timeout: const Duration(seconds: 45));

      verifiedNextGen = discoveredServices.any((service) =>
          service.uuid.toLowerCase() == ngServiceUuid.toLowerCase());

      final serviceExists = discoveredServices
          .any((s) => s.uuid.toLowerCase() == serviceUuid.toLowerCase());
      if (!serviceExists) {
        throw Exception(l10n.noBLEServiceFound);
      }

      // Best-effort interval nudge (backlog S5): the granted LE interval
      // dominates write latency (~125 ms grant → 251 ms/chunk; ~30 ms →
      // 60 ms/chunk). Runs before the stopwatch so tuning is not counted
      // as transfer time; failures log and fall through harmlessly.
      await tightenConnectionInterval(
          address: deviceId, log: (m) => logger.i("BLE $m"));

      final Stopwatch transferTimer = Stopwatch()..start();
      for (final List<int> chunk in dataChunks) {
        if (cancellation.isCancelled) {
          return _handleAbortedState();
        }

        currentChunkIndex++;
        targetProgress = currentChunkIndex / totalChunks;

        bool shouldContinue = await _writeChunkWithRetry(
          deviceId: deviceId,
          chunk: chunk,
          chunkIndex: currentChunkIndex,
          totalChunks: totalChunks,
        );

        if (!shouldContinue) {
          targetProgress = 1.0;
          displayedProgress = targetProgress;
          break;
        }

        // First chunk done: notify OUTSIDE the 500 ms timer, otherwise the
        // dialog sits on its pre-write status for the first tick of writing.
        if (currentChunkIndex == 1) {
          final int displayedPercent = (displayedProgress * 100).round();
          _lastRenderedPercent = displayedPercent;
          bleDialogController.update(
            BleDialogStatus.transferring,
            l10n.writingInProgress(displayedPercent.toString()),
            newProgress: displayedProgress,
          );
        }
        // Last chunk: skip smoothing so the bar hits 100 % immediately
        // instead of crawling there while the success state already shows.
        if (currentChunkIndex >= totalChunks) {
          displayedProgress = targetProgress;
        }

        await Future.delayed(_interChunkDelay);
      }

      final int elapsedMs = transferTimer.elapsedMilliseconds;
      logger.i(
          "BLE transfer: $currentChunkIndex/$totalChunks chunks in "
          "${(elapsedMs / 1000).toStringAsFixed(1)} s "
          "(${(elapsedMs / currentChunkIndex).round()} ms/chunk, "
          "fastMode: $_fastMode)");

      targetProgress = 1.0;
      await Future.delayed(const Duration(milliseconds: 300));

      logger.d("All chunks written successfully");

      if (cancellation.isCancelled) return _handleAbortedState();

      completedSuccessfully = true;
      return CompletedState(
        isSuccess: true,
        message: l10n.transferSucceeded,
        isNextGen: verifiedNextGen,
      );
    } catch (e) {
      logger.e("Transfer failed: $e");
      if (!cancellation.isCancelled) {
        bleDialogController.update(
          BleDialogStatus.error,
          l10n.transferFailed,
        );
      }
      rethrow;
    } finally {
      progressTimer.cancel();
      // Keep-alive is SUCCESS-only: on failure/cancel the link is gone
      // either way and a lingering NG connection keeps a dead GATT session
      // open until the next command notices (docs/BACKLOG.md T4).
      if (completedSuccessfully && verifiedNextGen) {
        logger
            .i("Keeping GATT connection alive for Next-Gen profile commands.");
      } else {
        try {
          logger.d("Disconnecting from device after write...");
          await _safeDisconnect(deviceId);
        } catch (e) {
          logger.e("Error during disconnect: $e");
        }
      }
    }
  }

  Future<bool> _writeChunkWithRetry({
    required String deviceId,
    required List<int> chunk,
    required int chunkIndex,
    required int totalChunks,
  }) async {
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      if (cancellation.isCancelled) return false;

      try {
        final Stopwatch writeTimer = Stopwatch()..start();
        logger.d("BLE write chunk $chunkIndex/$totalChunks attempt $attempt");
        await UniversalBle.write(
          deviceId,
          serviceUuid,
          characteristicUuid,
          Uint8List.fromList(chunk),
          withoutResponse: false,
          // bluez retries a lost ATT Write for ~30 s on its own, so a
          // legitimately slow write outlives universal_ble's 10 s queue
          // default; 40 s covers that whole ladder before we call it hung.
          timeout: const Duration(seconds: 40),
        );
        logger.d("BLE write chunk $chunkIndex/$totalChunks ok in "
            "${writeTimer.elapsedMilliseconds} ms");
        logger.d("Chunk $chunkIndex written successfully on attempt $attempt");
        _consecutiveWriteTimeouts = 0;
        return true;
      } catch (e) {
        final errorStr = e.toString();

        // Hang watchdog: bluez can wedge mid-WriteValue (observed once —
        // badge stopped answering, TX froze for minutes, universal_ble's
        // per-device queue stayed blocked behind the dead call so every
        // later command timed out WITHOUT reaching the radio). Retrying
        // inside that wedge is pointless; clear the queue, tear the
        // connection down (disconnect bypasses the queue by design) and
        // fail fast so the next attempt starts from a clean stack.
        if (e is TimeoutException ||
            errorStr.toLowerCase().contains('timeout')) {
          // Same asymmetry as the disconnect branch below: timing out on the
          // LAST chunk is the badge acking then power-cycling — implicit
          // success, not a total failure.
          if (isDisconnectAcceptable(
              chunkIndex: chunkIndex, totalChunks: totalChunks)) {
            logger.w(
              "Chunk $chunkIndex/$totalChunks: write timed out after the last chunk — "
              "treating as implicit success.",
            );
            return false;
          }

          _consecutiveWriteTimeouts++;
          // First consecutive timeout gets a free retry (40 s above may still
          // be a slow-but-valid write); the second means the stack is wedged.
          if (_consecutiveWriteTimeouts >= 2) {
            logger.e(
                "Chunk $chunkIndex/$totalChunks HUNG ($e) — clearing queue + "
                "forcing disconnect to unwedge the BLE stack");
            try {
              UniversalBle.clearQueue(deviceId);
            } catch (e2) {
              logger.w("clearQueue after hang failed: $e2");
            }
            try {
              await UniversalBle
                  .disconnect(deviceId, timeout: const Duration(seconds: 5));
            } catch (e2) {
              logger.w("forced disconnect after hang failed: $e2");
            }
            throw Exception(l10n.transferFailed);
          }

          logger.w(
              "Chunk $chunkIndex/$totalChunks write timed out (attempt "
              "$attempt/$_maxRetries): $e — retrying before unwedging");
          if (attempt < _maxRetries) {
            await Future.delayed(_retryDelay);
          }
          continue;
        }

        // universal_ble surfaces errors as camelCase enum names inside
        // toString(); the old uppercase/snake patterns ('DEVICE_DISCONNECTED',
        // 'connection_terminated', ...) can never match those and let Linux
        // raw messages ("Host is down", "Message: Disconnected") fall into
        // generic retries. Match the lowercased whole string instead.
        final String lowerError = errorStr.toLowerCase();
        final isHardDisconnection = lowerError.contains('disconnected') ||
            lowerError.contains('notconnected') ||
            lowerError.contains('host is down') ||
            lowerError.contains('notfound') ||
            lowerError.contains('connectionterminated') ||
            lowerError.contains('characteristicnotfound') ||
            lowerError.contains('unknown characteristic');

        if (isHardDisconnection) {
          final isLastChunk = isDisconnectAcceptable(
              chunkIndex: chunkIndex, totalChunks: totalChunks);

          if (isLastChunk) {
            logger.w(
              "Chunk $chunkIndex/$totalChunks: device disconnected after the last chunk — "
              "treating as implicit success.",
            );
            return false;
          } else {
            logger.e(
              "Chunk $chunkIndex/$totalChunks: device disconnected too early — aborting retries.",
            );
            throw Exception(l10n.transferFailed);
          }
        }

        logger.e(
            "Chunk $chunkIndex write failed (attempt $attempt/$_maxRetries): $e");
        if (attempt < _maxRetries) {
          await Future.delayed(_retryDelay);
        }
      }
    }
    throw Exception(l10n.transferFailed);
  }

  Future<void> _safeDisconnect(String deviceId) async {
    try {
      logger.d("Disconnecting from device...");

      await UniversalBle.disconnect(deviceId).timeout(_disconnectTimeout);

      await Future.delayed(_postDisconnectDelay);
      logger.d("Device disconnected successfully.");
    } catch (e) {
      logger.w("Disconnect warning (non-critical): $e");
    }
  }
}
