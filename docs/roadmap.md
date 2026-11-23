# Klaxxxon - Implementation Roadmap

**Version:** 0.2
**Status:** Living plan, updated 2026-11-23 after the post-release polish and gap pass
**Owner:** TBD
**Related document:** `docs/design.md`

This is a living plan; dates and estimates will be revised as the foundation solidifies.
**Phase 0 is intentionally a tested foundation and vertical-slice kernel, not a playable
game.** No rendering, audio, or gameplay loop is expected until Phases 1 through 5. Only
the pure-logic core modules named in the design are being implemented in Phase 0.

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
| 4 | Levels & Hazards | ASCII levels, hazards, pickups | M | Parser and level validation gates | Done |
| 5 | Presentation & UX | Menus, HUD, audio, art, accessibility | L | UX and accessibility checklist | Done |
| 5R | Runtime Integration | Wire tested core modules into the live run | M | Integration tests, no unwired core modules | Done |
| 6 | Release Hardening | Desktop builds, Web stretch, polish | L | Release candidate gate | In progress |
| 6V | Verification Hardening | Replay input scripts, profiling, leak gate, manual Web check | M | Integration regression, perf and leak gates | In progress (manual Web check pending) |

## Phase 0 - Foundation (complete)

**Goal.** Establish repository conventions, a pure-logic simulation kernel, and a
verification pipeline that makes every later phase cheap to test. This phase produces a
headless-tested library, not a game.

### Phase 0 epics and tasks

- [x] Create repository skeleton: `project.godot`, `README.md`, `docs/`, `assets/`
- [x] Provide Makefile targets including `make check`, `make test`, `make test-unit`,
  `make test-python`, `make check-coverage`, `make deadcode`, `make check-assets`,
  `make lint`, `make lint-docs`, and `make build-web`
- [x] Write `docs/design.md` and `docs/roadmap.md` as the shared specification
- [x] Implement `IsoProjection` with projection, inverse, and depth-key helpers
- [x] Implement `GridMovement` with discrete steps, bounds checks and facing
- [x] Implement `ShipResources` for fuel, shield, and invulnerability
- [x] Implement `Collision` with AABB overlap, point tests and ordered resolution
- [x] Implement `Projectile` state and tick integration
- [x] Implement `SeededRng` for reproducible draws
- [x] Implement `WaveDirector` for config-driven spawn scheduling
- [x] Implement `ScoreKeeper` for score, combo, and high score
- [x] Implement `GameStateMachine` with the documented states and events
- [x] Implement `LevelGrid` Phase 0 ASCII wall parsing
- [x] Implement `GameSession` to orchestrate a headless tick
- [x] Implement `SoundtrackDirector` and four distinct per-level score loops
- [x] Add GUT 9.7.1 unit tests under `tests/unit/` named `test_<script_name>.gd`,
  one test method per public function named `test_<function_name>`
- [x] Add Python DevOps tooling under `scripts/*.py` with `unittest` coverage in
  `tests/python/test_scripts.py`
- [x] Add `scripts/testing/gut_orphan_guard.gd` as the GUT post-run guard
- [x] Wire GitHub Actions CI to mirror `make check`
- [x] Confirm `make deps` installs GUT into gitignored `addons/gut/`
- [x] Run a full cold-clone verification of `make check`

### Phase 0 deliverables

- Eighteen core classes with `class_name` declarations under `scripts/core/`
- A GUT unit suite covering every public core function
- A seeded fuzz suite reaching every core module, plus deterministic replay tests
- Python verification scripts with a 100% `coverage.py` gate
- This design and roadmap pair
- CI workflow that fails on any broken gate

### Phase 0 acceptance criteria

- All core classes are pure logic: no scene tree dependence, no rendering calls.
- `make test-unit` passes headlessly with the orphan guard attached.
- `make check-coverage` reports 100% for the public core API and Python scripts.
- `make check` passes from a clean clone after `make deps` (Python deps are installed
  automatically by the gate).
