# Klaxxxon - Implementation Roadmap

**Version:** 0.5
**Status:** Living plan, updated 2026-11-25 after publishing v0.3.0 (commit `80fa7b4`, tag `v0.3.0`)
**Owner:** TBD
**Related document:** `docs/design.md`

This is a living plan; dates and estimates will be revised as the foundation solidifies.
Completed steps are verified by `make check` and removed from active task lists once shipped;
completed phases retain their milestone summary, deliverables, and acceptance gates below.

## Status Legend

| Marker | Meaning |
| --- | --- |
| `[x]` | Done and verified |
| `[~]` | In progress |
| `[ ]` | Planned, not started |
| `[!]` | Blocked; see risk register or next actions |
| `[-]` | Deferred out of current scope |

Estimates: `S` = days, `M` = one to two weeks, `L` = multiple weeks or parallel streams.

## Milestone Overview

| Phase | Name | Goal | Estimate | Gate | Status |
| --- | --- | --- | --- | --- | --- |
| 0 | Foundation | Tested logic kernel, DevOps | M | `make check`, 100% coverage | Done |
| 1 | Projection & Movement | Trench, depth order, movement | M | Visual depth, movement tests | Done |
| 2 | Combat & Collision | Shots, hits, damage, resources | M | Combat and collision unit gates | Done |
| 3 | Enemies & Waves | Archetypes, seeded waves, scoring | L | Deterministic wave replay gate | Done |
| 4 | Levels & Hazards | ASCII levels, hazards, missile silos, pickups | M | Parser and level validation gates | Done |
| 5 | Presentation & UX | Menus, HUD, audio, art, accessibility | L | UX and accessibility checklist | Done |
| 5R | Runtime Integration | Wire tested core modules into the live run | M | Integration tests, no unwired core modules | Done |
| 6 | Release Hardening | Desktop builds, Web stretch, polish | L | Release candidate gate | In progress |
| 6V | Verification Hardening | Replay input scripts, profiling, leak gate, manual Web check | M | Integration regression, perf and leak gates | In progress (manual Web check pending) |
| 7 | Performance, DoF & Smoothness | Sub-cell glide, DoF occlusion, pooling, static caching, frame gate | M | P95 < 16.67 ms, 0 leaks, 0 deadcode | Done |

## Completed Phases (0 through 5R, and Phase 7)

Individual tasks for Phases 0, 1, 2, 3, 4, 5, 5R, and 7 have been verified as complete via
`make check` and `make profile` and removed from the active checklist.

### Summary of Verified Deliverables (Phases 0-5R & Phase 7)

- **Phase 0 (Foundation):** Pure-logic core classes under `scripts/core/`, GUT 9.7.1 unit test suite
  with 100% public API coverage, seeded fuzz suite with 100% module reach, Python verification scripts
  with 100% line coverage, post-run orphan guard, and GitHub Actions CI.
- **Phase 1 (Projection & Movement):** Axonometric `IsoProjection`, painter-depth key
  `(x - z) * 1000 + y` matching `+z` up-right travel, camera follow with altitude framing and forward
  lookahead, `InputIntent` layer, and `GridMovement` with buffered steering and wall pushback recovery.
- **Phase 2 (Combat & Collision):** Swept projectile collision against grid cells, pooled `Projectile`
  recycling in `GameSession`, wall pushback and auto-forward reset, shield invulnerability windows,
  fuel drain and periodic recovery, and typed `GameplayEvents`. Deferred items:
  - [-] Dedicated boost-cost input (deferred to Phase 6 playtest fuel tuning)
- **Phase 3 (Enemies & Waves):** Config-driven `EnemyArchetypes` (scout, gunner, escort, boss, phoenix
  space-bird), `WaveDirector` spawn masks validated against level geometry, aimed/burst/spread/sweep/dive
  enemy fire patterns, combo scoring, bomb drops, and aerial mines.
- **Phase 4 (Levels & Hazards):** `LevelParser` layered ASCII legend (`.`, `#`, `/`, `^`, `M`, `X`, `S`,
  `P`, `G`), two authored multi-route levels (`level_01` and `level_02`) with widened first-wall approach
  corridors, timed gates, mines, ground-placed (`y = 0`) upward-firing missile silos (`S`), deterministic
  pickup trails, and the leak-safe `klaxxxon_level_validation` editor plugin.
