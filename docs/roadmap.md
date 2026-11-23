# Klaxxxon - Implementation Roadmap

**Version:** 0.3
**Status:** Living plan, updated 2026-11-23 after first-wall pacing, missile silos, and frame-pacing pass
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
| 7 | Performance & Motion Smoothness | Sub-tick interpolation, draw caching, Godot 4.7.2 2D batching | M | Frame-time budget and visual smoothness gates | In progress |

## Completed Phases (0 through 5R)

Individual tasks for Phases 0, 1, 2, 3, 4, 5, and 5R have been verified as complete via `make check`
and removed from the active checklist.

### Summary of Verified Deliverables (Phases 0-5R)

- **Phase 0 (Foundation):** Pure-logic core classes under `scripts/core/`, GUT 9.7.1 unit test suite
  with 100% public API coverage, seeded fuzz suite with 100% module reach, Python verification scripts
  with 100% line coverage, post-run orphan guard, and GitHub Actions CI.
- **Phase 1 (Projection & Movement):** Axonometric `IsoProjection`, painter-depth sorting key
  `(x + z) * 1000 + y`, camera follow with altitude framing and forward lookahead, `InputIntent` layer,
  and `GridMovement` with buffered steering and smooth wall-collision recovery.
- **Phase 2 (Combat & Collision):** Swept projectile collision against grid cells, wall collision pushback
  and auto-forward reset, shield invulnerability windows, fuel drain and periodic recovery, and typed
  `GameplayEvents`. Validated deferred items:
  - [-] Dedicated boost-cost input (deferred to Phase 6 playtest fuel tuning)
  - [-] Pooled projectile scene nodes (superseded by single-canvas `BattlefieldView` draw batching)
- **Phase 3 (Enemies & Waves):** Config-driven `EnemyArchetypes` (scout, gunner, escort, boss, phoenix
  space-bird), `WaveDirector` spawn masks validated against level geometry, aimed/burst/spread/sweep/dive
  enemy fire patterns, combo scoring, bomb drops, and aerial mines.
- **Phase 4 (Levels & Hazards):** `LevelParser` layered ASCII legend (`.`, `#`, `/`, `^`, `M`, `X`, `S`,
  `P`, `G`), two authored multi-route levels (`level_01` and `level_02`) with widened first-wall approach
  corridors, timed gates, mines, upward-firing ground missile silos (`S`), deterministic pickup trails,
  and the `klaxxxon_level_validation` editor plugin.
- **Phase 5 & 5R (Presentation, UX & Runtime Integration):** Direct MENU launch, HUD and compact radar,
  per-level chiptune scores and Web audio gesture unlock, colorblind palettes and shape coding, accessibility
  remapping and one-handed presets, SpacePort upgrade shop, and full runtime reachability across all 37 core
  modules verified by `tests/integration/test_runtime_reachability.gd`.

## Phase 6 - Release Hardening

**Goal.** Ship reliable builds for desktop and Web, and tune feel from playtest feedback.

### Phase 6 active tasks

- [-] Tune difficulty curves and fuel economy with playtest data (`DifficultyTuner.scale_for()` is
  wired into `spawn_wave()`; further tuning awaits extended human playtest telemetry)

*(All other Phase 6 tasks — desktop/Web exports, crash-safe `SaveDataStore` / `SettingsStore`, release
notes, and cold-clone CI verification — are verified complete and removed.)*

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
`make profile` 250 ms stall test, `test_runtime_reachability.gd`, and `make check-leaks` — are verified
complete and removed.)*

### Phase 6V acceptance criteria

- Identical seed + input scripts produce identical final hashes after a full run.
- No regression when the fixed-tick loop absorbs a 250 ms frame stall.
- The runtime reachability gate reports only explicitly verification-only modules.
- Scene churn leaves no orphan nodes, ObjectDB instances, or resources behind.
- Web build passes the manual input/audio checklist on the deployed Pages artifact.

## Phase 7 - Performance & Motion Smoothness Plan (NEW)

**Goal.** Eliminate jerky, step-wise visual motion and per-frame CPU/GC churn by separating discrete
60 Hz grid simulation from continuous display-rate interpolation, removing duplicate canvas draws, and
adopting Godot 4.7.2 2D rendering best practices.

### Root Causes Identified in Gap Analysis

1. **Discrete 1-cell steps with slow auto-forward intervals:** The player ship only changes grid cells when
   an input or auto-forward timer fires (every 15 to 54 ticks). Linearly interpolating `_previous_cell` to
   `position` over a single `1/60` s tick means the ship snaps across an entire cell in 16.7 ms and then
   sits stationary for up to 880 ms, producing a stop-and-go lurch.
2. **Duplicate static floor and wall rendering:** `TrenchView` (`z_index = -1`) already renders the full floor,
   skyline, and extruded 3D buildings, but `BattlefieldView` (`z_index = 3`) was also inserting every floor
   tile and wall cell into `_render_items`, sorting hundreds of redundant dictionaries every frame, and
   re-drawing flat wall prisms on top of the city buildings.
