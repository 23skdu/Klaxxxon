# Klaxxxon - Game and Technical Design Document

**Version:** 0.5
**Status:** Shipped v0.4.1; Phases 0-5R and Phase 7 complete, with manual Web sign-off and playtest tuning pending
**Date:** 2026-11-26
**Engine:** Godot 4.7.2 stable, GDScript, 2D renderer with axonometric look
**Targets:** Linux, Windows, macOS; Web as a stretch goal

## 1. Executive Summary

Klaxxxon is a wave-based arcade shooter in the tradition of Zaxxon. The player pilots a
ship down an axonometric space trench, strafing and changing altitude while forward
motion is automatic. Success comes from reading depth, threading gaps in armored walls,
dodging vertical silo missiles and erupting volcano lava spouts, shooting waves of
defenders, and managing a finite fuel and shield budget.

The project separates a deterministic pure-logic core from Godot presentation. All rules
live in `scripts/core/` as `RefCounted` or static GDScript classes with `class_name`.
Scenes, sprites, sound, and input only translate intentions into logic calls and state
back into visuals. Fast headless GUT 9.7.1 tests enforce 100% public API coverage, 100%
fuzz-script reach, zero orphans/leaks, zero deadcode, and a rendered P95 frame budget.

Phases 0-5R and Phase 7 are complete and shipped in `v0.4.0` across desktop and Web.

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
| Strafe left / right | A / D or arrows | Stick left / right or D-pad | One lane per press; held keys repeat every 6 ticks; buffered across auto-forward ticks |
| Climb / dive | W / S or arrows | Stick up / down or D-pad | One altitude step per press; holding two axes steers diagonally (round-robin) |
| Fire | Space or J | A (button 0) | Held for repeated shots |
| Thrust / brake | E / Q | Shoulder buttons 10 / 9 | Forward/backward step, fuel cost |
| Bomb | K | B (button 1) | Screen-clearing secondary |
| Drop mine | M | Button 3 | Leaves an armed aerial mine |
| Pause | Escape or P | Start (button 6) | Toggle PLAYING and PAUSED |
| Restart / debug | R / F1 | Button 4 / Button 5 | Restart results overlay; toggle debug overlay |
| Screenshot | F12 or Print | — | Saves PNG (`user://screenshots/` or Web download) |
| Menu sector / music | L; Left / Right, `[` / `]`, M | D-pad / shoulders | Pick sector (1–3) and soundtrack (Auto + 8 scores) |
| Menu screens | Enter, S, U | A, Y, X | Launch, Settings, SpacePort |

All bindings feed an intent layer; no game rule reads a raw key directly. Steering cadence is
presentation-only: the first press steps immediately, held keys repeat every `MOVE_REPEAT_TICKS`
(6) ticks, sub-frame taps are buffered (3 slots) so they never drop, and holding two axes
alternates them round-robin for diagonal steering. The simulation still consumes exactly one
integer action per tick. Screen transitions mark the event handled *before* calling
`change_scene_to_file()`: swapping first left the viewport out of the tree and logged
`!is_inside_tree()` on every transition (regressed and now guarded by `make verify-web`).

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

Painter order uses exact isometric voxel depth matching `project()`, sorted ascending (far to near):

```gdscript
const DEPTH_ALTITUDE_WEIGHT := (2.0 * TILE_HALF_HEIGHT) / TILE_VERTICAL  # 4/3

static func depth_key(cell: Vector3) -> float:
    return (cell.x - cell.z) * 1.0 + cell.y * DEPTH_ALTITUDE_WEIGHT
```

