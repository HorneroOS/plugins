"""Static enforcement of Hornero Signal Visual Personality & Motion System contracts across all 37 plugins."""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGINS_DIR = ROOT / "plugins"
CATALOG_PATH = ROOT / "catalog.json"

HEX_COLOR_RE = re.compile(r'["\']#[0-9A-Fa-f]{3,8}["\']')
NAMED_COLOR_RE = re.compile(
    r'\b(?:color|border\.color|fillStyle|strokeStyle)\s*[:=]\s*["\']'
    r'(?:red|white|black|gray|grey|blue|green|yellow|orange|purple|pink|cyan|magenta)["\']',
    re.IGNORECASE,
)
RAW_RADIUS_RE = re.compile(r"\bradius\s*:\s*\d+(?:\.\d+)?\b")
RAW_DURATION_RE = re.compile(r"\bduration\s*:\s*\d+(?:\.\d+)?\b")
ANIMATION_TYPE_RE = re.compile(
    r"\b(?:NumberAnimation|PropertyAnimation|ColorAnimation|PauseAnimation|"
    r"SmoothedAnimation|SpringAnimation)\b"
)
RAW_EASING_RE = re.compile(r"\beasing\.(?:type|bezierCurve)\s*:\s*(?!Theme\.anim\.curves\.)")


def strip_qml_comments(source: str) -> str:
    """Strip /* ... */ and // ... comments while keeping string literals intact."""
    out: list[str] = []
    i = 0
    n = len(source)
    in_quote: str | None = None
    while i < n:
        ch = source[i]
        if in_quote is not None:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(source[i + 1])
                i += 2
                continue
            if ch == in_quote:
                in_quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_quote = ch
            out.append(ch)
            i += 1
            continue
        if ch == "/" and i + 1 < n and source[i + 1] == "/":
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch == "/" and i + 1 < n and source[i + 1] == "*":
            i += 2
            while i + 1 < n and not (source[i] == "*" and source[i + 1] == "/"):
                if source[i] == "\n":
                    out.append("\n")
                i += 1
            i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def extract_blocks(source: str, keyword: str) -> list[str]:
    """Return balanced `{ ... }` blocks starting with `<keyword> {`."""
    blocks: list[str] = []
    pattern = re.compile(rf"\b{re.escape(keyword)}\s*\{{")
    for match in pattern.finditer(source):
        start = match.end() - 1
        depth = 0
        i = start
        in_quote: str | None = None
        while i < len(source):
            ch = source[i]
            if in_quote is not None:
                if ch == "\\" and i + 1 < len(source):
                    i += 2
                    continue
                if ch == in_quote:
                    in_quote = None
            elif ch in ('"', "'"):
                in_quote = ch
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    blocks.append(source[match.start() : i + 1])
                    break
            i += 1
    return blocks


def official_plugin_ids() -> list[str]:
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    return [entry["id"] for entry in catalog["plugins"]]


def all_plugin_qml_files() -> list[Path]:
    files: list[Path] = []
    for pid in official_plugin_ids():
        files.extend(sorted((PLUGINS_DIR / pid).rglob("*.qml")))
    return files


class PersonalityAndMotionTests(unittest.TestCase):
    def test_catalog_covers_37_official_plugins(self):
        ids = official_plugin_ids()
        self.assertEqual(len(ids), 37)
        for pid in ids:
            self.assertTrue((PLUGINS_DIR / pid / "manifest.json").is_file(), pid)

    def test_zero_hardcoded_hex_or_named_colors(self):
        violations: list[str] = []
        for path in all_plugin_qml_files():
            clean = strip_qml_comments(path.read_text(encoding="utf-8"))
            for lineno, line in enumerate(clean.splitlines(), 1):
                if "placeholderText" in line:
                    continue
                if HEX_COLOR_RE.search(line) or NAMED_COLOR_RE.search(line):
                    violations.append(f"{path.relative_to(ROOT)}:{lineno}: {line.strip()}")
        self.assertEqual(violations, [])

    def test_zero_raw_radius_literals(self):
        violations: list[str] = []
        for path in all_plugin_qml_files():
            clean = strip_qml_comments(path.read_text(encoding="utf-8"))
            for lineno, line in enumerate(clean.splitlines(), 1):
                if RAW_RADIUS_RE.search(line):
                    violations.append(f"{path.relative_to(ROOT)}:{lineno}: {line.strip()}")
        self.assertEqual(violations, [])

    def test_custom_rectangles_and_canvases_inherit_personality_and_palette(self):
        rect_violations: list[str] = []
        canvas_violations: list[str] = []
        for path in all_plugin_qml_files():
            rel = str(path.relative_to(ROOT))
            clean = strip_qml_comments(path.read_text(encoding="utf-8"))
            for block in extract_blocks(clean, "Rectangle"):
                if "radius:" in block and "radius: width / 2" not in block and "radius: height / 2" not in block:
                    if "Theme.personalityMeta" not in block or "Theme.rounding." not in block:
                        rect_violations.append(f"{rel}: Rectangle radius must use Theme.personalityMeta with Theme.rounding fallback")
                if "color:" in block and "Theme.palette." not in block and '"transparent"' not in block:
                    rect_violations.append(f"{rel}: Rectangle color must use Theme.palette.*")
            for block in extract_blocks(clean, "Canvas"):
                if "Theme.palette." not in block:
                    canvas_violations.append(f"{rel}: Canvas must paint with Theme.palette.*")
                if "onRevisionChanged" not in clean or "Theme.personality" not in clean:
                    canvas_violations.append(f"{rel}: Canvas host must repaint on Theme.revision and Theme.personality")
        self.assertEqual(rect_violations, [])
        self.assertEqual(canvas_violations, [])

    def test_motion_system_compliance(self):
        violations: list[str] = []
        for path in all_plugin_qml_files():
            rel = str(path.relative_to(ROOT))
            clean = strip_qml_comments(path.read_text(encoding="utf-8"))
            for lineno, line in enumerate(clean.splitlines(), 1):
                if RAW_DURATION_RE.search(line):
                    violations.append(f"{rel}:{lineno}: raw duration literal: {line.strip()}")
                if RAW_EASING_RE.search(line):
                    violations.append(f"{rel}:{lineno}: non-Theme easing curve: {line.strip()}")
            for match in ANIMATION_TYPE_RE.finditer(clean):
                # Require any declared QML animation block to consult Theme motion tokens.
                if not any(tok in clean for tok in ("Theme.effectiveDuration", "Theme.duration", "Theme.anim")):
                    violations.append(f"{rel}: uses {match.group(0)} without Theme motion tokens")
        metronome = (PLUGINS_DIR / "hornero-metronome" / "Main.qml").read_text(encoding="utf-8")
        self.assertIn("Theme.effectiveDuration(", metronome)
        self.assertIn("Theme.reducedMotion", metronome)
        self.assertEqual(violations, [])

    def test_all_ui_plugins_consume_theme_tokens(self):
        missing: list[str] = []
        for pid in official_plugin_ids():
            manifest = json.loads((PLUGINS_DIR / pid / "manifest.json").read_text(encoding="utf-8"))
            if manifest.get("placement", "background") == "background":
                continue
            combined = "\n".join(p.read_text(encoding="utf-8") for p in (PLUGINS_DIR / pid).rglob("*.qml"))
            if "Theme." not in combined:
                missing.append(pid)
        self.assertEqual(missing, [])


if __name__ == "__main__":
    unittest.main()
