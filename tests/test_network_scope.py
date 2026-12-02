"""Regression tests for hornero-network-scope (R2.1 totals/fmt hardening)."""
from __future__ import annotations

import json
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGIN_DIR = ROOT / "plugins" / "hornero-network-scope"
MAIN_QML = PLUGIN_DIR / "Main.qml"


class NetworkScopeTests(unittest.TestCase):
    def test_totals_available_guards_negative_and_invalid_totals(self):
        src = MAIN_QML.read_text(encoding="utf-8")
        self.assertIn("readonly property bool totalsAvailable:", src)
        self.assertIn("valid(Network.downloadTotal)", src)
        self.assertIn("valid(Network.uploadTotal)", src)
        self.assertIn("Number(Network.downloadTotal) >= 0", src)
        self.assertIn("Number(Network.uploadTotal) >= 0", src)
        self.assertIn("available: root.totalsAvailable", src)
        self.assertNotIn("available: root.ratesAvailable", src)

    def test_fmt_handles_negative_invalid_and_pib_values(self):
        node = shutil.which("node")
        self.assertIsNotNone(node, "Node.js is required to test fmt() behavior")
        src = MAIN_QML.read_text(encoding="utf-8")

        # Extract valid() and fmt() from Main.qml and execute in Node.
        start = src.index("function valid(v)")
        end = src.index("function peakOf(samples)")
        js_snippet = src[start:end]

        script = """
const assert = require('node:assert/strict');
const fn = new Function(process.argv[1] + '\\nreturn { valid, fmt };');
const { valid, fmt } = fn();

assert.equal(fmt(undefined), "");
assert.equal(fmt(null), "");
assert.equal(fmt(NaN), "");
assert.equal(fmt(Infinity), "");
assert.equal(fmt(-Infinity), "");
assert.equal(fmt(-1), "");
assert.equal(fmt(-1024), "");
assert.equal(fmt(0), "0 B");
assert.equal(fmt(512), "512 B");
assert.equal(fmt(1024), "1.0 KiB");
assert.equal(fmt(1048576), "1.0 MiB");
assert.equal(fmt(1024 ** 3), "1.0 GiB");
assert.equal(fmt(1024 ** 4), "1.0 TiB");
assert.equal(fmt(1024 ** 5), "1.0 PiB");
assert.equal(fmt(16 * (1024 ** 5)), "16.0 PiB");
"""
        proc = subprocess.run([node, "-e", script, js_snippet], capture_output=True, text=True, check=False)
        self.assertEqual(proc.returncode, 0, proc.stderr)

    def test_manifest_and_static_plugin_contract(self):
        import importlib.util

        vp_path = ROOT / "scripts" / "validate_plugins.py"
        spec = importlib.util.spec_from_file_location("validate_plugins", vp_path)
        vp = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(vp)

        errors, warnings, _ = vp.validate_plugin_dir(PLUGIN_DIR)
        self.assertEqual(errors, [], f"errors: {errors}, warnings: {warnings}")

        manifest = json.loads((PLUGIN_DIR / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["id"], "hornero-network-scope")
        self.assertIn("network", manifest["capabilities"]["providers"])


if __name__ == "__main__":
    unittest.main()
