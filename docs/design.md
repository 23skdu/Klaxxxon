# Klaxxxon - Game and Technical Design Document

**Version:** 0.2
**Status:** Approved; Phases 0-5, 5R and 6V implemented, with manual Web sign-off and playtest tuning pending
**Date:** 2026-11-23
**Engine:** Godot 4.7.2 stable, GDScript, 2D renderer with axonometric look
**Targets:** Linux, Windows, macOS; Web as a stretch goal

## 1. Executive Summary

Klaxxxon is a wave-based arcade shooter in the tradition of Zaxxon. The player pilots a
ship down an axonometric space trench, strafing and changing altitude while forward
motion is automatic. Success comes from reading depth, threading gaps in armored walls,
shooting waves of defenders, and managing a finite fuel and shield budget.

The project separates a deterministic pure-logic core from Godot presentation. All rules
live in `scripts/core/` as `RefCounted` or static GDScript classes with `class_name`.
Scenes, sprites, sound, and input only translate intentions into logic calls and state
back into visuals. Fast headless GUT 9.7.1 tests carry a 100% public API coverage gate.

Phase 0 is complete; the tested foundation now supports a playable systems demo.

## 2. Design Pillars

1. **Readable depth.** The player must always know which lane and altitude an object
   occupies. Shading and depth order are gameplay information.
2. **Deliberate motion.** Movement is discrete and committed; collisions are fair.
3. **Deterministic arcade.** A seed and input sequence always produce the same run.
4. **Logic without a scene tree.** Rules are testable without rendering or physics.
5. **Short loops, long mastery.** Runs last minutes; depth comes from combos, risky
   routes, and resource management rather than grinding.

## 3. Target Audience

- Players with nostalgia for 1980s arcade shooters.
- Fans of tactical arcade action who prefer precision to twitch aim.
- Speedrunners and score chasers who value reproducible runs.
- Accessibility-conscious players needing remapping or reduced motion.

Non-targets: narrative campaigns, open-world exploration, and console-first play.

## 4. Core Gameplay Loop

1. Launch into a wave: the ship advances automatically along `+z`.
2. Read the trench: walls, gaps, mines, and formations at several altitudes.
3. Choose lane (`x`) and altitude (`y`) in discrete steps; avoid or shoot threats.
4. Spend fuel on forward progress and boosts; collect pickups to replenish it.
5. Clear the wave for a bonus; combo multipliers reward sustained accuracy.
6. On death, record the high score and restart; after the last wave, reach VICTORY.

Failure states: shield loss destroys the ship; empty fuel halts forward movement; walls cost shield.

## 5. Controls

Keyboard is the reference scheme; gamepad actions are equivalent.

| Action | Keyboard | Gamepad | Notes |
| --- | --- | --- | --- |
| Strafe left / right | A / D or arrows | Stick left / right or D-pad | One lane per press |
| Climb / dive | W / S or arrows | Stick up / down or D-pad | One altitude step per press |
| Fire | Space or J | A (button 0) | Held for repeated shots |
| Thrust / brake | E / Q | Shoulder buttons 10 / 9 | Forward/backward step, fuel cost |
| Bomb | K | B (button 1) | Screen-clearing secondary |
| Drop mine | M | Button 3 | Leaves an armed aerial mine |
| Pause | Escape or P | Start (button 6) | Toggle PLAYING and PAUSED |
| Resolve / select | Enter | A | Menus, GAME_OVER, VICTORY |

All bindings feed an intent layer; no game rule reads a raw key directly.

## 6. Coordinate System and Projection

### 6.1 World grid

Simulation uses `Vector3(x, y, z)` on an integer grid: lane, altitude (0 to 3), forward
distance. Logic and collision use discrete cells; visuals interpolate with tick alpha.

### 6.2 Projection math

```gdscript
const TILE_HALF_WIDTH := 32.0
const TILE_HALF_HEIGHT := 16.0
const TILE_VERTICAL := 24.0

static func project(cell: Vector3) -> Vector2:
    var screen_x := (cell.x + cell.z) * TILE_HALF_WIDTH
    var screen_y := (cell.x - cell.z) * TILE_HALF_HEIGHT - cell.y * TILE_VERTICAL
    return Vector2(screen_x, screen_y)
```