The camera view ray of `project()` is `(TILE_VERTICAL, 2 * TILE_HALF_HEIGHT, -TILE_VERTICAL)`
up to scale, so one altitude step must count as `4/3` lateral steps. Because `+z` moves up-right
(farther away), `+x` moves down-right (nearer), and `+y` rises toward the camera, this exact ratio
strictly orders every topological 3D voxel overlap without ties: an airborne fighter never shares
a key with an adjacent ground block or high wall. `BattlefieldView`
sorts individual `(x, y, z)` wall voxels, hazards, pickups, enemies, projectiles, and the player
anchor in one list, painting everything up to the player at `z_index = 2`, letting `ShipView` paint
at `z_index = 3`, and painting strictly nearer foreground occluders at `z_index = 4` with deep
X-ray glass cutaway (`0.08` fill alpha) and a tactical locator ring when overlapped. The cutaway
fade and ring trigger measure distance from the fighter to each foreground voxel's full
screen-space cube rect (not just its center) so tall tower edges also fade. Sorting is
stable when keys match.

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
| Player | `position`, `pending_steer`, `auto_progress`, `shield`, `fuel`, `invulnerable_ticks` | `GameSession` (`GridMovement`, `ShipResources`) |
| Enemy | `kind`, `cell`, `movement`, `hp`, `fire_timer`, `pattern`, `visual_position()` | `EnemyDirector` (spawned by `WaveDirector` / `SpaceZone`) |
| Projectile | `position`, `velocity`, `damage`, `ttl`, `active`, `reset()` | `GameSession` (pooled `_projectile_pool`) |
| Hazard | `kind`, `cell`, `period`, `phase` (mines, timed gates, missile silos) | `HazardDirector` |
| Pickup | `kind`, `cell`, `ttl` | `PickupDirector` |
| Bomb / AerialMine | `position`, `radius`, `damage`, `fuse` / `ttl` | `BombDirector` / `MineDirector` |
| Wall cell | Blocking flag, altitude segment (`#`, `/`, `^`) | `LevelGrid` |

Lifecycle: spawn at a validated cell, simulate one tick, resolve collisions in fixed
order, then recycle or remove when dead, behind the player, or expired. Both `GameSession`
(`_projectile_pool`) and `BattlefieldView` (render-item and entity descriptor pools) reuse
allocated instances across steady-state frames, resetting all fields on reuse.

## 9. Movement Rules

- One simulation tick is a fixed `1/60` second step; movement is expressed in integer cells.
- Forward `z` uses an integer tick accumulator (`auto_progress` vs. `auto_forward_interval`);
  reaching the threshold advances the ship one `z` cell automatically.
- Lateral and altitude moves are discrete requests consumed once per tick; if a steering input
  arrives on an auto-forward tick, `GridMovement.pending_steer` buffers it for the next tick so
  inputs are never dropped.
- A move commits only if the destination cell is not blocked by `LevelGrid`. Forward wall hits
  reset `auto_progress` and push the ship back one `z` cell when clear so the fighter can steer
  out smoothly.
- Boost/thrust advances forward along `+z` with a fuel cost; reaching the level goal launches the
  between-level `SpaceZone` and hands off to the next authored level.
- Visual position combines `GameSession.visual_forward_fraction()` with fixed-tick alpha
  interpolation and frame-rate-independent exponential smoothing (`Interpolation.exponential_alpha()`),
  bypassed in reduced-motion mode; logic never reads visual coordinates.

## 10. Combat and Projectiles

- The player fires along `+z` from the current `x` and `y`, plus bombs (`BombDirector`) and
  aerial mines (`MineDirector`).
- `Projectile` holds `position`, `velocity`, `damage`, `ttl`, and `active`, and supports
  in-place `reset()` for pooling across player shots, aimed enemy fire, and vertical `+y`
  missile-silo hazards.
- Scouts die in one hit; armored enemies and space-birds need two or more.
- Enemy shots aim at the player's cell when fired (single, burst, spread, sweep, dive) and then
  follow a fixed vector; silo missiles launch straight up along `+y` from ground silos (`y = 0`).
  Tuned shot speed: 7 cells/s (`ENEMY_SHOT_SPEED`), giving a readable ≈ 0.5 s dodge window at
  engagement range (playtest telemetry, v0.4.1).
- Fire rate uses a deterministic tick cooldown (`FIRE_COOLDOWN_TICKS`, or `RAPID_FIRE_COOLDOWN_TICKS`
  while rapid-fire is active), keeping cadence frame-rate independent.
- Projectiles recycle to `_projectile_pool` on hit, TTL expiry, or level handoff.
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
  Climbing and firing may carry a smaller cost. Periodic recovery is 1 fuel per 30 ticks
  (2 fuel/s, `FUEL_RECOVERY_PERIOD`), so sustained thrust spends a real budget
  (playtest telemetry, v0.4.1).
