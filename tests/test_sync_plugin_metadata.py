from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
sys.path.insert(0, str(SCRIPTS))

import sync_plugin_metadata  # noqa: E402


class SyncPluginMetadataTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / "plugins" / "sample-widget").mkdir(parents=True)
        (self.root / "scripts").mkdir(parents=True)
        (self.root / "plugins" / "sample-widget" / "Main.qml").write_text(
            "import QtQuick\nimport Hornero.PluginKit\n"
            'Item { Translations { id: i18n; pluginId: "sample-widget" } '
            'UiText { color: Theme.palette.ink; text: i18n.tr("Hello") } }\n',
            encoding="utf-8",
        )
        (self.root / "plugins" / "sample-widget" / "README.md").write_text("# Sample\n", encoding="utf-8")
        (self.root / "plugins" / "sample-widget" / "LICENSE").write_text("MIT\n", encoding="utf-8")
        (self.root / "plugins" / "sample-widget" / "translations").mkdir()
        (self.root / "plugins" / "sample-widget" / "translations" / "es.json").write_text(
            json.dumps({"Hello": "Hola"}) + "\n",
            encoding="utf-8",
        )
        manifest = {
            "schemaVersion": 3,
            "id": "sample-widget",
            "name": "Sample Widget",
            "version": "1.0.0",
            "description": "A sample widget for metadata sync tests.",
            "author": "Test",
            "license": "MIT",
            "entrypoint": "Main.qml",
            "placement": "dashboard",
            "translations": {"sourceLocale": "en", "locales": ["es"], "directory": "translations"},
            "files": ["Main.qml", "README.md", "LICENSE", "translations/es.json"],
            "capabilities": {"processCommands": [], "networkHosts": [], "settings": {}},
        }
        (self.root / "plugins" / "sample-widget" / "manifest.json").write_text(
            json.dumps(manifest, indent=2) + "\n",
            encoding="utf-8",
        )
        (self.root / "inventory.yaml").write_text("schemaVersion: 2\ncapabilities:\n", encoding="utf-8")
        (self.root / "quality-audit.json").write_text(
            json.dumps({
                "schemaVersion": 1,
                "disclaimer": "Static quality gate only; passing is NOT graphical acceptance.",
                "entries": [],
            }, indent=2) + "\n",
            encoding="utf-8",
        )
        (self.root / "scripts" / "gen_catalog.py").write_text(
            'CATEGORIES = {\n    "hornero-agenda": "productivity",\n}\n',
            encoding="utf-8",
        )

    def tearDown(self) -> None:
        self.temp.cleanup()

    def test_repo_root_passes_check(self) -> None:
        self.assertEqual(sync_plugin_metadata.main(["--check"]), 0)

    def test_sync_scaffolds_inventory_audit_and_category_and_passes_check(self) -> None:
        self.assertEqual(
            sync_plugin_metadata.main(["--check", "--root", str(self.root), "--plugin", "sample-widget"]),
            1,
        )
        rc = sync_plugin_metadata.main([
            "--sync",
            "--root", str(self.root),
            "--plugin", "sample-widget",
            "--category", "productivity",
            "--bump", "Initial sync",
            "--no-catalog",
        ])
        self.assertEqual(rc, 0)
        manifest = json.loads((self.root / "plugins" / "sample-widget" / "manifest.json").read_text())
        self.assertEqual(manifest["version"], "1.0.1")
        self.assertEqual(manifest["marketplace"]["changelog"][0]["notes"], "Initial sync")
        self.assertIn('  - id: sample-widget', (self.root / "inventory.yaml").read_text())
        self.assertIn('"sample-widget": "productivity"', (self.root / "scripts" / "gen_catalog.py").read_text())
        self.assertEqual(
            sync_plugin_metadata.main(["--check", "--root", str(self.root), "--plugin", "sample-widget"]),
            0,
        )

    def test_sync_normalizes_multiline_description_and_rejects_researched_id_conflict(self) -> None:
        manifest_path = self.root / "plugins" / "sample-widget" / "manifest.json"
        manifest = json.loads(manifest_path.read_text())
        manifest["description"] = "Line one\nLine two"
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

        rc = sync_plugin_metadata.main([
            "--sync",
            "--root", str(self.root),
            "--plugin", "sample-widget",
            "--category", "productivity",
            "--no-catalog",
        ])
        self.assertEqual(rc, 0)
        self.assertEqual(
            sync_plugin_metadata.main(["--check", "--root", str(self.root), "--plugin", "sample-widget"]),
            0,
        )

        # Preflight must reject an existing researched entry before bumping manifest version.
        inv_path = self.root / "inventory.yaml"
        inv_path.write_text(
            inv_path.read_text().replace("status: implemented", "status: researched"),
            encoding="utf-8",
        )
        rc_conflict = sync_plugin_metadata.main([
            "--sync",
            "--root", str(self.root),
            "--plugin", "sample-widget",
            "--bump", "Should not apply",
            "--no-catalog",
        ])
        self.assertEqual(rc_conflict, 1)
        self.assertEqual(json.loads(manifest_path.read_text())["version"], "1.0.0")


if __name__ == "__main__":
    unittest.main()
