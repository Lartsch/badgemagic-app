import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:badge_protocol/uuids.dart'; // service/characteristic UUIDs -
// implementation lives in the pure package shared with the CLI tool.

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

Future<bool> autocheckFirmwareUpdates() async {
  final prefs = await SharedPreferences.getInstance();
  bool? check = prefs.getBool('auto_check_updates');
  if (check == null) {
    prefs.setBool('auto_check_updates', false);
    check = false;
  }
  return check;
}
