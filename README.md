# Klaxxxon

![Klaxxxon — isometric space combat](assets/ui/klaxxxon_logo.svg)

An isometric (axonometric) space shooter inspired by Zaxxon, built with Godot 4.7.2 and GDScript.

The player pilots a ship through a 3D-looking trench: change lateral position, altitude and forward depth,
dodge walls and enemy fire, and clear waves of attackers. Rendering uses Godot's 2D pipeline with a pure
axonometric projection, while all gameplay rules live in a headless, deterministic logic core.

## Status

Phases 0–5R and Phase 7 (Performance, DoF & Motion Smoothness) are implemented: an axonometric
arcade shooter with a menu, sector selector (including the volcanic *Magma Rift* level), 8
selectable soundtracks, continuous sub-cell interpolated movement, swept-shot collision, seeded
waves with archetype-specific behavior, three authored ASCII levels, detailed vertical silo
missiles, volcano lava spouts, hazards, pickups, phoenix space-birds, per-voxel DoF cutaway
occlusion, `F12` screenshot capture, a dirty-flagged HUD/radar, overlays, settings, music and
sound effects. Desktop and Web exports are published; automated checks cover determinism,
rendered P95 frame time, leaks, deadcode, and 100% core API, fuzz-reach and Python coverage.
Manual browser audio/input sign-off and playtest tuning remain; see
[docs/roadmap.md](docs/roadmap.md) for status and [docs/release-notes.md](docs/release-notes.md)
for release details.

The game opens on a main menu backed by the high-resolution `assets/ui/klaxxxon_logo.svg`
logo, which also appears at the top of this README. Press **Enter** to launch, `L` (or `<` `>`)
to choose a starting sector (`Ion Thrust`, `Trench Run`, or `Magma Rift [Volcano]`),
`Left`/`Right` (`[`/`]` / `M` / `<` `>`) to pick from 8 soundtracks or Auto (Per-Level), and
`F12` at any time to capture a PNG screenshot (`user://screenshots/` on desktop or browser
download on Web). The menu footer shows the version and short commit SHA embedded in release
builds. See [docs/release-notes.md](docs/release-notes.md) for the 0.4.1 release notes and
controls.

## Requirements

- Godot **4.7.2-stable** on `PATH` (as `godot` or `godot4`)
- Python 3.10+ (`venv` is created automatically by `make deps-python`)
- `curl` and `unzip` (used by `make deps` to install GUT 9.7.1)

## Quick start

```bash
make deps          # install GUT into addons/gut/ (gitignored)
make deps-python   # create venv/ and install Pillow + coverage
make import        # import the Godot project
make run           # launch the game
make editor        # open the project in Godot
make lsp           # start Godot headless as a GDScript LSP on 127.0.0.1:6005
make build-all     # export Web, Linux, Windows and macOS release builds
```

Every push to `main` also builds the Web export and deploys it to GitHub Pages through
`.github/workflows/pages.yml`; the Web build injects a checksum-pinned COOP/COEP service worker.

In the demo: `A`/`D` or arrows change lane, `W`/`S` change altitude, `E`/`Q` thrust and brake,
`Space`/`J` fire, `K` drops a bomb, `M` drops a mine, `P` pauses, `R` restarts after a run,
`Esc` returns to the menu, and `F1` toggles the debug overlay. Steering steps once per press,
repeats every 6 ticks while held, buffers quick taps, and holding two axes (e.g. `D`+`W`)
steers diagonally. The HUD shows score, high score, combo, wave progress, remaining
enemies and shield/fuel gauges; PAUSED, GAME_OVER and VICTORY use full-screen overlays.

Run `make help` for the full target list. For editor integration, `opencode.jsonc` in this
directory configures OpenCode to auto-launch Godot's GDScript language server for `.gd` and
`.gdshader` files via the `opencode-godot-lsp` stdio-to-TCP bridge. `make lsp` is the direct
headless server for other LSP clients.

## Testing and verification

```bash
make test            # full GUT suite (unit + integration + fuzz + regression) with orphan guard
make test-unit       # GUT unit tests only
make test-fuzz       # deterministic property-based fuzz suite
make test-regression # seeded replay determinism suite
make test-python     # Python tooling unit tests
make check-coverage  # 100% GDScript API + fuzz-reach + Python line coverage
make check           # complete local gate (Godot, lint, docs, dead code, tests, coverage)
make ci              # alias for check, used by GitHub Actions
```

