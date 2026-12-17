# Badge Magic — Improvement Backlog

Living checklist for the BLE speed/stability/performance/correctness campaign
across the Flutter app and the `led-badge` CLI. Status key:

- ✅ shipped (this session, pending commit unless noted)
- 🔨 in progress
- ⬜ backlog / waiting

Last updated: 2026-12-17

## Animation authoring

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| A1 | Future: users define animations IN the app — code snippets that render to animation (maybe JS, engine TBD) | app (CLI?) | ⬜ | User idea 2026-12-17; tech choice explicitly open (JS? Dart? Lua?). Sketch: a snippet sandboxes down to our frame contract — `List<List<List<bool>>>` / 120 frames × 11 × 44 — rendered as a catalog-style `[T]` entry, so it reuses pack/to-LED-hex/transfer untouched. Open questions: **runtime** (QuickJS via `flutter_js`, Dart isolate with a restricted API, or WASM), **untrusted-code safety** (CPU/time budget per frame, no I/O), authoring UX (in-app editor + live preview like fx_review, asset/clipart access from snippets), versioning/sharing/export of snippet definitions, and whether snippets ever leave the device (project share links vs CLI parity). Blocked by nothing — decide after emoji + F1 campaign. |

| F3 | Broader font-variation polish for ALL text animations (beyond F2's envelope fixes) | both | 🔨 | PART 1 DELIVERED 2026-12-17 pending verdict: splitflap shimmer now clears the ink-CENTER row (`2 + mid(inkExtent)`, default band -> row 5 byte-identical) instead of hard-coded row 5 (old row pointed into empty air on top-/descender-heavy canvases; test pins the slice); CLI --help budgets note states char estimates are Pixel-5x7 and wider --font faces fit fewer. PART 2 = device eyeball round (user judges by eye per row spec): variation matrix probes prepared - lowercase runs, accents, emoji+clipart+text mixes, 1-char/long/whitespace, punctuation-only, descender-heavy across all 6 effects, plus F5-animated full-height art; open candidates not yet touched: typewriter blink feel at 1-char (probe showed sane cursor), bounce wrap-gap aesthetics, sparkle star density under tall art (probe showed stars largely unblocked - only literal ink cells excluded). CROP-NOTICE DELIVERY (user: "actually calculate how much space the text needs (for the chosen font)…favorable"): runtime crop was ALWAYS font-real (`clampTextForEffect` -> `fitText` measures through the live registry in generateFxFrames), what was missing = REPORTING: new shared `textCropInfo(name,text)` returns (neededPx, limitPx, cropped); CLI prints the built textClampNotice per [T] effect (face-tagged, measured post-registry); app pivot per user 2026-12-17 ("stop using toasts… red warning symbol… pressed → popup… update whenever text changes like the same trigger"): LIVE red circle `!` symbol in the input bar's suffix row while the SELECTED [TEXT] effect would crop; tap opens an AlertDialog (title `customFxTextOverflowTitle`, body = localized `customFxTextCropped`, OK); recompute = `_updateTextWarning` hooked to `handleTextChange` (the SAME controller listener that re-renders the preview), on [T] selection/deselection, and font switches - seq-guarded against fast typing, clears itself when no text-fx is active; CLI help got px-only budgets (char estimates deleted). SHIMMER REWORK 2026-12-17 (user: "fix it" -> "better to actually FIX than remove"): static row-park replaced by a SWEEPING glint (row 2..8, one row per even frame, even-col checker preserved) + F3 test rewritten to pin the sweep (row moves, restores, reaches band bottom, static after lock). splitflap fixture re-blessed.
| F4 | CLI parity with app fonts: `--font <family>` (on-demand download/cache) | CLI | 🔨 | DELIVERED 2026-12-17 pending verdict - plan PIVOTED per user ("the cli should download/cache fonts on demand, not pre-ship. just like the app does"): no baked tables, no bundled TTFs. ONE shared spec table `badge_fx/font_specs.dart` (family/slug/weight/size) feeds BOTH `FontProvider` (now data-driven via `GoogleFonts.getFont`) and CLI `--font` - drift impossible by construction; `_syncFontGlyphs` scramble pool moved there too. CLI module `tools/led_badge_cli/lib/badge_fonts.dart`: source-of-truth UPGRADE 2026-12-17 (user: "EXACTLY the same fonts/weights as the app") - google_fonts 6.3.3 does NOT use css2: it fetches CONTENT-ADDRESSED `https://fonts.gstatic.com/s/a/<sha256>.ttf` with sha+length pinned per family+variant in its generated manifest. Those 7 pins now live IN badge_font_spec (both surfaces read one table); CLI downloads that exact URL and verifies sha256 - byte-identity with the app PROVEN live (cache sha == app payload sha, 82928B Roboto). css2/UA/EOT machinery deleted. cache `$LED_BADGE_CACHE`/XDG validated by length+sha (foreign cache healed), fixture-free. Raster = pure Dart `badge_fx/font_glyph.dart` (glyph_path outlines + supersampled fill + FreeType-light-hint emulation `round(y-0.30)` on flat/extremal edges, calibrated by exhaustive sweep vs Skia). PARITY GATE test/font_glyph_parity_test.dart vs the app's real `Converters` pipeline: 203/4884 cells 4.16% (Liberation), 6.44% production-Build (Roboto w700 = app's sha-pinned file, both sides same bytes), byte-exact pins {T,i,l,_,=,[,]}, bbox<=1 (excluding documented Skia 12px stem-pathology {#,',\",~} where the APP erases min-width vertical stems - CLI keeps true geometry), per-glyph<=20; word-composition audit measured 6.0-8.6% cells + ~15% of glyphs keep one trailing column on curved right edges (trim cascade shifts following letters) - documented residual, FreeType-interpreter-grade fix ported only if user wants it. sync tests font_spec_sync (table<->selector<->sha pins<->cache<->registry). Smoke: poison-cache cold run self-heals + renders; ASCII frame art proves Pixel-5x7 vs Roboto faces.
| F5 | Effects vs FULL-HEIGHT content: motion must survive (off-screen kiss allowed) | both | 🔨 | DELIVERED 2026-12-17 pending verdict - user rule encoded: MOTION FLOORS. sinescroll `amp = max(2.0, (11-inkH)/2)` (full-height sine restored; also lifts inkH=9/10 feel; inert <=7 -> goldens frozen), bounce `maxY = max(2, 11-inkH)` (vertical travel never dies; logo hops with off-panel kiss at extremes). F2 conservation tests INVERTED: 'full-height never loses rows' (bounce) replaced by motion contract (>=3 distinct top positions, both walls reached, never fully dark); sinescroll full-height keeps sine (>=3 distinct profiles, floor 180 lit vs observed 234..377); inkH=7 non-motion containment KEPT. Companion-exactness test re-pinned for the engaged floor (fixture inkH=9: y f0 c6 = 2->4, rows 4..10). Probe evidence: bounce/sinescroll 24/24 distinct frames post-change.

## UI

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| U1 | Update the custom-fx help popup (alterations) | app | ⬜ | User note 2026-12-17 ("we need to update help popup"). Keys `customFxHelpTitle/Speed/Search/Tabs/Text/Tap/Rotate` in `lib/l10n/app_en.arb`, bullet list in `lib/view/widgets/custom_fx_tab.dart:351+`. Stale after this session: `customFxHelpText` still advertises `:shortcode:` pixel icons (and will need rewording again when E1/E2 consolidate on clipart `<<id>>`), nothing says the **font selector** now drives `[T]` text (`Pixel 5x7` = our own table, default; picked Google font renders via the selected face), marquee is gone from effects, and clamp wording may want the new px-budget phrasing. en-only key change + `flutter gen-l10n`. |
| U2 | App GUI lifecycle weirdness: restore-last-text-on-open vs entering text vs picking a custom animation vs switching to stock | app | ⬜ | User report 2026-12-17: "some weirdness between loading the last text on open, entering text, choosing custom animation, switching to normal animation etc. - sth wrong or multiple things" (deferred to backlog per user). SUSPECT SURFACES to bisect: (a) preference restore on startup (`_debouncedSavePreferences`/initial load) vs `inlineImageController` listener wiring order; (b) `handleTextChange` gates - `keepTextFx` requires active `[T]` + `text` flag, else `badgeAnimation(...)` fires and `clearCustomFx()`s; (c) selection path: `showSpecialAnimationDialog` confirm/cancel, `expand()` ordering, `_selectedFxId` set; (d) toggle-off/deselect returns at line ~435; (e) `primeNewGrid` stock-grid priming vs late `badgeAnimation` races; (f) this session's new hooks (`_updateTextWarning` on the same paths - must not perturb transitions). Plan: repro matrix (cold open / type / select T / deselect / select stock / switch font) with logging, fix per found defect; candidate for the NEXT bug-fix round. |
| V1 | Re-verify ALL text length limits for the text animations (full pass) | both | ⬜ | User directive 2026-12-17: "we need to verify all text length limits for the text animations again in future" - today's numbers (sinescroll 220px, typewriter 76px, splitflap/sparkle 42px, glitch 44px, bounce's internal 42px cap) derive from the Python-era prose and the 5x7 layout assumptions; with F4 fonts (wider faces shrink chars-per-budget) and the new real crop notices (textCropInfo -> CLI stderr / app toast), every budget needs a UX re-audit: per effect x per face (Pixel 5x7 + all 7 downloaded weights), judge whether the px cap still yields a good look, re-validate the word-boundary crop preference, and touch up the help/toast copy that quotes the numbers. Frames BEFORE blessing any change: default-font goldens stay frozen (budgets are px, not face-specific) unless this vote says otherwise.|
| V2 | Give OUR 5x7 font proper lowercase glyphs | both | ✅ | DELIVERED 2026-12-17 pending verdict (user: "when u are done, please add lowercase support"). 26 NEW glyph entries designed in-house (same format: 5 cols, byte = column, LSB = top row): x-height rows 2..6, ascenders (b d f h k l t + i/j dots) from row 0, descenders (g j p q y) expressed as shortened bowls + stems/tails pressing into the band FLOOR row 6 - the 7-bit column format has no row below the band (documented tradeoff; the original caps also baseline at row 6). Lookup flipped to exact-key-then-fold (`font5x7[ch] ?? font5x7[ch.toUpperCase()] ?? '?'`); fold RETIRED for known lowercase, kept as fallback for everything else. PREDICTIONS CONFIRMED GATE-CLEAN: every glyph 5 cols wide -> px math identical -> budgets/notices/clamps untouched; ALL golden defaults are uppercase/digits ('38C3 ...') -> goldens FROZEN (256/256 incl. new test/font5x7_lowercase_test.dart: 26 distinct-from-caps + width invariant + band/ascender/descender row contract + fold-as-fallback only). Old fold pin inverted; `yyy` vs `YYY` now renders DIFFERENTLY (was byte-identical PNGs - the probe that exposed it). fx_live untouched (hardcoded 'LIVE'). Device eyeball TODO: a-z sprite + descender-heavy strings across all 6 [T] effects; `--font` faces unaffected.| ROUND 2 (user device verdict: "thats NOT good yet. weird spacing, y not visible" + "mixing lower/uppercase should align properly" + design options offered - proportional vs shifts vs mono, "you decide"): **DECISION = faithful MONOSPACE 5x7 with optical discipline** (keeps the 5x7 NAME honest, px budgets provably frozen at textPx==155 for a-z == uppercase, python parity, and matches how mono LED fonts read at 11px). Fixes: rounds/wides now ink edge-to-edge (b/d/p/q/r lost their dead full-height column; p had col4 empty all rows = the visible 2-col gap before y), narrow forms i/l/t/f CENTERED so flanks are symmetric (old j sat in cells 1-2 = 3-col dead flank BEFORE u - the "weird spacing"); y rebuilt: both outer legs r2..r5 + SEPARATE tail pixel col2 at r6 (old fused 3px bottom bar read as junk - "y not visible"). Mixed-case: EVERY glyph inks through baseline row 6 (caps rows 0-6 + lowercase rows 2-6) - pixel-verified 'Jump': J hooks and lowercase bottoms all on row 8 of the grid. E2E: gaps now [2,1,1,1] (2 = centered-narrow's flank + spacer, else 1) - even mono rhythm. 256/256, analyze 0, goldens frozen throughout.

| V3 | Re-check CLI `--help` budget pointer | cli | ⬜ | The per-effect px budget block prints inside `printList()` (`-l`), NOT `--help` - our own checklist had claimed `--help` shows budgets. Either carry the budget table into `--help` usage output or adjust docs/checklist wording; done during review round 2026-12-17 while verifying truthfulness of budget rows.|


## Emoji

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| E1 | Future: unify on clipart-style emojis ONLY — translate OUR pixel emojis into the app's clipart system and drop the whole new emoji logic ("no more customs") | both | 🔨 | IMPLEMENTED 2026-12-17 UNCOMMITTED: the 20 emojis are `assets/vectors/pixel_00..19_*.svg` ABOVE a **reserved 100-id seam** (`pad_000..099`, hidden from the menu) per user request -> emoji ids start at 160, upstream's future clipart has 100 free ids below them; manifest order pinned with `.sort()`; legacy `<<1000+i>>` rewire was built then REMOVED again per user (family never released -> dead ids drop, zero coexistence logic); ALL pixel branches, painter, PNG loop and pixelEmojiIdBase/pixelEmojiChars deleted; new `isPixel` image branch = never-trim-never-resample (byte-parity with the old baked table, proven against pre-E1 golden captures). E2/CLI still pending. | Original: User idea 2026-12-17, to decide **after** the emoji campaign verdict (the dual-family design ships first). Today: TWO families — clipart `<<id>>` (< `pixelEmojiIdBase`) and the port's pixel emojis (ids ≥ 1000, baked `icons7x7`, menu painter branch, `_pixelEmojiMatrix`, input-bar PNGs, pixel branches in all 3 parser paths). Future state: materialize the 20 `icons7x7` glyphs as *clipart assets* (SVG vectors / saved-clipart entries in `imageCache`), then delete `pixelEmojiIdBase`/`pixelEmojiChars`, the pixel branches, and the menu's special painter — ONE id family, one lookup path, one input-bar code path. CLI follows: `:shortcode:` resolves to the same clipart assets instead of its baked table (asset packaging needed). Payoff: single pipeline, no id-gap bookkeeping; cost: re-home 20 emoji as assets + rewire menu/resolver/converters/cache + CLI bundling. |
| E2 | Follow-on to E1: CLI drops the `:shortcode:` syntax entirely — speak the app's clipart `<<id>>` style only (after E1's registration + coexistence logic removal) | CLI | 🔨 | PART 1 SHIPPED 2026-12-17: `:shortcode:` syntax FULLY dropped everywhere per user (expandShortcodes+map gone from badge_fx, FE0F hygiene kept inline, CLI --shortcodes flag/help/README removed, l10n bullet updated+gen-l10n, negative regression tests). PART 2 in progress: baked clipart dump + drift test green (`bake_clipart_dump_test`, 80 entries); remaining = CLI `<<id>>` consumption in --text + `--font` (F4). User addendum 2026-12-17 ("we will also drop support for the `: :` syntax for the cli too ... make the cli compatible with the clipart style emojis from the app"). Blocked on E1. Then: `expandShortcodes`/`shortcodes` map retire in `badge_fx`, CLI `--text ':rocket:'` examples + README shortcodes section go, the CLI resolves `<<id>>` against the same clipart asset table the app uses (bundled assets or a shipped id→glyph dump), and `icons7x7`'s ONLY remaining role becomes the source for E1's pixel-emoji→clipart conversion. Preserve `?`-fallback + px-budget behaviour while swapping the lookup source. | BUG FIX 2026-12-17 (user-caught via `-t '<<160>> <<162>>'` rendering DEFAULT text): `expandBakedPlaceholders` populated the sink but never wrote the PUA replacement INTO the output string (effects received ' ' -> trim-empty -> default message); root cause = original test asserted sink presence but not output content - now pinned char-for-char (PUA-in-string + exact multi-id repro + non-blank guard).

## Typography

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| F1 | After the emoji campaign closes: drop OUR letter font, use the app's fonts for our animations | both | ✅ | Delivered the OTHER way round per user call: our font was NOT dropped but **added to the selector** (`Pixel 5x7`), and `[T]` effects follow whatever is selected (default = ours, byte-identical). Verdict 2026-12-17: "looks good so far". | Gated on emoji completion (backlog first item, per user 2026-12-17). Our font = `font5x7` in `packages/badge_fx/lib/pixel_text.dart` (the ASCII source of truth for all 6 text effects — sinescroll/typewriter/bounce/splitflap/sparkle/glitch — plus the `textPx`/`fitText`/`TEXT_PX_LIMITS` width budgets, which assume 6px/glyph incl. spacer). `badge_fx` is SHARED with the CLI, so a pure-Dart conversion of the app's font pipeline is needed or the CLI inherits the change too. Expect churn: every text-effect golden contains ASCII → re-bless + user GIF/device review round; per-glyph width metric and the `?` fallback path must be redefined; tall companion layer (emoji, in progress) must land first so both glyph sources composite the same way. |
| F2 | Font-aware animation polish: all 6 text effects must look good with ALL fonts (lowercase, descenders, varying ink extents — not just the fixed 7-row look) | both | 🔨 | IMPLEMENTED 2026-12-17 (ink rundown: bounce envelope, sinescroll wave, typewriter cursor + verify-only proofs; 227/227 goldens frozen) — UNCOMMITTED, awaiting device verdict. Original direction 2026-12-17: "some animations were not prepared for that (ex: in bounce, some lowercase letters won't reach the ceiling...) — added complexity to have all text animations look good with all fonts". Lead case: **bounce** key its travel envelope + wall-contact/wrap thresholds off the rendered INK bbox (canvas-nested glyphs give lowercase a 2-3 row gap at the walls; maxY should be 11 - inkH, ink must touch rows 0/10 at extremes). Also review: typewriter cursor vertical extent (fixed rows 2..8 vs tall canvases), centered boards (splitflap/glitch/sparkle center the CANVAS — vs centering the string's ink), sinescroll baseline offset, corner-flash symmetry. Constraint: px budgets stay font-agnostic (F1 invariant); golden churn IS expected here for effect geometry changes — bless per effect with user review rounds. Study each fx_* visual invariant against: our font5x7 (7-row), a Google font (11-row canvas + descenders), empty/short strings. |
| F6 | LOOSE: the `y` in 'My' reportedly DISAPPEARS everywhere our font is used (typing/CLI/app) - investigation with pinning conflict | both | RESOLVED 2026-12-17 - root cause = **ADOPTED GLYPH LEGIBILITY, not a pipeline**: user's eyes + a browser screenshot of the actual GIF/PNG montage proved the y WAS rendered everywhere (dart board dumps already matched pixel-for-pixel) but the classic set's y reads as an arrow/'4' - left leg stops after 2 rows, right-anchored crossbar, orphan bottom-left dot. FIX = surgical ONE-GLYPH redesign (other 25 classic glyphs kept - user: 'way better'): fork `(r4 .#.#.)` -> stem `(r5 ..#..)` -> diagonal-kissed left foot `(r6 ##...)` - junction pixel removed per user sketch (3 iterations: classic-y -> fork+tail -> +1px left -> -junction pixel = 'yeah that looks good'). Contract pins held through all variants (r0/r1 empty, r6 lit, 5 cols, px frozen). LESSON recorded: text-decoder forensics were argued for ~6 rounds before opening the file VISUALLY - next ghost hunt starts with eyes. |

## Speed

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| S1 | Remove inter-chunk pacing (`_fastMode`) | app | ✅ | 370→251 ms/chunk (2:22 total, verified live) |
| S2 | `--ble-fast` (pacing off + WWR-if-advertised) | CLI | ✅ | 60 ms/chunk, 30.2 s, badge does NOT advertise WWR |
| S3 | Per-chunk latency telemetry | both | ✅ | app file log + CLI streamed-in-Ns line |
| S4 | LE connection interval: diagnose granted value | both | ✅ | btmon: granted **50 ms** this session (badge accepts 25–125 ms) → explains 74 ms/chunk; slow session = 125 ms grant → 251 ms/chunk. Interval roulette = the CLI/app difference |
| S5 | Post-connect interval nudge (`hcitool lecup`) | both | 🔨 | wired, BUT controller refuses edits with `EIO` even as root (kernel owns the connection) — a likely no-op on this stack; effective lever TBD via sanctioned (Mgmt/kernel) path. Rootless `setcap` quest paused as probably-moot |
| S7 | CLI default cadence alignment with app's fast default | CLI | ✅ | 120 ms default pacing removed everywhere; `--ble-fast` now = WWR-if-advertised only; help text updated |

## Stability

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| T1 | Scan-start retry through bluez `In Progress` race | app | ✅ | 3 attempts, stop+600 ms between |
| T2 | Stale-cache false "found" fix (require live advertisement) | app | ✅ | RSSI-recency guard in ScanState: cache never changes RSSI, live ads do (btmon proved the false-match case) |
| T3 | Write-hang watchdog: `clearQueue` + force disconnect + fail fast | app | ✅ | the 12:45 wedge froze the per-device queue so nothing reached the radio again |
| T4 | Always-clean disconnect on failure paths | app | ✅ | verified: `finally` disconnects legacy devices on success *and* failure (T3 forces it when queue is wedged) |
| T5 | Full root-cause of the 12:45 badge-went-silent hang | both | ⬜ | mitigated by T3; RCA needs the full event log of a reproduction (badge firmware/MTU/conn event) |
| T6 | Scan window timeout widened 15→25 s | app | ✅ | upstream's 15 s slot caused real false-negative timeouts; btmon showed badge advertising **bursty with 3.7–15.5 s inter-burst gaps** (dense ~60–150 ms inside bursts) — a 15 s window could straddle a gap and see nothing |
| T7 | **USB `--flash` reports 125/125 + "successfully" but badge shows nothing** | CLI | ✅ | **fixed** — H-A (`libusb_reset_device()` in `close()`, upstream calls `dev.reset()`). Reword of cause: a badge power-cycle landed *between* the failing runs and the first success, so sole-cause is unconfirmed — shipped anyway (cheap, upstream parity, rc=0 every run). H-D disproved (payload was same size/proven); H-B (HID report-ID) never needed. Three hardware successes since: plasma, fire k=8, fire k=4 |

## Performance

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| P1 | Progress dialog: 500 ms tick + notify-on-percent-change | app | ✅ | ~100 rebuilds/transfer vs ~7,500; did NOT affect write RTT (experiment-proven) |
| P2 | Release-grade logging: `ProductionFilter` + file mirror + ISO timestamps | app | ✅ | discovery: `DevelopmentFilter` drops ALL logs in release (assert-stripped) |
| P3 | Render-log noise trim (`Data to write` full payload dump) | app | ⬜ | builds a ~15 KB string per transfer; minor |

## Correctness

| # | Item | Scope | Status | Notes |
|---|------|-------|--------|-------|
| C1 | Release logging actually works (was 100 % silent) | app | ✅ | see P2 — root cause found, fixed |
| C2 | Exception detail preserved (`startScan` failures logged pre-throw) | app | ✅ | generic dialog copy stays i18n; specifics land in `badgemagic.log` |
| C3 | Measure-and-document, no unverified behavior claims | both | ⬜ | e.g. P1 comment corrected after experiment |
| C4 | Docs: README/DEPENDENCIES speed numbers, root strategy, interval tuning | both | ✅ | measured numbers, no-root BLE story, burst symptoms, stale pacing claim removed |
| C5 | GIF export sanity: `--gif` decode via PIL/ImageMagick disagrees with sibling PNG (near-empty boards) while PNG writer decodes correctly | cli | CLOSED(debunked) 2026-12-17: the GIF was ALWAYS correct - side-by-side browser screenshot of GIF-frame54 vs PNG-frame54 showed identical content; the 'near-empty board' was MY sampling scripts' fault (wrong luminance threshold for red palette + PIL disposal/delta composition), merged into F6's resolution. No writer fix needed; idea retained for future export-parity paranoia. |

## Ship

- ✅ App post-wave hardware smoke: 500/500, 66 ms/chunk, total 1:03 — parity with CLI (2026-12-16 14:07)

(Ship rows are numbered H1–H4; bug-hunt findings below are prefixed **B** to avoid collision.)

| # | Item | Status | Notes |
|---|------|--------|-------|
| H1 | Remove `tools/bleprobe/` + unpin from root `pubspec.yaml` + `flutter pub get` | ✅ | archived to /tmp/opencode/bleprobe_forensics.tar.gz, workspace unpinned |
| H2 | Verify: `flutter analyze` (21 baseline, no new), `flutter test` (202/202), `dart analyze tools/led_badge_cli` | ✅ | green at time of commit |
| H3 | Commit + push the whole drop | ✅ | `d685993` on origin/development (41 files, +2130/−651) |
| H4 | Restore blueman applet? (killed during session) | ✅ | restarted 14:0x, tray back |

## Bug hunt — 2026-12-16 (subagent audit: 5 HIGH / 11 MED / 8 LOW)

| ID | Finding | Status |
|---|---|---|
| B1 (hunt) | Scan match/timeout paths could permanently wedge "searching" (completer never settles) | ✅ fixed — every path settles (try/finally, guarded double-complete) |
| B2 (hunt) | Cancellation only half-wired (stale connect+PIN after cancel, silent background retries, startNew orphaning) | ✅ fixed — token checked in Scan/Connect/PIN loop; settle-active-scan hook; supersession semantics |
| B3 (hunt) | startScan/stopScan untimed (global queue) | ✅ app side: 5 s bounds everywhere · ⬜ package-level root cause parked (upstream universal_ble) |
| B4 (hunt) | RSSI-recency guard unpassable when rssi null/0 (web) | ✅ fixed — count fallback (`>=3 reports`) where RSSI can't verify |
| B5 (hunt) | CLI writes unbounded (stubborn bluez hang) | ✅ fixed — 10 s timeout + disconnect-before-retry |
| M1–M11 | timeout matrix (40 s write / 45 s discovery), leaked specific error messages, dialog epoch guard, CLI phantom match, fee0 scan/seize consistency, dead disconnect patterns, last-chunk timeout symmetry, NG keep-alive leak, ≤3 min connect waits, masked exceptions (all but M5-CLI) | ✅ fixed |
| M5-CLI | CLI phantom match | ✅ fixed — fee0-only + ≥2 reports (Agent B) |

> **Deliberately dropped (decision, 2026-12-16):** S6 Write-Without-Response,
> B3(hunt) upstream universal_ble scan-queue timeouts, L8 firmware progress
> bar — not functionality we own or intend to pursue.
| L1–L8 | progress smoothing regression, NG-cmd status lies, sibling-scanner timers, wrong-route pop, CLI sub leak, scan/seize mismatch, silent legacy writes, FW progress bar | ✅ all fixed |
## T7 — USB flash: reports success, badge unchanged (investigation)

**Reported** 2026-12-16 by the user, twice in a row: `./dist/led-badge fire --flash`
prints `written 125/125 chunks` + `[+] Badge flashed successfully!` (exit 0),
yet the badge never changes. A **short unknown animation ("maybe an error
indicator")** appeared once right after a flash.

### Facts already established (do not re-derive)

| # | Observation | Source |
|---|---|---|
| 1 | Badge present on the bus: `0416:5020` (Winbond CH583), bus 002 | `lsusb` |
| 2 | Interface 0, HID class, single **interrupt** OUT `EP 0x02`, 64 B, ivl 1 ms | `lsusb -v`, `usb-devices` |
| 3 | udev rule exists and grants 0666 — access is **not** the blocker (writes would throw `LIBUSB_ERROR_ACCESS`, they don't) | `/etc/udev/rules.d/99-led-badge-44x11.rules` |
| 4 | Every chunk verified `rc==0 && actual==64` — `writeBuffer` throws otherwise, so the host side genuinely sent it all | `native_usb.dart:294-305` |
| 5 | VID/PID and endpoint selection match upstream's match logic | `native_usb.dart:113`, `_get_available_devices` |
| 6 | dmesg: `hid-generic` re-binds after each flash (232680 / 232734) | `dmesg` |

### Leading hypotheses (ordered by likelihood)

- **H-A — device reset never issued.** Upstream `WriteLibUsb.close()` calls
  `self.dev.reset()` *before* disposing; our `BadgeUsb.close()` does only
  release_interface → close → exit, no `libusb_reset_device`. The badge
  may only latch its staged buffer on that reset. Cheapest test: add a
  reset to `close()` (guarded, best-effort) and re-flash.
- **H-B — HID report-ID byte required on the interrupt transfer.** Upstream's
  *hidapi* path prepends a `0x00` report-ID byte to each 65-byte packet
  (`sendbuf = array('B', [0])`), and HID devices often expect it. We send raw
  64 B. If the firmware shifts every payload byte by one, the header magic
  `wang` never parses → firmware ignores the frame (plausibly the error blip).
  Test: send 64 B with a leading `0x00` (needs endpoint max-packet check — 65 > 64,
  so more likely a `SET_REPORT` control transfer / different framing).
- **H-C — 100 ms inter-chunk cadence vs. device's expected pacing.** We copy
  upstream's `time.sleep(0.1)` loop, but upstream *also* writes via
  `endpoint.write()` per 64 B through pyusb, which for interrupt endpoints is a
  `libusb_interrupt_transfer`. Ours uses the same; low suspicion. Keep as a
  variant if A/B fail (try faster/`0` pacing).
- **H-D — writing while the device is in a mode that discards input.** The
  prize still unknown: flash a **known-good tiny payload** (the built-in
  marquee fixture, `native_flash_reference.txt` case1) to rule out our
  *payload* (`fire.png` 120 frames / 7920 B / only 192 B headroom) rather than
  our transport.

### Not yet ruled out / pricing

- **T7.1** Confirm whether `native_usb` has **ever** been hardware-validated —
  git log shows only `f43249f fix: Detach kernel driver before configuring`
  + `0560120 feat: Flash badges natively over libusb`; no recorded green
  hardware run. This may be the first-ever USB flash attempt.
- **T7.2** Payload path (`packCustomFxHex` → `hexSegmentsToBytes`) shares
  fixtures with BLE, which **is** hardware-proven (500/500 + plasma) — so
  payload is *probably* fine unless mode 5 differs, see T7/D.
- **T7.3** The short "error indicator" animation observed once — capture it
  next time (photo) to map it to a firmware state.

### Next experiment (cheapest → most invasive)

1. Flash a **tiny known-good** payload (marquee) — isolates transport vs payload.
2. Add `libusb_reset_device()` to `close()` (**H-A**) — reflash.
3. If still dead, test **H-B** framing on a logic-analyzer/hex dump of the
   upstream python tool's actual packets (re-fetch `lednamebadge.py`,
   `WriteLibUsb._write` is the reference: raw 64 B, 0.1 s cadence — then
   compare byte-exact against ours via `usbmon`.
4. Only then suspect the badge ignores writes when connected over HCI/BLE
   simultaneously (bluetooth off during test).
