# Session state — animation speed work (durable, survives compaction)

> Last updated: 2026-12-17 — **EMOJI ROUND pushed** (merged menu, full-
> height companion layer, default-animation ids, marquee removed).
> Update this file whenever a status changes. Deeper history:
> `docs/BACKLOG.md` (T5/T7/C3, F1/E1/A1).

## MOVED: Python is gone
`custom-animations/` + `scripts/gen_custom_fx.py` deleted (`89e3711`).
**THE APP IS THE SOURCE OF TRUTH.** Goldens are blessed from Dart:
`dart run tools/led_badge_cli/bin/fx_review.dart bless <id>`.
Pre-delete backup: `/tmp/opencode/anim_backup_20261216/` (+ SHA256 files,
flasher copy, original per-effect sources in `targets/`).
Pristine 1x baselines: `git show HEAD:test/fixtures/sprites/<id>.png` or
`git show HEAD:packages/badge_fx/lib/fx_<id>.dart`.

## User rules (binding)
- **Human = reviewer.** Show GIFs (`out_review/<id>.ab.gif`, top=before,
  bottom=now) at review-worthy milestones only, not per edit. Metrics alone
  never prove quality — cv/peak **improve mechanically** under decimation.
- **Backup is NEVER deleted until user approves the changed animations**
  (Phase 2 sign-off still outstanding ⇒ backup stays).
- **Do not touch `lib/` (app)** — CLI-only changes unless explicitly asked.
- Speed tuner = `speedMult` **inside the generator** (content timing), NOT
  `defaultSpeed` (device dial, mostly 8=max; matrix bumped 7→8).
- Multipliers must be **INTEGER** (non-integer k breaks the loop seam — u
  must land on lap 1.0 at f=nFrames). heartbeat=2.5 is the known exception
  (88·k/44 closure holds for k multiple of 0.5).
- Detail rule: every causal stage keeps a **>=5 real frame floor at its
  speed**, stolen from idle time. Decimation = d/k frames at k×.
- Review ordering (see below) — audit-driven fixes RESET a result to
  unchecked until re-shown.

## Progress table — FINAL after Phase 1 (16 Dec 2026)

| effect | speedMult | detail fix(es) | blessed | device | approved |
|---|---|---|---|---|---|
| matrix | dial 7→8 only | n/a | n/a | ✅ | ✅ |
| fire | 4 | none needed | ✅ d8c0… | ✅ | ✅ "4 is good!" |
| raindrops | 2 | causal duty + floors 0.145/0.125 | ✅ 1b1452… | ✅ | ✅ "looks good now" |
| fireworks | 3 | `_activeSpan .72` `_ascentEnd .28` `_flashEnd .512` @4x, re-verified @3x | ✅ dce46d26 | ✅ 3× | ✅ "looks good. next" |
| heartbeat | 2.5 | audit: sprite window 5..9→**3..11** (dwell 3f→5f) | ✅ ff41c9a4 | ✅ re-show | ✅ "looks good" (Phase-1 final item) |
| wavecurl | **2** (was 4) | audit: `fxRound(curl)` lip (6f→12f), both twinkle gates reverted to absolute `f` | ✅ 7c8ce2be | ✅ 2× | ✅ "its fine" |
| rocket | **3** (was 4) | P1/P2 timeline retune (`_ignite .17`→ then 0.125, windows ≥5f), **+8f (0.53s) post-launch break** | ✅ (phase-1 final) | ✅ 3×+break | ✅ "looks good" |
| fishing | **2** (was 4) | P3 integer-lap bite (3f×4, float-edge bug), P4 swim-in 5f, P5 lap-local wiggle `lapLen~/2` | ✅ a6902c2a | ✅ 2× | ✅ "perfect" |
| equalizer | 4 | right block (b16..21) kick = decay-compensated so net = b0's 2.2625/beat — six columns rise together, zero delta on b0..15 | ✅ e2251689 | ✅ (final) | ✅ "good!" |

Equalizer's final blessing is the one recorded above (third round:
single column → six-column block).

Final speeds: fire 4 · heartbeat 2.5 · equalizer 4 · raindrops 2 ·
fireworks 3 · wavecurl 2 · rocket 3 · fishing 2.

## Post-phase-1 (16 Dec): snake rework (user request)

