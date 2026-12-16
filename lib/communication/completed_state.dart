import 'package:badgemagic/communication/base_ble_state.dart';
import 'package:get_it/get_it.dart';

import 'package:badgemagic/view/widgets/ble_progress_dialog.dart';
import 'package:badgemagic/view/widgets/ble_progress_dialog_controller.dart';

class CompletedState extends NormalBleState {
  final bool isSuccess;
  final String message;
  final bool isNextGen;

  /// Dialog epoch captured by the producing state machine (see
  /// BleDialogController.beginEpoch). When set, the dialog update is dropped
  /// if a newer transfer has started in the meantime.
  final int? epoch;

  final bleDialogController = GetIt.instance<BleDialogController>();

  CompletedState(
      {required this.isSuccess,
      required this.message,
      this.isNextGen = false,
      this.epoch});

  @override
  Future<BleState?> processState() async {
    if (isSuccess) {
      bleDialogController.update(BleDialogStatus.success, message,
          epoch: epoch);
    } else {
      bleDialogController.update(BleDialogStatus.error, message, epoch: epoch);
    }
    return null;
  }
}
