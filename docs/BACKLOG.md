# Badge Magic — Improvement Backlog

Living checklist for the BLE speed/stability/performance/correctness campaign
across the Flutter app and the `led-badge` CLI. Status key:

- ✅ shipped (this session, pending commit unless noted)
- 🔨 in progress
- ⬜ backlog / waiting

Last updated: 2026-12-16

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

## Ship

- ⬜ App post-wave hardware smoke — DONE ✅: 500/500, 66 ms/chunk, total 1:03 (2026-12-16 14:07), parity with CLI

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