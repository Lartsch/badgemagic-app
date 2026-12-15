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

- You keep developing the Python generator
  (`custom-animations/led_badge.py`, gitignored, has its own venv) and we
  need a smooth, repeatable way to fold changes into the app fork.
- Existing pieces to build on:
  - `custom-animations/venv/bin/python scripts/gen_custom_fx.py`
    → regenerates `lib/badge_animation/custom/custom_fx_catalog.dart` and
    golden spritesheets in `test/fixtures/sprites/` from `EFFECTS`.
  - `test/fixtures/py_random_vectors.txt` + `test/fixtures/numpy_rng_vectors.txt`
    → RNG reference dumps from the real interpreters.
  - `test/generated_fx_batch_*_test.dart` → 120-frame pixel-exact golden
    comparisons per effect (69/69 currently green).
- Needed: a checklist/script "generator changed → regen goldens → run
  batches → patch affected Dart ports" (and how to handle NEW effects,
  renamed ids, changed defaults/speeds/categories).

## 3. Work on some animations

- All 69 effects are currently 1:1 ports of the Python goldens.
- Next: design/tune animations (or extend existing ones), decide whether
  they are developed in Python first and ported (golden flow supports this),
  or added directly in Dart with Dart-generated goldens.