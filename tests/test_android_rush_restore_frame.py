"""Offline regressions for the AVD frame reader. No gameplay screenshots are generated."""
from io import BytesIO
from pathlib import Path
import unittest

from PIL import Image

from android_rush_restore_frame import inspect_frame

ROOT = Path(__file__).resolve().parents[1]
PROOF = ROOT / "docs/diagnostics/stage_1e_4b_3/android/expansion"
ITEMS = ("reverse", "ghost", "pulse")


class RestoreFrameTests(unittest.TestCase):
    def test_splash_and_quotes_rejected(self):
        for item in ITEMS:
            for other in ITEMS:
                splash = (PROOF / "initial-restoration" / (other + "-restored.png")).read_bytes()
                self.assertIsNone(inspect_frame(splash, item))
            self.assertIsNone(inspect_frame((PROOF / (item + "-quote.png")).read_bytes(), item))

    def test_original_applied_frames_distinguished(self):
        for item in ITEMS:
            png = (PROOF / (item + "-applied.png")).read_bytes()
            for other in ITEMS:
                self.assertEqual(inspect_frame(png, other) is not None, other == item)

    def test_timer_values(self):
        # Compose in-memory recognition fixtures from the Godot caption atlas.
        # These are never written to the evidence directory.
        with Image.open(PROOF / "pulse-applied.png") as base, Image.open(
                Path(__file__).parent / "fixtures/rush_restore_hud_reference.png") as sheet:
            for seconds in range(1, 11):
                image = base.convert("RGB")
                image.paste((16, 29, 39), (0, 1040, 720, 1135))
                image.paste(sheet.crop((0, (seconds-1)*80, 540, seconds*80)), (90, 1050))
                data = BytesIO()
                image.save(data, format="PNG")
                self.assertEqual(inspect_frame(data.getvalue(), "pulse")["displayed_seconds"], seconds)


if __name__ == "__main__":
    unittest.main()