| Constant | Default | Purpose |
| --- | --- | --- |
| `TILE_HALF_WIDTH` | 32 | Half width of a floor tile in pixels |
| `TILE_HALF_HEIGHT` | 16 | Half height of a floor tile in pixels |
| `TILE_VERTICAL` | 24 | Screen pixels per altitude step |

A step in `+x` moves right and down; `+z` moves right and up; altitude moves straight
up. The camera follows `+z`, so the trench and its buildings stream from the upper right
toward the lower left while the fighter rides along with them. Example: `(1, 1, 2)`
projects to `(96, -40)`: `x = (1+2)*32`, `y = (1-2)*16 - 24`.

### 6.3 Depth sorting

Painter order uses one integer key matching `project()`, sorted ascending (far to near):

```gdscript
static func depth_key(cell: Vector3) -> float:
    return (cell.x - cell.z) * 1000.0 + cell.y
```

Because `+z` moves up-right (farther away) and `+x` moves down-right (nearer), the `x - z` term
gives exact ground screen depth while `y` breaks ties so higher objects paint after lower ones at
the same `(x, z)` column. `BattlefieldView` sorts wall segments, hazards, pickups, enemies,
projectiles, and the player anchor in one list, painting everything up to the player at
`z_index = 2`, letting `ShipView` paint at `z_index = 3`, and painting nearer foreground occluders
at `z_index = 4` with smart foreground occlusion fade. Sorting is stable when keys match.

## 7. Camera Behavior

- Follow the player's projected position with about four to six `z` cells of forward lookahead.
- Smoothing is presentation-only and frame-rate independent; it never mutates logic.
- Vertical framing tracks altitude with a clamped offset to keep the trench in view.
- Bounds come from the active `LevelGrid`, clamped to trench edges.
- Forward camera travel is up-right in screen space, so level art scrolls down-left.
- Parallax starfield and dust sell depth without affecting gameplay coordinates.
- Inverse projection serves debug overlays; the ship always aims along `+z`.

## 8. Entity Model

Scene nodes hold references to logic objects but never own authoritative state.

| Entity | Key fields | Owner |
| --- | --- | --- |
| Player | `cell`, `prev_cell`, `speed`, `shield`, `fuel`, `invuln_ticks` | `GameStateMachine` |
| Enemy | `kind`, `cell`, `behavior`, `hp`, `fire_timer`, `score_value` | `WaveDirector` |
| Projectile | `cell`, `velocity`, `team`, `damage`, `ttl_ticks` | Presentation pool, logic data |
| Hazard | `kind`, `cell`, `active_ticks`, `phase` | `LevelGrid` / wave config |
| Pickup | `kind`, `cell`, `value`, `ttl_ticks` | `WaveDirector` |
| Wall cell | Blocking flag, armor class | `LevelGrid` |

Lifecycle: spawn at a validated cell, simulate one tick, resolve collisions in fixed
order, then remove when dead, behind the player, or expired. Pooling avoids allocation
spikes, but pooled objects reset from logic data on every reuse.

## 9. Movement Rules

- One simulation tick is a fixed `1/60` second step; movement is expressed in cells.
- Forward `z` uses a subcell accumulator: whole units promote the ship one `z` cell.
- Lateral and altitude moves are discrete requests consumed once per tick with a
  cooldown, so a held key cannot teleport the ship.
- A move commits only if the destination cell is not blocked by `LevelGrid`.
- Boost multiplies the forward accumulator and fuel drain for a limited duration.
- Reaching the level end triggers wave-clear handling instead of clamping the ship.
- Visual position is `lerp(prev_cell, cell, alpha)`; logic never uses that value.

## 10. Combat and Projectiles

- The player fires along `+z` from the current `x` and `y`.
- `Projectile` holds team, damage, cells-per-tick velocity, and TTL in ticks; both teams
  share one shape so resolution stays symmetric.
- Scouts die in one hit; armored enemies need two or more.
- Enemy shots aim at the player's cell when fired, then follow a fixed vector. No homing.
- Fire rate uses a tick cooldown, so it is frame-rate independent.
- Projectiles vanish on hit, TTL expiry, or leaving level bounds.
- No friendly fire between enemies; player shots cannot hit the player.

## 11. Collision Model

- Collision is grid-based; archetypes may declare larger integer half-extents.
- Wall checks use the destination cell; fast projectiles get a swept cell check.
- Per-tick order is fixed: movement, wall check, projectile integration, projectile
  hits, hazard contact, pickup collection, cleanup.
