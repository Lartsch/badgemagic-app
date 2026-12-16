# What you need to run `led-badge`

**The short version (Linux):** download the `led-badge` binary, install
`libusb-1.0-0` if it isn't already there, run `led-badge --install-udev`
once — done. **No Python, no Dart, no Flutter.**

---

## Linux

### 1. The binary itself — everything is built in

The animation engine, the previews, PNG/GIF export and even the flash
protocol live *inside* `led-badge`. You don't need anything from this
repository, and you don't need Python (unless you explicitly opt into the
legacy `--flash-python` mode — see below).

### 2. `libusb-1.0` — needed for flashing (`--flash`)

This is the one real library dependency. It's how the tool talks USB.

```sh
# Debian / Ubuntu
sudo apt install libusb-1.0-0

# Fedora
sudo dnf install libusb

# Arch
sudo pacman -S libusb
```

Most systems already have it. If yours doesn't, the tool says so itself:

```
[!] libusb-1.0 not found. Install it (Debian/Ubuntu: sudo apt install libusb-1.0-0).
```

### 3. Permission to open the badge — one-time setup

Linux normally only lets `root` talk to the badge. Grant your user access
once:

```sh
led-badge --install-udev
```

- It writes the udev rules file **embedded in the binary** (no source
  checkout needed, no internet needed) to
  `/etc/udev/rules.d/99-led-badge-44x11.rules`
- Reloads udev so a reboot is not needed
- Your terminal will show a `Password:` prompt from `sudo` — type it in

After that, plugging in the badge "just works". Already have the same
rules file installed from the Python flasher tool? They're the same
rules — running the command again is harmless.

**If you skip this step** you get a clear error instead of a mystery:

```
[!] No write access to device (LIBUSB_ERROR_ACCESS (check udev permissions)).
    Run "led-badge --install-udev" to grant user access, or re-plug the badge.
```

### 4. Optional: Python — ONLY for the legacy `--flash-python` mode

Not needed for anything else:

- any Python 3 with **`pyusb`** installed (`pip install pyusb`)
  - auto-probes `custom-animations/venv`, `venv`, `python3`
  - or point at your own: `led-badge --flash-python --python /path/to/venv/bin/python`
- the upstream flasher script (`led-badge-11x44.py` from
  [led-name-badge-ls32](https://github.com/fossasia/led-name-badge-ls32))
  - or `--flasher /path/to/led-badge-11x44.py`

### 5. Optional: Bluetooth (`--scan` / `--ble`)

BLE flashing talks to **BlueZ over D-Bus** — no python, no extra
libraries, but the BlueZ daemon must be installed *and running*:

```sh
sudo apt install bluez            # Debian/Ubuntu (usually preinstalled)
sudo systemctl enable --now bluetooth
```

Check: `bluetoothctl list` should print your controller. Then:

```sh
led-badge --scan                   # find badges (press discover when prompted)
led-badge marquee -t 'HI' --ble   # flash over BLE
```

A desktop Bluetooth applet such as Blueman can interfere with the
connection — close it if transfers flake out. If service discovery
stalls repeatedly on your adapter, USB `--flash` remains the reliable
path.

**No root is needed for BLE** — everything goes through BlueZ over D-Bus
as your normal user. One optional exception: after connecting the tool
tries `hcitool lecup` to request a tighter connection interval (speed);
this needs raw-HCI privilege *and* a controller willing to accept user
edits — modern kernels refuse it (`Input/output error`) even from root,
so a `hcitool: … Operation not permitted` message can simply be ignored:
the transfer runs at whatever interval the session negotiated anyway.

### Quick symptom guide

| You see… | It means… | Fix |
|---|---|---|
| `libusb-1.0 not found` | missing library | `sudo apt install libusb-1.0-0` |
| `LIBUSB_ERROR_ACCESS` | no udev permission | `led-badge --install-udev` |
| `LIBUSB_ERROR_BUSY` / "interface is busy" | another program or the kernel has the device | close other flash tools, unplug/replug |
| `No badge found (416:5020)` | not plugged in | check the cable |
| `No python with the flash dependency (pyusb)` | only `--flash-python` needs this | `pip install pyusb` or use plain `--flash` |
| `Cannot reach the Bluetooth daemon` | `bluetooth.service` not running | `sudo systemctl enable --now bluetooth` |
| `No Bluetooth adapter` / `powered off` | no controller visible | attach one (VM: Removable Devices), `bluetoothctl power on`, check `rfkill` |
| `No badge found in 25s` (BLE) | badge not advertising (matching needs fresh radio evidence, never cache) | press the badge's discover button **during** the window — advertising is bursty (3.7–15.5 s gaps) |
| `connect attempt N did not land` (BLE) | you're between advertising bursts | keep the button pressed; it auto-retries across ~38 s |
| `Could not change connection params … error(5)` | kernel rejects the optional interval tune (speed) | ignore — transfer proceeds normally; only the interval roulette affects speed |
| `le-connection-abort-by-local` (BLE) | instant re-connect rejected | wait a few seconds, re-run; close Blueman-like applets |

---

## Windows

> 🚧 **Placeholder — native flashing on Windows is not wired yet.**

The rest of the tool (list, preview, PNG/GIF export) is plain Dart and
ports over fine; the native `--flash` path needs a small Windows pass
that is **planned, not yet implemented**. When it lands, expect:

| Dependency | Purpose | Notes (planned) |
|---|---|---|
| Windows build of `led-badge.exe` | the tool itself | `dart compile exe` run on Windows |
| `libusb-1.0.dll` | USB access (the Windows sibling of `libusb-1.0.so.0`) | e.g. from [libusb releases](https://github.com/libusb/libusb/releases) or MSYS2 |
| WinUSB/libusbK driver for the badge | replacing the default driver so libusb can open `0416:5020` | the [Zadig](https://zadig.akeo.nl/) driver swap — the same dance the upstream Python flasher documents for Windows |

There is no udev equivalent on Windows: driver replacement (Zadig)
*is* the permission step. Until then, `--flash-python` with your own
`--python` / `--flasher` paths is the intended workaround on Windows.