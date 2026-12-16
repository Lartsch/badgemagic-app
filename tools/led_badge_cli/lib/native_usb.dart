import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

/// Minimal native USB flashing for the LED badge (VID `0x0416`, PID
/// `0x5020`) via **libusb-1.0** - the same library pyusb drives for the
/// upstream Python flasher.  Only what the write path needs:
///
///  * open by vid/pid, auto-detach the kernel driver, set configuration
///  * discover the first OUT endpoint from the config descriptor blob
///    (python does `find_descriptor(..., endpoint_direction == OUT)`)
///  * transfer 64-byte chunks every 100 ms (python: `time.sleep(0.1)`
///    between `endpoint.write(64B)` calls)
///
/// Linux-first: fails with a clear message when `libusb-1.0.so.0` is
/// missing (install `libusb-1.0-0`).

// ---------------------------------------------------------------------------
// libusb bindings (hand-rolled so the tool stays dependency-free)
// ---------------------------------------------------------------------------
typedef _InitNative = Int32 Function(Pointer<Pointer<Void>>);
typedef _InitDart = int Function(Pointer<Pointer<Void>>);
typedef _ExitNative = Void Function(Pointer<Void>);
typedef _ExitDart = void Function(Pointer<Void>);
typedef _OpenVidPidNative = Pointer<Void> Function(
    Pointer<Void>, Uint16, Uint16);
typedef _OpenVidPidDart = Pointer<Void> Function(Pointer<Void>, int, int);
typedef _GetDeviceNative = Pointer<Void> Function(Pointer<Void>);
typedef _GetDeviceDart = Pointer<Void> Function(Pointer<Void>);
typedef _GetCfgNative = Int32 Function(
    Pointer<Void>, Uint8, Pointer<Pointer<Void>>);
typedef _GetCfgDart = int Function(Pointer<Void>, int, Pointer<Pointer<Void>>);
typedef _FreeCfgNative = Void Function(Pointer<Void>);
typedef _FreeCfgDart = void Function(Pointer<Void>);
typedef _SetCfgNative = Int32 Function(Pointer<Void>, Int32);
typedef _SetCfgDart = int Function(Pointer<Void>, int);
typedef _AutoDetachNative = Int32 Function(Pointer<Void>, Int32);
typedef _AutoDetachDart = int Function(Pointer<Void>, int);
typedef _ClaimNative = Int32 Function(Pointer<Void>, Int32);
typedef _ClaimDart = int Function(Pointer<Void>, int);
typedef _ReleaseNative = Int32 Function(Pointer<Void>, Int32);
typedef _ReleaseDart = int Function(Pointer<Void>, int);
typedef _XferNative = Int32 Function(Pointer<Void>, Uint8, Pointer<Uint8>,
    Int32, Pointer<Int32>, Uint32);
typedef _XferDart = int Function(
    Pointer<Void>, int, Pointer<Uint8>, int, Pointer<Int32>, int);
typedef _KernelActiveNative = Int32 Function(Pointer<Void>, Int32);
typedef _KernelActiveDart = int Function(Pointer<Void>, int);
typedef _DetachNative = Int32 Function(Pointer<Void>, Int32);
typedef _DetachDart = int Function(Pointer<Void>, int);
typedef _GetCfgValNative = Int32 Function(Pointer<Void>, Pointer<Int32>);
typedef _GetCfgValDart = int Function(Pointer<Void>, Pointer<Int32>);
typedef _CloseNative = Void Function(Pointer<Void>);
typedef _CloseDart = void Function(Pointer<Void>);
typedef _ResetNative = Int32 Function(Pointer<Void>);
typedef _ResetDart = int Function(Pointer<Void>);

late final DynamicLibrary _usb;
bool _libUsbLoaded = false;

/// Human-readable libusb error codes (LIBUSB_ERROR_* are negative).
String libUsbError(int code) {
  switch (code) {
    case -1:
      return 'LIBUSB_ERROR_IO';
    case -2:
      return 'LIBUSB_ERROR_INVALID_PARAM';
    case -3:
      return 'LIBUSB_ERROR_ACCESS (check udev permissions)';
    case -4:
      return 'LIBUSB_ERROR_NO_DEVICE';
    case -5:
      return 'LIBUSB_ERROR_NOT_FOUND';
    case -6:
      return 'LIBUSB_ERROR_BUSY';
    case -7:
      return 'LIBUSB_ERROR_TIMEOUT';
    case -8:
      return 'LIBUSB_ERROR_OVERFLOW';
    case -9:
      return 'LIBUSB_ERROR_PIPE';
    case -10:
      return 'LIBUSB_ERROR_INTERRUPTED';
    case -11:
      return 'LIBUSB_ERROR_NO_MEM';
    case -12:
      return 'LIBUSB_ERROR_NOT_SUPPORTED';
    default:
      return 'LIBUSB_ERROR($code)';
  }
}

