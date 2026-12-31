"""Tests for Milestone M3 direct interactive controls and state sync."""

import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGINS = ROOT / "plugins"
NODE = shutil.which("node")
HORNEROCTL = shutil.which("horneroctl")


def read_text(plugin_id: str, filename: str) -> str:
    return (PLUGINS / plugin_id / filename).read_text(encoding="utf-8")


def read_manifest(plugin_id: str) -> dict:
    return json.loads(read_text(plugin_id, "manifest.json"))


def version_tuple(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in version.split("."))


class DirectControlsContractTests(unittest.TestCase):
    def test_studio_audio_direct_controls_and_sync(self):
        manifest = read_manifest("hornero-studio-audio")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (3, 2, 0))
        self.assertGreaterEqual(manifest["pluginKit"], 7)
        self.assertNotIn("Read-only", manifest["description"])

        for fname in ("Main.qml", "Dashboard.qml"):
            src = read_text("hornero-studio-audio", fname)
            self.assertIn("UiSegmentedControl {", src, fname)
            self.assertIn('"balanced"', src, fname)
            self.assertIn('"low-latency"', src, fname)
            self.assertIn('"advanced"', src, fname)
            self.assertIn('"studio", "mode", "audio"', src, fname)
            self.assertIn("UiToggle {", src, fname)
            self.assertIn('"studio", "mode", "performance", "--yes"', src, fname)
            self.assertIn('"studio", "mode", "restore"', src, fname)
            self.assertIn("UiSlider {", src, fname)
            self.assertIn("Audio.setVolume", src, fname)
            self.assertIn("Audio.toggleMute()", src, fname)
            self.assertIn('glyph: "refresh"', src, fname)
            self.assertIn("Store.tryStartAction", src, fname)
            self.assertIn("Store.finishAction", src, fname)
            self.assertIn("env.message", src, fname)
            self.assertIn("return -1;", src, fname)
            self.assertIn("_queuedForceRefresh", src, fname)
            self.assertNotIn("Read-only. Change modes in Control Center.", src, fname)

        tile = read_text("hornero-studio-audio", "Tile.qml")
        self.assertIn("Store.tryStartAction", tile)
        self.assertIn("Store.finishAction", tile)

    def test_battery_power_profile_switcher_across_surfaces(self):
        manifest = read_manifest("hornero-battery")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (3, 1, 0))
        self.assertGreaterEqual(manifest["pluginKit"], 7)
        self.assertNotIn("Read-only", manifest["description"])

        for fname in ("Main.qml", "Dashboard.qml"):
            src = read_text("hornero-battery", fname)
            self.assertIn("UiSegmentedControl {", src, fname)
            self.assertIn('"power-saver"', src, fname)
            self.assertIn('"balanced"', src, fname)
            self.assertIn('"performance"', src, fname)
            self.assertIn("Power.setProfile(", src, fname)
            self.assertIn('visible: Power.profile !== ""', src, fname)
            # Profile switcher must remain outside the Power.hasBattery-only block.
            after_seg = src.split("UiSegmentedControl {", 1)[0]
            self.assertGreater(src.index("UiSegmentedControl {"), src.index("Power.healthAvailable"), fname)
            self.assertNotIn('label: i18n.tr("Profile")', after_seg, fname)

    def test_volume_inline_output_device_selector(self):
        manifest = read_manifest("hornero-volume")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (3, 1, 0))
        self.assertGreaterEqual(manifest["pluginKit"], 7)

        for fname in ("Main.qml", "Dashboard.qml"):
            src = read_text("hornero-volume", fname)
            self.assertIn("Audio.sinks", src, fname)
            self.assertIn("Audio.defaultSinkId", src, fname)
            self.assertIn("Audio.setOutputDevice(", src, fname)
            self.assertIn("UiActionRow {", src, fname)
            self.assertNotIn("Switch output devices in the shell audio settings.", src, fname)

    def test_microphone_input_slider_and_device_selector(self):
        manifest = read_manifest("hornero-microphone")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (3, 1, 0))
        self.assertGreaterEqual(manifest["pluginKit"], 7)

        for fname in ("Main.qml", "Dashboard.qml"):
            src = read_text("hornero-microphone", fname)
            self.assertIn("UiSlider {", src, fname)
            self.assertIn("Audio.sourceVolume", src, fname)
            self.assertIn("Audio.setSourceVolume(", src, fname)
            self.assertIn("enabled: Audio.hasSource && !Audio.sourceMuted", src, fname)
            self.assertIn("Qt.binding(() => Audio.sourceVolume)", src, fname)
            self.assertIn("Audio.sources", src, fname)
            self.assertIn("Audio.defaultSourceId", src, fname)
            self.assertIn("Audio.setInputDevice(", src, fname)
            self.assertIn("UiActionRow {", src, fname)
            self.assertNotIn("Switch input devices in the shell audio settings.", src, fname)

    def test_studio_jobs_direct_controls(self):
        manifest = read_manifest("hornero-studio-jobs")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (2, 2, 0))
        self.assertNotIn("Read-only", manifest["description"])

        src = read_text("hornero-studio-jobs", "Main.qml")
        self.assertIn('"studio", "jobs", "log"', src)
        self.assertIn('"studio", "jobs", "cancel"', src)
        self.assertIn('"studio", "jobs", "run", id, "--yes"', src)
        self.assertIn("armedRunId", src)
        self.assertIn('i18n.tr("Confirm run")', src)
        self.assertIn('i18n.tr("Run")', src)
        self.assertIn('i18n.tr("Cancel")', src)
        self.assertIn('i18n.tr("Log")', src)
        self.assertIn("_queuedRefresh", src)
        self.assertIn("!root._pendingLog", src)
        self.assertIn('glyph: "refresh"', src)
        self.assertNotIn("never submits, runs or cancels", src)

    def test_pomodoro_mode_set_fix_and_inline_toggle(self):
        manifest = read_manifest("hornero-pomodoro")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (4, 1, 4))

        src = read_text("hornero-pomodoro", "Main.qml")
        self.assertIn('command: ["horneroctl", "mode", "set", root.hookTarget]', src)
        self.assertNotIn('"experience", "set"', src)
        self.assertIn("UiToggle {", src)
        self.assertIn('i18n.tr("Focus mode while running")', src)
        self.assertIn('pluginSettings.setValue("experienceHook"', src)
        self.assertIn("_pendingHookTarget", src)
        self.assertNotIn("see Settings", src)

    def test_gaming_hud_power_profile_switcher(self):
        manifest = read_manifest("hornero-gaming-hud")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (1, 1, 0))
        self.assertGreaterEqual(manifest["pluginKit"], 7)

        for fname in ("Main.qml", "Dashboard.qml"):
            src = read_text("hornero-gaming-hud", fname)
            self.assertIn("UiSegmentedControl {", src, fname)
            self.assertIn("Power.setProfile(", src, fname)
            self.assertIn('i18n.tr("Saver")', src, fname)
            self.assertIn('i18n.tr("Balanced")', src, fname)
            self.assertIn('i18n.tr("Perf")', src, fname)
            self.assertIn("value: Power.profile || hud.perfProfile", src, fname)

    def test_weather_inline_location_units_and_refresh(self):
        manifest = read_manifest("hornero-weather")
        self.assertGreaterEqual(version_tuple(manifest["version"]), (3, 2, 0))
        self.assertGreaterEqual(manifest["pluginKit"], 7)

        for fname in ("Bar.qml", "Main.qml"):
            src = read_text("hornero-weather", fname)
            self.assertIn("UiTextField {", src, fname)
            self.assertIn("Weather.setLocation(", src, fname)
            self.assertIn("UiSegmentedControl {", src, fname)
            self.assertIn("Weather.setUseFahrenheit(", src, fname)
            self.assertIn("Weather.refresh()", src, fname)
            self.assertIn('i18n.tr("Apply")', src, fname)
            self.assertNotIn("Set a location in Settings", src, fname)
            self.assertNotIn("set a location in Settings", src, fname)

        bar = read_text("hornero-weather", "Bar.qml")
        self.assertIn("popover.hostOpen", bar)
        self.assertIn("popover.dismiss()", bar)

    def test_equalizer_remains_locked_spectrum_analyser(self):
        manifest = read_manifest("hornero-equalizer")
        self.assertEqual(manifest["capabilities"]["processCommands"], [])
        src = read_text("hornero-equalizer", "Main.qml")
        self.assertNotIn("UiSlider", src)
        self.assertNotIn("UiSegmentedControl", src)