- No orphaned objects or nodes are reported after the GUT suite.

### Phase 0 test gates

- `make test-unit`, `make test-python`, `make check-coverage`, `make deadcode`,
  `make check-orphans`, `make lint`, `make lint-docs`.

### Phase 0 dependencies

- None; this is the starting phase.

### Phase 0 estimate

- `M` (complete).

## Phase 1 - Projection & Movement

**Goal.** Put the ship and trench on screen and make discrete axonometric movement feel
correct, using Phase 0 logic unchanged.

### Phase 1 epics and tasks

- [x] Create the main game scene and a thin presentation adapter around core state
- [x] Render floor diamonds and trench walls from grid cells using `IsoProjection`
- [x] Implement painter-depth sorting with the `(x + z) * 1000 + y` key
- [x] Add camera follow, forward lookahead, altitude framing, and clamping
- [x] Add an input intent layer for keyboard and gamepad; no raw inputs in rules
- [x] Connect `GridMovement` requests to ship visuals with tick-alpha interpolation
- [x] Add a debug overlay for grid cells, depth keys, and tick counters

### Phase 1 deliverables

- Navigable trench demo with visible lane and altitude changes
- Camera and depth-sorting behavior matching the design document
- Debug visualization useful for later regression checks

### Phase 1 acceptance criteria

- A ship at `(1, 1, 2)` projects to `(96, -40)` with default constants.
- Depth order is stable for equal keys and correct across lane and altitude changes.
- Movement never enters a blocked cell and respects the input cooldown.
- Frame rate changes do not alter grid state for the same input sequence.

### Phase 1 test gates

- `make test`, `make deadcode`, manual headless smoke run, visual depth checklist.

### Phase 1 dependencies

- Phase 0 complete; placeholder art assets sufficient to read lanes and altitudes.

### Phase 1 estimate

- `M`.

## Phase 2 - Combat & Collision

**Goal.** Add deterministic shooting, grid collision, and the resource pressure that
makes movement choices matter.

### Phase 2 epics and tasks

- [x] Wire `Projectile` spawning and tick integration into the fixed loop
- [x] Implement swept projectile collision against grid cells
- [x] Implement ship collision with walls and the fixed per-tick resolution order
- [x] Add shield loss, invulnerability ticks, and destruction handling
- [x] Add fuel drain, zero-fuel drift prevention, and periodic fuel recovery
- [-] Add boost cost with a dedicated input (deferred to Phase 4 fuel tuning)
- [-] Add pooled projectile visuals and impact feedback (deferred to Phase 5 presentation)
- [x] Emit typed gameplay events for presentation and audio

### Phase 2 deliverables

- Working fire, hit, damage, and resource systems
- Projectile pooling and event stream
- Unit tests for every collision and resource branch

### Phase 2 acceptance criteria

- Fast projectiles cannot skip a cell in one tick.
- Invulnerability suppresses repeated damage from the same contact window.
- The documented resolution order is observable in unit tests.
- Combat state is identical for identical seeds and inputs.

### Phase 2 test gates

- `make test-unit`, `make check-coverage`, `make check-orphans`, replay comparison.

### Phase 2 dependencies

- Phase 1 presentation adapter and camera.

### Phase 2 estimate

- `M`.

## Phase 3 - Enemies & Waves (complete)

**Goal.** Fill the trench with readable, seeded opposition and a working score loop.

### Phase 3 epics and tasks

- [x] Implement scout, gunner, escort, and boss placeholders from config; `EnemyArchetypes`
  provides tuned hp, fire interval, speed, score, movement and footprint for every kind
- [x] Connect `WaveDirector` scheduling to live spawns; spawn depth reaches `EnemyDirector`,
  spawns are validated against `LevelGrid`, and enemies behind the ship are culled
- [x] Add enemy firing patterns with deterministic timers; aimed, burst, spread, sweep and
  dive patterns all reach live projectiles