bool loadLibUsb() {
  if (_libUsbLoaded) return true;
  for (final String name in const [
    'libusb-1.0.so.0',
    'libusb-1.0.so',
    'libusb-1.0.so.3',
  ]) {
    try {
      _usb = DynamicLibrary.open(name);
      _libUsbLoaded = true;
      return true;
    } catch (_) {
      // try the next name
    }
  }
  return false;
}

/// A badge opened for writing.  Construct with [BadgeUsb.open].
class BadgeUsb {
  BadgeUsb._(this._ctx, this._handle, this._endpoint, this._interrupt);

  static const int vid = 0x0416;
  static const int pid = 0x5020;
  static const int iface = 0;

  final Pointer<Void> _ctx;
  final Pointer<Void> _handle;
  final int _endpoint; // endpoint address (dir bit already included)
  final bool _interrupt; // interrupt vs bulk transfer

  late final _ExitDart _exit = _usb.lookupFunction<_ExitNative, _ExitDart>('libusb_exit');
  late final _CloseDart _close = _usb.lookupFunction<_CloseNative, _CloseDart>('libusb_close');
  late final _ReleaseDart _release =
      _usb.lookupFunction<_ReleaseNative, _ReleaseDart>('libusb_release_interface');
  late final _XferDart _transfer =
      _usb.lookupFunction<_XferNative, _XferDart>('libusb_interrupt_transfer');
  late final _XferDart _bulk =
      _usb.lookupFunction<_XferNative, _XferDart>('libusb_bulk_transfer');

  /// Same op upstream's python does in WriteLibUsb.close():
  /// `self.dev.reset()` staged data into the device before disposal.
  late final _ResetDart _reset =
      _usb.lookupFunction<_ResetNative, _ResetDart>('libusb_reset_device');

