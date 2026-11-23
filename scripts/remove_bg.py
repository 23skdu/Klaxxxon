"""Remove a solid-color background from an image.

Used as an offline cleanup helper for sprites that were exported without a
transparent background.  Pixels whose channels are all within *tolerance* of
*color* become fully transparent; every other pixel is preserved unchanged.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Sequence

from PIL import Image

DEFAULT_COLOR = (0, 0, 0)
DEFAULT_TOLERANCE = 10


def _parse_color(value: str) -> tuple[int, int, int]:
    """Parse and validate a comma separated ``R,G,B`` command line value."""
    parts = value.split(",")
    if len(parts) != 3:
        raise ValueError("color must contain exactly three comma-separated channels")
    try:
        red, green, blue = (int(part.strip()) for part in parts)
    except ValueError as exc:
        raise ValueError("color channels must be integers") from exc
    if any(channel < 0 or channel > 255 for channel in (red, green, blue)):
        raise ValueError("color channels must be between 0 and 255")
    return red, green, blue


def remove_background(
    source: Path,
    destination: Path,
    color: tuple[int, int, int] = DEFAULT_COLOR,
    tolerance: int = DEFAULT_TOLERANCE,
) -> bool:
    """Write *source* to *destination* with matching pixels made transparent.

    Raises ``FileNotFoundError`` when *source* cannot be opened and
    ``ValueError`` when *tolerance* is negative.  Returns ``True`` on success.
    """
    if tolerance < 0:
        raise ValueError("tolerance must be non-negative")

    with Image.open(source) as image:
        rgba = image.convert("RGBA")

    pixels = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            red, green, blue, _alpha = pixels[x, y]
            delta = max(
                abs(red - color[0]),
                abs(green - color[1]),
                abs(blue - color[2]),
            )
            if delta <= tolerance:
                pixels[x, y] = (red, green, blue, 0)

    destination.parent.mkdir(parents=True, exist_ok=True)
    rgba.save(destination)
    return True


def main(argv: Sequence[str] | None = None) -> int:
    """Run the command line background remover and return an exit code."""
    parser = argparse.ArgumentParser(
        description="Replace a solid-color image background with transparency.",
    )
    parser.add_argument("--input", "-i", type=Path, required=True, help="source image")
    parser.add_argument(
        "--output", "-o", type=Path, required=True, help="destination PNG image"
    )
    parser.add_argument(
        "--color",
        default="0,0,0",
        help="comma separated background color R,G,B (default: %(default)s)",
    )
    parser.add_argument(
        "--tolerance",
        type=int,
        default=DEFAULT_TOLERANCE,
        help="maximum per-channel delta to remove (default: %(default)s)",
    )
    args = parser.parse_args(argv)

    color = _parse_color(args.color)
    remove_background(args.input, args.output, color, args.tolerance)
    print(f"Removed background from '{args.input}' -> '{args.output}'.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