- [x] Implement combo scoring, wave bonuses and high score with disk persistence
- [x] Add wave-clear and final-wave `WIN` handling through `GameStateMachine`
- [x] Add enemy health, death effects and score popups to the battlefield view
- [x] Add bomb drops and aerial mines with visuals, blast damage and perk rewards
- [x] Add seeded phoenix space-birds in between-level zones with depth, swoop movement, dive
  fire, points and the `extra_fuel` perk
- [x] Add seeded replay test harness for wave determinism

### Phase 3 deliverables

- Multiple playable waves with archetype variety
- Score, combo, and high score systems
- Boss placeholder usable for sorting and footprint validation

### Phase 3 acceptance criteria

- Two runs with the same seed and input script produce identical final state hashes.
- Every spawn cell is validated against level geometry.
- Combos reset on damage and respect the configured window and cap.
- Wave clear and victory transitions follow the state table exactly.

### Phase 3 test gates

- `make test`, `make test-fuzz`, `make test-regression`, `make check-coverage`, seeded replay regression suite.

### Phase 3 dependencies

- Phase 2 combat and collision.

### Phase 3 estimate

- `L`.

## Phase 4 - Levels & Hazards (complete)

**Goal.** Replace placeholder geometry with authored, validated ASCII levels and hazards.

### Phase 4 epics and tasks

- [x] Finalize ASCII legend parsing for all glyphs and altitude layers (`LevelParser`)
- [x] Author a first full level and one alternate route (`LevelDirector`)
- [x] Add static walls, low and high walls, mines and timed gates driven by `LevelParser` glyphs
  and `HazardDirector`
- [x] Add pickups with spawn validation, TTL handling, live collection, effects and visuals
- [x] Add level end conditions and wave-to-level handoff through the automatic space-zone trigger
- [x] Add editor-facing validation UI; the `klaxxxon_level_validation` plugin parses every authored
  level from the Tools menu and reports glyph, spawn and goal mismatches in one dialog

### Phase 4 deliverables

- At least two complete level layouts
- Hazard and pickup systems driven by data
- Documented, frozen ASCII legend

### Phase 4 acceptance criteria

- Unequal row lengths, unknown characters, and missing player spawns are rejected.
- No enemy or pickup spawns inside blocked cells.
- Timed gates follow a deterministic phase visible in tests.
- All levels are completable with the tuned ship speed and fuel budget.

### Phase 4 test gates

- `make test-unit`, `make check-assets`, `make check-coverage`, level validation script.

### Phase 4 dependencies

- Phase 3 wave system and scoring.

### Phase 4 estimate

- `M`.

## Phase 5 - Presentation & UX (complete)

**Goal.** Turn the systems demo into an arcade game with a complete, accessible front end.

### Phase 5 epics and tasks

- [x] Launch directly into MENU; the BOOT splash scene was removed after the first-frame blank
  splash was reported. PAUSED/GAME_OVER/VICTORY remain full-screen overlays.
- [x] Implement HUD: score, combo, high score, shield, fuel, wave, remaining enemies
- [x] Add radar showing enemy lane and altitude (`radar_view.gd` is compact and renders
  `HudModel.radar_blips` in the HUD)
- [x] Add original music and effects with separate volume controls; per-level scores switch on
  handoff and the Web gesture unlock is wired (browser sign-off remains manual)
- [x] Establish palette, sprite silhouettes, parallax layers and altitude-aware character shadows
  on the shared ground plane
- [x] Implement accessibility options: remapping, one-handed presets, colorblind palettes,
  reduced motion, assist speed, captions and UI scale are persisted and applied in-game
- [x] Add settings persistence and apply at MENU (`SettingsStore` persists; the menu and the game
  adapter both load and apply saved values)
- [x] Carry the ship with the map via automatic `+z` travel, while one sampled movement intent per
  frame preserves strafing and altitude changes; throttle wave concurrency to five spawns per
  wave with a 1.4 s interval and hold-to-fire cooldown

### Phase 5 deliverables

- Complete screen flow and HUD
- Audio and visual package with documented licenses
- Accessibility settings screen

