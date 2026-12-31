"""Regression tests for Wave 1E plugin quality fixes and PluginKit 4 polish."""

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGINS = ROOT / "plugins"


def read_qml(plugin_id: str, filename: str = "Main.qml") -> str:
    return (PLUGINS / plugin_id / filename).read_text(encoding="utf-8")


def read_manifest(plugin_id: str) -> dict:
    return json.loads((PLUGINS / plugin_id / "manifest.json").read_text(encoding="utf-8"))


class Wave1EQualityTests(unittest.TestCase):
    def test_studio_jobs_a11y_responsive_width_loading_and_watchdog(self):
        src = read_qml("hornero-studio-jobs", "Main.qml")
        self.assertIn("property int hostAvailableWidth", src)
        self.assertNotIn("implicitWidth: 320", src)
        self.assertIn("Accessible.name:", src)
        self.assertIn('kind: "loading"', src)
        self.assertIn("id: lostExit", src)
        self.assertIn("onRunningChanged:", src)

    def test_github_stats_responsive_width_vertical_bar_and_watchdog(self):
        main = read_qml("hornero-github-stats", "Main.qml")
        self.assertIn("property int hostAvailableWidth", main)
        self.assertNotIn("implicitWidth: 360", main)

        bar = read_qml("hornero-github-stats", "Bar.qml")
        self.assertIn('root.hostOrientation === "vertical"', bar)

        data = read_qml("hornero-github-stats", "GithubData.qml")
        self.assertIn("id: lostExit", data)
        self.assertEqual(data.count("onRunningChanged:"), 3)

    def test_missing_executable_watchdogs_on_tailscale_studio_audio_ai_usage(self):
        for pid, files in (
            ("hornero-tailscale", ("Bar.qml", "Main.qml", "Tile.qml")),
            ("hornero-studio-audio", ("Main.qml", "Dashboard.qml", "Tile.qml")),
            ("hornero-ai-usage", ("UsageData.qml",)),
        ):
            for fname in files:
                src = read_qml(pid, fname)
                self.assertIn("id: lostExit", src, f"{pid}/{fname}")
                self.assertIn("onRunningChanged:", src, f"{pid}/{fname}")

    def test_toolbox_uses_signal_palette_token_not_hex_literal(self):
        src = read_qml("hornero-toolbox", "Main.qml")
        self.assertNotIn("#E8A33D", src)
        self.assertIn("Theme.palette.signal", src)

    def test_pluginkit4_hidden_internal_keys_on_timers(self):
        pomodoro = read_manifest("hornero-pomodoro")
        self.assertGreaterEqual(pomodoro["pluginKit"], 4)
        for key in ("deadlineEpochMs", "remainingSeconds", "phase", "setCount"):
            self.assertIs(pomodoro["capabilities"]["settings"][key]["hidden"], True, key)

        countdown = read_manifest("hornero-countdown")
        self.assertGreaterEqual(countdown["pluginKit"], 4)
        for key in ("deadlineEpochMs", "totalSeconds", "remainingSeconds", "accumulatedMs", "startedEpochMs"):
            self.assertIs(countdown["capabilities"]["settings"][key]["hidden"], True, key)

    def test_pluginkit4_quick_settings_tiles(self):
        for pid, expected_id in (
            ("hornero-tailscale", "tailscale"),
            ("hornero-pomodoro", "pomodoro"),
            ("hornero-studio-audio", "performance"),
        ):
            manifest = read_manifest(pid)
            self.assertGreaterEqual(manifest["pluginKit"], 4, pid)
            self.assertEqual(manifest["surfaces"]["quickSetting"]["entrypoint"], "Tile.qml", pid)
            self.assertIn("Tile.qml", manifest["files"], pid)
            tiles = manifest["contributes"]["quickSettings"]
            self.assertEqual(len(tiles), 1, pid)
            self.assertEqual(tiles[0]["id"], expected_id, pid)
            tile_src = read_qml(pid, "Tile.qml")
            self.assertIn("property bool checked", tile_src, pid)
            self.assertIn("function toggle(", tile_src, pid)


if __name__ == "__main__":
    unittest.main()
