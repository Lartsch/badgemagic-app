import 'dart:async';
import 'package:badgemagic/communication/connect_state.dart';
import 'package:badgemagic/communication/completed_state.dart';
import 'package:badgemagic/communication/datagenerator.dart';
import 'package:badgemagic/providers/badge_scan_provider.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:badgemagic/others/app_logger.dart';
import 'package:badgemagic/others/localization_service.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog_controller.dart';
import 'package:provider/provider.dart';
import 'package:universal_ble/universal_ble.dart';
import 'package:badgemagic/others/globals.dart';
import 'base_ble_state.dart';
import 'transfer_cancellation.dart';

class ScanState extends NormalBleState {
  final BuildContext context;
  final DataTransferManager manager;
  final TransferCancellation cancellation;
  final BadgeScanMode mode;
  final List<String> allowedNames;
  final bleDialogController = GetIt.instance<BleDialogController>();
  final l10n = GetIt.instance.get<LocalizationService>().l10n;

  final String targetServiceUuid = serviceUuid;

  /// The ScanState currently inside [processState], if any.
  ///
  /// Registered so ConnectState.stopAllBleOperations (the Cancel button) can
  /// settle the state machine immediately instead of letting a dead scan run
  /// out its 25 s timeout after the dialog is already gone — a stale machine
  /// used to pop the PIN dialog minutes later (docs/BACKLOG.md H2).
  static ScanState? _activeScan;

  Completer<BleState?>? _stateCompleter;
  Timer? _timeoutTimer;
  bool _isCompleted = false;
  StreamSubscription<BleDevice>? _subscription;
  int _dialogEpoch = 0;

  /// Settles an in-flight scan immediately as "cancelled by user".
  static void settleActiveScan() {
    _activeScan?._settleCancelled();
  }

  ScanState({
    required this.cancellation,
    required this.manager,
    required this.mode,
    required this.allowedNames,
    required this.context,
  });

  void _settleCancelled() {
    if (_isCompleted) return;
    _isCompleted = true;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _stateCompleter?.complete(CompletedState(
      isSuccess: false,
      message: l10n.transferCanceledByUser,
      epoch: _dialogEpoch,
    ));
  }

  /// Decides whether an advertising report is genuinely live.
  ///
  /// BlueZ keeps known devices in memory — LSLED was connected minutes
  /// earlier — and re-emits their cached properties when discovery starts, so
  /// a badge that is NOT advertising could match instantly (btmon proved zero
  /// live LSLED packets during such a "found"). A real advertisement updates
  /// RSSI on nearly every report; stale cache never moves, so with a usable
  /// RSSI a match requires a *changed* value.
  ///
  /// Where RSSI cannot be verified (web reports `rssi == null`, some stacks
  /// report `0`) the changed-value check would never pass and every scan
  /// would run into the 25 s timeout — so accept on the third report instead
  /// of never (docs/BACKLOG.md H4). Trade-off, honestly: a phantom match can
  /// slip through on those platforms, but "guaranteed timeout" is the worse
  /// failure. The BlueZ cache re-emit happens at discovery start, so three
  /// reports from an absent device are unlikely.
  /// True only for a [rssi] that has MOVED since this device's first
  /// sighting — fresh radio packets are the one signal BlueZ's stale-public-
  /// properties cache cannot forge (docs/BACKLOG.md T2).
  /// * `rssi == null`: platform cannot report RSSI at all (web) — fall back
  ///   to requiring repeated reports instead of blocking forever.
  /// * `rssi == 0`: BlueZ's "never measured this session" — the device has
  ///   never advertised here; waiting is correct, counting is not.
  static bool isLiveAdvertisement({
    required int report,
    required int? rssi,
    required int staleBaseline,
  }) {
    if (rssi == null) {
      return report >= 3;
    }
    if (rssi == 0) {
      return false;
    }
    return report > 1 && rssi != staleBaseline;
  }