### Phase 5 acceptance criteria

- Every state in the transition table is reachable and testable.
- No critical information is conveyed by color alone.
- Reduced-motion mode removes flashing and screen shake.
- All audio cues have visual counterparts.
- `make lint-docs` and asset checks pass with final assets.

### Phase 5 test gates

- `make check`, manual UX walkthrough, accessibility checklist review.

### Phase 5 dependencies

- Phases 1 through 4 complete.

### Phase 5 estimate

- `L`.

## Phase 5R - Runtime Gameplay Integration (NEW)

**Goal.** Close the gap between modules that are unit/fuzz tested and modules that actually affect
a live run.

### Phase 5R epics and tasks (priority order)

- [x] Move the automatic forward accumulator and per-tick movement cooldown into
  `GameSession`/`GridMovement` behind `GameSession.step_tick()`; the adapter only samples one
  intent per frame while the core owns auto-forward and firing cadence
- [x] Validate wave lanes, altitudes and depth against `LevelGrid`; descriptors are routed through
  `LevelParser` and a spawn mask so no enemy spawns inside blocked geometry
- [x] Consume archetype `movement` data, implement real aimed/burst/spread enemy projectiles and
  damage, set boss score to 2000 and give it a multi-cell footprint
- [x] Wire `HazardDirector` and `PickupDirector` into `GameSession`'s documented tick order; render
  mines, gates and pickups; add the no-damage bonus and rapid-fire token
- [x] Load authored levels through `LevelParser` instead of `LevelGrid.from_ascii()` so `M`/`X`
  glyph semantics survive into gameplay
- [x] Add gamepad input events, apply persisted remappings at MENU/in-game, add one-handed presets
  in Settings, and accept Enter/A on result overlays
- [x] Build one depth-sorted render list using `IsoProjection.depth_key` for tiles, hazards,
  enemies, projectiles and the player
- [x] Make camera smoothing delta-time based, add altitude framing and configurable lookahead, and
  add parallax stars/dust with a reduced-motion path
- [x] Switch per-level music on handoff, complete the SFX cue map and add the Web audio unlock
- [x] Centralize colorblind palettes and shape coding across all views, and extend captions to
  bomb, mine, perk and space-zone events

### Phase 5R deliverables

- Integration tests under `tests/integration/` that exercise a full seeded run
  (`test_seeded_run.gd`) and prove runtime reachability (`test_runtime_reachability.gd`)
- No core gameplay module that is only reachable from tests; the transitive closure gate verifies
  all 37 core scripts are reachable from scenes/presentation
- Complete hazard, pickup, enemy-fire and accessibility behavior in the live scene

### Phase 5R acceptance criteria

- A spawned enemy can be destroyed by a normal forward shot, and its depth is respected by radar
  and rendering.
- Hazard contact, timed gates and pickups have observable state changes and matching visuals.
- Gamepad events map through `InputIntent`; saved remappings apply at MENU and in-game.
- Every frame's world entities are drawn through one deterministic depth-sorted list.

### Phase 5R test gates

- `make check` (includes integration through `check-orphans`), `make test-integration`, rendered
  smoke captures, and the manual keyboard/gamepad checklist in `docs/web-verification.md`.

### Phase 5R estimate

- `L`.

## Phase 6 - Release Hardening

**Goal.** Ship reliable builds for desktop and, if time permits, Web.

### Phase 6 epics and tasks

- [-] Tune difficulty curves and fuel economy with playtest data (`DifficultyTuner.scale_for()` is
  now instantiated by `spawn_wave()`; further tuning needs real playtest data)
- [x] Profile headless and rendered performance; confirm fixed-tick stability
- [x] Produce Linux, Windows, and macOS exports with `make` targets (all three exports verified;
  universal macOS required enabling ETC2/ASTC texture import)
- [x] Ship Web export through `make build-web` and the Pages workflow; the v0.2.0 web archive is on
  the release page and the deployed build is live (manual browser check remains a Phase 6V task)
