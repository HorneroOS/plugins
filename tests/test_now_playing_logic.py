"""Unit tests for hornero-now-playing 3.1 metadata, artwork, progress, and capability gating."""

from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGIN = ROOT / "plugins" / "hornero-now-playing"
NODE = shutil.which("node")


def extract_logic(filename: str) -> str:
    text = (PLUGIN / filename).read_text(encoding="utf-8")
    begin = text.index("LOGIC-BEGIN")
    end = text.index("LOGIC-END")
    return text[text.index("\n", begin) : end]


class NowPlayingStructureTests(unittest.TestCase):
    def test_manifest_exposes_show_artwork_and_bilingual_catalog(self) -> None:
        manifest = json.loads((PLUGIN / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["schemaVersion"], 3)
        self.assertEqual(manifest["capabilities"]["providers"], ["media"])
        show_art = manifest["capabilities"]["settings"]["showArtwork"]
        self.assertEqual(show_art["type"], "boolean")
        self.assertTrue(show_art["default"])

        es = json.loads((PLUGIN / "translations" / "es.json").read_text(encoding="utf-8"))
        for key in ("Album", "Album artwork", "Track progress"):
            self.assertIn(key, es)

    def test_bar_and_dashboard_wire_artwork_album_progress_and_capabilities(self) -> None:
        for fname in ("Main.qml", "Dashboard.qml"):
            src = (PLUGIN / fname).read_text(encoding="utf-8")
            self.assertIn("Media.artUrl", src, fname)
            self.assertIn("Media.album", src, fname)
            self.assertIn("Media.lengthSupported", src, fname)
            self.assertIn("Media.position", src, fname)
            self.assertIn("Media.length", src, fname)
            self.assertIn("Media.refreshPosition()", src, fname)
            self.assertIn("Media.canGoPrevious", src, fname)
            self.assertIn("Media.canTogglePlaying", src, fname)
            self.assertIn("Media.canGoNext", src, fname)
            self.assertIn("UiProgress", src, fname)

        # Bar popover must remain horizontally oriented on vertical rails and gate position timer.
        main_src = (PLUGIN / "Main.qml").read_text(encoding="utf-8")
        self.assertIn("(popover.hostOpen || popover.opened) && Media.hasPlayer && Media.isPlaying && Media.lengthSupported", main_src)
        self.assertEqual(extract_logic("Main.qml"), extract_logic("Dashboard.qml"))


@unittest.skipUnless(NODE, "node not available; JS logic check skipped")
class NowPlayingLogicTests(unittest.TestCase):
    def _eval(self, exprs: list[str]) -> list[object]:
        driver = (
            "const cases = JSON.parse(require('fs').readFileSync(process.argv[2], 'utf8'));\n"
            "process.stdout.write(JSON.stringify(cases.map(c => eval(c))));\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            script = Path(tmp) / "harness.js"
            cases_file = Path(tmp) / "cases.json"
            script.write_text(extract_logic("Main.qml") + "\n" + driver, encoding="utf-8")
            cases_file.write_text(json.dumps(exprs), encoding="utf-8")
            res = subprocess.run([NODE, str(script), str(cases_file)], capture_output=True, text=True, check=True)
        return json.loads(res.stdout)

    def test_format_track_time_and_progress_fraction(self) -> None:
        got = self._eval([
            "formatTrackTime(0)",
            "formatTrackTime(65.9)",
            "formatTrackTime(3661)",
            "formatTrackTime(-5)",
            "formatTrackTime(NaN)",
            "progressFraction(30, 120, true)",
            "progressFraction(200, 120, true)",
            "progressFraction(30, 120, false)",
            "progressFraction(30, 0, true)",
        ])
        self.assertEqual(got, ["0:00", "1:05", "1:01:01", "0:00", "0:00", 0.25, 1, 0, 0])


if __name__ == "__main__":
    unittest.main()