@unittest.skipUnless(NODE, "node is required to execute StudioAudioStore JS logic")
class StudioAudioStoreLogicTests(unittest.TestCase):
    def _run_store(self, body: str):
        src = read_text("hornero-studio-audio", "StudioAudioStore.js").replace(".pragma library", "", 1)
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "store_test.js"
            p.write_text(src + "\n" + body, encoding="utf-8")
            res = subprocess.run([NODE, str(p)], capture_output=True, text=True, check=True)
        return json.loads(res.stdout)

    def test_action_lock_syncs_and_surfaces_refusal_without_corrupting_snapshot(self):
        driver = """
const bar = nextOwnerId();
const dash = nextOwnerId();
const tile = nextOwnerId();
const seen = { bar: [], dash: [], tile: [] };
subscribe((snap, follow, act) => seen.bar.push({ snap, act }));
subscribe((snap, follow, act) => seen.dash.push({ snap, act }));
subscribe((snap, follow, act) => seen.tile.push({ snap, act }));

finishFetch(bar, { loaded: true, available: true, mode: "balanced", performance: false });
const lock1 = tryStartAction(bar, "perf:on");
const lock2 = tryStartAction(tile, "perf:on"); // locked while bar holds action
// Simulate refusal when powerprofilesctl is already performance outside Studio
finishAction(bar, null, "current profile is already performance outside Studio Temporary Performance");
const lock3 = tryStartAction(dash, "audio:low-latency");
finishAction(dash, { loaded: true, available: true, mode: "low-latency", performance: false }, "");

process.stdout.write(JSON.stringify({ lock1, lock2, lock3, seen, snapshot }));
"""
        got = self._run_store(driver)
        self.assertTrue(got["lock1"])
        self.assertFalse(got["lock2"])
        self.assertTrue(got["lock3"])
        self.assertEqual(got["snapshot"]["mode"], "low-latency")
        self.assertFalse(got["snapshot"]["performance"])
        # Refusal surfaced to all surfaces with inFlight cleared and snapshot preserved
        refusal_tile = got["seen"]["tile"][2]
        self.assertFalse(refusal_tile["act"]["inFlight"])
        self.assertIn("outside Studio", refusal_tile["act"]["message"])
        self.assertFalse(refusal_tile["snap"]["performance"])

    def test_release_owner_clears_abandoned_action_lock(self):
        driver = """
const ownerA = nextOwnerId();
const ownerB = nextOwnerId();
const a1 = tryStartAction(ownerA, "audio:advanced");
releaseOwner(ownerA);
const b1 = tryStartAction(ownerB, "audio:balanced");
process.stdout.write(JSON.stringify({ a1, b1, act: currentActionState() }));
"""
        got = self._run_store(driver)
        self.assertTrue(got["a1"])
        self.assertTrue(got["b1"])
        self.assertTrue(got["act"]["inFlight"])