  /// Opens the badge and prepares it for writing.  Throws [BadgeUsbException]
  /// with a user-actionable message on any failure (mirrors the python
  /// flasher's sudo-hint behavior without the brutal sys.exit).
  static BadgeUsb open() {
    if (!loadLibUsb()) {
      throw BadgeUsbException('libusb-1.0 not found. Install it '
          '(Debian/Ubuntu: sudo apt install libusb-1.0-0).');
    }
    final _InitDart init =
        _usb.lookupFunction<_InitNative, _InitDart>('libusb_init');
    final _OpenVidPidDart open = _usb.lookupFunction<_OpenVidPidNative,
        _OpenVidPidDart>('libusb_open_device_with_vid_pid');

    final Pointer<Pointer<Void>> ctx = callocPtr();
    if (init(ctx) != 0) {
      throw BadgeUsbException('libusb_init failed.');
    }
    final Pointer<Void> context = ctx.value;
    freePtr(ctx);

    final Pointer<Void> handle = open(context, vid, pid);
    if (handle.address == 0) {
      final _ExitDart exit =
          _usb.lookupFunction<_ExitNative, _ExitDart>('libusb_exit');
      exit(context);
      throw BadgeUsbException(
          'No badge found (USB id ${vid.toRadixString(16)}:'
          '${pid.toRadixString(16)}). Plug it in and check the cable.');
    }

    try {
      final _SetCfgDart setCfg =
          _usb.lookupFunction<_SetCfgNative, _SetCfgDart>('libusb_set_configuration');
      final _AutoDetachDart autoDetach = _usb
          .lookupFunction<_AutoDetachNative, _AutoDetachDart>('libusb_set_auto_detach_kernel_driver');
      final _GetDeviceDart getDevice =
          _usb.lookupFunction<_GetDeviceNative, _GetDeviceDart>('libusb_get_device');
      final _GetCfgDart getCfg =
          _usb.lookupFunction<_GetCfgNative, _GetCfgDart>('libusb_get_config_descriptor');
      final _ClaimDart claim =
          _usb.lookupFunction<_ClaimNative, _ClaimDart>('libusb_claim_interface');
      final _FreeCfgDart freeCfg = _usb
          .lookupFunction<_FreeCfgNative, _FreeCfgDart>('libusb_free_config_descriptor');

      autoDetach(handle, 1);
      // Python's order (lednamebadge._get_available_devices): DETACH the
      // kernel driver BEFORE set_configuration - the kernel refuses config
      // changes with -EBUSY while an interface (hid-generic) is claimed.
      final _KernelActiveDart kernelActive = _usb
          .lookupFunction<_KernelActiveNative, _KernelActiveDart>(
              'libusb_kernel_driver_active');
      final _DetachDart detach = _usb
          .lookupFunction<_DetachNative, _DetachDart>(
              'libusb_detach_kernel_driver');
      try {
        if (kernelActive(handle, iface) == 1) {
          detach(handle, iface); // ignore -9 NOT_SUPPORTED
        }
      } catch (_) {
        // platform without driver switch (harmless)
      }

      // Read the config descriptor: it is a STRUCT with pointer members
      // (not a flat TLV stream - verified against the real device):
      //   cfg + 16            -> libusb_interface interfaces[0]
      //   iface + 0           -> altsetting* , iface + 8 -> num_altsetting
      //   alt + 16            -> endpoints*  (array, stride 32)
      //   ep + 1/2/3          -> bDescriptorType / addr / bmAttributes
      final Pointer<Void> device = getDevice(handle);
      final Pointer<Pointer<Void>> cfgPtr = callocPtr();
      final int rc = getCfg(device, 0, cfgPtr);
      if (rc != 0 || cfgPtr.value.address == 0) {
        throw BadgeUsbException(
            'Cannot read USB descriptors: ${libUsbError(rc)}.');
      }
      final Pointer<Uint8> blob = cfgPtr.value.cast<Uint8>();
      final int configValue = blob[5]; // bConfigurationValue
      final Pointer<Void> iface0 =
          (blob + 16).cast<Pointer<Void>>().value;
      final Pointer<Void> altsetting = iface0.cast<Pointer<Void>>().value;
      final Pointer<Uint8> alt = altsetting.cast<Uint8>();
      final int numEndpoints = alt[4];
      final Pointer<Void> endpoints = (alt + 16).cast<Pointer<Void>>().value;
      int? endpoint;
      int attrs = 0;
      for (int i = 0; i < numEndpoints; i++) {
        final Pointer<Uint8> ep = (endpoints.cast<Uint8>() + i * 32);
        if (ep[1] != 0x05) continue; // not an endpoint descriptor
        if ((ep[2] & 0x80) == 0) {
          endpoint = ep[2];
          attrs = ep[3];
          break; // first OUT endpoint (python's find_descriptor match)
        }
      }
      freeCfg(cfgPtr.value);
      freePtr(cfgPtr);
      if (endpoint == null) {
        throw BadgeUsbException('No OUT endpoint found on the badge.');
      }

      final int targetCfg = configValue == 0 ? 1 : configValue;
      int setRc = setCfg(handle, targetCfg);
      if (setRc == -6 /* BUSY */) {
        // Another party holds an interface, or the kernel re-claimed while
        // we detached. If the configuration is already what we want, keep
        // going - claim_interface below is the real exclusivity gate.
        final Pointer<Int32> current = malloc<Int32>(1);
        current.value = 0;
        final _GetCfgValDart getConfig = _usb.lookupFunction<
            _GetCfgValNative, _GetCfgValDart>('libusb_get_configuration');
        getConfig(handle, current);
        final int cur = current.value;
        freePtr(current);
        if (cur == targetCfg) {
          setRc = 0; // already configured - proceed to claim
        } else {
          throw BadgeUsbException(
              'Device busy (${libUsbError(setRc)}) while switching to '
              'configuration $targetCfg (current $cur). Close other '
              'programs using the badge and re-plug it.');
        }
      }
      if (setRc != 0) {
        throw BadgeUsbException(
            'No write access to device (${libUsbError(setRc)}). '
            'Run "led-badge --install-udev" to grant user access, '
            'or re-plug the badge.');
      }
      final int claimRc = claim(handle, iface);
      if (claimRc == -6) {
        throw BadgeUsbException(
            'The badge interface is busy - another program is using it '
            '(close other flash tools or re-plug the badge).');
      }
      if (claimRc != 0) {
        throw BadgeUsbException(
            'Cannot claim interface 0: ${libUsbError(claimRc)}. '
            'Try "led-badge --install-udev" then re-plug.');
      }

      return BadgeUsb._(context, handle, endpoint, (attrs & 0x03) == 0x02);
    } catch (e) {
      final _CloseDart close =
          _usb.lookupFunction<_CloseNative, _CloseDart>('libusb_close');
      final _ExitDart exit =
          _usb.lookupFunction<_ExitNative, _ExitDart>('libusb_exit');
      close(handle);
      exit(context);
      rethrow;
    }
  }