- Wall or hazard contact costs shield, grants brief invulnerability, and pushes the ship
  back one `z` cell if space permits while resetting the auto-forward progress timer.
- Hits during invulnerability are ignored; timers decrement once per tick.
- Collision only reports events. Sound, particles, and scenes react in presentation.

## 12. Fuel, Shield, and Hazards

`ShipResources` owns budgets and transitions:

- Fuel is finite; forward motion drains a fixed amount per cell, boost drains more.
  Climbing and firing may carry a smaller cost.
- At zero fuel, speed drops to a drift. Fuel pickups restore a capped amount.
- Shield absorbs damage; each unblocked hit removes points, and zero emits `DIE`.
- After a hit, an invulnerability window measured in ticks is handled entirely in logic.
- Hazards: static walls, destructible armor, mines, timed energy gates that toggle
  on a deterministic phase, and ground missile silos that fire vertical missiles straight
  up along `+y` on a deterministic cycle.

## 13. Enemy Archetypes

| Archetype | Behavior | Fire pattern | Score | Notes |
| --- | --- | --- | --- | --- |
| Scout | Holds lane, drifts slowly | Rare single shot | 100 | One hit |
| Gunner | Holds position, aims | Timed aimed shot | 200 | Teaches evasion |
| Escort | Weaves between lanes | Two-shot burst | 300 | Needs route planning |
| Boss placeholder | Multi-cell, slow | Telegraph then spread | 2000 | Single pattern in v1 |

Speed, hp, fire interval, score, and allowed lanes and altitudes are wave config data,
not branching simulation code. The boss placeholder validates sorting and multi-cell
collision before a full encounter is authored.

## 14. Wave Director Rules

- `WaveDirector` reads config and emits spawn, pickup, and wave-state events.
- A group declares count, interval, types, lanes, altitudes, and speed, plus optional
  hazard and pickup directives.
- Spawns are scheduled in ticks. `SeededRng` selects only among declared options.
- Lane and altitude choices are validated against `LevelGrid` geometry.
- A wave is clear when all spawns happened and no enemies remain.
- Clearing grants a bonus and advances; the last wave emits `WIN`.
- Identical seed, config, and tick sequence yield identical waves.

## 15. Level Structure and ASCII Levels

`LevelParser` validates layered ASCII input; `LevelGrid` stores the resulting blocked cells.
Each row is one `z` slice, each character one lateral `x` cell, and separate layers define
altitude occupancy. The table below is the frozen legend implemented by `LevelParser.LEGEND`.

| Character | Meaning |
| --- | --- |
| `.` | Open space |
| `#` | Solid wall, blocks all altitudes |
| `/` | Low wall, altitude 0 only |
| `^` | High wall, altitudes 2 and 3 |
| `M` | Mine hazard |
| `X` | Timed gate |
| `S` | Missile silo (periodically fires upward missiles) |
| `G` | Goal marker |
| `P` | Player spawn |

Example layer for altitude 0:

```text
####....#....####
#....M..#..X...##
#..P............#
####.........####
```

Parsing rules:

- Rows run front to back; row index is `z`, and rows in a layer must have equal length.
- Layers are cross-validated so a solid wall is not hidden by an open layer.
- Exactly one `P` is required; `X` cells are suggestions the director may relocate.
- Unknown characters are rejected, not treated as open space.

## 16. Scoring, Combo, and Pickups

- Kills award the archetype `score_value`.
- Consecutive kills raise a multiplier in steps up to `x5`; damage or a lapsed window
  resets it to `x1`.
- Wave clear and no-damage bonuses are awarded at wave end.
- Pickups: fuel canister, shield cell, score chip, brief rapid-fire token.
- `ScoreKeeper` owns score, multiplier, combo timer, and high score; the core `SaveDataStore`
  persists the record through `GameSession` at run end.
- Events carry computed values so HUD and audio never recompute rules.

## 17. HUD and UX

| State | Screen | Primary actions |
| --- | --- | --- |
| BOOT | Core-only initial state; no splash scene | `begin_run()` moves straight to PLAYING |
| MENU | Launch scene with title and options | Start, settings, SpacePort, quit |
| PLAYING | Game HUD | Fire, move, boost, pause |
| PAUSED | Overlay | Resume, restart, quit to menu |
| GAME_OVER | Results | Restart, quit to menu |
| VICTORY | Results | Restart, quit to menu |