- **Phase 5 & 5R (Presentation, UX & Runtime Integration):** Direct MENU launch with interactive 8-track
  soundtrack selector (`Auto` plus `level_01`..`level_08`, persisted in `AccessibilitySettings`), HUD and
  compact radar, colorblind palettes and shape coding, accessibility remapping and one-handed presets,
  SpacePort upgrade shop, and full runtime reachability across all 37 core modules.
- **Phase 7 (Performance, DoF & Motion Smoothness):**
  - Fixed painter's order across `IsoProjection.depth_key` (`x - z`), far-to-near atmospheric skyline
    bands, full-viewport multi-plane parallax starfield, altitude-faithful wall/overpass segments, and
    split-around-`ShipView` foreground occlusion with smart foreground DoF fade and altitude drop-lines.
  - Continuous sub-cell forward projection for both ship (`GameSession.visual_forward_fraction()`) and
    enemies (`Enemy.visual_position()`) without altering integer rules or `ReplayHash`.
  - Dirty-flagged `HudView` and `RadarView` rendering wired to `HudModel` formatters.
  - Godot 4.7.2 `CanvasGroup` static trench caching in `TrenchView` (zero per-frame static redraws).
  - Steady-state object pooling for `Projectile` in `GameSession` and render dictionaries in
    `BattlefieldView`, plus in-place effect compaction.
  - Strict leak gate (`scripts/check_leaks.gd` with active gameplay churn, `MAX_OBJECT_GROWTH = 12`,
    `MAX_RESOURCE_GROWTH = 8`), symbol-level deadcode gate (`scripts/check_deadcode.py`), and live
    rendered frame-time gate (`make profile` enforcing P95 < 16.67 ms).

## Phase 6 - Release Hardening

**Goal.** Ship reliable builds for desktop and Web, and tune feel from playtest feedback.

### Phase 6 active tasks

- [-] Tune difficulty curves and fuel economy with playtest data (`DifficultyTuner.scale_for()` is
  wired into `spawn_wave()`; further tuning awaits extended human playtest telemetry)

*(All other Phase 6 tasks — desktop/Web exports for `v0.3.0` (`linux-x86_64`, `macos-universal`,
`web`, `windows-x86_64`, and `SHA256SUMS`), crash-safe `SaveDataStore` / `SettingsStore`, release
notes, GitHub Pages deployment, and cold-clone CI verification — are verified complete and removed.)*

### Phase 6 acceptance criteria

- `make check` and CI are green on the release commit.
- Each desktop build launches and completes a full wave.
- No orphan, runtime memory-leak, dead-code, or coverage exceptions are present.
- Web build passes a manual audio and input check.

## Phase 6V - Verification Hardening

**Goal.** Prove determinism and performance through whole-run replays, not just module traces.

### Phase 6V active tasks

- [ ] Complete manual Web audio, keyboard and gamepad verification in the target browser
  (checklist in `docs/web-verification.md`)

*(All automated Phase 6V tasks — `DifficultyTuner` runtime wiring, `test_session_hash_state_trace_is_deterministic`,
`make profile` fixed-tick + rendered frame-time gate, `test_runtime_reachability.gd`, and tightened
`make check-leaks` — are verified complete and removed.)*

### Phase 6V acceptance criteria

- Identical seed + input scripts produce identical final hashes after a full run.
- No regression when the fixed-tick loop absorbs a 250 ms frame stall.
- Rendered P95 frame time stays within the 16.67 ms (60 FPS) budget.
- The runtime reachability gate reports only explicitly verification-only modules.
- Scene churn leaves no orphan nodes, ObjectDB instances, or resources behind.
- Web build passes the manual input/audio checklist on the deployed Pages artifact.

## Gap Analysis - 2026-11-25 (Depth-of-Field, Leaks, Deadcode, Soundtracks & Phase 7)

### Fixed in this pass

