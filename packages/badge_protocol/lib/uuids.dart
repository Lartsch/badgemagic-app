/// GATT UUIDs of the LED badge family.
///
/// Moved verbatim from the app's globals (lib/others/globals.dart) so the
/// CLI tool and the app agree on the wire without sharing Flutter code.
library;

/// Legacy (and current) transfer service.
final String serviceUuid = "0000fee0-0000-1000-8000-00805f9b34fb";

/// Write-with-response characteristic of [serviceUuid].
final String characteristicUuid = "0000fee1-0000-1000-8000-00805f9b34fb";

/// Next-gen profile service (presence detected during discovery).
const String ngServiceUuid = "0000f055-0000-1000-8000-00805f9b34fb";
const String ngWriteCharUuid = "0000f057-0000-1000-8000-00805f9b34fb";
const String ngNotifyCharUuid = "0000f056-0000-1000-8000-00805f9b34fb";