HUD shows score and multiplier, high score, shield, fuel, wave number, enemies left, and
a compact lane/altitude radar. Callouts are short and never obscure the trench center.
Menus support keyboard and gamepad with a clearly outlined selection.

## 18. Audio Direction

- Low synth pulse and sparse percussion intensify with the combo multiplier.
- Eight distinct loopable scores are bundled with unique tempos, melodies, and waveforms:
  `level_01` `score_ion_thrust` (104 BPM, square), `level_02` `score_trench_run` (120 BPM,
  triangle), `level_03` `score_ember_wall` (136 BPM, saw), `level_04` `score_last_stand`
  (152 BPM, sine), `level_05` `score_nebula_drift` (112 BPM, triangle), `level_06`
  `score_hyper_trench` (144 BPM, square), `level_07` `score_plasma_storm` (160 BPM, saw),
  and `level_08` `score_void_horizon` (96 BPM, sine). `SoundtrackDirector` owns the manifest,
  cycling (`next_level_id()`), and labels (`track_label()`). Players can select Auto (per-level)
  or any of the eight soundtracks directly from the main menu, persisted in
  `AccessibilitySettings.selected_soundtrack`. The WAV loops live under
  `res://assets/audio/score/` and are regenerated deterministically by `scripts/generate_scores.py`.
- Distinct cues: fire, hit, shield break, pickup, scrape, wave clear, death, victory.
- Panning follows projected `x`; no free-form 3D audio is required.
- Separate music and SFX volume controls; Web audio unlocks on a menu user gesture.
- Original or freely licensed material only; no third-party tracks in v1.

## 19. Visual Art Direction

- Palette: navy void, cyan trench lights, amber hazards, magenta enemies, white shots.
- Cached static floor diamonds and far-to-near atmospheric skyline bands in `TrenchView` (`CanvasGroup`),
  with altitude-faithful ground towers and elevated overpass lintels depth-sorted in `BattlefieldView`.
- Focal-plane Depth-of-Field shading softens distant skyline and far-field geometry into horizon haze,
  while foreground occluders fade smoothly when crossing directly over the player fighter.
- Compact silhouettes, altitude-dependent contact shadows, and subtle vertical altitude drop-lines
  make `(x, y, z)` coordinates readable at a glance.
- Multi-plane parallax stars and dust span the full camera envelope without changing coordinates.
- Effects are short and geometric; hazards telegraph at least one tick ahead.

## 20. Accessibility Options

- Remappable keyboard and gamepad bindings, including one-handed presets.
- Adjustable assist speed; hold-to-fire is the shipped behavior and the firing cooldown is
  owned by `GameSession` (a cooldown slider and a tap-to-fire mode remain deferred).
- Colorblind palettes plus shape coding for hazards and enemy types.
- Reduced motion: no shake, no flashing, no parallax and no phoenix wing animation.
- Captions and visual indicators for every audio cue.
- UI scale control, which also drives font scaling; settings load at MENU and again in the game
  adapter. A separate font-size slider remains deferred.

## 21. Technical Architecture

### 21.1 Intended file tree