- **Depth-of-Field & 3D occlusion fixes:**
  - Fixed `IsoProjection.depth_key()` from `(x + z) * 1000 + y` to `(x - z) * 1000 + y` so painter's
    order matches the `+z` up-right projection introduced in commit `60b76e5`.
  - Reversed skyline bands in `TrenchView` to draw far-to-near (`band 2 -> 0`) with atmospheric horizon
    haze and expanded parallax stars/dust to cover the full upper-right camera envelope.
  - Replaced collapsed wall towers with altitude-faithful vertical wall segments (ground towers plus
    elevated overpass lintels for `^` high walls) depth-sorted in `BattlefieldView` and split cleanly
    around `ShipView` (`z_index = 2 / 3 / 4`), adding focal-plane DoF fog, smart foreground wall fade,
    and airborne altitude drop-lines.
  - Moved authored missile silos (`S`) onto the ground plane (`y = 0`) in `level_01` and `level_02`.
- **Memory leak fixes & tightened gate:**
  - Freed editor validation `AcceptDialog` instances on close/exit in `addons/klaxxxon_level_validation/plugin.gd`.
  - Stopped `AudioStreamPlayer` instances before swapping streams and cleared `_sfx_cache`, object pools,
    signal connections, UI node dictionaries, and session references in `_exit_tree()` across scenes.
  - Upgraded `scripts/check_leaks.gd` to exercise live gameplay and soundtrack cycling and tightened
    `MAX_OBJECT_GROWTH` from 128 to 12 plus `MAX_RESOURCE_GROWTH = 8`.
- **Deadcode elimination & enforcement:**
  - Removed unused presentation functions/constants (`render_item_count`, `remap_action`, `next_fire_key`,
    `FIRE_KEYS`, `hide_overlay`, `FLOOR_COLOR`, `LANE_LIGHT`), deduplicated SpacePort palette tinting,
    and upgraded `scripts/check_deadcode.py` to fail on unused presentation symbols.
- **Four new selectable soundtracks:**
  - Added `level_05` (`Nebula Drift`), `level_06` (`Hyper Trench`), `level_07` (`Plasma Storm`), and
    `level_08` (`Void Horizon`) to `generate_scores.py`, `SoundtrackDirector`, and `assets/audio/score/`
    with seamless WAV loop import flags and an interactive persisted main-menu soundtrack selector.
- **Phase 7 completion (7.4–7.8) & `v0.3.0` release publication:**
  - Shipped continuous sub-cell forward glide for ship and enemies, dirty-flagged HUD/Radar updates,
    `CanvasGroup` static trench caching, `Projectile` and render-dictionary pooling, and the live
    rendered frame-time P95 gate in `make profile` (`median 0.502 ms`, `P95 0.978 ms` < `16.67 ms`).
  - Expanded property-based fuzz tests for `set_soundtrack()`, `next_level_id()`, `track_label()`,
    `Projectile.reset()`, `Enemy.visual_position()`, `GameSession.visual_forward_fraction()`, and
    silo pooling (`383/383` GUT tests, `65,890` assertions, `253/253` core APIs, `37/37` core scripts).
  - Published `v0.3.0` (commit `80fa7b4`, tag `v0.3.0`) with all 4 platform archives, `SHA256SUMS`,
    and live GitHub Pages deployment.

### Still open

- Manual Web audio, keyboard and gamepad sign-off in `docs/web-verification.md` (P0).
- Extended playtest tuning for `DifficultyTuner` and fuel economy (P1).

## Decision Log

