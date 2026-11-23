"""Gate on 100% test coverage of the public API exposed by ``scripts/core``.

GUT unit tests are named ``test_<function>`` for the public function they
exercise.  This script compares those names with the public functions declared
by every core GDScript and fails the build when any of them is untested.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path
from typing import Iterable, Sequence

CORE_DIR = Path("scripts/core")
TEST_DIR = Path("tests/unit")

# Optional leading whitespace also accepts methods of GDScript inner classes.
# The negative lookahead keeps commented-out declarations out of the report.
FUNC_PATTERN = re.compile(
    r"^[ \t]*(?!#)(?:static[ \t]+)?func[ \t]+([A-Za-z_][A-Za-z0-9_]*)[ \t]*\(",
    re.MULTILINE,
)
TEST_PATTERN = re.compile(
    r"^[ \t]*(?!#)(?:static[ \t]+)?func[ \t]+test_([A-Za-z_][A-Za-z0-9_]*)[ \t]*\(",
    re.MULTILINE,
)


def public_functions(source: str) -> list[str]:
    """Return unique public function names from GDScript *source* in order."""
    functions: list[str] = []
    for name in FUNC_PATTERN.findall(source):
        if name.startswith("_") or name in functions:
            continue
        functions.append(name)
    return functions


def tested_functions(sources: Iterable[str]) -> set[str]:
    """Return names covered by ``func test_<name>(`` declarations."""
    tested: set[str] = set()
    for source in sources:
        tested.update(TEST_PATTERN.findall(source))
    return tested


def check(root: Path = Path(".")) -> dict[str, dict]:
    """Build a per-script coverage report for the project rooted at *root*.

    Core scripts without a ``tests/unit/test_<stem>.gd`` counterpart get a
    synthetic zero-coverage entry for all of their public functions.
    """
    core_dir = root / CORE_DIR
    results: dict[str, dict] = {}
    if not core_dir.is_dir():
        return results

    for script in sorted(core_dir.glob("*.gd")):
        if not script.is_file():
            continue
        functions = public_functions(script.read_text(encoding="utf-8"))
        test_script = root / TEST_DIR / f"test_{script.stem}.gd"
        tested: list[str] = []
        if test_script.is_file():
            tested = sorted(tested_functions([test_script.read_text(encoding="utf-8")]))

        missing = [name for name in functions if name not in tested]
        covered = len(functions) - len(missing)
        percent = 100.0 if not functions else round(100.0 * covered / len(functions), 1)
        results[script.name] = {
            "name": script.name,
            "funcs": functions,
            "tested": tested,
            "missing": missing,
            "coverage": percent,
        }

    return dict(sorted(results.items()))


def main(argv: Sequence[str] | None = None) -> int:
    """Print the coverage table and return ``1`` unless coverage is 100%."""
    parser = argparse.ArgumentParser(
        description="Fail unless every core public function has a GUT unit test.",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("."),
        help="project root containing scripts/core and tests/unit (default: %(default)s)",
    )
    args = parser.parse_args(argv)

    results = check(args.root)
    total_functions = sum(len(entry["funcs"]) for entry in results.values())
    total_missing = sum(len(entry["missing"]) for entry in results.values())
    total_covered = total_functions - total_missing
    overall = (
        100.0
        if total_functions == 0
        else round(100.0 * total_covered / total_functions, 1)
    )

    print("Core public API test coverage")
    print(f"{'Script':<30}{'Covered':>9}{'Total':>8}{'Coverage':>10}")
    print("-" * 57)
    for entry in results.values():
        count = len(entry["funcs"])
        print(
            f"{entry['name']:<30}"
            f"{count - len(entry['missing']):>9}"
            f"{count:>8}"
            f"{entry['coverage']:>9.1f}%"
        )
    print("-" * 57)
    print(f"{'OVERALL':<30}{total_covered:>9}{total_functions:>8}{overall:>9.1f}%")

    if overall < 100.0:
        print(f"FAIL: core API coverage is {overall:.1f}%; 100% is required.")
        return 1
    print("PASS: every core public API function has a unit test.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