```text
Klaxxxon/
  project.godot
  Makefile
  README.md
  docs/
    design.md
    roadmap.md
    release-notes.md
    web-verification.md
  scripts/
    core/
      iso_projection.gd       # IsoProjection
      grid_movement.gd        # GridMovement
      ship_resources.gd       # ShipResources
      collision.gd            # Collision
      projectile.gd           # Projectile
      seeded_rng.gd           # SeededRng
      wave_director.gd        # WaveDirector
      score_keeper.gd         # ScoreKeeper
      game_state_machine.gd   # GameStateMachine
      level_grid.gd           # LevelGrid
      game_session.gd         # GameSession (core-loop orchestration)
      soundtrack_director.gd  # SoundtrackDirector (per-level score manifest)
      input_intent.gd         # InputIntent (raw action -> intent)
      interpolation.gd        # Interpolation (tick alpha, camera focus)
      gameplay_events.gd      # GameplayEvents (typed presentation events)
      enemy.gd                # Enemy (pure enemy state)
      enemy_director.gd       # EnemyDirector (live enemy roster)
      replay_hash.gd          # ReplayHash (deterministic state hashing)
      level_parser.gd         # LevelParser (ASCII legend, validation, parse errors)
      level_director.gd       # LevelDirector (authored levels and handoff)
      hazard_director.gd      # HazardDirector (mines and timed gates)
      pickup_director.gd      # PickupDirector (spawn validation, TTL, collection)
      hud_model.gd            # HudModel (HUD formatting, ratios, radar blips)
      settings_store.gd       # SettingsStore (persist/load settings, defaults merge)
      enemy_archetypes.gd     # EnemyArchetypes (tuned archetype parameters)
      difficulty_tuner.gd     # DifficultyTuner (wave/level scaling)
      save_data_store.gd      # SaveDataStore (versioned, crash-safe persistence)
      bomb.gd                 # Bomb (dropped bomb with fuse and blast radius)
      aerial_mine.gd          # AerialMine (armed mine left behind by the fighter)
      bomb_director.gd        # BombDirector (live bomb roster and explosions)
      mine_director.gd        # MineDirector (live mine roster and detonations)
      space_zone.gd           # SpaceZone (between-level space area with birds)
      perk_director.gd        # PerkDirector (special perks earned)
      score_popup_director.gd # ScorePopupDirector (floating score popups)
      accessibility_settings.gd  # AccessibilitySettings (palettes, motion, volumes, remap)
      sound_cue_director.gd   # SoundCueDirector (event -> cue/caption/volume)
      space_port.gd           # SpacePort (persistent credits and upgrade levels)
    presentation/
      main_menu.gd            # Raster title menu, settings and SpacePort shortcuts
      main_game.gd            # Thin GameSession adapter, fixed tick loop
      settings_screen.gd      # Visible, persisted accessibility controls
      spaceport_screen.gd     # Upgrade shop wired to SpacePort
      hud_view.gd             # Read-only HUD labels, gauges and captions
      radar_view.gd           # Compact lane/altitude/depth radar
      screen_overlay.gd       # PAUSED / GAME_OVER / VICTORY overlays
      trench_view.gd          # Floor diamonds and varied city buildings from LevelGrid
      battlefield_view.gd     # Enemies, shots, bombs, mines and effect snapshots
      ship_view.gd            # Interpolated menu-style fighter silhouette
      game_camera.gd          # Follow, lookahead, clamping
      debug_overlay.gd        # Tick, cell, depth and alpha debug info
      audio_unlock.gd         # Web gesture unlock for the audio context
      input_bindings.gd       # Persisted remaps and one-handed presets
      visual_palette.gd       # Shared colorblind palettes and shape coding
    testing/
      gut_orphan_guard.gd     # GUT post-run orphan guard
    check_leaks.gd            # Scene-churn ObjectDB/orphan/resource gate
    profile_fixed_tick.gd     # Headless fixed-tick profile and replay hash
    generate_scores.py        # Deterministic per-level WAV generator
    *.py                     # DevOps and verification tooling
  tests/
    unit/test_<script_name>.gd
    fuzz/test_*_fuzz.gd       # Seeded property-based invariants
    integration/              # Seeded full-run and runtime-reachability tests
    regression/test_determinism.gd
    python/test_scripts.py
  addons/gut/                 # Installed by make deps, gitignored
  addons/klaxxxon_level_validation/  # Editor Tools-menu level validator
  scenes/
    main_menu.tscn             # Launch scene with raster backdrop
    main.tscn                  # Gameplay scene and views
    settings.tscn              # Accessibility and audio settings
    spaceport.tscn             # Persistent upgrade shop
  assets/
    ui/klaxxxon_logo.svg       # Source artwork for the raster title backdrop
    ui/klaxxxon_logo.png       # Baked title + fighter used by the menu
    audio/score/               # Per-level WAV score loops
    audio/sfx/                 # Deterministic WAV effect placeholders
```

Core files use snake_case `class_name` forms; tests use `test_<script_name>.gd` with
`test_<function_name>` methods.

### 21.2 Responsibilities