| Date | Decision | Rationale |
| --- | --- | --- |
| 2026-11-22 | Godot 4.7.2 with 2D axonometric renderer | Deterministic, fast iteration |
| 2026-11-22 | Pure-logic core separate from presentation | Isolated headless testing |
| 2026-11-22 | Use integer grid cells with a fixed 1/60 second tick | Reproducible simulation across hardware |
| 2026-11-22 | Tiles 32x16, vertical step 24 | Classic Zaxxon proportions |
| 2026-11-22 | GUT 9.7.1, gitignored via `make deps` | Clean clones, pinned version |
| 2026-11-22 | Require 100% public API and Python coverage | Keeps the pure-logic boundary honest |
| 2026-11-22 | Use seeded RNG for all variation | Required for replay and regression testing |
| 2026-11-22 | Define six states and seven events | Covers full run flow without state explosion |
| 2026-11-22 | Treat Web as a stretch goal | Desktop quality takes priority |
| 2026-11-22 | 100% fuzz-reach for every core script | Seeded properties catch invariant regressions unit tests miss |
| 2026-11-22 | Pre-commit runs unit, fuzz, regression and coverage gates | Block broken commits locally, not in CI |
| 2026-11-23 | Enable ETC2/ASTC texture import for universal macOS exports | Required by the macOS export preset |
| 2026-11-23 | Launch directly into MENU and remove the BOOT splash scene | First rendered frame must be the title screen |
| 2026-11-23 | Project `+z` up-right so camera travel streams the map down-left | Matches the requested Zaxxon scroll direction |
| 2026-11-23 | Cap waves at five slower spawns and cull enemies behind the ship | Avoids an unreadable pileup and keeps shots hittable |
| 2026-11-23 | Render space-birds as animated phoenixes with fireball shots | Preserves the Zaxxon-style encounter while giving it a distinct, readable silhouette |
| 2026-11-23 | Add altitude-aware contact shadows drawn on the shared ground plane | Grounds airborne entities without adding depth-sort ambiguity |
| 2026-11-23 | Ship an editor Tools-menu level validator instead of a custom dock | Reuses `LevelParser` errors with minimal editor surface |
| 2026-11-23 | Buffer steering across auto-forward ticks and push back on forward wall hits | Prevents dropped inputs and sticky wall collisions |
| 2026-11-23 | Add `S` missile silo hazard glyph firing vertical `+y` projectiles | Creates readable vertical trench hazards using existing swept projectile collision |
| 2026-11-25 | Sort painter order with `(x - z) * 1000 + y` and split `BattlefieldView` around `ShipView` | Matches `+z` up-right projection so walls and entities accurately occlude the fighter |
| 2026-11-25 | Cache static floor/skyline in `TrenchView` `CanvasGroup` and pool projectiles/render dicts | Eliminates per-frame static tessellation and steady-state GC churn |
| 2026-11-25 | Expand soundtrack roster to 8 selectable scores persisted in `AccessibilitySettings` | Lets players preview and lock any score or leave per-level auto from the main menu |
| 2026-11-25 | Publish `v0.3.0` (tag `v0.3.0`, commit `80fa7b4`) with 4 platform builds and checksums | Ships Phase 7 smoothness, DoF occlusion, missile silos, 8 soundtracks, and tightened gates |

## Risk Register

| ID | Risk | Impact | Likelihood | Mitigation | Owner |
| --- | --- | --- | --- | --- | --- |
| R1 | Core module work exceeds Phase 0 | High | Low | Completed and gated at 100% coverage | TBD |
| R2 | Coverage gate creates churn | Medium | Medium | Write tests alongside functions, not after | TBD |
| R3 | Depth sorting looks wrong in motion | High | Low | Fixed `(x - z)` key, split occlusion, DoF haze and altitude tethers | TBD |
| R4 | Fuel tuning makes levels unfair | Medium | Medium | Spreadsheet tuning and seeded replay checks | TBD |
| R5 | CI diverges from local `make check` | Medium | Low | CI calls the same target; rehearsal in Phase 6 | TBD |
| R6 | Web audio or threading issues | Low | Medium | Keep Web isolated and optional | TBD |
| R7 | Stale template strings in tooling | Low | Low | Audited Makefile before release | TBD |
| R8 | Scope creep into full boss or campaign | High | Medium | Enforce non-goals in design document | TBD |
| R9 | Core module exists but is never called by `GameSession` or a scene | High | Low | Enforced by `test_runtime_reachability.gd` | TBD |
| R10 | Frame-rate jitter or memory leaks regress | High | Low | Enforced by `make profile` (P95 < 16.67 ms) and `make check-leaks` | TBD |

## Next Actions

1. (P0) Complete the human Web audio, keyboard and gamepad checklist in `docs/web-verification.md`,
   then remove the final Phase 6V task.
2. (P1) Tune difficulty curves and fuel economy once real playtest data exists.