3. **Un-interpolated enemies and discrete enemy z-steps:** `Enemy.advance_movement()` accumulates `_travel`
   and steps integer `cell.z`, while `BattlefieldView` renders `Vector3(enemy["cell"])` without sub-cell
   progress, causing enemies to hop tile-to-tile instead of gliding.
4. **Per-frame array/dictionary allocation and sorting churn:** `BattlefieldView.render()` deep-copies
   snapshots and rebuilds dictionaries every `_process()` frame, while `TrenchView` recomputed building columns
   on every redraw and `DebugOverlay` queued redraws even when hidden.

### Phase 7 epics and tasks (priority order)

- [x] **7.1 Eliminate duplicate static geometry in `BattlefieldView`:** Remove redundant floor-tile and
  wall-cell insertion from `BattlefieldView._build_render_list()` so `TrenchView` alone draws static trench
  geometry and `BattlefieldView` sorts only live dynamic entities (hazards, pickups, enemies, shots, bombs,
  mines, popups, and player shadow).
- [x] **7.2 Cache static trench building columns and gate hidden debug redraws:** Precompute `_cached_columns`
  in `TrenchView.setup()` instead of rebuilding and sorting wall columns on every parallax redraw, and guard
  `DebugOverlay.queue_redraw()` behind `show_debug`.
- [x] **7.3 Smooth ship display trajectory & wall recovery:** Add frame-rate-independent exponential visual
  smoothing (`SHIP_SMOOTHING_RATE`) over the sub-tick target cell in `main_game.gd` (with instant snap in
  `reduced_motion` mode), feed continuous `visual.z` into parallax scrolling, buffer lateral/altitude steering
  across auto-forward ticks (`GridMovement.pending_steer`), and push the ship back one `z` cell with reset
  `auto_progress` on forward wall impact.
- [ ] **7.4 Continuous sub-cell forward projection for ship and enemies:** Expose normalized auto-forward
  progress (`auto_progress / auto_forward_interval`) and enemy `_travel` fractional offsets in read-only
  visual snapshots so the ship and enemies glide continuously along `z` between discrete grid commits without
  altering integer collision or `ReplayHash`.
- [ ] **7.5 Dirty-flagged HUD and Radar updates:** Skip string formatting, `ProgressBar` assignments, and
  `RadarView.queue_redraw()` in `main_game.gd` when `HudModel` snapshot fields and radar blip positions have
  not changed during the frame.
- [ ] **7.6 Godot 4.7.2 `RenderingServer` / `CanvasGroup` static layer caching:** Bake static `TrenchView`
  skyline, floor diamonds, and building prisms into a cached `CanvasGroup` or `MultiMesh2D` / `RenderingServer`
  canvas item command list so scrolling only updates the parallax transform instead of re-issuing hundreds of
  polygon draw calls when parallax depth changes.
- [ ] **7.7 Object pooling for transient render dictionaries and projectiles:** Reuse pre-allocated dictionary
  buffers in `BattlefieldView` and `Projectile` pools in `GameSession` to achieve zero GDScript heap allocations
  during steady-state 60 Hz ticks.
- [ ] **7.8 Rendered frame-time verification gate:** Extend `make profile` with a rendered frame-time benchmark
  that measures 95th-percentile and worst-frame `_process` + `_draw` durations under dense waves and missile
  silos, failing if frame time exceeds the 16.67 ms (60 FPS) budget.

### Phase 7 deliverables

- Buttery-smooth continuous ship, camera, parallax, and enemy motion at any display refresh rate
- Zero duplicate tile/wall draw calls between `TrenchView` and `BattlefieldView`
- Sub-16.7 ms rendered frame-time gate in `make profile`

## Gap Analysis - 2026-11-23 (Post-0.2.0 Gameplay & Performance Audit)

A comprehensive audit of gameplay feel, level geometry, rendering performance, and Godot 4.7.2 practices
identified the following gaps and resolutions.

### Fixed in this pass

- **First-wall collision too early & sticky wall recovery:**
  - In `level_01`, the ship spawned at `(4, 1, 0)` with a solid wall immediately ahead at `(6, 1, 1)` and
    `(5, 2, 2)`, and auto-forward advanced every 45 ticks (0.75 s). In `level_01` and `level_02`, early-slice
    interior obstacles were opened up to give a clear onboarding approach before the first wall/gate hazard.
  - `GameSession.AUTO_FORWARD_TICKS` was increased from 45 to 54 (`MIN_AUTO_FORWARD_TICKS` to 15,
    `MAX_AUTO_FORWARD_TICKS` to 96) so players have more time to read and line up the first gap.
  - `GridMovement.advance_with_auto()` previously overwrote any lateral/altitude input (`LEFT`, `RIGHT`,
    `ASCEND`, `DESCEND`) on the tick when `auto_progress` reached `interval`, dropping player steering right
    as the ship stepped into a wall. It now buffers the steering action in `pending_steer` and applies it on
    the very next tick.
  - When a forward move hits a blocked wall in `GameSession.tick()`, `movement.auto_progress` is reset to `0`
    and the ship is pushed back one `z` cell (as documented in `docs/design.md` Section 11) if open, preventing
    repeated head-on wall grinding and letting the player strafe or climb away smoothly.