- At zero fuel, speed drops to a drift. Fuel pickups restore a capped amount.
- Shield absorbs damage; each unblocked hit removes points, and zero emits `DIE`.
- After a hit, an invulnerability window measured in ticks is handled entirely in logic.
- Hazards: static walls, destructible armor, mines, timed energy gates that toggle
  on a deterministic phase, ground missile silos (`S`) that launch detailed vertical rockets
  straight up along `+y`, and ground volcanoes (`V`) in volcanic sectors that erupt vertical
  spouts of molten lava along `+y` on a deterministic cycle.

## 13. Enemy Archetypes

| Archetype | Behavior | Fire pattern | Score | Notes |
| --- | --- | --- | --- | --- |
| Scout | Holds lane, drifts slowly | Rare single shot | 100 | One hit |
| Gunner | Holds position, aims | Timed aimed shot | 200 | Teaches evasion |
| Escort | Weaves between lanes (`zigzag`) | Two-shot burst | 300 | Needs route planning |
| Space-bird (Phoenix) | Swoops in `SpaceZone` (`swoop`) | Arcing dive fireballs | 400 | Awards `extra_fuel` perk |
| Boss placeholder | Multi-cell, slow (`sweep`) | Telegraph then spread | 2000 | Single pattern in v1 |

Speed, hp, fire interval, score, and allowed lanes and altitudes are wave config data,
not branching simulation code. The boss placeholder validates sorting and multi-cell
collision before a full encounter is authored.

## 14. Wave Director Rules

- `WaveDirector` reads config and emits spawn, pickup, and wave-state events.
- A group declares count, interval, types, lanes, altitudes, and speed, plus optional
  hazard and pickup directives.
- Spawns are scheduled in ticks. `SeededRng` selects only among declared options.
- Lane and altitude choices are validated against `LevelGrid` geometry.
- A wave is clear when all spawns happened and no enemies remain.  Clearing grants a bonus
  and advances to the next authored wave (re-scheduled from the stored wave config); the
  final wave emits `WIN`.
- Identical seed, config, and tick sequence yield identical waves.
- Tuned wave drift is 1.2 cells/s so the engagement window exceeds the 2 s enemy fire
  interval; enemies are fought, not culled untouched behind the ship (playtest telemetry,
  v0.4.1).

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
| `S` | Missile silo (periodically launches vertical rockets) |
| `V` | Volcano (periodically erupts vertical lava spouts) |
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
- Authored levels keep 2-column solid rims on a 16-wide grid, leaving 12 usable lanes for
  navigation; spawn, goal, and internal route geometry are authored per level.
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
| MENU | Launch scene with title, soundtrack picker, and options | Start, soundtrack, settings, SpacePort |
| PLAYING | Game HUD | Fire, move, boost, bomb, mine, pause |
| PAUSED | Overlay | Resume, restart, quit to menu |
| GAME_OVER | Results | Restart, quit to menu |
| VICTORY | Results | Restart, quit to menu |

HUD shows score and multiplier, high score, shield, fuel, wave number, enemies left, event
captions, and a compact lane/altitude radar. Radar altitude is encoded by color **and** by a
stack of 1–3 pips beside every blip and the player marker; in the world, the fighter carries a
bright altitude drop-line with one pip per climbed step and a `LOW/MID/HIGH` badge at its ground
reticle. `HudView` and `RadarView` use dirty flags and
`HudModel` formatters (`score_text()`, `combo_text()`, `wave_text()`) to skip redundant label
and draw updates on steady frames. Callouts are short and never obscure the trench center.
Menus support keyboard, mouse, and gamepad with clearly outlined controls.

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
- Distinct cues: fire, hit, shield break, pickup, scrape, silo launch, wave clear, death, victory.
  `main_game.gd` coalesces SFX dispatch to at most one cue per frame so `AudioStreamPlayer` never
  thrashes mid-frame while `SoundCueDirector` still records every caption. All 8 score `.wav.import`
  files enable seamless looping (`edit/loop_mode=1`).
- Separate master, music, and SFX volume controls; Web audio unlocks on a menu user gesture.
- Original or freely licensed material only; no third-party tracks in v1.

## 19. Visual Art Direction

- Deep-space clear color (`Color(0.02, 0.03, 0.08, 1)`) and full-envelope atmospheric backdrop in
  `TrenchView` eliminate grey viewport margins; volcanic sectors shift to obsidian-soot void,
  molten magma floor fissures, crimson horizon glow, and distant mountain peaks.
- High-contrast hero fighter (`ShipView`): bright pearl-white fuselage, warm amber-gold wing trim,
  glowing cyan canopy, and twin orange-white thruster plumes stand out crisply against both cyber
  navy trench walls and obsidian volcanic rock.
