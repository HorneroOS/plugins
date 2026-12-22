"""Bar popovers of the official plugins follow the native popout pattern:
subtitle header, caption state line, UiDetailRow label/value rows."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# Pomodoro 4 graduated to an interactive timer/progress layout in #81;
# studio-audio uses the native popout layout with PluginKit 7 direct controls.
POPOVERS = ["hornero-studio-audio"]


def test_popovers_use_native_pattern():
    for pid in POPOVERS:
        src = (ROOT / "plugins" / pid / "Main.qml").read_text(encoding="utf-8")
        popover = src.split("UiPopover {")[1]
        assert 'role: "subtitle"' in popover, pid
        assert "UiDetailRow {" in popover, pid
        assert 'role: "title"' not in popover, pid
        assert "UiMetric {" not in popover, pid
        assert "UiChip {" not in popover, pid
        manifest = json.loads((ROOT / "plugins" / pid / "manifest.json").read_text())
        # studio-audio moved to 2.6.0 for PluginKit 7 direct controls.
        expected = "2.6.0" if pid == "hornero-studio-audio" else "1.2.74"
        assert manifest["marketplace"]["compatibility"]["minShellVersion"] == expected, pid
