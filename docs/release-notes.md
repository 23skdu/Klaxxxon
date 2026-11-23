# Klaxxxon Release Notes

## 0.1.0 (2026-11-23)

Klaxxxon 0.1.0 is a playable axonometric arcade systems demo. It packages the deterministic
GDScript logic core with the menu, HUD, settings screen, audio cues and desktop/Web exports.

### Highlights

- Two authored ASCII trench layouts with alternate routes, hazards, pickups and seeded waves.
- Arcade front end: BOOT splash, SVG-backed main menu, settings screen, HUD, radar and
  PAUSED/GAME_OVER/VICTORY overlays.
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
| Toggle debug overlay | `F3` |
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

- Phase 5 visual polish, enemy/bomb/mine views, archetype-specific firing patterns, space-bird
  encounters and SFX playback are still in progress; see `docs/roadmap.md` for current status.
- Some accessibility settings are modeled but not yet applied visually or to input handling.
- The bundled scores are small generated chiptune placeholders rather than final compositions.
- Web audio and input should be verified manually in the target browser; the build is gated
  on export success and service-worker checksum validation, not automated browser testing.
