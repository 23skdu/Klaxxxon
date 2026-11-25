"""Generate distinct placeholder chiptune score loops for Klaxxxon levels.

Each planned level gets its own short, seamlessly loopable WAV file.  The
scores are synthesized from small note lists with Python's standard library so
that the assets can be regenerated deterministically without any dependencies.
"""

from __future__ import annotations

import argparse
import math
import struct
import wave
from pathlib import Path
from typing import Sequence

DEFAULT_OUTPUT_DIR = Path("assets/audio/score")
SAMPLE_RATE = 22050
MAX_NOTES = 16
WAVEFORMS = ("square", "triangle", "saw", "sine")
SEMITONES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

SCORES: dict[str, dict] = {
    "level_01": {
        "tempo": 104,
        "notes": [
            "A4", "C5", "E5", "A5", "G5", "E5",
            "C5", "REST", "A4", "C5", "E5", "REST",
        ],
        "waveform": "square",
    },
    "level_02": {
        "tempo": 120,
        "notes": [
            "D4", "F4", "A4", "D5", "C5", "A4",
            "F4", "REST", "E4", "G4", "B4", "REST",
        ],
        "waveform": "triangle",
    },
    "level_03": {
        "tempo": 136,
        "notes": [
            "E4", "G#4", "B4", "E5", "D#5", "B4",
            "G#4", "REST", "F#4", "A#4", "C#5", "REST",
        ],
        "waveform": "saw",
    },
    "level_04": {
        "tempo": 152,
        "notes": [
            "C5", "REST", "G4", "C5", "D#5", "G5",
            "F5", "D#5", "C5", "REST", "G4", "REST",
        ],
        "waveform": "sine",
    },
    "level_05": {
        "tempo": 112,
        "notes": [
            "G4", "B4", "D5", "G5", "F#5", "D5",
            "B4", "REST", "A4", "C5", "E5", "REST",
        ],
        "waveform": "triangle",
    },
    "level_06": {
        "tempo": 144,
        "notes": [
            "C5", "E5", "G5", "C6", "B5", "G5", "E5",
            "G5", "A4", "C5", "E5", "A5", "G5", "REST",
        ],
        "waveform": "square",
    },
    "level_07": {
        "tempo": 160,
        "notes": [
            "F4", "A4", "C5", "F5", "E5", "C5", "A4", "F4",
            "G4", "B4", "D5", "G5", "F5", "D5", "B4", "REST",
        ],
        "waveform": "saw",
    },
    "level_08": {
        "tempo": 96,
        "notes": [
            "D4", "A4", "F4", "C5", "A4", "E5",
            "D5", "REST", "C4", "G4", "E4", "REST",
        ],
        "waveform": "sine",
    },
}


def note_frequency(name: str) -> float:
    """Return the equal-temperament frequency of a note such as ``"C#5"``.

    ``"REST"`` maps to ``0.0`` (silence); malformed names raise ``ValueError``.
    """
    if name == "REST":
        return 0.0
    if not name:
        raise ValueError("invalid note name: empty string")

    letter = name[0].upper()
    if letter not in SEMITONES:
        raise ValueError(f"invalid note name: {name!r}")

    suffix = name[1:]
    semitone = SEMITONES[letter]
    if suffix.startswith("#"):
        semitone += 1
        suffix = suffix[1:]
    if not suffix.isdigit():
        raise ValueError(f"invalid note name: {name!r}")

    midi = (int(suffix) + 1) * 12 + semitone
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def render_score(
    tempo: int,
    notes: list[str],
    sample_rate: int = SAMPLE_RATE,
    waveform: str = "square",
) -> bytes:
    """Render one note-per-beat loop as 16-bit mono PCM bytes.

    At most ``MAX_NOTES`` notes are rendered; longer lists are truncated so
    every loop stays short.  A tiny attack/release ramp keeps notes from
    clicking, and rests are rendered as exact silence.
    """
    if waveform not in WAVEFORMS:
        raise ValueError(f"unknown waveform: {waveform!r}")
    if tempo <= 0:
        raise ValueError("tempo must be positive")
    if sample_rate <= 0:
        raise ValueError("sample_rate must be positive")
    if not notes:
        raise ValueError("notes must not be empty")

    beat_samples = max(1, int(sample_rate * 60 / tempo))
    fade_samples = max(1, int(sample_rate * 0.01))
    pcm = bytearray()
    for note in notes[:MAX_NOTES]:
        frequency = note_frequency(note)
        for index in range(beat_samples):
            if frequency == 0.0:
                value = 0.0
            else:
                phase = (frequency * index / sample_rate) % 1.0
                if waveform == "square":
                    value = 1.0 if phase < 0.5 else -1.0
                elif waveform == "triangle":
                    value = 4.0 * abs(phase - 0.5) - 1.0
                elif waveform == "saw":
                    value = 2.0 * phase - 1.0
                else:
                    value = math.sin(2.0 * math.pi * phase)
            gain = max(0.0, min(1.0, index / fade_samples, (beat_samples - 1 - index) / fade_samples))
            pcm.extend(struct.pack("<h", int(value * gain * 0.25 * 32767)))
    return bytes(pcm)


def write_wav(path: Path, pcm: bytes, sample_rate: int) -> None:
    """Write *pcm* as a valid 16-bit mono WAV, creating parent directories."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(sample_rate)
        output.writeframes(pcm)


def generate_all(output_dir: Path = DEFAULT_OUTPUT_DIR) -> list[Path]:
    """Render and write every score in :data:`SCORES`, returning sorted paths."""
    written = []
    for level_id, score in SCORES.items():
        pcm = render_score(
            score["tempo"], score["notes"], sample_rate=SAMPLE_RATE,
            waveform=score["waveform"],
        )
        path = output_dir / f"{level_id}_score.wav"
        write_wav(path, pcm, SAMPLE_RATE)
        written.append(path)
    return sorted(written)


def main(argv: Sequence[str] | None = None) -> int:
    """Run the score generator command line interface."""
    parser = argparse.ArgumentParser(
        description="Generate the placeholder chiptune loops for Klaxxxon.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_DIR,
        help="directory for the generated WAV files (default: %(default)s)",
    )
    args = parser.parse_args(argv)

    paths = generate_all(args.output)
    for path in paths:
        print(f"Generated {path}")
    print(f"Generated {len(paths)} score loop(s) in '{args.output}'.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
