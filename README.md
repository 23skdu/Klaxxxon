# Klaxxxon

An isometric (axonometric) space shooter inspired by Zaxxon, built with Godot 4.7.2 and GDScript.

The player pilots a ship through a 3D-looking trench: change lateral position, altitude and forward depth,
dodge walls and enemy fire, and clear waves of attackers. Rendering uses Godot's 2D pipeline with a pure
axonometric projection, while all gameplay rules live in a headless, deterministic logic core.

## Status

Phase 0 (Foundation) is in progress. The repository currently contains the tested logic kernel,
four distinct per-level placeholder sound scores, DevOps tooling and the living design/roadmap
documents. It is not yet a playable game; see [docs/roadmap.md](docs/roadmap.md) for the plan.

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
```

Run `make help` for the full target list. For editor integration, `opencode.jsonc` in this
directory configures OpenCode to auto-launch Godot's GDScript language server for `.gd` and
`.gdshader` files via the `opencode-godot-lsp` stdio-to-TCP bridge. `make lsp` is the direct
headless server for other LSP clients.

## Testing and verification

```bash
make test            # full GUT suite (unit + other suites) with orphan guard
make test-unit       # GUT unit tests only
make test-python     # Python tooling unit tests
make check-coverage  # 100% GDScript public-API gate + 100% Python line coverage
make check           # complete local gate (Godot, lint, docs, dead code, tests, coverage)
make ci              # alias for check, used by GitHub Actions
```

Coverage has two explicit meanings in this project:

- **GDScript core**: every public function in `scripts/core/` must have a correspondingly named GUT test
  (`test_<function>`) in `tests/unit/`; `scripts/check_coverage.py` fails the build otherwise.
- **Python tooling**: `coverage.py` must report 100% line coverage for `scripts/*.py` under
  `tests/python/test_scripts.py`.

The GUT post-run guard in `scripts/testing/gut_orphan_guard.gd` fails any run that leaks orphaned objects.
`make check-layout` enforces that all non-test GDScript files live under `scripts/`.

## Per-level sound scores

Each of the four planned levels has its own distinct music loop, so the soundtrack changes as the
player advances:

| Level | Score | Tempo | Waveform |
| --- | --- | --- | --- |
| 1 | `score_ion_thrust` | 104 BPM | square |
| 2 | `score_trench_run` | 120 BPM | triangle |
| 3 | `score_ember_wall` | 136 BPM | saw |
| 4 | `score_last_stand` | 152 BPM | sine |

The 16-bit mono WAV loops live in `assets/audio/score/` and are generated deterministically by
`venv/bin/python scripts/generate_scores.py` (standard library only). `SoundtrackDirector` in
`scripts/core/soundtrack_director.gd` owns the manifest, exposes `score_for(level_id)`, and
validates that no two levels share a score identity or track. Presentation code loads the
returned `track` path as an `AudioStream`; no audio nodes live in the headless core. The tracks
are intentionally small placeholder chiptunes, not final compositions.

## Project layout

```text
.
├── docs/              # design.md and roadmap.md
├── scenes/            # Godot scenes (main.tscn placeholder for Phase 0)
├── assets/
│   ├── audio/score/   # four distinct per-level WAV loops
│   └── sprites/       # art assets (empty in Phase 0)
├── scripts/
│   ├── core/          # pure, headless gameplay logic (GDScript)
│   ├── testing/       # GUT post-run orphan guard
│   ├── generate_scores.py  # deterministic per-level WAV generator
│   └── *.py           # DevOps and verification utilities
├── tests/
│   ├── unit/          # GUT unit tests for scripts/core/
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
