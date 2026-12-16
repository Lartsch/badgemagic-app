# led-badge — standalone LED badge animation tool

The Dart replacement for `custom-animations/led_badge.py`. Lists, previews
and exports all 69 animations, flashing via the upstream
[led-name-badge-ls32](https://github.com/fossasia/led-name-badge-ls32)
flasher — same flags, same output, same bytes.

The effect code itself is **not in this directory**: it lives once in
`packages/badge_fx/`, the shared workspace package also bundled by the
Flutter app. Edit an animation there and both consumers pick it up.

## Build a single static binary

```sh
dart compile exe tools/led_badge_cli/bin/led_badge.dart -o dist/led-badge
```

No Dart SDK (and no Python, outside `--flash`) is needed on the target
machine. Development runs use `dart run tools/led_badge_cli/bin/led_badge.dart`.

## Usage (python CLI parity)

```sh
led-badge --list                                 # 69 effects, speeds, descriptions
led-badge --shortcodes                           # emoji shortcodes for --text
led-badge flythrough fire --preview              # in-terminal LED simulator
led-badge marquee -t '38C3 🚀' --gif             # + scaled GIF export
led-badge plasma --outdir out_badge              # spritesheet PNG(s), 48px stride
led-badge moon palm --playlist --frames 10       # one merged slot
led-badge twister -t 'HI' --flash --speed 6      # PNG in, upstream flasher out
```

Preview keys: `SPACE` pause · `n`/`b` step · `q` next effect · `Ctrl+C` quit.
Flash delegation looks for `led-name-badge-ls32/led-badge-11x44.py` next to
the repo (or `$LED_BADGE_FLASHER`); python at `custom-animations/venv/bin/python`
(or `$LED_BADGE_PYTHON`). Both overridable via `--flasher` / `--python`.

## Verification

A CLI-generated spritesheet is pixel-identical to the Python-generated
goldens in `test/fixtures/sprites/` (checked during development, and the
badge_fx package itself is golden-tested 120 frames per effect).
