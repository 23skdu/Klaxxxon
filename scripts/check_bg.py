"""Verify that sprite images carry an alpha channel.

The project expects every sprite to be authored on a transparent background so
that runtime tinting and layering work consistently.  This module provides the
checks used by ``make check-assets`` as well as reusable library functions.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Sequence

from PIL import Image, UnidentifiedImageError

DEFAULT_ROOT = Path("assets/sprites")
IMAGE_SUFFIXES = (".png",)


def iter_images(root: Path) -> list[Path]:
    """Return sorted image files found recursively below *root*.

    An empty list is returned when *root* does not exist or is not a directory,
    which keeps the asset check harmless on projects without sprites yet.
    """
    if not root.is_dir():
        return []
    return sorted(
        path
        for path in root.rglob("*")
        if path.is_file() and path.suffix.lower() in IMAGE_SUFFIXES
    )


def has_alpha(path: Path) -> bool:
    """Return ``True`` when *path* is an image with usable transparency."""
    try:
        with Image.open(path) as image:
            return "A" in image.mode or "transparency" in image.info
    except (UnidentifiedImageError, OSError):
        return False


def check_directory(root: Path) -> list[Path]:
    """Return every image below *root* that lacks an alpha channel."""
    return [path for path in iter_images(root) if not has_alpha(path)]


def main(argv: Sequence[str] | None = None) -> int:
    """Run the command line asset check and return a process exit code."""
    parser = argparse.ArgumentParser(
        description="Fail when any sprite image has no alpha channel.",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=DEFAULT_ROOT,
        help="directory to scan recursively (default: %(default)s)",
    )
    args = parser.parse_args(argv)

    if not args.root.is_dir():
        print(f"NOTE: sprite directory '{args.root}' does not exist; nothing to check.")
        return 0

    offenders = check_directory(args.root)
    if offenders:
        print(f"FAIL: {len(offenders)} image(s) have no alpha channel:")
        for path in offenders:
            print(f"  - {path}")
        return 1

    print(f"PASS: all images under '{args.root}' have an alpha channel.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