- [x] Add crash-safe settings and high score saving (`SaveDataStore` persists high score at
  run end; settings persist via `SettingsStore`)
- [x] Finalize README, controls documentation, and release notes (see `docs/release-notes.md`)
- [x] Run a cold-clone CI rehearsal and a release candidate checklist (`make check` passes from a
  fresh clone after `make deps`)

### Phase 6 deliverables

- Desktop release artifacts for three platforms
- Optional Web build if the stretch goal is met
- Final documentation and release notes

### Phase 6 acceptance criteria

- `make check` and CI are green on the release commit.
- Each desktop build launches and completes a full wave.
- No orphan, runtime memory-leak, dead-code, or coverage exceptions are present.
- Web build, if shipped, passes a manual audio and input check.

### Phase 6 test gates

- `make check` (includes `make check-leaks`), `make build-linux`, `make build-windows`,
  `make build-macos`, optional `make build-web`.

### Phase 6 dependencies

- Phase 5 complete; export templates installed via `make templates`.

### Phase 6 estimate

- `L` (Web excluded from the base estimate).

## Phase 6V - Verification Hardening (NEW)

**Goal.** Prove determinism and performance through whole-run replays, not just module traces.

### Phase 6V epics and tasks

- [x] Wire `DifficultyTuner.scale_for()` into runtime wave configuration (`GameSession.spawn_wave()`)
- [x] Add a regression test that replays a seed plus input script through `GameSession` and
  compares `GameSession.hash_state()` snapshots (`test_session_hash_state_trace_is_deterministic`)
- [x] Profile headless and rendered fixed-tick stability under dense waves and the wider city
  (`make profile`, including a 250 ms stall batch)
- [x] Add a runtime reachability check that fails when a non-verification core module is never
  called from a scene or `GameSession`; `tests/integration/test_runtime_reachability.gd` walks the
  transitive preload/class-name graph, improving on the text-only dead-code gate
- [x] Add a scene-churn memory-leak gate (`make check-leaks`) that fails on orphan nodes,
  ObjectDB instances or resources left at exit; release playing audio streams at scene teardown
- [ ] Complete manual Web audio, keyboard and gamepad verification in the target browser
  (checklist in `docs/web-verification.md`)

### Phase 6V acceptance criteria

- Identical seed + input scripts produce identical final hashes after a full run.
- No regression when the fixed-tick loop absorbs a 250 ms frame stall.
- The runtime reachability gate reports only explicitly verification-only modules.
- Scene churn leaves no orphan nodes, ObjectDB instances, or resources behind; the failure path is
  exercised with `KLAXXXON_LEAK_SELFTEST=1 make check-leaks`.
- Web build passes the manual input/audio checklist on the deployed Pages artifact.

### Phase 6V test gates

- `make check` (including `make check-leaks`), `make test-regression`, `make profile`, and the
  manual Web checklist in `docs/web-verification.md`.

### Phase 6V estimate

- `M`.

## Cross-Cutting Concerns

### Phase 6 testing and CI

- Every public core function gets a `test_<function_name>` method before the phase is
  called done.
- Coverage gates are non-negotiable: 100% for public core APIs, fuzz-reach and Python scripts.
- Every core script must be preloaded by at least one deterministic fuzz test in `tests/fuzz/`.
- GUT runs headlessly with `scripts/testing/gut_orphan_guard.gd` attached.
- `.githooks/pre-commit` runs the unit, fuzz and regression suites plus all coverage gates
  before every commit; install it with `make install-hooks`.
- GitHub Actions mirrors `make check`; local and CI results must agree.
- Determinism tests use fixed seeds and recorded input scripts.

### Phase 6 Documentation

- `docs/design.md` is the authority for rules and formats; update it in the same change
  as any rule modification.
- This roadmap records status and decisions; do not let checkboxes drift from reality.
- Keep Markdown ATX headings, blank lines around lists and tables, fenced blocks with
  language tags, and lines near 120 characters or fewer.

