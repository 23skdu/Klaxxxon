"""Unit tests for the Python utility scripts under ``scripts/``.

The scripts are intentionally stand-alone (no package imports), so they are
loaded by file path.  Every public function, CLI success/failure path and
``__main__`` guard is exercised here.
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import os
import runpy
import tempfile
import unittest
import wave
from pathlib import Path
from types import ModuleType
from typing import Any
from unittest.mock import patch

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DIR = REPO_ROOT / "scripts"


def _load_script(name: str, filename: str) -> ModuleType:
    """Load a stand-alone script by file path without requiring a package."""
    path = SCRIPTS_DIR / filename
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load Python script: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


check_bg = _load_script("klaxxxon_check_bg", "check_bg.py")
remove_bg = _load_script("klaxxxon_remove_bg", "remove_bg.py")
check_coverage = _load_script("klaxxxon_check_coverage", "check_coverage.py")
check_deadcode = _load_script("klaxxxon_check_deadcode", "check_deadcode.py")
check_fuzz_coverage = _load_script(
    "klaxxxon_check_fuzz_coverage", "check_fuzz_coverage.py"
)
generate_scores = _load_script("klaxxxon_generate_scores", "generate_scores.py")


def _save_png(path: Path, image: Image.Image) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path)
    return path


class ScriptTestCase(unittest.TestCase):
    """Common fixture helpers for the script test classes."""

    def setUp(self) -> None:
        self._temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self._temporary.cleanup)
        self.root = Path(self._temporary.name)

    def run_entry_point(self, filename: str, *argv: str) -> int:
        """Execute a script as ``__main__`` and return its exit code."""
        with patch("sys.argv", [filename, *argv]), contextlib.redirect_stdout(
            io.StringIO()
        ):
            with self.assertRaises(SystemExit) as caught:
                runpy.run_path(str(SCRIPTS_DIR / filename), run_name="__main__")
        return int(caught.exception.code or 0)


class CheckBackgroundTests(ScriptTestCase):
    def test_iter_images_finds_sorted_images_recursively_and_ignores_other_files(
        self,
    ) -> None:
        _save_png(self.root / "z.png", Image.new("RGBA", (2, 2)))
        _save_png(self.root / "nested" / "a.png", Image.new("RGBA", (2, 2)))
        _save_png(self.root / "nested" / "UPPER.PNG", Image.new("RGBA", (2, 2)))
        (self.root / "nested" / "notes.txt").write_text("ignore", encoding="utf-8")

        self.assertEqual(
            check_bg.iter_images(self.root),
            [
                self.root / "nested" / "UPPER.PNG",
                self.root / "nested" / "a.png",
                self.root / "z.png",
            ],
        )

    def test_iter_images_returns_empty_list_for_missing_or_non_directory_root(
        self,
    ) -> None:
        self.assertEqual(check_bg.iter_images(self.root / "absent"), [])
        regular_file = self.root / "file.png"
        regular_file.write_bytes(b"not really an image")
        self.assertEqual(check_bg.iter_images(regular_file), [])

    def test_has_alpha_detects_rgba_alpha_channel(self) -> None:
        path = _save_png(self.root / "rgba.png", Image.new("RGBA", (2, 2)))
        self.assertTrue(check_bg.has_alpha(path))

    def test_has_alpha_detects_palette_transparency_info(self) -> None:
        path = self.root / "palette.png"
        Image.new("P", (2, 2)).save(path, transparency=0)
        self.assertTrue(check_bg.has_alpha(path))

    def test_has_alpha_is_false_for_plain_rgb_image(self) -> None:
        path = _save_png(self.root / "rgb.png", Image.new("RGB", (2, 2)))
        self.assertFalse(check_bg.has_alpha(path))

    def test_has_alpha_is_false_for_corrupt_image(self) -> None:
        path = self.root / "broken.png"
        path.write_bytes(b"this is not a PNG")
        self.assertFalse(check_bg.has_alpha(path))

    def test_has_alpha_is_false_for_missing_image(self) -> None:
        self.assertFalse(check_bg.has_alpha(self.root / "missing.png"))

    def test_check_directory_reports_only_images_without_alpha(self) -> None:
        _save_png(self.root / "good" / "ok.png", Image.new("RGBA", (1, 1)))
        _save_png(self.root / "good" / "palette.png", Image.new("LA", (1, 1)))
        flat = _save_png(self.root / "flat" / "flat.png", Image.new("RGB", (1, 1)))
        broken = self.root / "flat" / "broken.png"
        broken.write_bytes(b"garbage")
        nested = _save_png(
            self.root / "flat" / "subdir" / "nested.png", Image.new("RGB", (1, 1))
        )
        (self.root / "flat" / "readme.txt").write_text("ignored", encoding="utf-8")

        self.assertEqual(check_bg.check_directory(self.root), [broken, flat, nested])

    def test_check_directory_returns_empty_for_missing_root(self) -> None:
        self.assertEqual(check_bg.check_directory(self.root / "absent"), [])

    def test_main_fails_and_lists_images_without_alpha(self) -> None:
        flat = _save_png(self.root / "flat.png", Image.new("RGB", (1, 1)))
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_bg.main(["--root", str(self.root)])
        self.assertEqual(status, 1)
        self.assertIn("FAIL", output.getvalue())
        self.assertIn(str(flat), output.getvalue())

    def test_main_passes_when_every_image_has_alpha(self) -> None:
        _save_png(self.root / "ok.png", Image.new("RGBA", (1, 1)))
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_bg.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("PASS", output.getvalue())

    def test_main_tolerates_missing_default_root(self) -> None:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_bg.main(["--root", str(self.root / "absent")])
        self.assertEqual(status, 0)
        self.assertIn("NOTE", output.getvalue())

    def test_main_uses_default_root_when_no_arguments_are_given(self) -> None:
        _save_png(self.root / "ok.png", Image.new("RGBA", (1, 1)))
        output = io.StringIO()
        with (
            patch.object(check_bg, "DEFAULT_ROOT", self.root),
            patch("sys.argv", ["check_bg.py"]),
            contextlib.redirect_stdout(output),
        ):
            status = check_bg.main()
        self.assertEqual(status, 0)
        self.assertIn("PASS", output.getvalue())

    def test_command_line_entry_point_returns_exit_code(self) -> None:
        self.assertEqual(self.run_entry_point("check_bg.py", "--root", str(self.root)), 0)
        _save_png(self.root / "flat.png", Image.new("RGB", (1, 1)))
        self.assertEqual(self.run_entry_point("check_bg.py", "--root", str(self.root)), 1)


class RemoveBackgroundTests(ScriptTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.source = self.root / "source.png"
        self.destination = self.root / "generated" / "result.png"

    @staticmethod
    def _write_image(path: Path, mode: str, pixels: list[Any]) -> None:
        image = Image.new(mode, (2, 2))
        image.putdata(pixels)
        path.parent.mkdir(parents=True, exist_ok=True)
        image.save(path)

    def test_remove_background_zeroes_pixels_within_default_tolerance(self) -> None:
        self._write_image(
            self.source,
            "RGB",
            [(0, 0, 0), (8, 8, 8), (255, 255, 255), (0, 0, 255)],
        )

        self.assertTrue(remove_bg.remove_background(self.source, self.destination))

        with Image.open(self.destination) as result:
            pixels = [result.getpixel((x, y)) for y in range(2) for x in range(2)]
            self.assertEqual(result.mode, "RGBA")
            self.assertEqual([pixel[3] for pixel in pixels], [0, 0, 255, 255])
            self.assertEqual(
                [pixel[:3] for pixel in pixels],
                [(0, 0, 0), (8, 8, 8), (255, 255, 255), (0, 0, 255)],
            )

    def test_remove_background_honors_custom_color_and_zero_tolerance(self) -> None:
        self._write_image(
            self.source,
            "RGB",
            [(10, 20, 30), (11, 20, 30), (0, 0, 0), (255, 255, 255)],
        )

        remove_bg.remove_background(
            self.source, self.destination, color=(10, 20, 30), tolerance=0
        )

        with Image.open(self.destination) as result:
            pixels = [result.getpixel((x, y)) for y in range(2) for x in range(2)]
            self.assertEqual([pixel[3] for pixel in pixels], [0, 255, 255, 255])

    def test_remove_background_preserves_existing_alpha_on_other_pixels(self) -> None:
        self._write_image(
            self.source,
            "RGBA",
            [(0, 0, 0, 64), (255, 255, 255, 128), (5, 5, 5, 200), (10, 10, 10, 0)],
        )

        remove_bg.remove_background(
            self.source, self.destination, color=(0, 0, 0), tolerance=0
        )

        with Image.open(self.destination) as result:
            pixels = [result.getpixel((x, y)) for y in range(2) for x in range(2)]
            self.assertEqual(
                pixels,
                [(0, 0, 0, 0), (255, 255, 255, 128), (5, 5, 5, 200), (10, 10, 10, 0)],
            )

    def test_remove_background_raises_file_not_found_for_missing_source(self) -> None:
        with self.assertRaises(FileNotFoundError):
            remove_bg.remove_background(self.source, self.destination)

    def test_remove_background_rejects_negative_tolerance(self) -> None:
        with self.assertRaisesRegex(ValueError, "tolerance must be non-negative"):
            remove_bg.remove_background(self.source, self.destination, tolerance=-1)

    def test_main_parses_color_and_tolerance_and_writes_output(self) -> None:
        self._write_image(
            self.source, "RGB", [(10, 20, 30), (255, 255, 255), (0, 0, 0), (1, 1, 1)]
        )
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = remove_bg.main(
                [
                    "--input",
                    str(self.source),
                    "--output",
                    str(self.destination),
                    "--color",
                    " 10, 20, 30 ",
                    "--tolerance",
                    "0",
                ]
            )
        self.assertEqual(status, 0)
        self.assertIn("Removed background", output.getvalue())
        with Image.open(self.destination) as result:
            pixels = [result.getpixel((x, y)) for y in range(2) for x in range(2)]
            self.assertEqual([pixel[3] for pixel in pixels], [0, 255, 255, 255])

    def test_main_supports_short_input_and_output_options(self) -> None:
        self._write_image(
            self.source, "RGB", [(0, 0, 0), (30, 30, 30), (60, 60, 60), (90, 90, 90)]
        )
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = remove_bg.main(
                ["-i", str(self.source), "-o", str(self.destination)]
            )
        self.assertEqual(status, 0)
        with Image.open(self.destination) as result:
            pixels = [result.getpixel((x, y)) for y in range(2) for x in range(2)]
            self.assertEqual([pixel[3] for pixel in pixels], [0, 255, 255, 255])

    def test_main_rejects_malformed_color_values(self) -> None:
        self._write_image(self.source, "RGB", [(0, 0, 0)] * 4)
        cases = (
            ("1,2", "exactly three"),
            ("1,2,3,4", "exactly three"),
            ("red,green,blue", "integers"),
            ("256,0,0", "between 0 and 255"),
            ("-1,0,0", "between 0 and 255"),
        )
        for value, message in cases:
            with self.subTest(color=value):
                with self.assertRaisesRegex(ValueError, message):
                    remove_bg.main(
                        [
                            "-i",
                            str(self.source),
                            "-o",
                            str(self.destination),
                            "--color",
                            value,
                        ]
                    )

    def test_main_rejects_negative_tolerance(self) -> None:
        self._write_image(self.source, "RGB", [(0, 0, 0)] * 4)
        with self.assertRaisesRegex(ValueError, "tolerance must be non-negative"):
            remove_bg.main(
                [
                    "-i",
                    str(self.source),
                    "-o",
                    str(self.destination),
                    "--tolerance",
                    "-5",
                ]
            )

    def test_main_propagates_missing_source_error(self) -> None:
        with self.assertRaises(FileNotFoundError):
            remove_bg.main(["-i", str(self.source), "-o", str(self.destination)])

    def test_command_line_entry_point_exits_zero_on_success(self) -> None:
        self._write_image(self.source, "RGB", [(0, 0, 0)] * 4)
        status = self.run_entry_point(
            "remove_bg.py", "-i", str(self.source), "-o", str(self.destination)
        )
        self.assertEqual(status, 0)
        self.assertTrue(self.destination.is_file())


class CheckCoverageTests(ScriptTestCase):
    def _write_core(self, filename: str, source: str) -> None:
        path = self.root / "scripts" / "core" / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")

    def _write_test(self, filename: str, source: str) -> None:
        path = self.root / "tests" / "unit" / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")

    def test_public_functions_extracts_unique_public_names_in_order(self) -> None:
        source = """