Coverage has two explicit meanings in this project:

- **GDScript core**: every public function in `scripts/core/` must have a correspondingly named GUT test
  (`test_<function>`) in `tests/unit/`; `scripts/check_coverage.py` fails the build otherwise.
- **Fuzz reach**: every core script must be preloaded and exercised by at least one seeded fuzz test in
  `tests/fuzz/`; `scripts/check_fuzz_coverage.py` enforces this at 100%.
- **Python tooling**: `coverage.py` must report 100% line coverage for `scripts/*.py` under
  `tests/python/test_scripts.py`.

The GUT post-run guard in `scripts/testing/gut_orphan_guard.gd` fails any run that leaks orphaned objects.
`make check-layout` enforces that all non-test GDScript files live under `scripts/`.
The optional pre-commit hook (`.githooks/pre-commit`, installed with `make install-hooks`) runs the unit,
fuzz and regression suites plus all 100% coverage gates before every commit.

## Selectable soundtracks

Eight distinct loopable chiptune scores ship with Klaxxxon, selectable from the main menu (`Left`/`Right`,
`[`/`]`, `M`, or clicking `<` / `>`) or left on **Auto (Per-Level)**:

| Track | ID | Title | Tempo | Waveform |
| --- | --- | --- | --- | --- |
| 1 | `score_ion_thrust` | Ion Thrust | 104 BPM | square |
| 2 | `score_trench_run` | Trench Run | 120 BPM | triangle |
| 3 | `score_ember_wall` | Ember Wall | 136 BPM | saw |
| 4 | `score_last_stand` | Last Stand | 152 BPM | sine |
| 5 | `score_nebula_drift` | Nebula Drift | 112 BPM | triangle |
| 6 | `score_hyper_trench` | Hyper Trench | 144 BPM | square |
| 7 | `score_plasma_storm` | Plasma Storm | 160 BPM | saw |
| 8 | `score_void_horizon` | Void Horizon | 96 BPM | sine |

The 16-bit mono WAV loops live in `assets/audio/score/` and are generated deterministically by
`venv/bin/python scripts/generate_scores.py` (standard library only). `SoundtrackDirector` in
`scripts/core/soundtrack_director.gd` owns the manifest, exposes `score_for(level_id)`,
`next_level_id()`, and `track_label()`, and validates that no two scores share an identity or track.
Presentation code loads the returned `track` path as an `AudioStream`; no audio nodes live in the
headless core.

## Project layout

```text
.
├── docs/              # design.md, roadmap.md, release-notes.md and web-verification.md
├── scenes/            # Godot scenes (main_menu, main, settings, spaceport)
├── assets/
│   ├── audio/score/   # eight distinct loopable WAV scores
│   ├── audio/sfx/     # synthesized combat and UI sound cues
│   └── ui/            # SVG title logo and UI art
├── scripts/
│   ├── core/          # pure, headless gameplay logic (GDScript)
│   ├── presentation/  # Node2D views and the thin GameSession adapter
│   ├── testing/       # GUT post-run orphan guard
│   ├── generate_scores.py  # deterministic per-level WAV generator
│   └── *.py           # DevOps and verification utilities
├── tests/
│   ├── unit/          # GUT unit tests for scripts/core/
│   ├── fuzz/          # seeded property-based invariants
│   ├── regression/    # seeded replay determinism
│   └── python/        # unittest suite for scripts/*.py
├── opencode.jsonc     # Godot GDScript LSP wiring for OpenCode
├── .githooks/         # optional pre-commit gate
└── .github/workflows/ # CI
```

## Development workflow

1. Read [docs/design.md](docs/design.md) for architecture and gameplay rules.
2. Pick the next item in [docs/roadmap.md](docs/roadmap.md).
3. Implement logic in `scripts/core/` with a matching GUT test; keep Node/UI code out of the core.
4. Run `make check` before opening a pull request. Optionally install the hook with `make install-hooks`.

## License

Released into the public domain under the Unlicense; see [LICENSE](LICENSE).