| effect | change | blessed | device | approved |
|---|---|---|---|---|
| snake | 2 cells/frame + growth +3/pellet; seam redesigned as cause-and-effect story (sprint to edge -> 10f explosion on impact -> food-only -> spawn hold = frame-0 state, verified 1px seam); pathing: turn bias + squeeze penalty (anti double-line/blob), length cap stays 22; NO randomness — fixed seed is intentional for golden tests (user confirmed OK) | ✅ 5b37b5d6 | ✅ shown | ✅ "looks good" |
| diver | water glitter reduced: 12 stars (9 blinkers) -> 7 (4 blinkers), statics kept; twinkle rate −56%, density 7.5 -> 5.0 cells/frame | ✅ 6ccdb49b | ✅ shown | ✅ "perfect. done." |
| **lavalamp (NEW)** | portrait lava lamp: two wave-phase-offset pools (1 cycle/loop), 3 staggered smoothstep blobs (emerge/sway/stretch/merge), metal crown+plinth → **v2** display-is-the-lamp (fixtures removed, 4 blobs/2 speeds, failed-climb bounce) → **v3** natural motion (surge/asymmetric wander/enveloped wobble, shallow ceiling) → detail trials #1..#5 all kept after an interaction audit (#5 crest window reconciled vs #2 neck; quiver boosted 0.7→1.5 rows @3Hz). Registered: fx_lavalamp.dart + catalog + generatedFxRegistry + batch_c | ✅ (final) | ✅ device rounds | ✅ "its fine. keep." (all 5 details kept) |
| beam | saucer 3x9 → **5x11 edge-to-edge** (rise target svc+4 so the man still tucks behind hull); action windows vs idle: stand .30→.27, beam .50→.44, rise .48→.44 (~10% faster beaming). Golden ✅ 9cf20e3, jerk 2593→2262 | ✅ 9cf20e3 | ✅ device shown | ✅ "great. done" |
| **joint (NEW)** | landscape smoke story: face takes a hit → pocket → exhale cloud → return (windows .09/.30/.44/.78/.94; `_hit0` cut .18→.09 = shorter mouth-contact pause). ~12 device rounds: cone direction inverted (narrow mouth → blooms to ember, symmetric L/R merge), ember = exactly +1 row above body (rows 4..8, flicker confined to base), face rebuilt profile→ **FRONT face** (mirror-perfect rows, eyes r2 / nose r4 / mouth r7 animated **line ↔ pursed circle** on the pull), final pixel war: only the **image-render + single-cell round** resolved it — (7,9) made face-owned so it's lit all 120 frames. Registration: fx_joint.dart + catalog + generatedFxRegistry + batch_c. Lesson kept: verify by viewing rendered PNG pixels, ≤4 inline images/session, fill ONLY the exact cell the user marks. | ✅ b44c4982 | ✅ device rounds | ✅ "good! is done" |
| **creeper (NEW)** | portrait Minecraft creeper: canonical 8×8 face scaled to 11×11 head (eyes 3×3, mouth [3][5][5][2] legs), body widened 5→7 then feet to display edges per user (feet c0..c4 / c6..c10, 1-col gap). Story: walk-step every 8f → hiss solid/face flicker 4f → expanding whiteout (lit 1.000 @ f60) → 12-spark fallout → top-down reform (.80→.96). Seam trick: walk parity at f119 = planted = f0. Catalog group must stay CONTIGUOUS (portrait entry sat in the landscape block → custom_fx_test failed; moved to Portrait head). golden cf40398c | ✅ cf40398c | ✅ device shown | ✅ "good! keep." |
| **tnt (NEW)** | landscape MC TNT: 4×4 lever + 4px handle both states around fixed pivot (6,1) (user: pivot never moves, diagonal throws INTO the display), redstone crawl .15→.30 at 2× (last gap = prime trigger, exact f36), 11×11 full-height cube (letters rows 2..8, full-width T bars + N bridge), whiteout exactly 60/120, line pre-halved at _blastHalf=.4905 (ball-crossing midpoint — no full-line reveal), debris, cube reform .74→.82, lever release + **1-by-1 redstone regain** .82→.96 (each cell own threshold = the transition the faster crawl paid for), fully idle by .96. Lessons: whiteout constant MUST land on f/120 exactly; flash stale-CLI binary once (recompile after every source change). golden aba8089f (two-layer final) | ✅ aba8089f | ✅ device shown | ✅ "tnt is good now" |
| **newton-big (NEW)** | landscape frameless Newton cradle per user: ceiling bar DROPPED (ropes start at row 0), balls = user's exact 4×4 ` .xx. / xxxx / xxxx / .xx. ` packed edge-to-edge (5 balls, rest c12..31, rows 7..10 flush bottom), rope `_len=8.5`, swing law copied verbatim from fx_newton (amp .72, 4 cycles, balls 0&4) → same loop family as blessed original (jerk 23, seam 0.033 = original's own loop step). Separation mechanism = corner-free .xx. notches: r7/r10 break a 2-col dark gap ON every contact line while r8/r9 kiss. Extremes dx=±6 → ball0 c6..9 / ball4 c34..37, nothing past c37. DRAW ORDER lesson: line first, ball rows painted over it (no clear-erase pass needed). Bug caught pre-probe: frames var needed `List<List<List<bool>>>` nesting; dx must derive from `fxRound(sin*len)` not `fxRound(bx)-fxRound(restCx)` (9.5 tie → asymmetric -5/+4). Interactive flash showed content only after badge power-cycle (payload written fine, host side never wrong). golden 67bfc6ae | ✅ 67bfc6ae | ✅ device shown | ✅ "yep, looks good. keep." |
| **pacman (REVAMPED)** | full arcade rewrite per user ("make sense to people who know the game", P1+P2): 4-act story — f0..42 chomp run (mouth synced to columns, dots die as the mouth front passes, ghost ENTERS from off-screen left pen trailing the hunt), f43..47 corner power pellet (3x3 cols41..43, was strobing every frame → 8f blink) eaten SAME frame as turn + ghost turns FRIGHTENED (round eyes + zigzag mouth), f48..57 reversal (pac 1 col/f chases the 1/3 col/f frightened ghost LEFT), f58..66 CAUGHT + classic **"200"** 3x5 score popup in the death spot (rows1..5 cols16..26, pac holds mouth-open at c27 clear of every glyph cell), f67..89 eyes stream home left, f64..114 staggered right-to-left dot respawn = new round; f119 pixel-identical f0 (seam 0.000). Lessons: loop-point off-by-1 (`f-_popupEnd` vs `-1`) shifted the whole return leg → landed pac at -1 = 14-cell seam (probe row8 pac-only cells to catch); facing/flip transitions must be STORY turns, never ping-pong mid-loop; fxRound exists = Python ties-even. golden d040ef16 | ✅ d040ef16 | ✅ device shown | ✅ "looks great. keep." |
| **nyan-cat (REBUILT)** | FIRST procedural reskins both rejected by user ("cat still needs detail", "nothing to do with nyancat" → research online lesson: klange/nyancat frames + maxswinkels BUSY Bar geometry are the authority). FINAL APPROVED = original baked 13-frame art BYTE-IDENTICAL, only: shift **+11 cols** (cat bbox 22..43, flush right) + **stream**: 5 continuous lines cols0..20 at rows 1,3,5,7,9 ("lines with one gap row between") with 6-col blocks rocking ±1 together every 3f ("small waves"). Invariant proven across all 120 frames: col21 = dark gap every cell (0 violations), every stream column = exactly 5 lines with ≥1 gap row. Steps tried & rejected: dash-stitch, big-face reskin, crust/seam pastry, diagonal staircase, solid slab ("trail too solid"). User-tunable priorities: recognition/authenticity > seam metrics (native 13-step rhythm kept on purpose). Regenerated `test/fixtures/custom_fx_nyan-cat.hex` via the system Python `SimpleTextAndIcons.bitmap_img` (scripts/ gen script is gone — lednamebadge.py lives at ~/Tools/led-badge). golden 6a24bd62 | ✅ 6a24bd62 | ✅ device shown | ✅ "thats good. keep" |
| **F2+E1 round** | **F2** ink-relative animation geometry (bounce envelope `maxY=11-inkH` + `origin=y0-inkTop`, sinescroll `amp=(11-inkH)/2` with bit-identical default, typewriter cursor from ink extent; splitflap/glitch/sparkle proven only) + `inkExtent` helper (**sentinel -1 bug found by own test**); **font-switch fix** (cache key `(id,text,font)` + active-fx refresh via `_scheduleTextFxRefresh`, NUL byte removed from custom_fx.dart); **`primeNewGrid`** (stock source grid frozen during [T] playback = "switch showed pre-edit text" — verified user report 1, nonce-guarded); **E1 emoji unification**: 20 `pixel_*.svg` vectors above **100-pad seam (ids 160..179, spec-pinned by test)**, manifest `.sort()`, ALL coexistence logic deleted (incl. legacy rewire, built-then-dropped per user), `isPixel` no-resample pipeline branch, menu tiles streamed via parallel cache raster (2s pop-in gone). | ✅ n/a (pre-E1 goldens captured first & reproduced through vector path; suite frozen) | ✅ continuous device rounds | ✅ "looking good" |
| **F1 font round** | font selector gains **`Pixel 5x7`** (OUR table NOT deleted — stock default anims decode `renderPixelText` at rows 2..8 when picked, explicitly tested distinct from charCodes AND TextPainter); `[T]` effects now FOLLOW THE SELECTED FONT (resolver `_syncFontGlyphs` rasterises typed runes + splitflap pool + '?` via `Converters.renderSelectedFontGlyph`, charset rides the SAME compute-tuple map, tracked-key clear on deselect/switch); no selection / Pixel 5x7 = byte-identical default (**4 invariant tests**: default identity deep-equal, px budgets (`textPx`/`fitText`/`clamp` over runtime glyphs), `TEXT_PX_LIMITS` untouched, zero `fx_*` edits). Known follow-up: input preview for Pixel 5x7 is plain (bitmap table ≠ TTF). | ✅ n/a (goldens frozen) | ✅ device round | ✅ "looks good so far" |
| **Emoji round** | merged menu: 20 pixel emojis at `pixelEmojiIdBase`=1000 beside app clipart, `<<id>>` resolver (clipart SVG→matrix→PUA char, saved keys first), **isolate-safe registry rides the `compute()` tuple** (child isolate had empty top-level state → every clipart was `?`), input-bar PNG spans for pixel ids, **all 3 converters parsers** → anchored regex + value-semantics lookup (positional `keys.toList()[i]` + blind `vectors[i]` = silent wrong art / `RangeError` → now drop) with **full-height companion layer** (`PixelText.tall`, `blitTallColumn`/`centeredOnBand` in all 6 text effects — no squash; band-exclusive probes pin each), default animations render both id families, **marquee effect DELETED** (stock app features cover scrolling; `sprites/marquee.png` kept only as the pinned native-flash payload), backlog rows F1/E1/A1 recorded | ✅ n/a (goldens untouched: defaults carry no glyphs) | ✅ APK input+chart rounds | ✅ "push and go" |
| **Custom tab UI** | (user-driven lib/ work) live search bar filtering name+id (rebuild-rows on keystroke, clear button, en-only l10n keys customFxSearch/NoResults with untranslated fallback), empty state; vertical-space bug fixed: desktop branch gated on `!isHeightConstrained` (was `isPhone && ...`) so tall windows use the fill layout instead of the clamp(240..380) tab box + dead space below. **Help button moved into the search row** (its own row cost height without value → compact icon left of the field, tooltip l10n.customFxHelp). **"Recommended speed" switch** added directly under rotate180, default ON, pref `badge_custom_fx_recommended_speed` (mirrors rotate180 persistence): ON = catalog `defaultSpeed` (1-8) governs preview AND transfer, dial ignored while a custom fx plays; OFF = today's dial-driven behavior (subagent-implemented: provider `_customFxTransferSpeed` + `manualIntervalMs` param, `calculateDuration` gate; mixed wiring case documented). l10n key customFxRecommendedSpeed + gen-l10n. **Round 2 (Android review)**: help icon moved RIGHT of the search bar; popup bullets updated (speed bullet = switch semantics, NEW search bullet); toggles = flowing intrinsic `TEXT ⬜ 12 TEXT ⬜` pairs in a Wrap **pinned width:double.infinity** (root Column's default crossAxis **center** + Wrap shrink-wrap = the pairs floated centered — left-align lesson); 11sp labels, 44×28 switches, search 2h padding/14sp icon. **Android keyboard auto-close bug**: `isHeightConstrained = maxHeight < 650` judged the KEYBOARD-SHRUNK body → branch flip → subtree rebuild → search TextField destroyed/focus lost on keyboard open; fixed by `maxHeight + MediaQuery.viewInsetsOf(context).bottom` (branch reacts only to real window changes). | ✅ 09936f4 | ✅ device+desktop rounds | ✅ "okay, commit and push" |

