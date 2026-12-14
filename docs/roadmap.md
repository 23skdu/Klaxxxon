# Klaxxxon - Implementation Roadmap

This project is released under the [Unlicense](https://unlicense.org).


**Version:** 0.7
**Status:** Living plan, updated 2026-11-26 for v0.4.2 (release hardening: CI, Web verification, desktop smoke, tuning telemetry)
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
| 6 | Release Hardening | Desktop builds, Web stretch, polish | L | Release candidate gate | In progress (CI green; manual Web audio/gamepad + tuning pending) |
| 6V | Verification Hardening | Replay input scripts, profiling, leak gate, manual Web check | M | Integration regression, perf and leak gates | In progress (manual audio/gamepad/restart/accessibility visual pending; build/serve/console/keyboard/settings + deployed artifact machine-verified) |
| 7 | Performance, DoF & Smoothness | Sub-cell glide, DoF occlusion, pooling, static caching, frame gate | M | P95 < 16.67 ms, 0 leaks, 0 deadcode | Done |

## Completed Phases (0 through 5R, and Phase 7)

Individual tasks for Phases 0, 1, 2, 3, 4, 5, 5R, and 7 have been verified as complete via
`make check` and `make profile` and removed from the active checklist.

### Summary of Verified Deliverables (Phases 0-5R & Phase 7)

- **Phase 0 (Foundation):** Pure-logic core classes under `scripts/core/`, GUT 9.7.1 unit test suite
  with 100% public API coverage, seeded fuzz suite with 100% module reach, Python verification scripts
  with 100% line coverage, post-run orphan guard, and GitHub Actions CI.
- **Phase 1 (Projection & Movement):** Axonometric `IsoProjection`, isometric voxel depth key
  `(x - z) + y` matching `+z` up-right travel without altitude inversions, camera follow with
  altitude framing and forward lookahead, `InputIntent` layer, and `GridMovement` with buffered
  steering and wall pushback recovery.
- **Phase 2 (Combat & Collision):** Swept projectile collision against grid cells, pooled `Projectile`
  recycling in `GameSession`, wall pushback and auto-forward reset, shield invulnerability windows,
  fuel drain and periodic recovery, and typed `GameplayEvents`. Deferred items:
  - [-] Dedicated boost-cost input (deferred to Phase 6 playtest fuel tuning)
- **Phase 3 (Enemies & Waves):** Config-driven `EnemyArchetypes` (scout, gunner, escort, boss, phoenix
  space-bird), `WaveDirector` spawn masks validated against level geometry, aimed/burst/spread/sweep/dive
  enemy fire patterns, combo scoring, bomb drops, and aerial mines.
- **Phase 4 (Levels & Hazards):** `LevelParser` layered ASCII legend (`.`, `#`, `/`, `^`, `M`, `X`, `S`,
  `V`, `P`, `G`), three authored multi-route levels (`level_01` *Ion Thrust*, `level_02` *Trench Run*,
  and volcanic `level_03` *Magma Rift*) with open launch corridors, timed gates, mines, ground-placed
  (`y = 0`) detailed rocket silos (`S`), erupting lava-spout volcanoes (`V`), deterministic pickup
  trails, and the leak-safe `klaxxxon_level_validation` editor plugin.
- **Phase 5 & 5R (Presentation, UX & Runtime Integration):** Direct MENU launch with Sector picker
  (`L` / `<` `>`), interactive 8-track soundtrack selector (`Auto` plus `level_01`..`level_08`), `F12`
  in-game PNG screenshot capture (`ScreenshotNamer` + `ScreenshotCapture`) across every scene, HUD and
  compact radar, colorblind palettes and shape coding, accessibility remapping and one-handed presets,
  SpacePort upgrade shop, and full runtime reachability across all 38 core modules.
- **Phase 7 (Performance, DoF & Motion Smoothness):**
  - Fixed true isometric voxel depth sorting `(x - z) + y`, per-voxel walls with deep X-ray glass
    cutaway (`0.08` fill alpha) + tactical fighter locator ring, deep-space clear color and far-horizon
    isometric skyline, high-contrast fighter palette, detailed vertical rockets, and volcanic magma
    theme with erupting volcano lava spouts.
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

- [~] Tune difficulty curves and fuel economy with playtest data (`DifficultyTuner.scale_for()` is
  wired into `spawn_wave()`; `make playtest` drives seeded bots — **rush** and **combat**
  profiles across all three levels — and reports victory rate, fuel floor/end, damage causes
  and wave clears).

  **Pass 1 (v0.4.1):** wave progression bug fixed; `FUEL_RECOVERY_PERIOD` 10 → 30 (6 → 2 fuel/s
  so thrust spends a real budget), `ENEMY_SHOT_SPEED` 10 → 7 (dodge window ≈ 0.5 s), wave drift
  `3.0` → `1.2` cells/s (engagement window now exceeds the 2 s fire interval instead of enemies
  being culled untouched).
  **Pass 2 (2026-11-26):** the combat bot gained predictive dodging — exact line-versus-player-box
  crossing prediction matching `CollisionLib.swept_hit`, with a cell-score penalty for any cell a
  shot will cross. Combat went from 0/36 to **33/36 victories** (rush stays 36/36), damage fell
  from ≈ 45 to ≤ 19 hits per 12 runs, and every wave now gets fought. Difficulty reads as
  winnable-but-not-trivial for a competent pilot. **Fuel is still non-binding** (floor 95–97 of
  100 in every profile), so the remaining lever is thrust cost / recovery rather than enemy
  pressure; extended human playtest telemetry remains the acceptance gate

*(All other Phase 6 tasks — desktop/Web exports for `v0.3.0` (`linux-x86_64`, `macos-universal`,
`web`, `windows-x86_64`, and `SHA256SUMS`), crash-safe `SaveDataStore` / `SettingsStore`, release
notes, GitHub Pages deployment, and cold-clone CI verification — are verified complete and removed.)*

### Phase 6 acceptance criteria

- `make check` and CI are green on the release commit.
- Each desktop build launches and completes a full wave (Linux launch verified via
  `make smoke-linux`: 120 headless frames, exit 0, no script errors; wave completion is
  covered by `make profile` Stage 1's dense seeded wave run).
- No orphan, runtime memory-leak, dead-code, or coverage exceptions are present.
- Web build passes a manual audio and input check.

## Phase 6V - Verification Hardening

**Goal.** Prove determinism and performance through whole-run replays, not just module traces.

### Phase 6V active tasks

- [~] Complete manual Web audio, keyboard and gamepad verification in the target browser
  (checklist in `docs/web-verification.md`). The automated slice — `make verify-web` driving
  headless Chrome through build/serve headers, first-frame title art, a full keyboard session,
  settings persistence across reload, and a clean console — passed 9/9 on 2026-11-26 locally
  and against the deployed GitHub Pages artifact, and `make smoke-linux` proves the desktop
  build launches; still human-only: audio unlock, gamepad, result-overlay restart, visual
  accessibility states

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

## Gap Analysis - 2026-11-25 (v0.4.0: DoF Overhaul, Rockets, Volcano Level & Screenshots)

### Fixed in v0.4.0

- **Depth-of-Field & fighter visibility overhaul (visually verified via live Godot captures):**
  - Switched `IsoProjection.depth_key()` to `(x - z) + y` so ground blocks and far-left walls no
    longer invert ahead of an airborne fighter; switched `BattlefieldView` to per-voxel `(x, y, z)`
    wall rendering with deep X-ray cutaway (`0.08` fill alpha) and a tactical locator ring on overlap.
  - Cleared overhanging `y = 2` ceilings above launch corridors in `level_01` and `level_02`, added
    deep-space `default_clear_color` and full-envelope atmospheric backdrop, anchored isometric
    far-horizon skyline strictly beyond `+z`, and boosted fighter hull/wing contrast.
- **Detailed vertical missiles:** Upgraded `silo_missile` rendering in `BattlefieldView` to metallic
  white rockets with red warhead nosecones, dark-steel tail fins, hazard bands, animated thruster
  flames, and launch smoke puffs from armored ground pads.
- **Volcanic level (`level_03` *Magma Rift*) with erupting lava spouts:** Added `V` volcano glyph
  (`LevelParser`, `HazardDirector`, `GameSession._spawn_lava_spout()`, `SoundCueDirector`), obsidian
  volcanic theme in `TrenchView`/`BattlefieldView`, conical ground volcanoes, surging molten lava
  geysers (`kind = "lava_spout"`), and a main-menu Sector picker (`L` or `<` / `>`).
- **In-game screenshot capture (`F12` / `Print`):** Added pure-logic `ScreenshotNamer` (100% unit +
  fuzz tested) and `ScreenshotCapture` wired across Main Menu, Settings, SpacePort, and Gameplay
  (desktop PNG file save in `user://screenshots/` + Web browser download).

### Fixed earlier in v0.3.0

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

## Gap Analysis - 2026-11-26 (v0.4.1: Exact DoF Depth, Height Readouts, Steering & Wider Field)

A fresh gap analysis against `docs/design.md` pillars (readable depth, deliberate motion,
color-independent meaning) found five concrete gaps between the documented intent and the
live build; all five are fixed in v0.4.1 and verified by tests plus live Godot captures.

### Fixed in v0.4.1

- **Depth-of-Field sort was not the exact camera ray (design §6.3 gap):** `depth_key()` used
  altitude weight `1.0`, but the projection's view ray requires `2 * TILE_HALF_HEIGHT /
  TILE_VERTICAL = 4/3`. The shortcut tied airborne cells against adjacent ground/wall cells
  (e.g. fighter `(4,1,z)` vs wall `(5,0,z)` and `(3,2,z)` all keyed `5 - z`) and mis-ordered
  high walls behind the fighter. `DEPTH_ALTITUDE_WEIGHT` is now derived from the tile
  constants, ties are gone, and the integration regression asserts the corrected order.
- **Cutaway fade ignored voxel extent:** the foreground X-ray fade measured distance from the
  fighter to each voxel's *center*, so tall/wide towers whose edges overlapped the fighter
  stayed opaque. Fade and locator-ring triggers now use the distance to the voxel's full
  screen-space cube rect.
- **Fixed height visualizations (design §2/§17 gap):** the player had no altitude readout at
  all and the generic drop-line was nearly invisible; radar altitude was color-only, violating
  the shape-coding pillar. Added a bright player altitude drop-line with one pip per climbed
  step and a `LOW/MID/HIGH` badge at the ground reticle, strengthened entity tethers, and added
  1–3 altitude pips to every radar blip and to the radar player marker.
- **Wave progression was broken (playtest telemetry find):** `update_wave()` awarded the clear
  bonus but never started the next wave, so multi-wave runs re-awarded 250 points every tick
  (8,562 "clears" in a seeded bot run) and never ended. `spawn_wave()` now advances
  `wave_index + 1` from the stored `wave_config`; `test_wave_clear_advances_to_next_wave`
  locks the behavior.
- **Controls too twitchy and single-axis (design §5/§9 gap):** held steering moved one cell
  *per frame* (60 cells/s) and only the alphabetically-first held action was read, so diagonal
  steering was impossible and sub-frame taps could drop. Steering now samples per tick with an
  immediate first step, a 6-tick repeat cadence (10 cells/s), round-robin alternation when two
  axes are held together, and a 3-slot tap buffer fed by `_unhandled_input`.
- **Field too narrow to navigate:** rim walls consumed 3–4 columns per side of every 16-wide
  level, leaving ~8 usable lanes. All three authored levels now keep 2-column rims (12 usable
  lanes) with spawn, goal, and internal geometry byte-identical; wave lanes and floor lane
  guides were widened to match.
- **Results overlay never appeared on natural death/victory:** `run_end` only awarded credits;
  `show_for()` was called on pause/handoff but not on core-driven `end_run()`. The GAME_OVER /
  VICTORY overlay now surfaces from the `run_end` event (verified by live capture).
- **Every Web scene transition logged `!is_inside_tree()` (new `make verify-web` find):**
  `change_scene_to_file()` ran *before* `get_viewport().set_input_as_handled()` in eight input
  handlers, so the viewport was already out of the tree when the event was marked consumed —
  one engine error per Enter / Esc / S / U. Handlers now mark the event handled first, then
  swap scenes; the harness reports 0 console errors.

### Web verification automation (P0 slice)

`make verify-web` (`scripts/web_verify.mjs`) serves `build/web` with the COOP/COEP headers,
boots it in headless Chrome over the DevTools protocol, and drives a real keyboard session
(Enter, arrows, WASD, E/Q, Space/J/K/M, P, Esc, U, S, C) while capturing screenshots and an
IndexedDB fingerprint of `settings.cfg`. Result on 2026-11-26: **9/9 checks, 0 console errors** —
first-frame title art, animated title, settings toggle → reload → round-trip persistence, and a
clean console across boot, input and reload. Audio unlock, gamepad, result-overlay restart and
visual accessibility states remain human-only (see `docs/web-verification.md`).

### Still open after v0.4.1

- Manual Web audio, gamepad, result-overlay restart and visual accessibility sign-off in
  `docs/web-verification.md` (P0; the build/serve, console, keyboard and settings-persistence
  slices are now machine-verified by `make verify-web`).
- Extended playtest tuning for `DifficultyTuner` and fuel economy (P1): two bot-driven passes
  are recorded in Phase 6 (difficulty now winnable at 33/36 combat victories); fuel remains
  non-binding, so the next data point must come from human play.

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
| 2026-11-25 | Use `(x - z) + y` per-voxel depth, X-ray cutaway, rockets, volcano `level_03`, `F12` shots | Eliminates fighter occlusion, adds Magma Rift lava spouts, and enables instant bug captures |
| 2026-11-26 | Derive `DEPTH_ALTITUDE_WEIGHT` as `2 * TILE_HALF_HEIGHT / TILE_VERTICAL` (4/3) | Weight 1.0 tied airborne cells against ground/wall cells; the exact camera-ray ratio removes every painter-order tie |
| 2026-11-26 | Fade foreground cutaway by point-to-cube-rect distance | Center-distance fade let tall tower edges stay opaque over the fighter |
| 2026-11-26 | Player altitude drop-line + pips + LOW/MID/HIGH badge; radar altitude pips | Height must read without color and without hunting for the faint generic tether |
| 2026-11-26 | Per-tick steering with 6-tick repeat, dual-axis round-robin, 3-slot tap buffer | 60 cells/s held movement and single-axis sampling made the trench unnavigable |
| 2026-11-26 | Trim level rims to 2 columns (12 usable lanes), keep spawn/goal/internal cells | Wider field is easier to navigate without rewriting authored routes or replay geometry |
| 2026-11-26 | Show results overlay from the `run_end` event | Natural death/victory previously left a frozen trench with no GAME_OVER/VICTORY screen |
| 2026-11-26 | Mark input handled before `change_scene_to_file()` in all eight transition handlers | Swapping scenes first left the viewport out of the tree, logging `!is_inside_tree()` on every Web transition |
| 2026-11-26 | Automate the Web checklist with `make verify-web` (headless Chrome CDP harness) | Audio/gamepad still need a human, but build/serve, console, keyboard and settings persistence are machine-checkable on every export |
| 2026-11-26 | Re-enable CI, add `workflow_dispatch`, and lint workflows with `actionlint` in `make lint` | CI had been `disabled_manually` since 11-23 and every run failed on `env` in a job name, so pushes only ran the Pages deploy while Phase 6 acceptance required green CI |
| 2026-11-26 | Add `make smoke-linux` desktop launch gate | Exported Linux build runs 120 headless frames with exit 0 and no script errors; wave completion stays covered by `make profile` Stage 1 |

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

1. (P0) Run the human slice of `docs/web-verification.md` — audio unlock, gamepad, result-overlay
   restart and visual accessibility — then record sign-off and tick the final Phase 6V box. The
   build/serve, console, keyboard and settings-persistence slices are already machine-verified
   (`make verify-web`, 9/9).
2. (P1) Tune difficulty curves and fuel economy once real playtest data exists.