- Cached static floor diamonds and compact far-horizon isometric skyline spires in `TrenchView`
  (`CanvasGroup`), with individual `(x, y, z)` wall voxels depth-sorted in `BattlefieldView`.
- Focal-plane Depth-of-Field shading softens distant skyline and far-field geometry into horizon
  haze, while foreground occluders cut away to translucent wireframe glass (`0.08` fill alpha)
  with a subtle tactical locator ring whenever crossing the fighter.
- Detailed vertical rockets (`silo_missile`) feature red nosecones, white bodies, steel fins, and
  animated flame/smoke trails; volcano eruptions (`lava_spout`) surge as glowing crimson-gold
  magma jets from conical ground craters.
- Compact silhouettes, altitude-dependent contact shadows, and subtle vertical altitude drop-lines
  make `(x, y, z)` coordinates readable at a glance.
- Multi-plane parallax stars (or glowing embers in volcanic sectors) span the full camera envelope
  without changing gameplay coordinates.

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
      soundtrack_director.gd  # SoundtrackDirector (8-track manifest, cycling & labels)
      input_intent.gd         # InputIntent (raw action -> intent)
      interpolation.gd        # Interpolation (tick alpha, exponential smoothing, camera)
      gameplay_events.gd      # GameplayEvents (typed presentation events)
      enemy.gd                # Enemy (pure enemy state + read-only visual_position())
      enemy_director.gd       # EnemyDirector (live enemy roster)
      replay_hash.gd          # ReplayHash (deterministic state hashing)
      level_parser.gd         # LevelParser (ASCII legend, validation, parse errors)
      level_director.gd       # LevelDirector (authored levels and handoff)
      hazard_director.gd      # HazardDirector (mines, timed gates, missile silos)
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
      accessibility_settings.gd  # AccessibilitySettings (palettes, motion, volumes, track, remap)
      sound_cue_director.gd   # SoundCueDirector (event -> cue/caption/volume)
      space_port.gd           # SpacePort (persistent credits and upgrade levels)
      screenshot_namer.gd     # ScreenshotNamer (deterministic sanitized PNG names/paths)
    presentation/
      main_menu.gd            # Raster title menu, sector & 8-track picker, F12 screenshot
      main_game.gd            # Thin GameSession adapter, fixed tick loop, F12 screenshot
      settings_screen.gd      # Visible, persisted accessibility controls, F12 screenshot
      spaceport_screen.gd     # Upgrade shop wired to SpacePort, F12 screenshot
      screenshot_capture.gd   # Viewport PNG capture (desktop file save + Web download)
      hud_view.gd             # Dirty-flagged read-only HUD labels, gauges and captions
      radar_view.gd           # Dirty-flagged compact lane/altitude/depth radar
      screen_overlay.gd       # PAUSED / GAME_OVER / VICTORY overlays
      trench_view.gd          # CanvasGroup static floor/skyline + full-envelope parallax stars
      battlefield_view.gd     # Unified depth-sorted walls/entities, DoF haze, split occlusion
      ship_view.gd            # Interpolated fighter silhouette at z_index = 3
      game_camera.gd          # Follow, lookahead, clamping
      debug_overlay.gd        # Tick, cell, depth and alpha debug info
      audio_unlock.gd         # Web gesture unlock for the audio context
      input_bindings.gd       # Persisted remaps and one-handed presets
      visual_palette.gd       # Shared colorblind palettes and shape coding
    testing/
      gut_orphan_guard.gd     # GUT post-run orphan guard
    check_leaks.gd            # Live-churn ObjectDB/orphan/resource gate
    profile_fixed_tick.gd     # Fixed-tick 250 ms stall + rendered frame P95 gate
    generate_scores.py        # Deterministic 8-track WAV score generator
    *.py                      # DevOps, coverage, fuzz-reach and symbol deadcode tooling
  tests/
    unit/test_<script_name>.gd
    fuzz/test_*_fuzz.gd       # Seeded property-based invariants
    integration/              # Seeded full-run and runtime-reachability tests
    regression/test_determinism.gd
    python/test_scripts.py
  addons/gut/                 # Installed by make deps, gitignored
  addons/klaxxxon_level_validation/  # Editor Tools-menu level validator (leak-safe)
  scenes/
    main_menu.tscn             # Launch scene with raster backdrop and soundtrack bar
    main.tscn                  # Gameplay scene and views (Trench -1, Battlefield 2/4, Ship 3)
    settings.tscn              # Accessibility and audio settings
    spaceport.tscn             # Persistent upgrade shop
  assets/
    ui/klaxxxon_logo.svg       # Source artwork for the raster title backdrop
    ui/klaxxxon_logo.png       # Baked title + fighter used by the menu
    audio/score/               # Eight loopable WAV scores (level_01..level_08)
    audio/sfx/                 # Eleven deterministic WAV sound effects