- **Missile silos shooting vertical hazard missiles:**
  - Added glyph `S` (`silo`) to `LevelParser.LEGEND`, authored progressive missile silos across `level_01`
    (`z = 1..5`) and `level_02` (`z = 1..6`), and wired periodic silo launches in `HazardDirector.update()`.
  - On each silo cycle, `GameSession._spawn_silo_missile()` launches an upward enemy projectile along `+y`
    (`Vector3(0, 1, 0)`) from the silo floor cell (`y = 0`) with audio/caption cue `silo_launch`
    (`"Silo missile launched"`).
  - `BattlefieldView` and `VisualPalette` render ground silo hatches (`silo` shape) and upward-streaking
    missiles with exhaust plumes.
- **Jerky motion & duplicate rendering hot-spot:**
  - Removed duplicate floor tile and wall prism rendering from `BattlefieldView._build_render_list()` (which
    was re-sorting and re-drawing the entire level grid on top of `TrenchView` every frame).
  - Cached `_cached_columns` in `TrenchView.setup()`, gated `DebugOverlay.queue_redraw()` when hidden, and
    added frame-rate-independent exponential ship visual smoothing (`SHIP_SMOOTHING_RATE = 20.0`) and smooth
    `visual.z` parallax tracking in `main_game.gd`.
- **Repository hygiene:** Added `.vscode/`, `opencode.json`, and `opencode.jsonc` to `.gitignore`.

### Still open

- Complete Phase 7 tasks 7.4 through 7.8 (continuous sub-cell `z` projection for auto-forward and enemy travel,
  dirty-flagged HUD updates, `CanvasGroup` / `RenderingServer` static batching, and the rendered frame-time gate).
- Manual Web audio, keyboard and gamepad sign-off in `docs/web-verification.md` (P0).
- Extended playtest tuning for `DifficultyTuner` and fuel economy (P1).

## Decision Log

| Date | Decision | Rationale |
| --- | --- | --- |
| 2026-11-22 | Godot 4.7.2 with 2D axonometric renderer | Deterministic, fast iteration |
| 2026-11-22 | Pure-logic core separate from presentation | Isolated headless testing |
| 2026-11-22 | Use integer grid cells with a fixed 1/60 second tick | Reproducible simulation across hardware |
| 2026-11-22 | Tiles 32x16, vertical step 24 | Classic Zaxxon proportions |
| 2026-11-22 | Sort with `(x + z) * 1000 + y` ascending | Integer-stable far-to-near painter ordering |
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
| 2026-11-23 | Keep static floor/wall rendering in `TrenchView` only and smooth ship display position | Cuts per-frame depth-sort items by >80% and removes discrete step jitter |

## Risk Register

| ID | Risk | Impact | Likelihood | Mitigation | Owner |
| --- | --- | --- | --- | --- | --- |
| R1 | Core module work exceeds Phase 0 | High | Low | Completed and gated at 100% coverage | TBD |
| R2 | Coverage gate creates churn | Medium | Medium | Write tests alongside functions, not after | TBD |
| R3 | Depth sorting looks wrong in motion | High | Low | Single entity render list + continuous sub-tick smoothing | TBD |
| R4 | Fuel tuning makes levels unfair | Medium | Medium | Spreadsheet tuning and seeded replay checks | TBD |
| R5 | CI diverges from local `make check` | Medium | Low | CI calls the same target; rehearsal in Phase 6 | TBD |
| R6 | Web audio or threading issues | Low | Medium | Keep Web isolated and optional | TBD |
| R7 | Stale template strings in tooling | Low | Low | Audited Makefile before release | TBD |
| R8 | Scope creep into full boss or campaign | High | Medium | Enforce non-goals in design document | TBD |
| R9 | Core module exists but is never called by `GameSession` or a scene | High | Low | Enforced by `test_runtime_reachability.gd` | TBD |
| R10 | Frame-rate jitter from discrete grid steps or canvas draw churn | High | Medium | Phase 7 sub-cell interpolation and `CanvasGroup` batching | TBD |

## Next Actions

1. (P0) Execute Phase 7 tasks 7.4–7.8: continuous sub-cell forward interpolation for ship and enemies,
   dirty-flagged HUD updates, `CanvasGroup` static trench caching, and a rendered frame-time gate.
2. (P0) Complete the human Web audio, keyboard and gamepad checklist in `docs/web-verification.md`,
   then remove the final Phase 6V task.
3. (P1) Tune difficulty curves and fuel economy once real playtest data exists.
