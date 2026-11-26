# Klaxxxon Release Notes

## 0.4.2 (2026-11-26)

Klaxxxon 0.4.2 is a release-hardening cut: CI is green again, the desktop build now
launches and the Web build is verified on the deployed Pages artifact, and the tuning
loop has real data behind it.

### 0.4.2 highlights

- **CI repaired:** the workflow had been disabled since 2026-11-23 and every run failed on
  an invalid `env` context in a job name. CI now runs `make check` on every push/PR and
  passes; `actionlint` is wired into `make lint` (and `make check`) so this class of
  breakage is caught locally.
- **Desktop smoke gate:** `make smoke-linux` exports the Linux build and runs it headless
  for 120 frames, failing on non-zero exit or `SCRIPT ERROR`.
- **Automated Web verification:** `make verify-web` (headless Chrome over the DevTools
  protocol) serves the export with COOP/COEP headers, drives a full keyboard session, and
  fingerprints `settings.cfg` across a reload — 9/9 checks, 0 console errors, both locally
  and against `https://23skdu.github.io/Klaxxxon/`.
- **Input-order fix:** all eight transition handlers now mark the event handled *before*
  `change_scene_to_file()`, eliminating `!is_inside_tree()` on every Web scene change
  (found by the new harness).
- **Store robustness:** `SaveDataStore` and `SettingsStore` create their parent directory on
  save, so crash-safe writes work on a fresh machine (CI's `/tmp/opencode` was missing).
- **Tooling robustness:** `remove_bg.py` accepts `--color -1,0,0` on Python < 3.15.
- **Tuning passes 1–2:** wave progression bug fixed; fuel recovery 6 → 2/s, enemy shot speed
  10 → 7 cells/s, wave drift 3.0 → 1.2 cells/s, plus predictive bot dodging — combat
  profile 0/36 → 33/36 victories. Fuel remains non-binding (floor 95–97/100), so the next
  lever is thrust cost/recovery and needs human playtest data.
- **Seeded playtest tooling:** `make playtest` drives deterministic rush/combat bots through
  all three levels and reports victory rate, fuel floor/end, damage causes and wave clears.

### 0.4.2 known limitations

- Web audio unlock, gamepad, result-overlay restart and visual accessibility still need the
  human sign-off recorded in `docs/web-verification.md`.
- Extended human playtest is still needed to finalize fuel economy and late-wave difficulty.

## 0.4.1 (2026-11-26)

Klaxxxon 0.4.1 closes the gaps found by a fresh design-vs-build gap analysis: exact
camera-ray Depth-of-Field sorting, readable altitude everywhere, calmer and diagonal
steering, a wider navigable field, and the missing end-of-run results overlay.

### 0.4.1 highlights

- **Exact Depth-of-Field depth:** `IsoProjection.DEPTH_ALTITUDE_WEIGHT` is now derived from
  the tile constants (`2 * 16 / 24 = 4/3`) instead of `1.0`, removing every painter-order tie
  between airborne cells and adjacent ground/wall cells; the foreground X-ray cutaway fades by
  distance to each voxel's full screen-space cube rect so tall tower edges no longer stay
  opaque over the fighter.
- **Fixed height visualizations:** the fighter now draws a bright altitude drop-line with one
  pip per climbed step plus a `LOW/MID/HIGH` badge at its ground reticle, entity tethers are
  stronger, and the radar encodes altitude with 1–3 pips beside every blip and the player
  marker (no longer color-only).
- **Improved controls:** held steering repeats every 6 ticks (10 cells/s) instead of every
  frame (60 cells/s), the first press is immediate, sub-frame taps are buffered, and holding
  two axes steers diagonally via round-robin alternation.
- **Wider field:** all three authored levels trim rim walls to 2 columns (12 usable lanes
  instead of ~8) with spawn, goal, and internal geometry unchanged; wave lanes and floor lane
  guides widened to match.
- **Results overlay fix:** natural death and victory now surface the GAME_OVER / VICTORY
  overlay from the `run_end` event instead of leaving a frozen trench.
- **Verification:** full GUT suite green (391 tests), 100% core API / fuzz-reach / Python
  coverage, zero orphans, zero leaks, zero deadcode, and live Godot captures inspected for
  cruise, high-altitude, cutaway, and game-over states.
- **Seeded playtest telemetry & tuning passes:** added `make playtest`
  (`scripts/playtest_telemetry.gd`) driving deterministic rush/combat bots through all three
  levels. Telemetry exposed and locked a wave-progression bug (clear bonus re-awarded every
  tick, waves never advanced) and drove two tuning passes: fuel recovery 6 → 2/s, enemy shot
  speed 10 → 7 cells/s, wave drift 3.0 → 1.2 cells/s, plus predictive bot dodging — which took
  the combat profile from 0/36 to 33/36 victories with damage down ≈ 4×.
- **Automated Web verification:** added `make verify-web` (`scripts/web_verify.mjs`), a
  headless-Chrome DevTools harness that serves the export with COOP/COEP headers, drives a real
  keyboard session, and fingerprints `settings.cfg` across a reload — 9/9 checks, 0 console
  errors. It caught (and now guards) a real bug: all eight transition handlers called
  `change_scene_to_file()` before `set_input_as_handled()`, logging `!is_inside_tree()` on every
  Web scene change.

### 0.4.1 known limitations

- Web audio unlock, gamepad, result-overlay restart and visual accessibility still need the
  human sign-off recorded in `docs/web-verification.md`; build/serve, console, keyboard and
  settings persistence are machine-verified by `make verify-web`.
- Extended playtest data is still needed to finalize late-wave difficulty curves and fuel economy.

## 0.4.0 (2026-11-25)

Klaxxxon 0.4.0 overhauls isometric Depth-of-Field and fighter visibility, upgrades vertical
silo missiles into detailed rockets, adds a third volcanic level (`level_03` *Magma Rift*)
with erupting lava spouts, and adds `F12` in-game screenshot capture across every screen.

### 0.4 highlights

- **Fixed Depth-of-Field & unobstructed fighter:** Switched `IsoProjection.depth_key()` to true
  isometric voxel depth `(x - z) + y`, rendered walls per-voxel in `BattlefieldView` with deep
  X-ray glass cutaway (`0.08` fill alpha) plus a tactical locator ring when occluded, cleared
  overhanging launch ceilings in `level_01`/`level_02`, set a deep-space viewport clear color
  and far-horizon isometric skyline, and boosted fighter figure-ground contrast.
- **Detailed vertical missiles:** Silo missiles now render as upright metallic-white rockets
  with red warhead nosecones, dark-steel stabilizer fins, hazard bands, animated flame plumes,
  and trailing launch smoke rising from armored floor launch pads.
- **Volcanic level (`level_03` *Magma Rift*):** Added the `V` volcano glyph in `LevelParser`
  and `HazardDirector`, a volcanic obsidian/magma visual theme in `TrenchView`/`BattlefieldView`,
  conical ground volcanoes that erupt molten `+y` lava spouts (`kind = "lava_spout"`), and a
  main-menu Sector picker (`L` or `<` / `>`) to launch directly into any sector.
- **In-game screenshot capture (`F12` / `Print`):** Added pure-logic `ScreenshotNamer` plus
  `ScreenshotCapture` wired across Main Menu, Settings, SpacePort, and Gameplay — saving
  timestamped PNGs to `user://screenshots/` on desktop (or downloading PNGs on Web) with
  on-screen filename confirmation.
- **Verification gates:** 390 GUT tests (69,234 asserts, 0 orphans), 257/257 public core API
  functions (100%), 38/38 core scripts fuzzed (100%), 100% Python line coverage, zero leaks,
  zero deadcode, rendered P95 `4.883 ms`, and live rendered screenshots visually inspected for
  menu, trench, and volcano levels.

### 0.4 known limitations

- Web audio and input still require the human browser/gamepad sign-off recorded in
  `docs/web-verification.md`.
- Extended playtest data is still needed to finalize late-wave difficulty curves and fuel economy.

## 0.3.0 (2026-11-25)

Klaxxxon 0.3.0 completes Phase 7 (Performance, Depth-of-Field & Motion Smoothness), introduces
ground-based upward-firing missile silos, expands the soundtrack roster to 8 selectable scores,
and hardens memory-leak, deadcode, and GDScript 4.7.2 verification gates.

### 0.3 highlights

- **Depth-of-Field & 3D occlusion:** Fixed `IsoProjection.depth_key()` (`x - z`) to match `+z`
  up-right travel, rebuilt walls into altitude-faithful towers and elevated `^` overpasses split
  around `ShipView` (`z_index = 2 / 3 / 4`), added focal-plane DoF haze, smart foreground occlusion
  fade, airborne altitude drop-lines, far-to-near horizon haze, and full-viewport parallax stars.
- **Missile silos & smoother wall recovery:** Added ground-level (`y = 0`) `S` missile silos that
  launch vertical `+y` hazard missiles, widened the first-wall approach corridor, buffered lateral
  steering across auto-forward ticks, and added pushback recovery on forward wall hits.
- **8 selectable soundtracks:** Added 4 new deterministic WAV scores (`Nebula Drift`,
  `Hyper Trench`, `Plasma Storm`, `Void Horizon`) with seamless loop imports and a persisted main
  menu soundtrack picker (`Left`/`Right`, `[`/`]`, `M`, gamepad shoulders, or clickable `<` / `>`).
- **Smooth motion & Godot 4.7.2 performance:** Added continuous sub-cell forward glide for ship and
  enemies without altering integer logic or `ReplayHash`, `CanvasGroup` static trench caching,
  dirty-flagged HUD/radar rendering, pooled `Projectile` and render dictionaries, and a live
  rendered P95 frame-time gate (`make profile`, P95 < 16.67 ms).
- **Zero leaks, zero deadcode & clean diagnostics:** Fixed editor dialog and scene teardown leaks,
  coalesced per-frame SFX playback, tightened `make check-leaks` under live gameplay churn,
  enforced symbol-level deadcode checks, and resolved all GDScript compiler warnings.
- **Verification gates:** 383 GUT tests (100% pass, 0 orphans), 253/253 public core API functions
  (100%), 37/37 core scripts reached by fuzz tests (100%), 100% Python script line coverage, zero
  runtime leaks, rendered P95 ~1.0 ms, and Web/Linux/Windows/macOS release exports.

### 0.3 known limitations

- Web audio and input still require the human browser/gamepad sign-off recorded in
  `docs/web-verification.md`.
- Extended playtest data is still needed to finalize late-wave difficulty curves and fuel economy.

## 0.2.0 (2026-11-23)

Klaxxxon 0.2.0 completes the runtime integration pass and the first content pass for the
between-level space zone.

### 0.2 highlights

- Space-zone enemies now use seeded archetype descriptors with deterministic lanes, altitudes,
  depths, swoop speed, dive fire intervals, HP, score and the `extra_fuel` perk. Defeated birds
  are retired from the zone and counted in the completion event.
- Space-birds are now animated phoenixes: layered flapping wings, tail plumes, crest and beak.
  Their mouth shots appear as arcing fireballs, and reduced-motion mode freezes the wing flap.
- Runtime wiring is complete for hazards, pickups, archetype movement and firing patterns,
  gamepad/remapped input, per-level music, accessibility settings and the unified depth-sorted
  render list.
- Verification gates are green: 373 GUT tests, 247/247 public core API functions, 37/37 core
  scripts reached by fuzz tests, 100% Python script line coverage, zero orphans, no memory leaks,
  and Web/Linux/Windows/macOS export builds.

### 0.2 known limitations

- Web audio and input still require the human browser/gamepad sign-off recorded in
  `docs/web-verification.md`.
- The bundled chiptune scores remain generated placeholders, and difficulty tuning needs real
  playtest data.

## 0.1.0 (2026-11-23)

This section records the 0.1.0 release as shipped; see 0.2.0 above for current status.
Klaxxxon 0.1.0 is a playable axonometric arcade systems demo. It packages the deterministic
GDScript logic core with the menu, HUD, settings screen, audio cues and desktop/Web exports.

### Highlights

- Two wider authored ASCII trench layouts with alternate routes, hazards, pickups and seeded
  waves; the view scrolls from the upper right toward the lower left.
- Arcade front end: a raster-backed main menu launch scene, settings screen, SpacePort upgrades,
  HUD, compact radar and PAUSED/GAME_OVER/VICTORY overlays.
- Four generated chiptune scores plus typed event captions; the settings model covers volumes,
  color palettes, reduced motion, captions, assist speed and UI scaling.
- Deterministic fixed-tick simulation with replay hashing, seeded regression tests and a
  100% public-API/fuzz-reach/Python-line coverage gate.
- Desktop exports for Linux, Windows and macOS, plus a Web build deployed from `main` through
  GitHub Pages with a COOP/COEP-compatible service worker.

### Controls

| Action | Keyboard |
| --- | --- |
| Move left/right | `A`/`D` or arrow keys |
| Climb/dive | `W`/`S` or up/down arrows |
| Thrust/brake | `E`/`Q` |
| Fire | `Space` or `J` |
| Drop bomb | `K` |
| Pause | `P` |
| Restart after a run | `R` |
| Return to menu | `Esc` |
| Toggle debug overlay | `F1` |
| Open settings from the menu | `S` |
| Launch from the menu | `Enter` |

### Build and verification

```bash
make deps
make deps-python
make check
make build-all
```

`make check` mirrors CI and runs lint, dead-code, layout, asset, Python, unit, fuzz, regression
and orphan checks. The main menu displays the version and short commit SHA from the generated
`build_info.json` file; release builds embed that file through the export presets.

### Known limitations

- Phase 5 runtime integration is still in progress: hazard/pickup visuals, archetype-specific
  enemy behavior, space-bird encounters and rebindable/gamepad input remain tracked in
  `docs/roadmap.md`.
- Some accessibility settings are modeled but not yet applied visually or to input handling.
- The bundled scores are small generated chiptune placeholders rather than final compositions.
- Web audio and input should be verified manually in the target browser; the build is gated
  on export success and service-worker checksum validation, not automated browser testing.
