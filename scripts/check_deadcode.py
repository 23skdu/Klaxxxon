"""Report GDScript files that no project file appears to reference.

The scan deliberately ignores vendor/build directories and treats a file as
referenced when its stem or its path appears anywhere in project metadata,
scenes, GDScript sources, docs, CI configuration, or helper scripts.  A GUT
test file directly below any ``tests/`` subdirectory (``tests/unit``,
``tests/integration``, ``tests/fuzz``, ``tests/regression``, ...) is also
treated as referenced when that test directory appears in the project
references or when ``test_<stem>.gd`` has a matching
``scripts/core/<stem>.gd`` script.
"""

from __future__ import annotations

import argparse
import os
from pathlib import Path
from typing import Iterable, Sequence

EXCLUDED_DIRS = frozenset({"addons", ".godot", "build", "venv", ".git"})
TESTS_DIR = Path("tests")


def gd_files(root: Path = Path(".")) -> list[Path]:
    """Return sorted ``*.gd`` files below *root*, skipping vendor directories."""
    found: list[Path] = []
    for current, dirnames, filenames in os.walk(root):
        dirnames[:] = [name for name in dirnames if name not in EXCLUDED_DIRS]
        for filename in filenames:
            if filename.endswith(".gd"):
                found.append(Path(current) / filename)
    return sorted(found)


def collect_references(root: Path = Path(".")) -> str:
    """Concatenate text from all files that may reference GDScript sources."""
    paths: list[Path] = [
        root / "project.godot",
        root / "README.md",
        root / "Makefile",
    ]
    paths.extend(root.glob("**/*.tscn"))
    paths.extend(root.glob("**/*.gd"))
    paths.extend(root.glob("docs/**/*.md"))
    paths.extend(root.glob(".github/**/*"))
    paths.extend(root.glob("scripts/*.sh"))
    paths.extend(root.glob("scripts/*.py"))

    chunks: list[str] = []
    for path in paths:
        if not path.is_file():
            continue
        if any(part in EXCLUDED_DIRS for part in path.parts):
            continue
        try:
            chunks.append(path.read_text(encoding="utf-8", errors="replace"))
        except OSError:
            continue
    return "\n".join(chunks)


def _test_directory(path: Path) -> str | None:
    """Return the immediate ``tests/`` subdirectory containing *path*, if any."""
    if path.parent.parent.name == TESTS_DIR.name:
        return path.parent.name
    return None


def _has_matching_core_script(path: Path) -> bool:
    """Return ``True`` when ``test_X.gd`` has a matching core script ``X.gd``."""
    core_name = path.stem.removeprefix("test_")
    if not core_name or core_name == path.stem:
        return False
    core_script = path.parent.parent.parent / "scripts" / "core" / f"{core_name}.gd"
    return core_script.is_file()


def _is_referenced(path: Path, references: str) -> bool:
    """Return ``True`` when a source file is used by the project."""
    if path.stem in references or str(path) in references:
        return True
    test_directory = _test_directory(path)
    if test_directory is None:
        return False
    return (
        str(TESTS_DIR / test_directory) in references
        or _has_matching_core_script(path)
    )


def find_unreferenced(files: Iterable[Path], references: str) -> list[Path]:
    """Return the files that nothing in the project appears to reference."""
    return sorted(path for path in files if not _is_referenced(path, references))


def main(argv: Sequence[str] | None = None) -> int:
    """Print the dead-code report and return ``1`` if any file is unreferenced."""
    parser = argparse.ArgumentParser(
        description="Fail when a GDScript file is not referenced by project files.",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("."),
        help="project root to scan (default: %(default)s)",
    )
    args = parser.parse_args(argv)

    files = gd_files(args.root)
    references = collect_references(args.root)
    unreferenced = find_unreferenced(files, references)
    if unreferenced:
        print(f"FAIL: {len(unreferenced)} unreferenced GDScript file(s):")
        for path in unreferenced:
            print(f"  - {path}")
        return 1

    print(f"PASS: all {len(files)} GDScript file(s) are referenced.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