| **E2+F4 round** (uncommitted) | **E2**: `:shortcode:` syntax FULLY dropped (app+CLI+tests; FE0F hygiene stays inline) + CLI takes app-style `<<id>>` clipart via baked dump (`packages/badge_fx/lib/generated/clipart_glyphs.dart`, 80 entries, `bake_clipart_dump_test` regen+drift guard). **F4**: CLI `--font <family>` - download/cache ON DEMAND like the app (user: no pre-ship); ONE shared `badge_fx/font_specs.dart` table feeds FontProvider (data-driven `GoogleFonts.getFont`) + CLI; `badge_fonts.dart` = css2 fetch (UA `Mozilla/4.0` calibrated, EOT/woff2 rejected, poison-cache self-heal proven live) + XDG cache; pure-Dart raster `font_glyph.dart` (glyph_path + 6x6 AA + FreeType-light-hint emulation `round(y-0.30)` sweep-calibrated vs Skia) → parity gates: **203/4884 cells (4.16%)**, byte-exact pins {T,i,l,_,=,[,]}, bbox<=1 (exc. Skia 12px stem-pathology {'#','\'",'"','~'}), per-glyph<=20; `font_spec_sync_test` locks table↔selector↔css2↔cache↔registry. Scramble pool deduped into badge_fx; resolver shares it. Known divergence: no font fallback chain (emoji/clipart unaffected). | ✅ n/a (goldens frozen: default runs 248 green) | ✅ cold+warm CLI smoke, ASCII face-art proof | verdict pending |

## Test/analyzer status: ALL GREEN ✅
- `flutter test` = **248/248** (history: 214 -> 218F1 -> 224F2 -> 228 E1
  -> 229 E2-shortcode-drop -> 233 E2-clipart-CLI -> 248 F4-parity/sync -> 248 F4 sha-pin round (scratch probes pruned);
  goldens untouched throughout - every round leaves default runs frozen).
- `flutter analyze` = 0 errors/warnings · `dart analyze tools/led_badge_cli` clean.

## Phase status
**Phase 1 — ✅ COMPLETE.** All 8 individually approved on hardware
(fire ✅ · raindrops ✅ · equalizer ✅ · heartbeat ✅ · fireworks ✅ ·
wavecurl ✅ · rocket ✅ · fishing ✅), each after its own final fix round.
Multi-round detours recorded above (wavecurl 4→2, rocket 4→3+break,
fishing 4→2).

**Phase 2 — 🛑 CLOSED (user's call, 16 Dec):** replay started and
stopped early — fire ✅, raindrops ✅ flashed OK, user said
"stop phase 2. its fine." All eight were already approved
individually in Phase 1; nothing remained to validate. Backup
`/tmp/opencode/anim_backup_20261216/` DELETED 16 Dec after explicit
user approval ("Yes, delete it") — Python-era artifacts gone for good.

Flashing/boot-check pattern for replay:
`dart compile exe tools/led_badge_cli/bin/led_badge.dart -o dist/led-badge`
then `./dist/led-badge <effect> --flash` (rebuild already current).

## Background audit subagents (finished — reports applied)
- `ses_d7f382ea0ffefLaMdSwcbxWS62` — rocket+fishing audit (P1..P5 applied)
- `ses_d7f382e9effeXMIKL6todjC6Xg` — heartbeat/equalizer/wavecurl/fire audit

## Resolved infrastructure notes
- **USB flash WORKS**: `libusb_reset_device()` in `BadgeUsb.close()`
  (upstream parity). Sole-cause UNCONFIRMED (a power-cycle preceded first
  success) — kept honest in BACKLOG T7. 5+ successes since.
- fx_review metrics: `wrap<1.0` = seamless loop; `cv`/`peak` unreliable as
  quality proof (see rules above). rocket wrap >1.0 is INHERENT (sky→pad
  restart; 1× baseline 1.49) — never a hard requirement for rocket.
- Portrait effects transpose on emit → frames always 11×44, goldens same shape.
- Backup deleted ONLY after Phase 2 approval (see rules).