| Component | Responsibility |
| --- | --- |
| `IsoProjection` | Projection, inverse projection, depth keys |
| `GridMovement` | Cell stepping, bounds checks, facing, Manhattan distance |
| `ShipResources` | Fuel, shield, invulnerability, resource events |
| `Collision` | AABB overlap, point tests, swept segment sampling, ordered hit resolution |
| `Projectile` | Projectile state, integration, TTL |
| `SeededRng` | Reproducible draws from a seed |
| `WaveDirector` | Config parsing, spawn scheduling, wave state |
| `ScoreKeeper` | Score, combo, multiplier, high score |
| `GameStateMachine` | States, legal transitions, event dispatch |
| `LevelGrid` | Blocked cells and grid dimensions |
| `GameSession` | Owns the other core objects, exposes `tick`/`fire`/`end_run`/`step_intent` |
| `SoundtrackDirector` | Per-level score manifest, lookup and duplicate validation |
| `InputIntent` | Maps input-map action names to movement/fire/pause intents |
| `Interpolation` | Clamps tick alpha and interpolates cells and camera focus |
| `GameplayEvents` | Buffered typed events consumed by presentation and audio |
| `Enemy` / `EnemyDirector` | Pure enemy state and deterministic live roster |
| `ReplayHash` | Stable state hashing for seeded replay comparisons |
| `LevelParser` | Authored glyph legend, deterministic validation and structured parse errors |
| `LevelDirector` | Two authored levels with alternate routes and level handoff |
| `HazardDirector` | Mines and deterministic timed gates |
| `PickupDirector` | Pickup spawn validation, TTL expiry and collection |
| `HudModel` | Read-only HUD formatting, resource ratios, status flags and radar blips |
| `AccessibilitySettings` | Palettes, reduced motion, captions, UI scaling, volumes and remapping |
| `SoundCueDirector` | Gameplay event to cue/caption mapping with clamped volume channels |
| Presentation views | Menu backdrop, HUD, state overlays, input adapter, trench/ship rendering, camera, debug overlay |
| Python tooling | Coverage, fuzz-reach, dead-code, asset and build verification |

Dependencies point inward: core never references scenes, nodes, or rendering. The presentation
adapter is the only layer that reads `Input`, owns the fixed-tick accumulator and calls views.

### 21.3 Fixed tick loop

```gdscript
const FIXED_TICK := 1.0 / 60.0
const MAX_FRAME_DELTA := 0.25

func _process(delta: float) -> void:
    accumulator += minf(delta, MAX_FRAME_DELTA)
    while accumulator >= FIXED_TICK:
        input.sample_once_per_frame()
        session.step_tick(action, fire_held)
        accumulator -= FIXED_TICK
    presentation.render(interpolated_cell(accumulator / FIXED_TICK))
```

Simulation advances only in `session.step_tick()`; rendering and camera smoothing interpolate
but never mutate logic. Clamping a stalled frame to 0.25 seconds bounds catch-up work while
preserving a full 250 ms stall in the determinism test.

### 21.4 Determinism rules

- No `randf`, `randi`, or clock calls in core; variation comes from `SeededRng`.
- Simulation cells and accumulators use integers; visual interpolation and projectile motion
  use deterministic `Vector3` math under the fixed tick.
- Entity iteration is stable, with spawn sequence as tie-breaker.
- Transitions and collisions execute in a documented order.
- Core has no dependency on frame rate, refresh rate, or resolution.

### 21.5 State machine transitions

| From | Event | To | Side effects |
| --- | --- | --- | --- |
| BOOT | START | MENU | Load settings; the app launches directly at the title screen |
| MENU | START | PLAYING | Reset run, seed RNG, load first wave |
| MENU | QUIT_TO_MENU | MENU | No-op, uniform handling |
| PLAYING | PAUSE | PAUSED | Suspend simulation ticks |
| PLAYING | DIE | GAME_OVER | Persist score, show results |
| PLAYING | WIN | VICTORY | Persist score, show results |
| PAUSED | RESUME | PLAYING | Resume simulation ticks |
| PAUSED | QUIT_TO_MENU | MENU | Discard run, unload level |
| GAME_OVER | RESTART | PLAYING | Reset run |
| GAME_OVER | QUIT_TO_MENU | MENU | Discard run |
| VICTORY | RESTART | PLAYING | Reset run |
| VICTORY | QUIT_TO_MENU | MENU | Discard run |

Illegal transitions are rejected and logged in debug builds; state never mutates. Restart from
PAUSED or a results screen reloads the gameplay scene in the presentation layer, so the machine
only accepts `RESTART` from GAME_OVER and VICTORY.

## 22. Data Formats

### 22.1 Wave config

```json
{
  "id": "wave_01",
  "seed": 1337,
  "groups": [
    {
      "type": "scout",
      "count": 8,
      "interval_ticks": 45,
      "lanes": [0, 2, 4],
      "altitudes": [0, 1],
      "speed": 2,
      "start_z": 40
    },
    {
      "type": "gunner",
      "count": 3,
      "interval_ticks": 90,
      "lanes": [1, 3],
      "altitudes": [2],
      "speed": 1,
      "start_z": 70
    }
  ],
  "pickups": [
    { "kind": "fuel", "z": 30, "lane": 2, "altitude": 0 }
  ]
}
```