@unittest.skipUnless(HORNEROCTL, "horneroctl is required for live CLI contract checks")
class LiveHorneroCtlContractTests(unittest.TestCase):
    def test_studio_mode_and_jobs_cli_roundtrip_in_isolated_env(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            env = dict(os.environ)
            env["XDG_CONFIG_HOME"] = str(tmp_path / "config")
            env["XDG_STATE_HOME"] = str(tmp_path / "state")
            env["HORNERO_STUDIO_MODE_FILE"] = str(tmp_path / "studio-mode.json")
            env["HORNERO_STUDIO_JOBS_DIR"] = str(tmp_path / "studio-jobs")

            def run_ctl(*args):
                return subprocess.run(
                    [HORNEROCTL, "--json", *args],
                    env=env,
                    capture_output=True,
                    text=True,
                    check=True,
                )

            initial = json.loads(run_ctl("studio", "mode").stdout)
            self.assertTrue(initial["ok"])
            self.assertEqual(initial["data"]["audio_mode"], "balanced")

            ll = json.loads(run_ctl("studio", "mode", "audio", "low-latency", "--yes").stdout)
            self.assertTrue(ll["ok"])
            self.assertEqual(ll["data"]["audio_mode"], "low-latency")

            restored = json.loads(run_ctl("studio", "mode", "restore").stdout)
            self.assertTrue(restored["ok"])
            self.assertEqual(restored["data"]["audio_mode"], "balanced")

            # Studio jobs: submit -> list -> cancel -> log
            sample_in = tmp_path / "in.mp4"
            sample_in.write_bytes(b"test")
            sample_out = tmp_path / "out.mp4"
            submitted = json.loads(run_ctl(
                "studio", "jobs", "submit",
                "--adapter", "ffmpeg-export",
                "--input", str(sample_in),
                "--output", str(sample_out),
            ).stdout)
            self.assertTrue(submitted["ok"])
            job_id = submitted["data"]["id"]

            listed = json.loads(run_ctl("studio", "jobs", "list").stdout)
            self.assertTrue(listed["ok"])
            self.assertEqual(listed["data"]["count"], "1")
            self.assertIn(f"{job_id}\tqueued\tffmpeg-export", listed["data"]["job_0"])

            cancelled = json.loads(run_ctl("studio", "jobs", "cancel", job_id).stdout)
            self.assertTrue(cancelled["ok"])
            self.assertEqual(cancelled["data"]["state"], "cancelled")

            log_res = json.loads(run_ctl("studio", "jobs", "log", job_id).stdout)
            self.assertTrue(log_res["ok"])


if __name__ == "__main__":
    unittest.main()