  /// Writes [buf] in 64-byte chunks, 100 ms apart - byte-for-byte the same
  /// cadence as the upstream python flasher.
  void writeBuffer(Uint8List buf, {void Function(int sent, int total)?
      onProgress}) {
    const int chunk = 64;
    final Pointer<Uint8> data = malloc<Uint8>(buf.length);
    final Pointer<Int32> actual = malloc<Int32>(1);
    try {
      data.asTypedList(buf.length).setAll(0, buf);
      final int chunks = buf.length ~/ chunk;
      for (int i = 0; i < chunks; i++) {
        final int rc = (_interrupt ? _transfer : _bulk)(
            _handle,
            _endpoint,
            (data + i * chunk),
            chunk,
            actual,
            1000 /* ms timeout */);
        if (rc != 0 || actual.value != chunk) {
          throw BadgeUsbException(
              'USB transfer failed at chunk ${i + 1}/$chunks: '
              '${rc == 0 ? 'short write (${actual.value} B)' : libUsbError(rc)}.');
        }
        onProgress?.call(i + 1, chunks);
        sleep(const Duration(milliseconds: 100)); // python parity
      }
    } finally {
      freePtr(data);
      freePtr(actual);
    }
  }

  void close() {
    // H-A (docs/BACKLOG.md): upstream python does dev.reset() here before
    // dispose - the badge only seems to latch the staged payload on that
    // reset. Without it every chunk is ACKed but nothing reaches the flash.
    // Best-effort: a reset can legitimately fail (NO_DEVICE) right after the
    // write, so never let it block the cleanup below.
    try {
      final int rc = _reset(_handle);
      if (rc != 0) {
        stderr.writeln('[!] usb device reset failed before close: '
            '${libUsbError(rc)} (payload may not have been committed)');
      }
    } catch (e) {
      stderr.writeln('[!] usb device reset failed before close: $e');
    }
    try {
      _release(_handle, iface);
    } catch (_) {}
    try {
      _close(_handle);
    } catch (_) {}
    try {
      _exit(_ctx);
    } catch (_) {}
  }
}

class BadgeUsbException implements Exception {
  BadgeUsbException(this.message);
  final String message;
  @override
  String toString() => message;
}

// ---------------------------------------------------------------------------
// Tiny allocator shims (avoid a package:ffi dependency)
// ---------------------------------------------------------------------------
final DynamicLibrary _libc =
    Platform.isWindows ? DynamicLibrary.open('msvcrt.dll') : DynamicLibrary.process();

typedef _MallocNative = Pointer<Void> Function(IntPtr);
typedef _MallocDart = Pointer<Void> Function(int);
typedef _FreeNative = Void Function(Pointer<Void>);
typedef _FreeDart = void Function(Pointer<Void>);

final _MallocDart _malloc =
    _libc.lookupFunction<_MallocNative, _MallocDart>(
        Platform.isWindows ? 'malloc' : 'malloc');
final _FreeDart _free =
    _libc.lookupFunction<_FreeNative, _FreeDart>('free');

Pointer<T> malloc<T extends NativeType>(int count) {
  final Pointer<Void> p = _malloc(count);
  if (p.address == 0) {
    throw StateError('out of native memory');
  }
  return p.cast<T>();
}

void freePtr(Pointer<NativeType> p) => _free(p.cast<Void>());

/// calloc-style zeroed pointer-to-pointer for libusb out-params.
Pointer<Pointer<Void>> callocPtr() {
  final Pointer<Void> p = _malloc(8);
  if (p.address == 0) throw StateError('out of native memory');
  // zero it
  p.cast<Uint8>().asTypedList(8).fillRange(0, 8, 0);
  return p.cast<Pointer<Void>>();
}