```

Core files use snake_case `class_name` forms; tests use `test_<script_name>.gd` with
`test_<function_name>` methods.

### 21.2 Responsibilities

| Component | Responsibility |
| --- | --- |
| `IsoProjection` | Projection, inverse projection, exact isometric `(x - z) + y` depth keys |
| `GridMovement` | Cell stepping, bounds checks, steering buffer (`pending_steer`), facing |
| `ShipResources` | Fuel, shield, invulnerability, resource events |
| `Collision` | AABB overlap, point tests, swept segment sampling, ordered hit resolution |
| `Projectile` | Pooled projectile state (`reset()`, `kind` for lasers/rockets/lava spouts), TTL |
| `SeededRng` | Reproducible draws from a seed |
| `WaveDirector` | Config parsing, spawn-mask filtering, spawn scheduling, wave state |
| `ScoreKeeper` | Score, combo window, multiplier, high score |
| `GameStateMachine` | States, legal transitions, event dispatch |
| `LevelGrid` | Blocked cells and grid dimensions |
| `GameSession` | Owns core subsystems, exposes `tick`/`step_tick`/`fire`/`visual_forward_fraction`/`end_run` |
| `SoundtrackDirector` | 8-track manifest, lookup, cycling (`next_level_id`), labels (`track_label`), validation |
| `InputIntent` | Maps input-map action names to movement/fire/bomb/mine/pause intents |
| `Interpolation` | Tick alpha clamping, exponential smoothing, camera focus |
| `GameplayEvents` | Buffered typed events consumed by presentation and audio |
| `Enemy` / `EnemyDirector` | Pure enemy state, sub-cell `visual_position()`, deterministic live roster |
| `EnemyArchetypes` | Data-driven stats, movement patterns, fire patterns, and phoenix perks |
| `DifficultyTuner` | Wave/level scaling for enemy HP, speed, cadence, fire interval, fuel drain |
| `ReplayHash` | Stable state hashing for seeded replay comparisons |
| `LevelParser` | Authored glyph legend (incl. `S` silos and `V` volcanoes), validation, parse errors |
| `LevelDirector` | Three authored levels (`level_01`, `level_02`, volcanic `level_03`), themes & handoff |
| `HazardDirector` | Deterministic mines, timed gates, ground missile silos, and erupting volcanoes |
| `PickupDirector` | Pickup spawn validation, TTL expiry and collection |
| `Bomb` / `BombDirector` | Dropped bomb fuses, blast radii, and area detonation events |
| `AerialMine` / `MineDirector` | Armed aerial mines, proximity triggers, and detonations |
| `SpaceZone` / `PerkDirector` | Between-level phoenix encounters and earned run perks |
| `ScorePopupDirector` | Floating score callout lifetimes and positions |
| `HudModel` | Read-only HUD formatting (`score_text`, `combo_text`, `wave_text`), ratios, radar blips |
| `AccessibilitySettings` | Palettes, reduced motion, captions, UI scaling, volumes, `selected_soundtrack`, remaps |
| `SettingsStore` / `SaveDataStore` | Crash-safe temp-and-backup JSON/CFG persistence for settings, scores, SpacePort |
| `SpacePort` | Persistent run credits and ship/weapon/thruster upgrade shop |
| `SoundCueDirector` | Gameplay event to cue/caption mapping with clamped volume channels |
| `ScreenshotNamer` | Deterministic sanitized `.png` screenshot filename and path helper |
| Presentation views | Menu + sector/music bars, `ScreenshotCapture`, HUD/radar, themed trench & DoF battlefield |
| Python tooling | Coverage (API, fuzz, Python), symbol-level deadcode, asset alpha, score generation |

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

Presentation projects continuous sub-cell forward glide (`GameSession.visual_forward_fraction()`
for the fighter and `Enemy.visual_position()` for enemies), interpolates across fixed-tick
snapshots with `alpha = accumulator / FIXED_TICK`, and applies frame-rate-independent exponential
smoothing (`Interpolation.exponential_alpha()`) unless reduced motion is enabled. All simulation
rules, collisions, and `ReplayHash` values remain strictly driven by integer grid cells.

## 23. Testing Strategy

- GUT 9.7.1 is installed into gitignored `addons/gut/` by `make deps` (390 tests / 69,234 asserts
  in `v0.4.0`).
- Unit tests live in `tests/unit/` as `test_<script_name>.gd`, with one
  `test_<function_name>` method per public function and extra edge-case methods.
- Fuzz tests live in `tests/fuzz/`, are driven by fixed seeds, and assert invariants rather
  than fixed values. Every core script (38/38) is exercised by seeded fuzz tests.
- Regression tests in `tests/regression/` replay a seed and input script and compare final
  state hashes computed by `ReplayHash`.
- `make check-unit-coverage` enforces 100% public API unit coverage (`257/257` functions).
- `make check-fuzz-coverage` enforces 100% fuzz-reach across every core module (`38/38` scripts).
- `make check-coverage` aggregates both gates plus the 100% Python line coverage gate.
- `make deadcode` verifies both zero unreferenced GDScript files and zero unused presentation
  functions or constants (`scripts/check_deadcode.py`).
- `scripts/testing/gut_orphan_guard.gd` runs as the GUT post-run guard and fails on any orphan.
- `make check-leaks` exercises live scene churn (gameplay + soundtrack cycling) and fails on
  orphan growth, ObjectDB/resource growth, or engine exit leaks (`KLAXXXON_LEAK_SELFTEST=1`
  verifies the failure path).
- `make profile` runs Stage 1 fixed-tick 250 ms stall determinism plus Stage 2 live rendered
  frame profiling gated at P95 < 16.67 ms.
- `make playtest` runs `scripts/playtest_telemetry.gd`: seeded rush/combat bots across all three
  levels for difficulty and fuel-economy tuning data. The combat bot predicts shot crossings
  against the player's hit box (matching `CollisionLib.swept_hit`) and refuses to steer into a
  cell an incoming shot will cross, so its win rate measures the difficulty curve rather than
  its own clumsiness.
- `make verify-web` runs `scripts/web_verify.mjs`: serves the Web export with COOP/COEP headers,
  boots it in headless Chrome over the DevTools protocol, drives a real keyboard session, and
  asserts first-frame title art, a clean console, and `settings.cfg` persistence across reload
  (9 checks; screenshots + JSON report land in the output directory).
- `make check` aggregates lint (Python, GDScript and GitHub Actions workflows), docs lint,
  dead-code, script layout, coverage, assets, Python tests, orphan-guarded GUT tests, and
  memory-leak verification; GitHub Actions mirrors it.
- `.githooks/pre-commit`, installed with `make install-hooks`, gates commits on unit, fuzz,
  regression, coverage, and `make check`, and refuses empty test-suite directories.
- Key commands: `make test-unit`, `make test-fuzz`, `make test-regression`, `make test`,
  `make test-python`, `make check-unit-coverage`, `make check-fuzz-coverage`,
  `make check-coverage`, `make check-leaks`, `make profile`, `make playtest`,
  `make verify-web`, `make deadcode`, `make check-assets`, `make lint`, `make lint-docs`,
  `make lint-workflows`, `make build-all`.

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
| Depth reads ambiguously | Unfair play | `(x - z)` depth keys, split foreground occlusion, DoF haze, drop-lines |
| Fixed-tick drift or frame jitter | Non-determinism / stutter | Capped steps, sub-cell glide, `CanvasGroup` caching, pooling, `make profile` |
| Runtime memory leaks or deadcode | Regressions | `make check-leaks` (live churn), `make deadcode` (file + symbol gate) |
| Coverage gate slows work | Schedule pressure | Tests alongside each function (`257/257` API, `38/38` fuzz, 100% Python) |
| GUT missing in fresh clone | Tests cannot run | `make deps`, documented gitignore |
| Web export quirks | Stretch goal slips | Isolate Web; verify exports with `make build-web` and manual checklist |
| Core/presentation coupling | Testability lost | Inward dependencies, `test_runtime_reachability.gd`, review |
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