### 22.2 ASCII level sample

```text
layer 0
####....#....####
#....M..#..X...##
#..P............#
####.........####
layer 1
####.........####
#.../.........X.#
#................#
####...G......####
```

### 22.3 Interpolation

Tick alpha drives only `visual_cell = lerp(prev_cell, cell, alpha)`; depth keys use the
discrete cell.

## 23. Testing Strategy

- GUT 9.7.1 is installed into gitignored `addons/gut/` by `make deps`.
- Unit tests live in `tests/unit/` as `test_<script_name>.gd`, with one
  `test_<function_name>` method per public function and extra edge-case methods.
- Fuzz tests live in `tests/fuzz/`, are driven by fixed seeds, and assert invariants rather
  than fixed values. Every core script must be exercised by at least one fuzz test.
- Regression tests in `tests/regression/` replay a seed and input script and compare final
  state hashes computed by `ReplayHash`.
- `make check-unit-coverage` is the dedicated unit-test coverage gate: every public function in
  `scripts/core/` must have a matching `test_<function>` method in `tests/unit/`.
- `make check-fuzz-coverage` is the dedicated fuzz-reach gate for every core module.
- `make check-coverage` aggregates both gates plus the 100% Python line coverage gate.
- Python DevOps scripts use `unittest` in `tests/python/test_scripts.py` and a 100%
  `coverage.py` gate.
- `scripts/testing/gut_orphan_guard.gd` runs as the GUT post-run guard and fails on any orphan.
- `make check` aggregates lint, dead-code, script layout, coverage, assets, Python tests, and
  orphan-guarded GUT tests (unit, fuzz and regression); GitHub Actions mirrors it.
- `.githooks/pre-commit`, installed with `make install-hooks`, explicitly gates commits on the
  unit suite, `make check-unit-coverage`, the fuzz and regression suites,
  `make check-fuzz-coverage`, the combined coverage gate, and finally `make check`. The hook
  also refuses empty test-suite directories, so a deleted or renamed suite cannot silently
  disable coverage.
- Key commands: `make test-unit`, `make test-fuzz`, `make test-regression`, `make test`,
  `make test-python`, `make check-unit-coverage`, `make check-fuzz-coverage`,
  `make check-coverage`, `make deadcode`, `make check-assets`, `make lint`, `make lint-docs`,
  `make build-web`.

## 24. Non-Goals and Out of Scope

- No 3D physics, perspective camera, or camera rotation.
- No free aiming or twin-stick controls in v1.
- No multiplayer, online leaderboards, or user-generated levels.
- No narrative campaign, dialogue, or cutscenes.
- No mobile or console certification; Web is a stretch goal.
- No procedural levels: waves are seeded but authored.
- No full boss encounter in v1, only the placeholder archetype.

## 25. Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Depth reads ambiguously | Unfair play | Shading, shadows, keys, playtest tuning |
| Fixed-tick drift on slow hardware | Non-determinism | Capped steps, integer subcells |
| Coverage gate slows work | Schedule pressure | Tests alongside each function |
| GUT missing in fresh clone | Tests cannot run | `make deps`, documented gitignore |
| Web export quirks | Stretch goal slips | Isolate Web; verify late with `make build-web` |
| Core/presentation coupling | Testability lost | Inward dependencies, review, dead-code scan |
| ASCII format changes mid-production | Rework | Freeze parser and legend in Phase 4 tests |

## 26. Definition of Done

1. Public logic is covered by tests named to the API convention.
2. `make check` passes locally and in CI, including coverage and orphans.
3. Presentation code contains no duplicate game rules.
4. The relevant design section and roadmap checkbox are updated.
5. The change is verified headlessly and in the Godot editor.
6. New assets pass `make check-assets` and document source and license.
7. Color, motion, and input accessibility implications are reviewed.

## 27. References

- Zaxxon (1982), Sega: reference for axonometric trench flight and altitude.
- Godot 4.7.2 documentation: 2D rendering, `_physics_process`, export presets.
- GUT 9.7.1 documentation: headless runner and post-run scripts.
- Repository Makefile and CI configuration.
- `docs/roadmap.md` for phased delivery status.
