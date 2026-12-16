import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:get_it/get_it.dart';

import 'package:badgemagic/others/localization_service.dart';
import 'ble_progress_dialog.dart';

class BleDialogController {
  final l10n = GetIt.instance.get<LocalizationService>().l10n;

  final ValueNotifier<BleDialogStatus> status =
      ValueNotifier(BleDialogStatus.searching);
  final ValueNotifier<double> progress = ValueNotifier(0.0);
  late final ValueNotifier<String> message =
      ValueNotifier(l10n.searchingDeviceBLE);

  int _epoch = 0;

  /// Starts a new "epoch" for the shared dialog and returns it.
  ///
  /// A new transfer calls this when its state machine starts; the machine
  /// keeps the returned value and passes it to [update]. Updates carrying an
  /// older epoch are dropped, so a dead machine — e.g. an abandoned
  /// ScanState's 25 s timeout, or a superseded PIN-retry chain — can no
  /// longer clobber the dialog owned by the transfer that is live now
  /// (docs/BACKLOG.md M4).
  int beginEpoch() => ++_epoch;

  void update(BleDialogStatus newStatus, String newMessage,
      {double newProgress = 0.0, int? epoch}) {
    if (epoch != null && epoch != _epoch) {
      // Stale writer: a newer transfer owns the dialog now.
      return;
    }
    status.value = newStatus;
    message.value = newMessage;
    progress.value = newProgress;
  }
}