# func commented_out(
# static func also_commented(
func alpha(value):
    return value
static func beta() -> int:
    return 1
    func inner():
        pass
func alpha(value, other):
    return other
func _private():
    pass
"""
        self.assertEqual(
            check_coverage.public_functions(source), ["alpha", "beta", "inner"]
        )

    def test_public_functions_ignores_malformed_and_commented_declarations(self) -> None:
        source = """
## func docs_example(
func  spaced ():
    pass
func no_parentheses
xfunc not_a_function(
\tfunc tab_indented():
\t\tpass
"""
        self.assertEqual(
            check_coverage.public_functions(source), ["spaced", "tab_indented"]
        )

    def test_public_functions_returns_empty_for_source_without_functions(self) -> None:
        self.assertEqual(check_coverage.public_functions("var value := 1\n"), [])

    def test_tested_functions_collects_names_from_all_sources(self) -> None:
        first = "func test_alpha():\n\tpass\n# func test_ignored():\n\tpass\n"
        second = "static func test_beta():\n\tpass\n\tfunc test_gamma():\n\t\tpass\n"
        self.assertEqual(
            check_coverage.tested_functions([first, second, ""]),
            {"alpha", "beta", "gamma"},
        )

    def test_tested_functions_returns_empty_for_no_matching_tests(self) -> None:
        self.assertEqual(
            check_coverage.tested_functions(["func not_a_test():\n\tpass\n"]), set()
        )

    def test_check_reports_full_coverage_with_sorted_entries(self) -> None:
        self._write_core("player.gd", "func move():\n\tpass\nstatic func jump():\n\tpass\n")
        self._write_core("enemy.gd", "func chase():\n\tpass\n")
        self._write_test(
            "test_player.gd", "func test_move():\n\tpass\nfunc test_jump():\n\tpass\n"
        )
        self._write_test("test_enemy.gd", "func test_chase():\n\tpass\n")

        report = check_coverage.check(self.root)

        self.assertEqual(list(report), ["enemy.gd", "player.gd"])
        self.assertEqual(
            report["player.gd"],
            {
                "name": "player.gd",
                "funcs": ["move", "jump"],
                "tested": ["jump", "move"],
                "missing": [],
                "coverage": 100.0,
            },
        )
        self.assertEqual(report["enemy.gd"]["coverage"], 100.0)

    def test_check_marks_core_script_without_test_file_as_zero_coverage(self) -> None:
        self._write_core("orphan.gd", "func first():\n\tpass\nfunc second():\n\tpass\n")

        report = check_coverage.check(self.root)

        self.assertEqual(report["orphan.gd"]["tested"], [])
        self.assertEqual(report["orphan.gd"]["missing"], ["first", "second"])
        self.assertEqual(report["orphan.gd"]["coverage"], 0.0)

    def test_check_reports_partial_coverage_for_missing_test_methods(self) -> None:
        self._write_core("mixed.gd", "func a():\n\tpass\nfunc b():\n\tpass\nfunc c():\n\tpass\n")
        self._write_test("test_mixed.gd", "func test_a():\n\tpass\n")

        entry = check_coverage.check(self.root)["mixed.gd"]

        self.assertEqual(entry["tested"], ["a"])
        self.assertEqual(entry["missing"], ["b", "c"])
        self.assertEqual(entry["coverage"], 33.3)

    def test_check_treats_core_script_without_public_functions_as_covered(self) -> None:
        self._write_core("data.gd", "func _ready():\n\tpass\nvar value := 1\n")

        entry = check_coverage.check(self.root)["data.gd"]

        self.assertEqual(entry["funcs"], [])
        self.assertEqual(entry["coverage"], 100.0)

    def test_check_skips_directories_that_look_like_core_scripts(self) -> None:
        (self.root / "scripts" / "core" / "fake.gd").mkdir(parents=True)
        self._write_core("real.gd", "func work():\n\tpass\n")

        self.assertEqual(list(check_coverage.check(self.root)), ["real.gd"])

    def test_check_returns_empty_report_when_core_directory_is_missing(self) -> None:
        self.assertEqual(check_coverage.check(self.root), {})

    def test_main_passes_and_prints_table_when_coverage_is_complete(self) -> None:
        self._write_core("core.gd", "func work():\n\tpass\n")
        self._write_test("test_core.gd", "func test_work():\n\tpass\n")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_coverage.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("OVERALL", output.getvalue())
        self.assertIn("100.0%", output.getvalue())
        self.assertIn("PASS", output.getvalue())

    def test_main_fails_and_prints_table_when_coverage_is_incomplete(self) -> None:
        self._write_core("core.gd", "func work():\n\tpass\nfunc rest():\n\tpass\n")
        self._write_test("test_core.gd", "func test_work():\n\tpass\n")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_coverage.main(["--root", str(self.root)])
        self.assertEqual(status, 1)
        self.assertIn("50.0%", output.getvalue())
        self.assertIn("FAIL", output.getvalue())

    def test_main_passes_when_there_are_no_core_scripts(self) -> None:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_coverage.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("PASS", output.getvalue())

    def test_command_line_entry_point_returns_coverage_gate_status(self) -> None:
        self.assertEqual(self.run_entry_point("check_coverage.py", "--root", str(self.root)), 0)
        self._write_core("core.gd", "func work():\n\tpass\n")
        self.assertEqual(self.run_entry_point("check_coverage.py", "--root", str(self.root)), 1)


class CheckFuzzCoverageTests(ScriptTestCase):
    def _write_core(self, filename: str, source: str = "") -> None:
        path = self.root / "scripts" / "core" / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")

    def _write_fuzz(self, filename: str, source: str) -> None:
        path = self.root / "tests" / "fuzz" / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")

    def test_fuzz_references_collects_unique_stems_from_both_path_forms(self) -> None:
        sources = [
            'preload("res://scripts/core/player.gd")\nload("res://scripts/core/enemy.gd")',
            'load("scripts/core/player.gd")\n# scripts/core/helper.gd',
        ]

        self.assertEqual(
            check_fuzz_coverage.fuzz_references(sources),
            {"player", "enemy", "helper"},
        )

    def test_fuzz_references_returns_empty_for_no_matches(self) -> None:
        self.assertEqual(check_fuzz_coverage.fuzz_references([]), set())
        self.assertEqual(
            check_fuzz_coverage.fuzz_references(["no core script paths here"]), set()
        )

    def test_check_reports_full_coverage_with_sorted_entries(self) -> None:
        self._write_core("player.gd")
        self._write_core("enemy.gd")
        self._write_fuzz("test_player.gd", 'preload("res://scripts/core/player.gd")')
        self._write_fuzz("test_enemy.gd", 'load("scripts/core/enemy.gd")')

        report = check_fuzz_coverage.check(self.root)

        self.assertEqual(list(report), ["enemy.gd", "player.gd"])
        self.assertEqual(
            report["player.gd"],
            {
                "name": "player.gd",
                "referenced": True,
                "fuzz_files": ["test_player.gd"],
                "coverage": 100.0,
            },
        )
        self.assertTrue(report["enemy.gd"]["referenced"])
        self.assertEqual(report["enemy.gd"]["fuzz_files"], ["test_enemy.gd"])

    def test_check_lists_all_sorted_fuzz_files_referencing_a_core_script(self) -> None:
        self._write_core("shared.gd")
        self._write_fuzz("test_z.gd", "scripts/core/shared.gd")
        self._write_fuzz("test_a.gd", "res://scripts/core/shared.gd")

        entry = check_fuzz_coverage.check(self.root)["shared.gd"]

        self.assertEqual(entry["fuzz_files"], ["test_a.gd", "test_z.gd"])
        self.assertEqual(entry["coverage"], 100.0)

    def test_check_marks_core_scripts_without_fuzz_references_as_zero(self) -> None:
        self._write_core("orphan.gd")

        entry = check_fuzz_coverage.check(self.root)["orphan.gd"]

        self.assertEqual(
            entry,
            {
                "name": "orphan.gd",
                "referenced": False,
                "fuzz_files": [],
                "coverage": 0.0,
            },
        )

    def test_check_ignores_fuzz_references_to_unknown_core_scripts(self) -> None:
        self._write_core("known.gd")
        self._write_fuzz("test_ghost.gd", "res://scripts/core/ghost.gd")

        entry = check_fuzz_coverage.check(self.root)["known.gd"]

        self.assertFalse(entry["referenced"])
        self.assertEqual(entry["coverage"], 0.0)

    def test_check_skips_directories_that_look_like_scripts(self) -> None:
        (self.root / "scripts" / "core" / "fake.gd").mkdir(parents=True)
        (self.root / "tests" / "fuzz" / "fake.gd").mkdir(parents=True)
        self._write_core("real.gd")

        self.assertEqual(list(check_fuzz_coverage.check(self.root)), ["real.gd"])

    def test_check_tolerates_unreadable_fuzz_sources(self) -> None:
        self._write_core("reader.gd")
        self._write_core("silent.gd")
        self._write_fuzz("unreadable.gd", "res://scripts/core/reader.gd")
        self._write_fuzz("readable.gd", "res://scripts/core/reader.gd")
        original = Path.read_text

        def sometimes_unreadable(path: Path, *args: Any, **kwargs: Any) -> str:
            if path.name == "unreadable.gd":
                raise OSError("simulated permission error")
            return original(path, *args, **kwargs)

        with patch.object(
            Path, "read_text", autospec=True, side_effect=sometimes_unreadable
        ):
            report = check_fuzz_coverage.check(self.root)

        self.assertEqual(report["reader.gd"]["fuzz_files"], ["readable.gd"])
        self.assertEqual(report["silent.gd"]["coverage"], 0.0)

    def test_check_returns_empty_report_when_core_directory_is_missing(self) -> None:
        self._write_fuzz("test_orphan.gd", "scripts/core/anything.gd")

        self.assertEqual(check_fuzz_coverage.check(self.root), {})

    def test_main_passes_and_prints_table_when_all_core_scripts_are_fuzzed(self) -> None:
        self._write_core("core.gd")
        self._write_fuzz("test_core.gd", "res://scripts/core/core.gd")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_fuzz_coverage.main(["--root", str(self.root)])

        self.assertEqual(status, 0)
        self.assertIn("OVERALL", output.getvalue())
        self.assertIn("100.0%", output.getvalue())
        self.assertIn("PASS", output.getvalue())

    def test_main_fails_and_prints_table_when_coverage_is_incomplete(self) -> None:
        self._write_core("covered.gd")
        self._write_core("missing.gd")
        self._write_fuzz("test_covered.gd", "scripts/core/covered.gd")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_fuzz_coverage.main(["--root", str(self.root)])

        self.assertEqual(status, 1)
        self.assertIn("50.0%", output.getvalue())
        self.assertIn("FAIL", output.getvalue())

    def test_main_passes_when_there_are_no_core_scripts(self) -> None:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_fuzz_coverage.main(["--root", str(self.root)])

        self.assertEqual(status, 0)
        self.assertIn("100.0%", output.getvalue())
        self.assertIn("PASS", output.getvalue())

    def test_command_line_entry_point_returns_fuzz_gate_status(self) -> None:
        self.assertEqual(
            self.run_entry_point("check_fuzz_coverage.py", "--root", str(self.root)),
            0,
        )
        self._write_core("core.gd")
        self.assertEqual(
            self.run_entry_point("check_fuzz_coverage.py", "--root", str(self.root)),
            1,
        )


class CheckDeadcodeTests(ScriptTestCase):
    @staticmethod
    def _write(path: Path, content: str = "pass\n") -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    def test_gd_files_finds_sorted_sources_and_skips_excluded_directories(self) -> None:
        self._write(self.root / "scripts" / "a.gd")
        self._write(self.root / "scripts" / "core" / "b.gd")
        for directory in ("addons", ".godot", "build", "venv", ".git"):
            self._write(self.root / directory / "ignored.gd")
        self._write(self.root / "notes.txt")

        self.assertEqual(
            check_deadcode.gd_files(self.root),
            [
                self.root / "scripts" / "a.gd",
                self.root / "scripts" / "core" / "b.gd",
            ],
        )

    def test_gd_files_returns_empty_for_missing_root(self) -> None:
        self.assertEqual(check_deadcode.gd_files(self.root / "absent"), [])

    def test_collect_references_reads_all_supported_project_files(self) -> None:
        fixtures = {
            "project.godot": "project_marker",
            "README.md": "readme_marker",
            "Makefile": "makefile_marker",
            "main.tscn": "scene_marker",
            "nested/extra.tscn": "nested_scene_marker",
            "docs/guide.md": "docs_marker",
            "docs/nested/deep.md": "deep_docs_marker",
            ".github/workflows/ci.yml": "ci_marker",
            "scripts/helper.sh": "shell_marker",
            "scripts/tool.py": "python_marker",
        }
        for relative, marker in fixtures.items():
            self._write(self.root / relative, marker)
        self._write(self.root / "addons" / "vendor.tscn", "vendor_marker")
        self._write(self.root / "scripts" / "nested" / "deep.py", "deep_py_marker")
        (self.root / "binary.tscn").write_bytes(b"\xff\xfe\x00binary_marker")

        references = check_deadcode.collect_references(self.root)

        for marker in [*fixtures.values(), "binary_marker"]:
            with self.subTest(marker=marker):
                self.assertIn(marker, references)
        self.assertNotIn("vendor_marker", references)
        self.assertNotIn("deep_py_marker", references)

    def test_collect_references_skips_files_that_cannot_be_read(self) -> None:
        self._write(self.root / "scripts" / "unreadable.py", "unreadable_marker")
        self._write(self.root / "scripts" / "readable.py", "readable_marker")
        original = Path.read_text

        def sometimes_unreadable(path: Path, *args: Any, **kwargs: Any) -> str:
            if path.name == "unreadable.py":
                raise OSError("simulated permission error")
            return original(path, *args, **kwargs)

        with patch.object(
            Path, "read_text", autospec=True, side_effect=sometimes_unreadable
        ):
            references = check_deadcode.collect_references(self.root)

        self.assertIn("readable_marker", references)
        self.assertNotIn("unreadable_marker", references)

    def test_collect_references_returns_empty_text_for_missing_root(self) -> None:
        self.assertEqual(check_deadcode.collect_references(self.root / "absent"), "")

    def test_find_unreferenced_returns_sorted_files_absent_from_references(self) -> None:
        files = [Path("beta.gd"), Path("alpha.gd"), Path("nested/gamma.gd")]

        self.assertEqual(
            check_deadcode.find_unreferenced(files, "alpha and nested/gamma.gd"),
            [Path("beta.gd")],
        )

    def test_find_unreferenced_returns_empty_when_everything_is_referenced(self) -> None:
        files = [Path("one.gd"), Path("two.gd")]

        self.assertEqual(
            check_deadcode.find_unreferenced(files, "one two"), []
        )
        self.assertEqual(check_deadcode.find_unreferenced([], "anything"), [])

    def test_find_unreferenced_accepts_unit_test_with_matching_core_script(self) -> None:
        self._write(
            self.root / "scripts" / "core" / "collision.gd", "func hit():\n\tpass\n"
        )
        test_script = self.root / "tests" / "unit" / "test_collision.gd"
        self._write(test_script, "func test_hit():\n\tpass\n")

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "unrelated text"), []
        )

    def test_find_unreferenced_accepts_unit_test_when_config_uses_tests_unit(
        self,
    ) -> None:
        test_script = self.root / "tests" / "unit" / "test_orphan.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced(
                [test_script], "gdir=res://tests/unit -gexit"
            ),
            [],
        )

    def test_find_unreferenced_flags_unit_test_without_core_or_config_reference(
        self,
    ) -> None:
        test_script = self.root / "tests" / "unit" / "test_nothing.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "no references here"),
            [test_script],
        )

    def test_find_unreferenced_flags_unit_test_with_empty_core_name(self) -> None:
        test_script = self.root / "tests" / "unit" / "test_.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "no references here"),
            [test_script],
        )

    def test_find_unreferenced_flags_unit_test_without_test_prefix(self) -> None:
        test_script = self.root / "tests" / "unit" / "helper.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "no references here"),
            [test_script],
        )

    def test_find_unreferenced_ignores_tests_unit_config_for_other_directories(
        self,
    ) -> None:
        misplaced = self.root / "other" / "unit" / "test_misplaced.gd"
        self._write(misplaced)

        self.assertEqual(
            check_deadcode.find_unreferenced([misplaced], "tests/unit is configured"),
            [misplaced],
        )

    def test_find_unreferenced_accepts_fuzz_test_with_matching_core_script(self) -> None:
        self._write(self.root / "scripts" / "core" / "physics.gd")
        test_script = self.root / "tests" / "fuzz" / "test_physics.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "no references here"), []
        )

    def test_find_unreferenced_accepts_other_test_directories_with_core_scripts(
        self,
    ) -> None:
        for directory, stem in (("integration", "scene"), ("regression", "replay")):
            with self.subTest(directory=directory):
                self._write(self.root / "scripts" / "core" / f"{stem}.gd")
                test_script = self.root / "tests" / directory / f"test_{stem}.gd"
                self._write(test_script)

                self.assertEqual(
                    check_deadcode.find_unreferenced([test_script], "unrelated text"),
                    [],
                )

    def test_find_unreferenced_accepts_any_configured_test_directory(self) -> None:
        for directory in ("unit", "integration", "fuzz", "regression", "performance"):
            with self.subTest(directory=directory):
                test_script = self.root / "tests" / directory / "test_orphan.gd"
                self._write(test_script)

                self.assertEqual(
                    check_deadcode.find_unreferenced(
                        [test_script], f"gdir=res://tests/{directory}"
                    ),
                    [],
                )

    def test_find_unreferenced_rejects_test_nested_below_a_test_directory(self) -> None:
        self._write(self.root / "scripts" / "core" / "nested.gd")
        test_script = self.root / "tests" / "unit" / "nested" / "test_nested.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "tests/unit"), [test_script]
        )

    def test_find_unreferenced_rejects_other_parent_with_matching_core_script(
        self,
    ) -> None:
        self._write(self.root / "scripts" / "core" / "misplaced.gd")
        test_script = self.root / "other" / "fuzz" / "test_misplaced.gd"
        self._write(test_script)

        self.assertEqual(
            check_deadcode.find_unreferenced([test_script], "tests/fuzz"), [test_script]
        )

    def test_find_unreferenced_accepts_relative_test_path_with_matching_core(
        self,
    ) -> None:
        self._write(self.root / "scripts" / "core" / "relative.gd")
        previous_directory = Path.cwd()
        self.addCleanup(os.chdir, previous_directory)
        os.chdir(self.root)

        self.assertEqual(
            check_deadcode.find_unreferenced(
                [Path("tests/fuzz/test_relative.gd")], "no references here"
            ),
            [],
        )

    def test_main_passes_when_fuzz_test_has_matching_core_script(self) -> None:
        self._write(self.root / "scripts" / "core" / "engine.gd")
        self._write(
            self.root / "tests" / "fuzz" / "test_engine.gd",
            "func test_engine():\n\tpass  # engine\n",
        )
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])

        self.assertEqual(status, 0)
        self.assertIn("PASS: all 2 GDScript", output.getvalue())

    def test_main_passes_when_all_scripts_are_referenced(self) -> None:
        self._write(self.root / "scripts" / "core" / "helper.gd")
        self._write(self.root / "README.md", "The helper script is documented here.")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("PASS", output.getvalue())

    def test_main_passes_when_unit_test_has_matching_core_script(self) -> None:
        self._write(
            self.root / "scripts" / "core" / "collision.gd", "func hit():\n\tpass\n"
        )
        self._write(
            self.root / "tests" / "unit" / "test_collision.gd",
            "func test_hit():\n\tpass  # collision\n",
        )
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("PASS: all 2 GDScript", output.getvalue())

    def test_main_passes_when_project_config_references_tests_unit(self) -> None:
        self._write(self.root / "tests" / "unit" / "test_orphan.gd")
        self._write(
            self.root / "Makefile", "test-unit:\n\tgut -gdir=res://tests/unit\n"
        )
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("PASS: all 1 GDScript", output.getvalue())

    def test_main_fails_and_lists_unreferenced_scripts(self) -> None:
        self._write(self.root / "scripts" / "lonely.gd")
        self._write(self.root / "README.md", "nothing useful here\n")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])
        self.assertEqual(status, 1)
        self.assertIn("FAIL", output.getvalue())
        self.assertIn("lonely.gd", output.getvalue())

    def test_main_passes_when_project_has_no_gd_scripts(self) -> None:
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])
        self.assertEqual(status, 0)
        self.assertIn("all 0 GDScript", output.getvalue())

    def test_find_unused_symbols_detects_dead_presentation_funcs_and_consts(self) -> None:
        pres = self.root / "scripts" / "presentation" / "view.gd"
        self._write(
            pres,
            "const USED_CONST := 1\n"
            "const DEAD_CONST := 2\n"
            "func _ready() -> void:\n\tused_func()\n"
            "func used_func() -> int:\n\treturn USED_CONST\n"
            "func dead_func() -> void:\n\tpass\n",
        )
        core = self.root / "scripts" / "core" / "pure.gd"
        self._write(core, "func core_only() -> void:\n\tpass\n")
        unreadable = self.root / "scripts" / "presentation" / "unreadable.gd"
        self._write(unreadable, "func ghost() -> void:\n\tpass\n")
        original = Path.read_text

        def fail_unreadable(path: Path, *args: Any, **kwargs: Any) -> str:
            if path.name == "unreadable.gd":
                raise OSError("simulated permission error")
            return original(path, *args, **kwargs)

        references = check_deadcode.collect_references(self.root)
        with patch.object(Path, "read_text", autospec=True, side_effect=fail_unreadable):
            unused = check_deadcode.find_unused_symbols([pres, core, unreadable], references)

        self.assertEqual(unused, [f"{pres}:DEAD_CONST", f"{pres}:dead_func"])

    def test_main_fails_on_unused_presentation_symbols(self) -> None:
        pres = self.root / "scripts" / "presentation" / "view.gd"
        self._write(pres, "func unused_helper() -> void:\n\tpass\n")
        self._write(self.root / "README.md", "references view.gd\n")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            status = check_deadcode.main(["--root", str(self.root)])
        self.assertEqual(status, 1)
        self.assertIn("unused presentation symbol", output.getvalue())
        self.assertIn("unused_helper", output.getvalue())

    def test_command_line_entry_point_returns_deadcode_gate_status(self) -> None:
        self.assertEqual(self.run_entry_point("check_deadcode.py", "--root", str(self.root)), 0)
        self._write(self.root / "scripts" / "lonely.gd")
        self.assertEqual(self.run_entry_point("check_deadcode.py", "--root", str(self.root)), 1)


class GenerateScoresTests(ScriptTestCase):
    def test_scores_defines_eight_distinct_levels(self) -> None:
        scores = generate_scores.SCORES

        self.assertEqual(
            set(scores),
            {
                "level_01", "level_02", "level_03", "level_04",
                "level_05", "level_06", "level_07", "level_08",
            },
        )
        self.assertEqual(len({score["tempo"] for score in scores.values()}), 8)
        self.assertEqual(
            {score["waveform"] for score in scores.values()},
            set(generate_scores.WAVEFORMS),
        )
        self.assertEqual(
            len({tuple(score["notes"]) for score in scores.values()}), 8
        )
        for level, score in scores.items():
            with self.subTest(level=level):
                self.assertGreaterEqual(len(score["notes"]), 8)
                self.assertLessEqual(len(score["notes"]), generate_scores.MAX_NOTES)
                for note in score["notes"]:
                    self.assertIsInstance(
                        generate_scores.note_frequency(note), float
                    )

    def test_note_frequency_uses_equal_temperament(self) -> None:
        note_frequency = generate_scores.note_frequency

        self.assertAlmostEqual(note_frequency("A4"), 440.0)
        self.assertAlmostEqual(note_frequency("a4"), 440.0)
        self.assertAlmostEqual(note_frequency("A5"), 880.0)
        self.assertAlmostEqual(note_frequency("C4"), 261.6256, places=3)
        self.assertAlmostEqual(note_frequency("C#5"), 554.3653, places=3)
        self.assertAlmostEqual(note_frequency("B3"), 246.9417, places=3)
        self.assertEqual(note_frequency("REST"), 0.0)

    def test_note_frequency_rejects_malformed_names(self) -> None:
        for name in ("", "H4", "A", "A4#", "A##4", "4A", "A#"):
            with self.subTest(name=name):
                with self.assertRaisesRegex(ValueError, "invalid note name"):
                    generate_scores.note_frequency(name)

    def test_render_score_rejects_invalid_arguments(self) -> None:
        cases = (
            ({"waveform": "noise"}, "unknown waveform"),
            ({"tempo": 0}, "tempo must be positive"),
            ({"tempo": -1}, "tempo must be positive"),
            ({"sample_rate": 0}, "sample_rate must be positive"),
            ({"sample_rate": -22050}, "sample_rate must be positive"),
            ({"notes": []}, "notes must not be empty"),
        )
        for overrides, message in cases:
            with self.subTest(overrides=overrides):
                arguments = {"notes": ["A4"], "tempo": 120, "sample_rate": 100}
                arguments.update(overrides)
                with self.assertRaisesRegex(ValueError, message):
                    generate_scores.render_score(**arguments)

    def test_render_score_is_deterministic_and_sized(self) -> None:
        notes = ["A4", "REST", "C#5"]

        pcm = generate_scores.render_score(120, notes, sample_rate=100)

        self.assertEqual(pcm, generate_scores.render_score(120, notes, sample_rate=100))
        self.assertEqual(len(pcm), 3 * 50 * 2)
        self.assertGreater(len(set(pcm)), 1)

    def test_render_score_supports_each_waveform_and_silences_rests(self) -> None:
        rendered = {}
        beat_bytes = 240 * 2

        for waveform in generate_scores.WAVEFORMS:
            pcm = generate_scores.render_score(
                150, ["A4", "REST"], sample_rate=600, waveform=waveform
            )
            self.assertEqual(len(pcm), 2 * beat_bytes)
            self.assertTrue(any(pcm[:beat_bytes]))
            self.assertEqual(pcm[beat_bytes:], bytes(beat_bytes))
            rendered[waveform] = pcm

        self.assertEqual(len(set(rendered.values())), 4)

    def test_render_score_caps_notes_at_sixteen(self) -> None:
        self.assertEqual(
            generate_scores.render_score(120, ["A4"] * 20, sample_rate=100),
            generate_scores.render_score(120, ["A4"] * 16, sample_rate=100),
        )

    def test_write_wav_creates_directories_and_valid_mono_file(self) -> None:
        path = self.root / "nested" / "tone.wav"
        pcm = b"\x00\x80\xff\x7f"

        generate_scores.write_wav(path, pcm, 12345)

        with wave.open(str(path), "rb") as audio:
            self.assertEqual(audio.getnchannels(), 1)
            self.assertEqual(audio.getsampwidth(), 2)
            self.assertEqual(audio.getframerate(), 12345)
            self.assertEqual(audio.getnframes(), 2)
            self.assertEqual(audio.readframes(2), pcm)

    def test_generate_all_writes_four_distinct_scores(self) -> None:
        output_dir = self.root / "scores"

        paths = generate_scores.generate_all(output_dir)

        self.assertEqual(
            paths,
            sorted(
                output_dir / f"{level}_score.wav" for level in generate_scores.SCORES
            ),
        )
        frames = {}
        for path in paths:
            with self.subTest(path=path.name):
                with wave.open(str(path), "rb") as audio:
                    self.assertEqual(audio.getnchannels(), 1)
                    self.assertEqual(audio.getsampwidth(), 2)
                    self.assertEqual(
                        audio.getframerate(), generate_scores.SAMPLE_RATE
                    )
                    self.assertTrue(4 <= audio.getnframes() / 22050 <= 10)
                    frames[path.name] = audio.readframes(audio.getnframes())
                self.assertGreater(len(frames[path.name]), 44)
        self.assertEqual(len(set(frames.values())), 8)

    def test_generate_all_uses_each_scores_settings(self) -> None:
        with patch.object(
            generate_scores, "render_score", return_value=b"\x00\x00"
        ) as render:
            generate_scores.generate_all(self.root / "scores")

        self.assertEqual(render.call_count, 8)
        for level, score in generate_scores.SCORES.items():
            with self.subTest(level=level):
                render.assert_any_call(
                    score["tempo"],
                    score["notes"],
                    sample_rate=generate_scores.SAMPLE_RATE,
                    waveform=score["waveform"],
                )

    def test_main_prints_each_path_and_summary(self) -> None:
        output_dir = self.root / "generated"

        with contextlib.redirect_stdout(io.StringIO()) as output:
            status = generate_scores.main(["--output", str(output_dir)])

        self.assertEqual(status, 0)
        for level in generate_scores.SCORES:
            self.assertIn(str(output_dir / f"{level}_score.wav"), output.getvalue())
        self.assertIn("Generated 8 score loop(s)", output.getvalue())
        self.assertEqual(len(list(output_dir.glob("*.wav"))), 8)

    def test_main_uses_default_output_directory(self) -> None:
        with patch.object(
            generate_scores, "generate_all", return_value=[]
        ) as generate, patch("sys.argv", ["generate_scores.py"]):
            with contextlib.redirect_stdout(io.StringIO()) as output:
                status = generate_scores.main()

        self.assertEqual(status, 0)
        generate.assert_called_once_with(generate_scores.DEFAULT_OUTPUT_DIR)
        self.assertIn("Generated 0 score loop(s)", output.getvalue())

    def test_command_line_entry_point_generates_all_scores(self) -> None:
        output_dir = self.root / "cli"

        self.assertEqual(
            self.run_entry_point("generate_scores.py", "--output", str(output_dir)),
            0,
        )

        self.assertEqual(
            sorted(path.name for path in output_dir.glob("*.wav")),
            [f"{level}_score.wav" for level in sorted(generate_scores.SCORES)],
        )


class ReleaseConfigurationTests(unittest.TestCase):
    """Guard the release metadata that the roadmap treats as a gate."""

    def test_makefile_has_no_stale_demo_directory_references(self) -> None:
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")

        self.assertNotIn(" demo", makefile)
        self.assertNotIn("demo;", makefile)
        self.assertNotIn("demo\n", makefile)

    def test_build_all_exports_every_release_target(self) -> None:
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")

        target = next(line for line in makefile.splitlines() if line.startswith("build-all:"))
        for dependency in ("build-web", "build-linux", "build-windows", "build-macos"):
            self.assertIn(dependency, target)

    def test_build_all_help_matches_actual_dependencies(self) -> None:
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")

        help_line = next(line for line in makefile.splitlines() if "build-all         Export" in line)
        self.assertIn("Web, Linux, Windows, and macOS", help_line)

    def test_release_notes_document_version_and_controls(self) -> None:
        notes = (REPO_ROOT / "docs" / "release-notes.md").read_text(encoding="utf-8")

        self.assertIn("## 0.4.2", notes)
        self.assertIn("## 0.4.1", notes)
        self.assertIn("## 0.4.0", notes)
        self.assertIn("## 0.3.0", notes)
        self.assertIn("## 0.2.0", notes)
        self.assertIn("## 0.1.0", notes)
        self.assertIn("### Controls", notes)
        self.assertIn("`Space`", notes)
        project = (REPO_ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn('config/version="0.4.2"', project)
        self.assertIn("environment/defaults/default_clear_color=", project)
        self.assertIn("screenshot={", project)
        presets = (REPO_ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        self.assertIn('application/short_version="0.4.2"', presets)
        self.assertIn('application/version="0.4.2"', presets)

    def test_readme_links_release_notes_and_pages_workflow(self) -> None:
        readme = (REPO_ROOT / "README.md").read_text(encoding="utf-8")

        self.assertIn("docs/release-notes.md", readme)
        self.assertIn(".github/workflows/pages.yml", readme)

    def test_project_enables_etc2_astc_for_universal_macos(self) -> None:
        project = (REPO_ROOT / "project.godot").read_text(encoding="utf-8")

        self.assertIn("textures/vram_compression/import_etc2_astc=true", project)

    def test_export_presets_embed_build_info(self) -> None:
        presets = (REPO_ROOT / "export_presets.cfg").read_text(encoding="utf-8")

        self.assertEqual(presets.count('include_filter="build_info.json"'), 4)

    def test_cosmic_favicon_and_app_icon_are_wired(self) -> None:
        favicon_path = REPO_ROOT / "favicon.ico"
        icon_path = REPO_ROOT / "assets" / "ui" / "klaxxxon_icon.png"
        self.assertTrue(favicon_path.is_file())
        self.assertTrue(icon_path.is_file())
        with Image.open(favicon_path) as ico:
            self.assertEqual(ico.format, "ICO")
            sizes = set(ico.info.get("sizes", set()))
            for expected in ((16, 16), (32, 32), (48, 48), (256, 256)):
                self.assertIn(expected, sizes)
        with Image.open(icon_path) as icon:
            self.assertEqual(icon.format, "PNG")
            self.assertEqual(icon.mode, "RGBA")
        project = (REPO_ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn('config/icon="res://assets/ui/klaxxxon_icon.png"', project)
        presets = (REPO_ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        self.assertIn("favicon.ico", presets)
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")
        self.assertIn('cp favicon.ico "$(WEB_DIR)/favicon.ico"', makefile)


class GameplayWiringTests(unittest.TestCase):
    """Guard the presentation-to-core call that keeps waves and enemies alive."""

    def test_main_game_advances_waves_through_game_session(self) -> None:
        source = (REPO_ROOT / "scripts" / "presentation" / "main_game.gd").read_text(
            encoding="utf-8"
        )

        self.assertIn("session.step_tick(_movement_action_for_tick(), fire_held)", source)
        self.assertNotIn("session.waves.update(FIXED_TICK)", source)
        self.assertNotIn("session.update_wave(FIXED_TICK)", source)
        self.assertNotIn("_auto_forward_ticks", source)
        self.assertNotIn("_fire_cooldown", source)

    def test_main_game_uses_authored_levels_and_renders_combat(self) -> None:
        source = (REPO_ROOT / "scripts" / "presentation" / "main_game.gd").read_text(
            encoding="utf-8"
        )
        scene = (REPO_ROOT / "scenes" / "main.tscn").read_text(encoding="utf-8")

        self.assertIn('session.load_level("level_01")', source)
        self.assertIn('event_type == "space_zone_complete"', source)
        self.assertIn("session.advance_level()", source)
        self.assertIn("battlefield_view.render(session, visual)", source)
        self.assertIn("battlefield_view.gd", scene)
        self.assertIn("ship_view.gd", scene)
        self.assertNotIn("battlefield_view.render(session)\n", source)
        battlefield = (REPO_ROOT / "scripts" / "presentation" / "battlefield_view.gd").read_text(
            encoding="utf-8"
        )
        self.assertIn("_draw_player_shadow()", battlefield)
        self.assertNotIn("\t\t\t\t_draw_player()", battlefield)

    def test_main_game_plays_resolved_sound_cues(self) -> None:
        source = (REPO_ROOT / "scripts" / "presentation" / "main_game.gd").read_text(
            encoding="utf-8"
        )
        expected = {
            "sfx_bump", "sfx_damage", "sfx_enemy_shot", "sfx_explosion",
            "sfx_impact", "sfx_laser", "sfx_run_end", "sfx_spawn",
            "sfx_warning", "sfx_wave_clear", "sfx_wave_start",
        }
        sfx_dir = REPO_ROOT / "assets" / "audio" / "sfx"

        self.assertIn("sound_cues.resolve(events)", source)
        self.assertIn("_play_sfx(str(cue.get(\"cue\", \"\"))", source)
        self.assertEqual(
            {path.stem for path in sfx_dir.glob("*.wav")}, expected
        )

    def test_verification_tooling_is_wired(self) -> None:
        profiler = (REPO_ROOT / "scripts" / "profile_fixed_tick.gd").read_text(
            encoding="utf-8"
        )
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")

        self.assertIn("250 ms", makefile)
        self.assertIn("scripts/profile_fixed_tick.gd", makefile)
        self.assertIn("STALL_TICKS", profiler)
        self.assertIn("hash_state()", profiler)

    def test_memory_leak_gate_is_wired(self) -> None:
        checker = (REPO_ROOT / "scripts" / "check_leaks.gd").read_text(
            encoding="utf-8"
        )
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")

        self.assertIn("check-leaks:", makefile)
        self.assertIn("check-leaks", next(
            line for line in makefile.splitlines() if line.startswith("check: ")))
        self.assertIn("leaked at exit", makefile)
        self.assertIn("scripts/check_leaks.gd", makefile)
        self.assertIn("OBJECT_ORPHAN_NODE_COUNT", checker)
        self.assertIn("OBJECT_COUNT", checker)
        self.assertIn("KLAXXXON_LEAK_SELFTEST", checker)

    def test_workflow_lint_is_wired(self) -> None:
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")
        workflows = sorted((REPO_ROOT / ".github" / "workflows").glob("*.yml"))
        self.assertTrue(workflows)
        self.assertIn("lint-workflows:", makefile)
        self.assertIn("lint-workflows", next(
            line for line in makefile.splitlines() if line.startswith("lint: ")))
        self.assertIn("actionlint", makefile)
        ci = (REPO_ROOT / ".github" / "workflows" / "ci.yml").read_text(
            encoding="utf-8"
        )
        # `env` is not a valid context in jobs.<job_id>.name; that mistake
        # failed every CI run until actionlint caught it.
        self.assertNotIn("${{ env.", ci)
        self.assertIn("workflow_dispatch:", ci)
        self.assertIn("run: make check", ci)

    def test_desktop_smoke_is_wired(self) -> None:
        makefile = (REPO_ROOT / "Makefile").read_text(encoding="utf-8")
        self.assertIn("smoke-linux:", makefile)
        self.assertIn("quit-after 120", makefile)
        self.assertIn("SCRIPT ERROR", makefile)

    def test_phase5_runtime_helpers_are_referenced(self) -> None:
        main_game = (REPO_ROOT / "scripts" / "presentation" / "main_game.gd").read_text(
            encoding="utf-8"
        )
        menu = (REPO_ROOT / "scripts" / "presentation" / "main_menu.gd").read_text(
            encoding="utf-8"
        )
        settings = (REPO_ROOT / "scripts" / "presentation" / "settings_screen.gd").read_text(
            encoding="utf-8"
        )

        self.assertIn("InputBindings.apply_remappings(settings)", main_game)
        self.assertIn("InputBindings.apply_remappings(settings)", menu)
        self.assertIn("InputBindings.apply_preset(settings", settings)
        self.assertIn("AudioUnlock.unlock(music_player)", main_game)
        self.assertIn("event.is_action_pressed(\"ui_accept\")", main_game)
        self.assertIn("_play_level_music", main_game)
        self.assertIn("ScreenshotCapture.capture(", main_game)
        self.assertIn("ScreenshotCapture.capture(", menu)
        self.assertIn("ScreenshotCapture.capture(", settings)
        self.assertIn("cycle_soundtrack", menu)
        self.assertIn("cycle_level", menu)
        self.assertIn("soundtrack.next_level_id", menu)

    def test_phoenix_bird_presentation_is_wired(self) -> None:
        palette = (REPO_ROOT / "scripts" / "presentation" / "visual_palette.gd").read_text(
            encoding="utf-8"
        )
        battlefield = (REPO_ROOT / "scripts" / "presentation" / "battlefield_view.gd").read_text(
            encoding="utf-8"
        )
        main_game = (REPO_ROOT / "scripts" / "presentation" / "main_game.gd").read_text(
            encoding="utf-8"
        )

        self.assertIn('"space_bird": "phoenix"', palette)
        self.assertIn('"fireball_core"', palette)
        self.assertIn("func _draw_phoenix", battlefield)
        self.assertIn("func add_fireball", battlefield)
        self.assertIn("func set_reduced_motion", battlefield)
        self.assertIn("battlefield_view.add_fireball(", main_game)
        self.assertIn("battlefield_view.set_reduced_motion(", main_game)
        self.assertIn('"shadow":', palette)
        self.assertIn("func _draw_shadow", battlefield)
        self.assertIn("func _draw_vertical_missile", battlefield)
        self.assertIn("func _draw_lava_spout", battlefield)
        self.assertIn("func _draw_volcano_cone", battlefield)
        self.assertIn("_draw_shadow(world,", battlefield)
        self.assertIn("_draw_shadow(_player_cell,", battlefield)

    def test_editor_level_validation_plugin_is_registered(self) -> None:
        project = (REPO_ROOT / "project.godot").read_text(encoding="utf-8")
        config = (REPO_ROOT / "addons" / "klaxxxon_level_validation" / "plugin.cfg").read_text(
            encoding="utf-8"
        )
        plugin = (REPO_ROOT / "addons" / "klaxxxon_level_validation" / "plugin.gd").read_text(
            encoding="utf-8"
        )

        self.assertIn("res://addons/klaxxxon_level_validation/plugin.cfg", project)
        self.assertIn('script="plugin.gd"', config)
        self.assertIn("extends EditorPlugin", plugin)
        self.assertIn("add_tool_menu_item", plugin)
        self.assertIn("LevelParserLib.parse", plugin)
        self.assertIn("func validate_levels", plugin)

    def test_settings_store_uses_crash_safe_temp_and_backup(self) -> None:
        source = (REPO_ROOT / "scripts" / "core" / "settings_store.gd").read_text(
            encoding="utf-8"
        )

        self.assertIn("temp_path", source)
        self.assertIn("backup_path", source)
        self.assertIn("DirAccess.rename_absolute(temp_path, path)", source)


if __name__ == "__main__":
    unittest.main()
