"""Regression tests for catalogue hardening fixes and Gaming Essentials plugins."""

import json
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGINS = ROOT / "plugins"
NODE = shutil.which("node")


def read(plugin_id: str, filename: str = "Main.qml") -> str:
    return (PLUGINS / plugin_id / filename).read_text(encoding="utf-8")


def run_library_js(exprs: list[str]):
    src = (PLUGINS / "hornero-game-library" / "LibraryLogic.js").read_text(encoding="utf-8")
    src = src.replace(".pragma library", "", 1)
    driver = (
        "const cases = JSON.parse(require('fs').readFileSync(process.argv[2], 'utf8'));\n"
        "process.stdout.write(JSON.stringify(cases.map(c => eval(c))));\n"
    )
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp) / "lib.js"
        cases_file = Path(tmp) / "cases.json"
        script.write_text(src + "\n" + driver, encoding="utf-8")
        cases_file.write_text(json.dumps(exprs), encoding="utf-8")
        out = subprocess.run([NODE, str(script), str(cases_file)], capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


def run_gaming_hud_js(exprs: list[str]):
    src = (PLUGINS / "hornero-gaming-hud" / "GamingHudStore.js").read_text(encoding="utf-8")
    src = src.replace(".pragma library", "", 1)
    driver = (
        "const cases = JSON.parse(require('fs').readFileSync(process.argv[2], 'utf8'));\n"
        "process.stdout.write(JSON.stringify(cases.map(c => eval(c))));\n"
    )
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp) / "hud.js"
        cases_file = Path(tmp) / "cases.json"
        script.write_text(src + "\n" + driver, encoding="utf-8")
        cases_file.write_text(json.dumps(exprs), encoding="utf-8")
        out = subprocess.run([NODE, str(script), str(cases_file)], capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


class HardeningRegressionTests(unittest.TestCase):
    def test_hosted_bar_popouts_use_host_open_and_dismiss(self):
        bar_files = (
            ("hornero-ai-usage", "Bar.qml"),
            ("hornero-github-stats", "Bar.qml"),
            ("hornero-countdown", "Main.qml"),
            ("hornero-equalizer", "Main.qml"),
            ("hornero-pomodoro", "Main.qml"),
            ("hornero-studio-audio", "Main.qml"),
            ("hornero-tailscale", "Bar.qml"),
            ("hornero-weather", "Bar.qml"),
            ("hornero-world-clock", "Bar.qml"),
        )
        for pid, fname in bar_files:
            src = read(pid, fname)
            self.assertIn("popover.hostOpen", src, f"{pid}/{fname}")
            self.assertNotIn("popover.close()", src, f"{pid}/{fname}")
            self.assertNotRegex(src, re.compile(r"popover\.visible"), f"{pid}/{fname}")
        self.assertIn("popover.dismiss()", read("hornero-ai-usage", "Bar.qml"))
        self.assertIn("popover.dismiss()", read("hornero-github-stats", "Bar.qml"))

    def test_bar_popovers_never_bind_stack_to_host_orientation(self):
        for pid, fname in (
            ("hornero-ai-usage", "Bar.qml"),
            ("hornero-battery", "Main.qml"),
            ("hornero-countdown", "Main.qml"),
            ("hornero-gaming-hud", "Main.qml"),
            ("hornero-metronome", "Main.qml"),
            ("hornero-microphone", "Main.qml"),
            ("hornero-now-playing", "Main.qml"),
            ("hornero-pomodoro", "Main.qml"),
            ("hornero-studio-audio", "Main.qml"),
            ("hornero-volume", "Main.qml"),
            ("hornero-weather", "Bar.qml"),
        ):
            src = read(pid, fname)
            popover_section = src.split("UiPopover {", 1)[1]
            self.assertNotIn("root.hostOrientation", popover_section, f"{pid}/{fname}")
            self.assertNotIn("root.hostCompact", popover_section, f"{pid}/{fname}")

    def test_audit_functional_fixes(self):
        self.assertIn("UiScrollArea", read("hornero-github-stats", "DevPulse.qml"))
        self.assertIn("lostExit", read("hornero-git-board", "Main.qml"))
        self.assertIn("hookLostExit", read("hornero-pomodoro", "Main.qml"))
        self.assertIn("Theme", read("hornero-moon-phase", "Main.qml"))
        self.assertIn("onRevisionChanged", read("hornero-moon-phase", "Main.qml"))
        self.assertIn('domain: "time"', read("hornero-moon-phase", "Main.qml"))
        self.assertIn('domain: "time"', read("hornero-moon-phase", "Bar.qml"))
        self.assertNotIn("Timer {", read("hornero-moon-phase", "Main.qml"))
        self.assertNotIn("Timer {", read("hornero-moon-phase", "Bar.qml"))
        self.assertIn("Flow {", read("hornero-system-insight", "Main.qml"))
        self.assertIn("minTempF", read("hornero-weather", "Main.qml"))
        self.assertIn("yyyy-MM-dd HH:mm", read("hornero-uptime", "Main.qml"))
        self.assertIn("yyyy-MM-dd HH:mm", read("hornero-uptime", "Dashboard.qml"))
        self.assertIn('Theme.experience !== "gaming"', read("hornero-device-battery", "Main.qml"))
        self.assertIn("hostCalendarEvents", read("hornero-calendar", "Main.qml"))
        self.assertIn("hostCalendarEvents", read("hornero-agenda", "Main.qml"))

    def test_clipboard_opt_in_and_equalizer_visualizer_copy(self):
        clip_manifest = json.loads(read("hornero-clipboard", "manifest.json"))
        self.assertFalse(clip_manifest["capabilities"]["settings"]["recording"]["default"])
        self.assertIn('pluginSettings.value("recording", false) === true', read("hornero-clipboard", "Launcher.qml"))
        self.assertIn('pluginSettings.value("recording", false) === true', read("hornero-clipboard", "Main.qml"))

        eq_manifest = json.loads(read("hornero-equalizer", "manifest.json"))
        self.assertEqual(eq_manifest["id"], "hornero-equalizer")
        self.assertIn("Spectrum Visualizer", eq_manifest["name"])
        self.assertIn("EasyEffects", eq_manifest["description"])

    def test_shared_stores_prevent_multi_surface_polling_duplication(self):
        for pid, store in (
            ("hornero-ai-usage", "UsageStore.js"),
            ("hornero-github-stats", "GithubStore.js"),
            ("hornero-studio-audio", "StudioAudioStore.js"),
            ("hornero-tailscale", "TailscaleStore.js"),
        ):
            manifest = json.loads(read(pid, "manifest.json"))
            self.assertIn(store, manifest["files"], pid)
            self.assertTrue((PLUGINS / pid / store).is_file(), f"{pid}/{store}")
            store_src = read(pid, store)
            self.assertIn("releaseOwner", store_src, f"{pid}/{store}")
        self.assertIn("releaseOwner", read("hornero-gaming-hud", "GamingHudStore.js"))
        self.assertIn("releaseOwner", read("hornero-gaming-hud", "GamingHudData.qml"))
        self.assertIn("hasResult", read("hornero-tailscale", "TailscaleStore.js"))
        self.assertIn("binaryMissing", read("hornero-tailscale", "TailscaleStore.js"))
        for fname in ("Main.qml", "Bar.qml", "Tile.qml"):
            ts_src = read("hornero-tailscale", fname)
            self.assertIn("binaryMissing", ts_src, f"hornero-tailscale/{fname}")
            self.assertIn("!root.binaryMissing", ts_src, f"hornero-tailscale/{fname}")
        self.assertIn("_waitingFollowUp", read("hornero-tailscale", "Tile.qml"))
        self.assertIn('root.hostOrientation === "vertical"', read("hornero-tailscale", "Bar.qml"))
        self.assertIn("releaseOwner", read("hornero-game-library", "LibraryData.qml"))
        self.assertIn("steamVdfFlatpak", read("hornero-game-library", "LibraryData.qml"))
        self.assertIn("/.config/lutris/games", read("hornero-game-library", "LibraryData.qml"))
        self.assertIn("Manifests/*.item", read("hornero-game-library", "LibraryData.qml"))
        self.assertIn("-readonly", read("hornero-game-library", "LibraryData.qml"))
        self.assertNotIn("user.json", read("hornero-game-library", "LibraryData.qml"))

    def test_polling_plugins_guard_missing_binaries_and_gaming_mode(self):
        for pid, fname in (
            ("hornero-ai-usage", "UsageData.qml"),
            ("hornero-device-battery", "Main.qml"),
            ("hornero-git-board", "Main.qml"),
            ("hornero-github-stats", "GithubData.qml"),
            ("hornero-port-watch", "Main.qml"),
            ("hornero-studio-audio", "Main.qml"),
            ("hornero-studio-audio", "Dashboard.qml"),
            ("hornero-studio-audio", "Tile.qml"),
            ("hornero-studio-jobs", "Main.qml"),
        ):
            src = read(pid, fname)
            self.assertIn("binaryMissing", src, f"{pid}/{fname}")
        self.assertIn("_allRuntimesMissing", read("hornero-containers", "Main.qml"))
        self.assertIn("missingGh", read("hornero-forge-board", "Main.qml"))
        for pid, fname in (
            ("hornero-ai-usage", "Agents.qml"),
            ("hornero-ai-usage", "Bar.qml"),
            ("hornero-clipboard", "Main.qml"),
            ("hornero-clipboard", "Launcher.qml"),
            ("hornero-toolbox", "Main.qml"),
        ):
            src = read(pid, fname)
            self.assertIn('Theme.experience !== "gaming"', src, f"{pid}/{fname}")
        self.assertIn('root.hostOrientation === "vertical"', read("hornero-countdown", "Main.qml"))
        self.assertIn('root.hostOrientation === "vertical"', read("hornero-pomodoro", "Main.qml"))
        self.assertIn('root.hostOrientation === "vertical"', read("hornero-moon-phase", "Bar.qml"))

    def test_gaming_hud_has_no_overlays_notifications_or_gaming_polling(self):
        for fname in ("Main.qml", "Dashboard.qml", "GamingHudData.qml"):
            src = read("hornero-gaming-hud", fname)
            self.assertNotIn("Notifications", src, fname)
            self.assertNotIn("Companion.react", src, fname)
            self.assertNotIn("PanelWindow", src, fname)
        data = read("hornero-gaming-hud", "GamingHudData.qml")
        self.assertIn("running: root.active && !root.gamingExperience", data)
        self.assertIn("_allMissing", data)
        self.assertIn("_hcMissing", data)

    def test_game_library_has_no_timers_or_network(self):
        manifest = json.loads(read("hornero-game-library", "manifest.json"))
        self.assertEqual(manifest["capabilities"]["networkHosts"], [])
        for fname in ("Main.qml", "Bar.qml"):
            src = read("hornero-game-library", fname)
            self.assertNotIn("Timer {", src, fname)
            self.assertNotIn("XMLHttpRequest", src, fname)


@unittest.skipUnless(NODE, "node is required to execute Gaming Essentials JS logic")
class GamingEssentialsLogicTests(unittest.TestCase):
    def test_steam_vdf_and_acf_parsing(self):
        vdf = '"libraryfolders"\n{\n  "0"\n  {\n    "path" "/home/user/.local/share/Steam"\n  }\n  "1"\n  {\n    "path" "/mnt/games/SteamLibrary"\n  }\n}'
        acf = '"AppState"\n{\n  "appid" "1245620"\n  "name" "ELDEN RING"\n  "StateFlags" "4"\n  "SizeOnDisk" "53687091200"\n  "UserConfig"\n  {\n    "platform_override_dest" "linux"\n  }\n}'
        proton_acf = '"AppState"\n{\n  "appid" "228980"\n  "name" "Steamworks Common Redistributables"\n  "StateFlags" "4"\n}'
        got = run_library_js([
            f"parseVdfLibraries({json.dumps(vdf)})",
            f"parseSteamAcf({json.dumps(acf)})",
            f"parseSteamAcf({json.dumps(proton_acf)})",
        ])
        self.assertEqual(got[0], ["/home/user/.local/share/Steam", "/mnt/games/SteamLibrary"])
        self.assertEqual(got[1]["id"], "1245620")
        self.assertEqual(got[1]["title"], "ELDEN RING")
        self.assertEqual(got[1]["store"], "steam")
        self.assertEqual(got[1]["runtime"], "Proton")
        self.assertTrue(got[1]["installed"])
        self.assertIsNone(got[2])

    def test_heroic_lutris_and_safe_launch_uri(self):
        heroic = json.dumps([
            {"app_name": "Sugar", "title": "Celeste", "platform": "linux", "is_dlc": False},
            {"app_name": "Bad;Id", "title": "Invalid", "platform": "windows"},
        ])
        lutris = "name: Hollow Knight\ngame_slug: hollow-knight\nrunner: wine\nwine:\n  version: wine-ge-8-26\n"
        got = run_library_js([
            f"parseHeroicInstalled({json.dumps(heroic)}, 'legendary')",
            f"parseLutrisYaml({json.dumps(lutris)}, '/tmp/hollow-knight-1.yml')",
            "launchUri({store:'steam', id:'1245620'})",
            "launchUri({store:'steam', id:'bad'})",
            "launchUri({store:'heroic', id:'Sugar', runner:'legendary'})",
            "launchUri({store:'lutris', id:'hollow-knight'})",
            "formatSizeGib(53687091200)",
        ])
        self.assertEqual(len(got[0]), 1)
        self.assertEqual(got[0][0]["title"], "Celeste")
        self.assertEqual(got[0][0]["runtime"], "Native")
        self.assertEqual(got[1]["id"], "hollow-knight")
        self.assertEqual(got[1]["runtime"], "wine-ge-8-26")
        self.assertEqual(got[2], "steam://rungameid/1245620")
        self.assertEqual(got[3], "")
        self.assertEqual(got[4], "heroic://launch/legendary/Sugar")
        self.assertEqual(got[5], "lutris:rungame/hollow-knight")
        self.assertEqual(got[6], "50 GiB")

    def test_heroic_nile_library_join_and_yaml_extension(self):
        nile_lib = json.dumps([
            {"id": "amzn1.adg.product.abc", "product": {"id": "amzn1.adg.product.abc", "title": "Chivalry 2"}},
        ])
        nile_installed = json.dumps([
            {"app_name": "amzn1.adg.product.abc", "platform": "windows", "install_size": 21474836480},
        ])
        got = run_library_js([
            f"parseHeroicInstalled({json.dumps(nile_installed)}, 'nile', parseNileLibrary({json.dumps(nile_lib)}))",
            "parseLutrisYaml('name: Crosscode\\nrunner: linux\\n', '/home/u/.config/lutris/games/crosscode-2.yaml')",
        ])
        self.assertEqual(len(got[0]), 1)
        self.assertEqual(got[0][0]["title"], "Chivalry 2")
        self.assertEqual(got[0][0]["runner"], "nile")
        self.assertEqual(got[1]["id"], "crosscode")
        self.assertEqual(got[1]["runtime"], "Native")

    def test_gaming_hud_parsers(self):
        upower = (
            "Device: /org/freedesktop/UPower/devices/gaming_input_pad\n"
            "  model: DualSense Wireless Controller\n"
            "  gaming-input\n"
            "    present: yes\n"
            "    state: discharging\n"
            "    percentage: 65%\n"
            "Device: /org/freedesktop/UPower/devices/mouse_hid\n"
            "  model: Mouse\n"
            "  mouse\n"
            "    present: yes\n"
            "    percentage: 80%\n"
        )
        got = run_gaming_hud_js([
            "parseGameModeStatus(0, 'gamemode is active\\n')",
            "parseGameModeStatus(0, 'gamemode is inactive\\n')",
            "parseGameModeStatus(127, '')",
            "parseToolVersion(0, 'gamescope version 3.14.2\\n')",
            "parseToolVersion(0, 'v0.7.2\\n')",
            f"parseControllers({json.dumps(upower)})",
        ])
        self.assertEqual(got[0], {"available": True, "active": True})
        self.assertEqual(got[1], {"available": True, "active": False})
        self.assertEqual(got[2], {"available": False, "active": False})
        self.assertEqual(got[3], "3.14.2")
        self.assertEqual(got[4], "0.7.2")
        self.assertEqual(len(got[5]), 1)
        self.assertEqual(got[5][0]["model"], "DualSense Wireless Controller")
        self.assertEqual(got[5][0]["percent"], 65)

    def test_epic_item_and_lutris_db_and_legendary_cli_parsing(self):
        epic_ok = json.dumps({
            "AppName": "Fortnite",
            "DisplayName": "Fortnite",
            "InstallSize": 75161927680,
            "bIsIncompleteInstall": False,
            "bIsApplication": True,
            "MainGameAppName": "Fortnite",
            "refresh_token": "SECRET_SHOULD_NEVER_APPEAR"
        })
        epic_incomplete = json.dumps({
            "AppName": "IncompleteGame",
            "DisplayName": "Incomplete",
            "bIsIncompleteInstall": True,
            "bIsApplication": True,
        })
        epic_dlc = json.dumps({
            "AppName": "FortniteDLC1",
            "DisplayName": "Season Pack",
            "bIsIncompleteInstall": False,
            "bIsApplication": True,
            "MainGameAppName": "Fortnite",
        })
        epic_eos = json.dumps({
            "AppName": "EpicOnlineServices",
            "DisplayName": "Epic Online Services",
            "bIsIncompleteInstall": False,
            "bIsApplication": True,
        })
        lutris_db = json.dumps([
            {"name": "Alan Wake 2", "slug": "alan-wake-2", "runner": "wine", "installed": 1, "lastplayed": 1700000000},
            {"name": "Uninstalled", "slug": "uninstalled-game", "runner": "linux", "installed": 0, "lastplayed": 0},
        ])
        legendary_cli = json.dumps([
            {"app_name": "Pigeon", "title": "Rocket League", "platform": "windows", "is_dlc": False}
        ])
        got = run_library_js([
            f"parseEpicItem({json.dumps(epic_ok)}, '/home/u/.wine/drive_c/ProgramData/Epic/EpicGamesLauncher/Data/Manifests/abc.item')",
            f"parseEpicItem({json.dumps(epic_incomplete)}, '/tmp/a.item')",
            f"parseEpicItem({json.dumps(epic_dlc)}, '/tmp/b.item')",
            f"parseEpicItem({json.dumps(epic_eos)}, '/tmp/c.item')",
            "launchUri({store:'epic', id:'Fortnite'})",
            f"parseLutrisDbJson({json.dumps(lutris_db)})",
            f"parseHeroicInstalled({json.dumps(legendary_cli)}, 'legendary-cli')",
            "launchUri({store:'heroic', id:'Pigeon', runner:'legendary-cli'})",
        ])
        self.assertEqual(got[0]["id"], "Fortnite")
        self.assertEqual(got[0]["title"], "Fortnite")
        self.assertEqual(got[0]["store"], "epic")
        self.assertEqual(got[0]["storeLabel"], "Epic")
        self.assertEqual(got[0]["runtime"], "Wine/Proton")
        self.assertNotIn("SECRET_SHOULD_NEVER_APPEAR", json.dumps(got[0]))
        self.assertIsNone(got[1])
        self.assertIsNone(got[2])
        self.assertIsNone(got[3])
        self.assertEqual(got[4], "")
        self.assertEqual(len(got[5]), 1)
        self.assertEqual(got[5][0]["id"], "alan-wake-2")
        self.assertEqual(got[5][0]["store"], "lutris")
        self.assertEqual(got[6][0]["storeLabel"], "Legendary")
        self.assertEqual(got[7], "")

    def test_gaming_hud_perf_kernel_and_doctor_parsers(self):
        perf_json = json.dumps({
            "command": "perf status",
            "ok": True,
            "data": {
                "active_profile": "competitive-gaming",
                "sched_ext_supported": "true",
                "sched_ext_state": "enabled",
                "active_scx_scheduler": "scx_bpfland",
                "effective_scheduler": "scx_bpfland",
                "power_profile": "performance",
            },
        })
        perf_eevdf_json = json.dumps({
            "command": "perf status",
            "ok": True,
            "data": {
                "active_profile": "balanced",
                "sched_ext_supported": "true",
                "sched_ext_state": "disabled",
                "active_scx_scheduler": "",
                "effective_scheduler": "eevdf (native)",
                "power_profile": "balanced",
            },
        })
        perf_unsupported_json = json.dumps({
            "command": "perf status",
            "ok": True,
            "data": {
                "active_profile": "gaming",
                "sched_ext_supported": "false",
                "sched_ext_state": "unsupported",
                "active_scx_scheduler": "",
                "effective_scheduler": "eevdf (native)",
                "power_profile": "performance",
            },
        })
        kern_eac_json = json.dumps({
            "command": "kernel status",
            "ok": True,
            "data": {
                "running_release": "7.3.6-cachyos-eac",
                "running_pkgbase": "linux-cachyos-eac",
                "sched_ext_available": "true",
                "ntsync_available": "true",
                "reboot_required": "false",
            },
        })
        kern_arch_json = json.dumps({
            "command": "kernel status",
            "ok": True,
            "data": {
                "running_release": "7.3.6-arch1-2",
                "running_pkgbase": "linux",
                "sched_ext_available": "true",
                "ntsync_available": "true",
                "eac_signed": "false",
                "reboot_required": "false",
            },
        })
        doc_ok = json.dumps({
            "command": "gaming doctor",
            "ok": True,
            "data": {"ntsync": "ok", "secure-boot": "ok", "eac-kernel-signature": "ok", "scx-scheduler": "ok"},
        })
        doc_fail = json.dumps({
            "command": "gaming doctor",
            "ok": False,
            "data": {"ntsync": "ok", "secure-boot": "warn", "scx-scheduler": "warn", "gpu-driver-coherence": "fail"},
        })
        got = run_gaming_hud_js([
            f"parsePerfStatus(0, {json.dumps(perf_json)}, 'disabled', '', 'balanced')",
            f"parsePerfStatus(0, {json.dumps(perf_eevdf_json)}, 'disabled', '', 'performance')",
            f"parsePerfStatus(0, {json.dumps(perf_unsupported_json)}, 'disabled', '', 'balanced')",
            "parsePerfStatus(127, '', 'enabled\\n', 'lavd_1.0\\n', 'performance')",
            "parsePerfStatus(127, '', 'disabled\\n', '', 'balanced')",
            "parsePerfStatus(127, '', '', '', '')",
            f"parseKernelStatus(0, {json.dumps(kern_eac_json)}, '7.3.6-arch1-2')",
            f"parseKernelStatus(0, {json.dumps(kern_arch_json)}, '7.3.6-arch1-2')",
            "parseKernelStatus(127, '', '7.3.6-arch1-2\\n')",
            f"parseGamingDoctor(0, {json.dumps(doc_ok)})",
            f"parseGamingDoctor(1, {json.dumps(doc_fail)})",
            "parseGamingDoctor(127, '')",
        ])
        self.assertEqual(got[0], {"profile": "competitive-gaming", "scxState": "enabled", "scxScheduler": "scx_bpfland"})
        self.assertEqual(got[1], {"profile": "balanced", "scxState": "disabled", "scxScheduler": ""})
        self.assertEqual(got[2], {"profile": "gaming", "scxState": "unavailable", "scxScheduler": ""})
        self.assertEqual(got[3], {"profile": "performance", "scxState": "enabled", "scxScheduler": "lavd_1.0"})
        self.assertEqual(got[4], {"profile": "balanced", "scxState": "disabled", "scxScheduler": ""})
        self.assertEqual(got[5], {"profile": "", "scxState": "unavailable", "scxScheduler": ""})
        self.assertEqual(got[6]["release"], "7.3.6-cachyos-eac")
        self.assertEqual(got[6]["kernelId"], "linux-cachyos-eac")
        self.assertTrue(got[6]["eacSigned"])
        self.assertTrue(got[6]["schedExt"])
        self.assertTrue(got[6]["ntsyncAvailable"])
        self.assertEqual(got[7]["release"], "7.3.6-arch1-2")
        self.assertEqual(got[7]["kernelId"], "linux")
        self.assertFalse(got[7]["eacSigned"])
        self.assertTrue(got[7]["schedExt"])
        self.assertTrue(got[7]["ntsyncAvailable"])
        self.assertEqual(got[8]["release"], "7.3.6-arch1-2")
        self.assertFalse(got[8]["eacSigned"])
        self.assertTrue(got[9]["available"])
        self.assertTrue(got[9]["ok"])
        self.assertEqual(got[9]["passed"], 4)
        self.assertEqual(got[9]["eacSignature"], "ok")
        self.assertEqual(got[9]["scx"], "ok")
        self.assertTrue(got[10]["available"])
        self.assertFalse(got[10]["ok"])
        self.assertEqual(got[10]["failed"], 1)
        self.assertEqual(got[10]["warned"], 2)
        self.assertEqual(got[10]["scx"], "warn")
        self.assertFalse(got[11]["available"])

        data_qml = read("hornero-gaming-hud", "GamingHudData.qml")
        self.assertIn('["horneroctl", "mode", "set", target]', data_qml)
        self.assertNotIn('"experience", "set"', data_qml)


if __name__ == "__main__":
    unittest.main()
