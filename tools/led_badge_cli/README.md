# led-badge — standalone LED badge animation tool

> **Installing on a new machine?** See [DEPENDENCIES.md](DEPENDENCIES.md)
> for what you need (spoiler: one library + one udev call on Linux).

Standalone LED badge animation tool (Dart). Lists, previews
and exports all 67 animations, flashing via the upstream
[led-name-badge-ls32](https://github.com/fossasia/led-name-badge-ls32)
flasher — same flags, same output, same bytes.

The effect code itself is **not in this directory**: it lives once in
`packages/badge_fx/`, the shared workspace package also bundled by the
Flutter app. Edit an animation there and both consumers pick it up.

## Build a single static binary

```sh
dart compile exe tools/led_badge_cli/bin/led_badge.dart -o dist/led-badge
```

No Dart SDK (and no Python at all with native `--flash`) is needed on
the target machine. Development runs use `dart run tools/led_badge_cli/bin/led_badge.dart`.

## Usage (python CLI parity)

```sh
led-badge --list                                 # 67 effects, speeds, descriptions
led-badge flythrough fire --preview              # in-terminal LED simulator
led-badge marquee -t '38C3 🚀' --gif             # + scaled GIF export
led-badge plasma --outdir out_badge              # spritesheet PNG(s), 48px stride
led-badge --fonts                                # 8 faces + sha pins (F4)
led-badge sinescroll -t '38C3' --font Roboto --preview
                                      # render with the app's font selector
                                      # pick (TTFs download on demand + cache
                                      # like google_fonts; byte-pinned to the
                                      # exact bytes the app flashes)
led-badge moon palm --playlist --frames 10       # one merged slot
led-badge twister -t 'HI' --flash --speed 6      # NATIVE libusb flash
led-badge twister --flash-python                 # legacy: python flasher
led-badge twister --flash-python \
  --python $HOME/venvs/badge/bin/python          # ...with a custom venv
```

Preview keys: `SPACE` pause · `n`/`b` step · `q` next effect · `Ctrl+C` quit.

## Flashing

`--flash` is **native**: the protocol buffer (64-byte "wang" header + the
same bytes `lednamebadge.py` produces - pinned by byte-parity tests in
`test/native_flash_test.dart`) is pushed over **libusb-1.0** in 64-byte
chunks, 100 ms apart - the exact cadence of the upstream flasher.
Linux needs `libusb-1.0.so.0` (`libusb-1.0-0`) plus USB permissions
for your user. One-time setup:

```sh
led-badge --install-udev    # sudo tee's the upstream rules file into
                             # /etc/udev/rules.d, reloads + triggers udev
```

(Uses the flasher repo's `99-led-badge-44x11.rules` when present, an
embedded copy otherwise; the sudo prompt appears right in your terminal.)
The native open sequence mirrors python's - kernel driver detached
*before* `set_configuration` (that ordering is what otherwise yields
`LIBUSB_ERROR_BUSY`), with an already-configured fallback and clear
`[!]` messages for busy/access errors.

`--flash-python` keeps the upstream flasher as an *option*: it looks for
`led-name-badge-ls32/led-badge-11x44.py` next to the repo (or
`$LED_BADGE_FLASHER`) and a python with `pyusb` - probing
`venv`, `python3`
(or `$LED_BADGE_PYTHON`, or your own `--python`). Use `--python` to point
at any venv.

### Bluetooth

`--scan` finds badges over BLE, `--ble` flashes them over BLE (BlueZ/D-Bus):

```sh
led-badge --scan                     # shows name / MAC / rssi
led-badge plasma --ble               # scan + connect + GATT write
led-badge twister -t 'hi' --ble --ble-address 5C:53:10:B7:AD:41
```

Put the badge into discover mode when prompted (button on the back). Needs
`bluez` + a running `bluetooth.service` - see
[DEPENDENCIES.md](DEPENDENCIES.md#5-bluetooth---scan----ble). The write
timing mirrors the app's transfer exactly: write-with-response (each
16-byte chunk is acknowledged by the badge), 3 retries per chunk, no
inter-chunk pacing — the acknowledgements pace themselves.

#### Speed

Measured on the LSLED badge: **500 chunks ≈ 30–33 s** (~60 ms per chunk).
Per-chunk time is dominated by the LE *connection interval* the badge
grants per session (it advertises 25–125 ms): good rolls run ~60 ms per
chunk, unlucky ones ~250 ms (≈ 2 min total). The tool makes a best-effort
`hcitool lecup` request for a tighter interval after connecting — modern
kernels often refuse `lecup` even as root (`Input/output error`), and the
transfer is completely unaffected either way.

`--ble-fast` additionally requests Write-Without-Response (an
unacknowledged stream) *when the characteristic advertises it* — current
badges don't, so it falls back to the acknowledged mode.

Scanning matches only on **fresh radio evidence** (a moving RSSI), never
on BlueZ's cached record of a previously-seen badge — a silent badge can
therefore never be "found". Badge advertising runs in bursts (measured
3.7–15.5 s gaps), so press discover while the window is open and keep it
pressed until connected; connect retries span several burst windows.

## Verification

A CLI-generated spritesheet is pixel-identical to the Python-generated
goldens in `test/fixtures/sprites/` (checked during development, and the
badge_fx package itself is golden-tested 120 frames per effect).