### Phase 6 Accessibility

- Accessibility is designed in Phase 0 interfaces and verified in Phase 5, not bolted
  on at release.
- All input goes through the intent layer so remapping remains possible.
- All feedback has at least two channels: visual, audio, or text.

## Gap Analysis - 2026-11-23

A fresh docs-versus-code pass after the 0.2.0 release produced the following findings. Items
marked Fixed are addressed in this change; the rest are tracked here and in Next Actions.

### Fixed in this pass

- Duplicate player ship: `BattlefieldView.render()` defaulted the player marker to `Vector3.ZERO`,
  so a stationary ship was drawn at the origin while `ShipView` drew the interpolated fighter.
  The adapter now passes the interpolated cell and the battlefield draws only the contact shadow;
  `test_battlefield_player_marker_uses_the_interpolated_cell` guards the actual render-list cell.
- Editor level validation and character shadows were completed, and their stale roadmap markers
  and "polish time allows" next action were corrected.
- Status and spec docs were reconciled: README status and controls, design status, gamepad keys,
  fuel, fixed loop, determinism, state transitions and high-score ownership, release-notes history
  and debug key, plus the projection example above.

### Accepted deviations

- Tap-to-fire, an input-cooldown slider and a separate font-size slider remain deferred. The
  shipped behavior is hold-to-fire with a core-owned cooldown and UI-scaled fonts; `docs/design.md`
  now states this explicitly.
- Visual interpolation and projectile motion use deterministic floating-point math rather than
  fixed point; integer cells still drive rules and replay hashes.
- Restart from PAUSED reloads the gameplay scene instead of adding a `PAUSED -> RESTART` edge.
- High-score persistence lives in the core `SaveDataStore`, not a presentation-layer helper.

### Still open

- Manual Web audio, keyboard and gamepad sign-off in `docs/web-verification.md` (P0).
- Rendered performance is captured visually but not timed by a gate; `make profile` measures only
  the headless fixed tick.
- Verification gates remain structural: GDScript lint is skipped when `gdlint` is absent, coverage
  and reachability checks match source text, and the leak gate tolerates up to 128 ObjectDB
  instances of growth. Documentation claims are limited to what the gates actually prove.
- Difficulty and fuel tuning needs real playtest data.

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

## Risk Register

| ID | Risk | Impact | Likelihood | Mitigation | Owner |
| --- | --- | --- | --- | --- | --- |
| R1 | Core module work exceeds Phase 0 | High | Medium | Keep scope to twelve named classes; defer helpers | TBD |
| R2 | Coverage gate creates churn | Medium | Medium | Write tests alongside functions, not after | TBD |
| R3 | Depth sorting looks wrong in motion | High | Medium | Debug overlay plus early visual playtest in Phase 1 | TBD |
| R4 | Fuel tuning makes levels unfair | Medium | Medium | Spreadsheet tuning and seeded replay checks | TBD |
| R5 | CI diverges from local `make check` | Medium | Low | CI calls the same target; rehearsal in Phase 6 | TBD |
| R6 | Web audio or threading issues | Low | Medium | Keep Web isolated and optional | TBD |
| R7 | Stale template strings in tooling | Low | High | Audit Makefile before release | TBD |
| R8 | Scope creep into full boss or campaign | High | Medium | Enforce non-goals in design document | TBD |
| R9 | Core module exists but is never called by `GameSession` or a scene | High | High | Phase 5R integration tasks plus a runtime reachability gate in 6V | TBD |

## Next Actions

1. (P0) Complete the human Web audio, keyboard and gamepad checklist in `docs/web-verification.md`,
   then tick the final Phase 6V roadmap box.
2. (P1) Time rendered frames in a gate, run `gdlint` in CI, and tighten the leak-growth tolerance.
3. (P1) Tune difficulty curves and fuel economy once real playtest data exists.
4. (P2) Add tap-to-fire, an input-cooldown slider and a separate font-size slider if requested.
