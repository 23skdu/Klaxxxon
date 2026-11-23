# Klaxxxon Release Notes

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
