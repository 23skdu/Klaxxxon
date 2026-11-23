"""Gate on fuzz-test coverage of the public GDScript modules under scripts/core.

Fuzz tests are expected to load core scripts through ``scripts/core/<name>.gd``
(or ``res://scripts/core/<name>.gd``).  This script compares those references
with the core scripts present in the project and fails the build when any core
script is never used by a fuzz test.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path
from typing import Iterable, Sequence

FUZZ_DIR = Path("tests/fuzz")
CORE_DIR = Path("scripts/core")

FUZZ_PATTERN = re.compile(r"(?:res://)?scripts/core/([A-Za-z0-9_]+)\.gd")


def fuzz_references(fuzz_sources: Iterable[str]) -> set[str]:
    """Return core script stems referenced by the fuzz *sources*."""
    return {name for source in fuzz_sources for name in FUZZ_PATTERN.findall(source)}


def check(root: Path = Path(".")) -> dict[str, dict]:
    """Build a per-script fuzz coverage report for the project rooted at *root*."""
    core_dir = root / CORE_DIR
    if not core_dir.is_dir():
        return {}

    fuzz_files: dict[str, list[str]] = {}
    fuzz_dir = root / FUZZ_DIR
    for fuzz_script in sorted(fuzz_dir.glob("*.gd")):
        if not fuzz_script.is_file():
            continue
        try:
            source = fuzz_script.read_text(encoding="utf-8")
        except OSError:
            continue
        for name in sorted(fuzz_references([source])):
            fuzz_files.setdefault(name, []).append(fuzz_script.name)

    results: dict[str, dict] = {}
    for script in sorted(core_dir.glob("*.gd")):
        if not script.is_file():
            continue
        referencing = sorted(fuzz_files.get(script.stem, []))
        results[script.name] = {
            "name": script.name,
            "referenced": bool(referencing),
            "fuzz_files": referencing,
            "coverage": 100.0 if referencing else 0.0,
        }

    return dict(sorted(results.items()))


def main(argv: Sequence[str] | None = None) -> int:
    """Print the fuzz coverage table and return ``1`` unless coverage is 100%."""
    parser = argparse.ArgumentParser(
        description="Fail unless every core script is referenced by a fuzz test.",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("."),
        help="project root containing scripts/core and tests/fuzz (default: %(default)s)",
    )
    args = parser.parse_args(argv)

    results = check(args.root)
    total = len(results)
    referenced = sum(1 for entry in results.values() if entry["referenced"])
    overall = 100.0 if total == 0 else round(100.0 * referenced / total, 1)

    print("Core script fuzz test coverage")
    print(f"{'Script':<30}{'Fuzz files':>11}{'Coverage':>10}")
    print("-" * 51)
    for entry in results.values():
        print(
            f"{entry['name']:<30}"
            f"{len(entry['fuzz_files']):>11}"
            f"{entry['coverage']:>9.1f}%"
        )
    print("-" * 51)
    print(f"{'OVERALL':<30}{referenced:>11}{overall:>9.1f}%")

    if overall < 100.0:
        print(f"FAIL: core fuzz coverage is {overall:.1f}%; 100% is required.")
        return 1
    print("PASS: every core script is referenced by at least one fuzz test.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
