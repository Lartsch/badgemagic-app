# TODO

## 1. Easy upstream merges (fossasia/badgemagic-app)

- Remotes: `origin` = your fork (`Lartsch/badgemagic-app`), `upstream` = the
  original repo (`fossasia/badgemagic-app`).
- Find a comfortable flow for repeatedly pulling `upstream` changes into our
  `development` branch without clobbering the custom-animation work
  (Custom tab, generated fx ports, l10n keys, catalog, tests).
- Consider: rebase vs merge policy, keeping our generated/derived files
  (`lib/badge_animation/generated/*`, `lib/l10n/app_localizations*.dart`,
  `lib/badge_animation/custom/custom_fx_catalog.dart`) out of the way of
  conflicts, and a script/alias for "sync upstream".
- Note: current animation work is uncommitted on `development` (~46 files) —
  commit strategy should be settled as part of this.

## 2. Python generator ↔ app integration workflow

> **RESOLVED (2026-12-16):** the conversion layer is gone. The effect core
> now lives once in `packages/badge_fx/` (Dart pub workspace): the app and
> the new standalone CLI `tools/led_badge_cli` both consume it directly -
> edit animations there, both benefit, nothing is copied.

- **RESOLVED (2026-12-16): Python is gone.** The whole `custom-animations/`
  tree and its codegen scripts were deleted - THE APP IS THE SOURCE OF TRUTH.
  Goldens in `test/fixtures/sprites/` are now pinned **from Dart**:

      dart run tools/led_badge_cli/bin/fx_review.dart bless <effect-id>

  which rewrites that fixture from current app output. Only bless after
  eyeballing the diff GIF (`fx_review diff <id>`), and keep the backup until
  the change is approved.
- RNG reference dumps (`test/fixtures/py_random_vectors.txt`,
  `test/fixtures/numpy_rng_vectors.txt`) stay - they pin the algorithms.
- `test/generated_fx_batch_*_test.dart` -> 120-frame pixel-exact golden
  comparisons per effect (68/68 currently green).

## 3. Work on some animations

> The standalone CLI (`tools/led_badge_cli`, `--list`, `--preview`,
> PNG/GIF export, `--flash` native, `--ble` over BlueZ) is fully Dart.
> `--flash-python` is a legacy option only (its upstream flasher script is
> external); `--flash`/`--ble` are the shipped paths.

- All 68 effects are produced by the Dart generators; goldens are pinned
  from that output via `fx_review bless`.
- Next: design/tune animations directly in Dart, eyeball the diff GIF,
  then bless.