  @override
  Future<BleState?> processState() async {
    final badgeScanProvider =
        Provider.of<BadgeScanProvider>(context, listen: false);

    // New writer claims the shared dialog; later updates from state machines
    // that started under an older epoch get dropped (docs/BACKLOG.md M4).
    _dialogEpoch = bleDialogController.beginEpoch();
    if (cancellation.isCancelled) {
      // Cancel landed before this scan even started.
      return CompletedState(
        isSuccess: false,
        message: l10n.transferCanceledByUser,
        epoch: _dialogEpoch,
      );
    }

    manager.clearConnectedDevice();
    try {
      // Best-effort teardown of any previous session; bounded like every
      // other UniversalBle call below — a wedged bluetoothd must not wedge
      // this state machine (docs/BACKLOG.md H3).
      await UniversalBle.stopScan().timeout(const Duration(seconds: 5));
    } catch (e) {
      logger.w("Pre-scan stopScan failed: $e");
    }
    bleDialogController.update(BleDialogStatus.searching,
        l10n.searchingDeviceBLE, epoch: _dialogEpoch);

    _stateCompleter = Completer<BleState?>();
    _isCompleted = false;
    _activeScan = this;

    final normalizedAllowedNames = allowedNames
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();

    // M6: "specific" mode with nothing entered would match no device and
    // always run the clock out — fall back to matching any badge.
    final bool specificWithoutNames =
        mode == BadgeScanMode.specific && normalizedAllowedNames.isEmpty;
    if (specificWithoutNames) {
      logger.w(
          "Scan mode is 'specific' but no badge names are set — matching any "
          "badge (docs/BACKLOG.md M6)");
    }

    // Stale-cache false-match guard (docs/BACKLOG.md T2), see
    // [isLiveAdvertisement] for the full rationale.
    final Map<String, int> reportCount = {};
    final Map<String, int> firstRssi = {};

    try {
      _subscription = UniversalBle.scanStream.listen(
        (device) async {
          if (_isCompleted) return;
          if (cancellation.isCancelled) {
            // Buffered event arriving after Cancel must not drive a full
            // connect + PIN (docs/BACKLOG.md H2).
            _settleCancelled();
            return;
          }

          try {
            final String addr = device.deviceId;
            final int report = reportCount.update(addr, (v) => v + 1,
                ifAbsent: () => 1);
            final int? rssi = device.rssi;
            final int staleBaseline =
                firstRssi.putIfAbsent(addr, () => rssi ?? -999);
            final bool liveAdvertisement = isLiveAdvertisement(
              report: report,
              rssi: rssi,
              staleBaseline: staleBaseline,
            );

            final matchesUuid = device.services.contains(targetServiceUuid);

            final deviceName = (device.name ?? "").trim().toLowerCase();
            final matchesName = mode == BadgeScanMode.any ||
                specificWithoutNames ||
                normalizedAllowedNames.contains(deviceName);

            if (matchesUuid && matchesName) {
              if (!liveAdvertisement) {
                // Cached report(s) only — do not connect yet.
                logger.d("Scan match $addr held back (report #$report, "
                    "rssi=$rssi) — waiting for a live advertisement");
                return;
              }
              if (cancellation.isCancelled) {
                _settleCancelled();
                return;
              }
              badgeScanProvider.addBadgeName(deviceName);
              _isCompleted = true;
              _timeoutTimer?.cancel();
              _timeoutTimer = null;
              // The awaits below can throw; whatever happens the completer
              // MUST settle, or the state machine wedges in "searching"
              // forever (docs/BACKLOG.md H1).
              try {
                await _subscription?.cancel();
                await UniversalBle.stopScan()
                    .timeout(const Duration(seconds: 5));
                bleDialogController.update(
                    BleDialogStatus.connecting, l10n.deviceFound,
                    epoch: _dialogEpoch);

                _stateCompleter?.complete(ConnectState(
                  cancellation: cancellation,
                  scanResult: device,
                  manager: manager,
                  context: context,
                ));
              } catch (e) {
                logger.e("Scan teardown after match failed: $e");
                if (!(_stateCompleter?.isCompleted ?? true)) {
                  _stateCompleter!.completeError(
                    e is Exception ? e : Exception(e.toString()),
                  );
                }
              }
            }
          } catch (e) {
            logger.w("Device discovered but filtered out: $e");
          }
        },
        onError: (e) {
          if (!_isCompleted) {
            _isCompleted = true;
            _timeoutTimer?.cancel();
            logger.e("Scan error: $e");
            bleDialogController.update(BleDialogStatus.error, l10n.scanError,
                epoch: _dialogEpoch);
            _stateCompleter?.completeError(
              Exception("Error during scanning: $e"),
            );
          }
        },
      );

      // bluez rejects a StartDiscovery while a previous session is still
      // tearing down (killed instances, rapid retries — observed as "stuck
      // at searching" with `Discovering: no` even while the badge
      // advertised). Retry through the race instead of failing the scan.
      // Every await is bounded: universal_ble queues these calls with no
      // timeout, so a wedged bluetoothd would otherwise hang them forever
      // (docs/BACKLOG.md H3).
      Object? startScanError;
      for (int attempt = 1; attempt <= 3; attempt++) {
        try {
          await UniversalBle.startScan(
            scanFilter: ScanFilter(
              withServices: [targetServiceUuid],
            ),
          ).timeout(const Duration(seconds: 5));
          startScanError = null;
          logger.d("BLE scan session started (attempt $attempt)");
          break;
        } catch (e) {
          startScanError = e;
          logger.w("startScan attempt $attempt failed: $e");
          if (attempt < 3) {
            try {
              await UniversalBle.stopScan()
                  .timeout(const Duration(seconds: 5));
            } catch (_) {}
            await Future.delayed(const Duration(milliseconds: 600));
          }
        }
      }
      if (_isCompleted) {
        // Already settled (buffered match, scan error or the Cancel hook
        // fired while startScan was retrying) — surface that outcome
        // instead of arming the timeout.
        return await _stateCompleter!.future;
      }
      if (startScanError != null) {
        throw startScanError;
      }
      if (cancellation.isCancelled) {
        _settleCancelled();
        return await _stateCompleter!.future;
      }

      // 25 s window: the badge discovery mode is long-lived (user-observed)
      // but advertising is BURSTY — btmon measured 3.7-15.5 s silent gaps
      // between bursts — so the old 15 s slot could straddle a gap and see
      // nothing (backlog T6). The body always settles the completer even if
      // stopScan throws (docs/BACKLOG.md H1).
      _timeoutTimer = Timer(const Duration(seconds: 25), () async {
        if (_isCompleted) return;
        _isCompleted = true;
        try {
          await UniversalBle.stopScan().timeout(const Duration(seconds: 5));
        } catch (e) {
          logger.w("stopScan after scan timeout failed: $e");
        } finally {
          if (!(_stateCompleter?.isCompleted ?? true)) {
            bleDialogController.update(
                BleDialogStatus.error, l10n.noBadgesFound,
                epoch: _dialogEpoch);
            _stateCompleter!.completeError(Exception(l10n.noBadgesFound));
          }
        }
      });

      return await _stateCompleter!.future;
    } catch (e) {
      _timeoutTimer?.cancel();
      logger.e("Exception during scanning: $e");
      // M3: surface the original cause — the 25 s timer already carries the
      // specific l10n.noBadgesFound — instead of overwriting every failure
      // with one hardcoded string. Timeouts of the bounded UniversalBle
      // calls have no better l10n message than the generic scan error.
      if (e is TimeoutException) {
        throw Exception(l10n.scanError);
      }
      final detail = e.toString().replaceFirst('Exception: ', '').trim();
      throw Exception(detail.isNotEmpty ? detail : l10n.scanError);
    } finally {
      if (identical(_activeScan, this)) {
        _activeScan = null;
      }
      try {
        await _subscription?.cancel();
      } catch (e) {
        logger.w("Scan subscription cancel failed: $e");
      }
      try {
        await UniversalBle.stopScan().timeout(const Duration(seconds: 5));
      } catch (e) {
        logger.w("stopScan during scan cleanup failed: $e");
      }
    }
  }
}