# Session state — animation speed work (durable, survives compaction)

> Last updated: 2026-12-16, mid-animation review. **Update this file whenever
> a status changes.** Deeper history: `docs/BACKLOG.md` (T5/T7/C3 etc).

## MOVED: Python is gone
`custom-animations/` + `scripts/gen_custom_fx.py` deleted (`89e3711`).
**THE APP IS THE SOURCE OF TRUTH.** Goldens are blessed from Dart:
`dart run tools/led_badge_cli/bin/fx_review.dart bless <id>`.
Pre-delete backup: `/tmp/opencode/anim_backup_20261216/` (+ SHA256 files,
flasher copy, original per-effect sources in `targets/`).
Pristine 1x baselines still available: `git show HEAD:packages/badge_fx/lib/fx_X.dart`
for everything NOT yet blessed.

## User rules (binding)
- **Human = reviewer.** Show GIFs (`out_review/<id>.ab.gif`, top=before,
  bottom=now) at review-worthy milestones only, not per edit. Metrics alone
  never prove quality — cv/peak **improve mechanically** under decimation.
- **Backup is NEVER deleted until user approves the changed animations.**
- **Do not touch `lib/` (app)** — CLI-only changes unless explicitly asked.
- Speed tuner = `speedMult` **inside the generator** (content timing), NOT
  `defaultSpeed` (device dial, mostly 8=max; matrix bumped 7→8).
- Multipliers must be **INTEGER** (non-integer k breaks loop seam — u must
  land on lap 1.0 at f=nFrames). heartbeat=2.5 is the known exception;
  it stays seamless because 88·k/44 closure holds for k multiple of 0.5.
- Detail rule: every causal stage keeps a **>=5 real frame floor at its
  speed**, stolen from idle time. Decimation = d/k frames at k×.

## FAULT FOUND (user diagnosed): staging detail collapse
Original raindrops had ripples with NO in-flight drop on 45/120 frames, and
all 5 ripple onsets were born the frame after their crown vanished. Fixed via
frame floors + duty cycle > phase spacing.

## Progress table — 7 sped-up effects + approved fire

| effect | speedMult | fille code | detail-fix | golden blessed | device verified | approved |
|---|---|---|---|---|---|---|
| matrix | dial 7→8 only | n/a | n/a | n/a (regen) | — | — |
| fire | 4 | fx_fire.dart | none needed | ✅ (hash d8c0...) | ✅ | ✅ "4 is good!" |
| heartbeat | 2.5 | fx_heartbeat.dart |? AUDIT RUNNING | ⬜ | ✅ shows | 👍 speed only |
| equalizer | 4 | fx_equalizer.dart |? AUDIT RUNNING | ⬜ | ✅ shows | 👍 speed only |
| raindrops | 2 | fx_raindrops.dart |✅ causal + floors 0.145/0.125 | ✅ (1b1452...) | ✅ | ✅ "looks good now" |
| fireworks | 3 | fx_fireworks.dart |✅ _activeSpan .72, _ascentEnd .28, _flashEnd .512 (floors sized at 4x, re-measured at 3x: ascent 8-9f, flash 5-7f) | ✅ (dce46d26) | ⬜ re-flash at 3x pending | "slow to about 3/4" = applied 3x, unverified |
| wavecurl | 4 | fx_wavecurl.dart |? AUDIT RUNNING | ⬜ | ⬜ not yet in queue | ⬜ |
| rocket | 4 | fx_rocket.dart |❌ KNOWN: ignite only 3.0f @4x (12.0@1x) | ⬜ | ⬜ | ⬜ |
| fishing | _fshSpeedMult=4 | fx_fishing.dart |✅ bite floored to 2f (u-space) — needs VERIFY | ⬜ | ⬜ | ⬜ |

fullscreen golden/tests status: `dart analyze tools/led_badge_cli` clean,
`flutter analyze` = 21 baseline. Full `flutter test` = **195/201** — the 6
failures are exactly the un-blessed effects (equalizer, fireworks*, fishing,
heartbeat, rocket, wavecurl). *fireworks+raindrops now blessed → re-run test
MAY already show 197/197... verify. Bless remaining only after user approval.

## In-flight right now (2 background subagents, READ-ONLY audits)
- `ses_d7f382ea0ffefLaMdSwcbxWS62` — audit rocket + fishing, verify
  raindrops/fireworks floors
- `ses_d7f382e9effeXMIKL6todjC6Xg` — audit heartbeat/equalizer/wavecurl/fire
Both: no edits, no bless, no flash, no commit. Reports = frame-budget tables
+ SAFE-AS-IS vs NEED-FIXED. Apply fixes myself after they return.

## Review ordering (user's explicit rule — do NOT reorder or interleave)
**Phase 1 — EVERY animation gets its OWN individual hardware check first.**
Flash one at a time; user says "next". An animation counts checked only when
user gives an explicit verdict on THAT animation. Audit-driven fixes RESET an
animation to unchecked (must re-show it).

Phase 1 status — individually checked ✅ / in queue ⬜ / (audit-affected ⇒
re-check after fix):
- ✅ fire (4×) — approved "4 is good!"
- ✅ raindrops (2× + causal fix) — approved "looks good now"
- ✅ heartbeat (2.5×) — speed approved; DETAIL still pending audit result
- ✅ equalizer (4×) — speed approved; DETAIL still pending audit result
- ⬜ fireworks (3×) — slowed per user, flashed, awaiting verdict
- ⬜ wavecurl (4×)
- ⬜ rocket (4×) — must be FIXED first (ignite only 3.0f@4x), then shown
- ⬜ fishing (_fshSpeedMult=4)
- matrix = dial only (7→8), no generator change — still get a look if user wants

**Phase 2 — ONLY AFTER all of Phase 1 are approved** (user's explicit rule):
full re-flash of ALL animations, one after another, final live pass.
Re-blessing + full green test suite happens at Phase 1 completion,
NOT before.

## Unpushed (6 commits, origin/development)
`7a3ab79` fx_review tool · `18d3236` flythrough→flythrough2 promotion ·
`89e3711` Python retired · `4a03f9b` T7 docs · `4061354` typo ·
`46e47ae` USB reset fix + fire 4x
Uncommitted (8 files): fx_{equalizer,fireworks,fishing,heartbeat,raindrops,
rocket,wavecurl}.dart + 2 blessed goldens (raindrops, fireworks).

## Resolved infrastructure notes
- **USB flash WORKS**: `libusb_reset_device()` in `BadgeUsb.close()`
  (upstream parity). Sole-cause UNCONFIRMED (a power-cycle preceded first
  success) — kept honest in BACKLOG T7. 3+ successes since.
- fx_review metrics: `wrap<1.0` = seamless loop; `cv`/`peak` unreliable as
  quality proof (see rules above).
- Portrait effects transpose on emit → frames always 11×44, goldens same shape.
- Backup deleted ONLY after approval of ALL animations (see rules).