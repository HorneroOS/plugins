import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts" / "validate_plugins.py"
spec = importlib.util.spec_from_file_location("validate_plugins", SCRIPT)
validate_plugins = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validate_plugins)
vp = validate_plugins

GOOD_QML = """import QtQuick
import QtQuick.Controls
import Hornero.PluginKit

Item {
    Translations { id: i18n; pluginId: "hornero-example" }
    Text { color: Theme.palette.ink; text: i18n.tr("Example") }
    Button {
        text: i18n.tr("Go")
        Accessible.name: i18n.tr("Go")
        ToolTip.text: i18n.tr("Go")
        ToolTip.visible: hovered
    }
}
"""

GOOD_ES = {"Example": "Ejemplo", "Go": "Ir"}


def make_plugin(root: Path, pid="hornero-example", qml=GOOD_QML, **overrides) -> Path:
    plugin_dir = root / "plugins" / pid
    plugin_dir.mkdir(parents=True)
    manifest = {
        "schemaVersion": 3,
        "id": pid,
        "name": "Hornero Example",
        "version": "1.0.0",
        "description": "An example plugin used by the validator tests.",
        "author": "HorneroOS contributors",
        "license": "MIT",
        "entrypoint": "Main.qml",
        "files": ["Main.qml", "README.md", "LICENSE", "translations/es.json"],
        "translations": {"sourceLocale": "en", "locales": ["es"]},
        "capabilities": {"processCommands": [], "networkHosts": [], "settings": {}},
        "placement": "dashboard",
    }
    manifest.update(overrides)
    (plugin_dir / "manifest.json").write_text(json.dumps(manifest))
    (plugin_dir / "Main.qml").write_text(qml)
    (plugin_dir / "README.md").write_text("# Hornero Example\n")
    (plugin_dir / "LICENSE").write_text("MIT\n")
    (plugin_dir / "translations").mkdir()
    (plugin_dir / "translations" / "es.json").write_text(json.dumps(GOOD_ES))
    return plugin_dir


def audit_entry(pid, probe, **overrides):
    dims = {d: {"status": probe[d], "note": "probe"} for d in vp.PROBED_DIMENSIONS}
    for dim in ("orientation", "loadingErrorStates", "performance"):
        dims[dim] = {"status": "unverified", "note": "not yet reviewed"}
    entry = {
        "id": pid,
        "classification": "needs-upgrade",
        "valueProposition": "Shows an example value to the user.",
        "nativeOverlap": "No native equivalent identified yet.",
        "dimensions": dims,
        "issue": "HorneroOS/plugins#21",
    }
    entry.update(overrides)
    return entry


def write_audit(root: Path, entries, disclaimer="Static audit; this is not graphical acceptance."):
    (root / vp.AUDIT_FILE).write_text(json.dumps(
        {"schemaVersion": 1, "disclaimer": disclaimer, "entries": entries}))


def inventory_yaml(entries, schema_version=2):
    lines = [f"schemaVersion: {schema_version}", "capabilities:"]
    for entry in entries:
        first = True
        for key, value in entry.items():
            prefix = "  - " if first else "    "
            first = False
            if key == "origin":
                value = "{project: %s, url: \"%s\", license: %s}" % (
                    value["project"], value["url"], value["license"])
            elif isinstance(value, str) and (":" in value or value.startswith("https://")):
                value = json.dumps(value)
            lines.append(f"{prefix}{key}: {value}")
    return "\n".join(lines) + "\n"


def implemented_entry(pid="hornero-example", **overrides):
    entry = {
        "id": pid,
        "name": "Hornero Example",
        "category": "dashboard",
        "origin": {"project": "HorneroOS/plugins", "url": "https://github.com/HorneroOS/plugins", "license": "MIT"},
        "classification": "hornero-original",
        "license_status": "verified",
        "license_evidence": f"plugins/{pid}/LICENSE",
        "inspiration_notes": "First-party HorneroOS plugin; no upstream code is copied.",
        "hornero_equivalent": f"plugins/{pid}",
        "status": "implemented",
    }
    entry.update(overrides)
    return entry


def researched_entry(pid="upstream-widgets", **overrides):
    entry = {
        "id": pid,
        "name": "Upstream widget system",
        "category": "widgets",
        "origin": {"project": "Upstream", "url": "https://example.invalid/upstream", "license": "MIT"},
        "classification": "inspiration",
        "license_status": "verified",
        "license_evidence": "https://example.invalid/upstream/LICENSE",
        "inspiration_notes": "Studied as a capability reference; reimplemented independently, no code copied.",
        "hornero_equivalent": "hornero-example plugin",
        "status": "researched",
    }
    entry.update(overrides)
    return entry


def write_inventory(root: Path, entries, schema_version=2):
    (root / vp.INVENTORY_FILE).write_text(inventory_yaml(entries, schema_version))


class ContractTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def errors_for(self, **kwargs):
        plugin_dir = make_plugin(self.root, **kwargs)
        errors, _, _ = vp.validate_plugin_dir(plugin_dir)
        return errors

    def test_good_plugin_has_no_errors(self):
        self.assertEqual(self.errors_for(), [])

    def test_missing_and_unknown_fields(self):
        plugin_dir = make_plugin(self.root)
        manifest = json.loads((plugin_dir / "manifest.json").read_text())
        del manifest["author"]
        manifest["surprise"] = True
        (plugin_dir / "manifest.json").write_text(json.dumps(manifest))
        errors, _, _ = vp.validate_plugin_dir(plugin_dir)
        self.assertTrue(any("missing required field author" in e for e in errors))
        self.assertTrue(any("unknown top-level field surprise" in e for e in errors))

    def test_settings_default_must_match_type(self):
        errors = self.errors_for(capabilities={
            "processCommands": [], "networkHosts": [],
            "settings": {"count": {"type": "integer", "default": "three"}},
        })
        self.assertTrue(any("does not match declared type" in e for e in errors))

    def test_forbidden_process_command(self):
        errors = self.errors_for(capabilities={
            "processCommands": ["bash"], "networkHosts": [], "settings": {}})
        self.assertTrue(any("forbidden or malformed processCommands" in e for e in errors))

    def test_entrypoint_must_be_listed_in_files(self):
        errors = self.errors_for(files=["README.md", "LICENSE", "Other.qml"])
        self.assertTrue(any("entrypoint must be listed in files" in e for e in errors))

    def test_payload_drift(self):
        plugin_dir = make_plugin(self.root)
        (plugin_dir / "extra.txt").write_text("surprise")
        errors, _, _ = vp.validate_plugin_dir(plugin_dir)
        self.assertTrue(any("payload drift" in e for e in errors))

    def test_disallowed_import_and_undeclared_process(self):
        qml = GOOD_QML.replace("import QtQuick", "import QtQuick\nimport Quickshell.Io\nimport Evil.Module")
        qml += '\nProcess { command: ["uptime", "https://example.invalid"] }\n'
        errors = self.errors_for(qml=qml)
        self.assertTrue(any("disallowed QML import: Evil.Module" in e for e in errors))
        self.assertTrue(any("not declared in processCommands: uptime" in e for e in errors))
        self.assertTrue(any("URL host not declared" in e for e in errors))

    def test_qstr_is_rejected_as_never_translated(self):
        errors = self.errors_for(qml=GOOD_QML.replace('i18n.tr("Example")', 'qsTr("Example")'))
        self.assertTrue(any("never translated for plugins" in e for e in errors))

    def test_material_era_schema_versions_are_rejected_with_a_migration_hint(self):
        for legacy in (1, 2):
            with self.subTest(schemaVersion=legacy):
                tmp = tempfile.TemporaryDirectory()
                try:
                    plugin_dir = make_plugin(Path(tmp.name), schemaVersion=legacy)
                    errors, _, _ = vp.validate_plugin_dir(plugin_dir)
                finally:
                    tmp.cleanup()
                self.assertTrue(any("Material-era PluginKit" in e and "schemaVersion: 3" in e for e in errors), errors)

    def test_surfaces_are_allowed_on_v3(self):
        self.assertEqual(self.errors_for(surfaces={"bar": {"entrypoint": "Main.qml"}}), [])

    def test_v2_surface_entrypoint_must_be_listed(self):
        errors = self.errors_for(surfaces={"bar": {"entrypoint": "Bar.qml"}})
        self.assertTrue(any("surfaces.bar.entrypoint must be listed in files" in e for e in errors))

    def test_v2_primary_surface_conflict_is_rejected(self):
        plugin_dir = make_plugin(self.root)
        manifest = json.loads((plugin_dir / "manifest.json").read_text())
        manifest["files"].append("Other.qml")
        manifest["surfaces"] = {"dashboard": {"entrypoint": "Other.qml"}}
        (plugin_dir / "manifest.json").write_text(json.dumps(manifest))
        (plugin_dir / "Other.qml").write_text(GOOD_QML)
        errors, _, _ = vp.validate_plugin_dir(plugin_dir)
        self.assertTrue(any("conflicts with the top-level entrypoint" in e for e in errors))

    def test_dashboard_hints_only_on_dashboard_surface(self):
        errors = self.errors_for(surfaces={"bar": {"entrypoint": "Main.qml", "size": "wide"}})
        self.assertTrue(any("only allowed on the dashboard surface" in e for e in errors))
        errors = self.errors_for(pid="hornero-example2", surfaces={"dashboard": {"entrypoint": "Main.qml", "size": "huge"}})
        self.assertTrue(any("size must be one of" in e for e in errors))
        errors = self.errors_for(pid="hornero-example3", surfaces={"dashboard": {"entrypoint": "Main.qml", "category": "Pinned"}})
        self.assertTrue(any("category must be" in e for e in errors))

    def test_marketplace_rules(self):
        errors = self.errors_for(marketplace={})
        self.assertTrue(any("marketplace must declare at least one" in e for e in errors))
        errors = self.errors_for(pid="hornero-example2", marketplace={"compatibility": {"minShellVersion": "2.0.0", "maxShellVersion": "1.0.0"}})
        self.assertTrue(any("minShellVersion must not exceed" in e for e in errors))
        errors = self.errors_for(pid="hornero-example3", marketplace={"changelog": [{"version": "1.0.0", "notes": "a"}, {"version": "1.0.0", "notes": "b"}]})
        self.assertTrue(any("must not repeat a version" in e for e in errors))
        errors = self.errors_for(pid="hornero-example4", marketplace={"screenshots": [{"path": "previews/x.svg"}]})
        self.assertTrue(any("must be a static image" in e for e in errors))
        errors = self.errors_for(pid="hornero-example5", marketplace={"deprecation": {"replacedBy": "hornero-example5"}})
        self.assertTrue(any("must not name the plugin itself" in e for e in errors))

    def test_capabilities_actions_must_be_snake_case(self):
        errors = self.errors_for(capabilities={
            "processCommands": [], "networkHosts": [], "settings": {}, "actions": ["BadAction"]})
        self.assertTrue(any("capabilities.actions" in e for e in errors))
        errors = self.errors_for(pid="hornero-example2", capabilities={
            "processCommands": [], "networkHosts": [], "settings": {}, "actions": ["system_info"]})
        self.assertFalse(any("capabilities.actions" in e for e in errors))

    def test_incomplete_translation_catalog_is_rejected(self):
        plugin_dir = make_plugin(self.root)
        (plugin_dir / "translations" / "es.json").write_text(json.dumps({"Example": "Ejemplo"}))
        errors, _, _ = vp.validate_plugin_dir(plugin_dir)
        self.assertTrue(any("missing translations for strings passed to Translations.tr()" in e for e in errors))

    def test_typed_setting_constraints(self):
        errors = self.errors_for(capabilities={
            "processCommands": [], "networkHosts": [],
            "settings": {"refresh": {"type": "integer", "default": 5, "minimum": 15, "maximum": 60}},
        })
        self.assertTrue(any("does not match declared type" in e for e in errors))
        errors = self.errors_for(pid="hornero-example2", capabilities={
            "processCommands": [], "networkHosts": [],
            "settings": {"mode": {"type": "enum", "default": "x", "options": ["a", "b"]}},
        })
        self.assertTrue(any("does not match declared type" in e for e in errors))
        errors = self.errors_for(pid="hornero-example3", capabilities={
            "processCommands": [], "networkHosts": [],
            "settings": {"label": {"type": "string", "default": "ok", "minimum": 1}},
        })
        self.assertTrue(any("cannot declare minimum" in e for e in errors))

    def test_level_4_settings_need_the_pluginkit_declaration_and_validate(self):
        settings = {
            "tint": {"type": "colour", "default": "#33ccff", "title": "Accent", "group": "Look"},
            "metrics": {"type": "list", "default": ["cpu"], "options": ["cpu", "mem"], "minItems": 1},
            "note": {"type": "text", "default": "", "rows": 3},
            "folder": {"type": "path", "default": "notes"},
            "size": {"type": "integer", "default": 12, "minimum": 8, "maximum": 32, "step": 2, "unit": "px"},
            "show": {"type": "boolean", "default": True, "visibleWhen": {"key": "size", "equals": 12}},
        }
        caps = {"processCommands": [], "networkHosts": [], "settings": settings}
        errors = self.errors_for(capabilities=caps)
        self.assertTrue(any('declare "pluginKit": 4' in e for e in errors), errors)
        errors = self.errors_for(pid="hornero-example2", capabilities=caps, pluginKit=4)
        self.assertEqual([e for e in errors if "never used in QML" not in e and "Settings pluginId" not in e], [], errors)

    def test_invalid_level_4_declarations(self):
        bad = [
            {"c": {"type": "colour", "default": "red"}},
            {"c": {"type": "colour", "default": "#33ccff80"}},
            {"l": {"type": "list", "default": ["x"], "options": ["a"]}},
            {"l": {"type": "list", "default": [], "options": ["a"], "minItems": 1}},
            {"t": {"type": "text", "default": "x", "rows": 13}},
            {"p": {"type": "path", "default": "/etc/passwd"}},
            {"p": {"type": "path", "default": "../x"}},
            {"n": {"type": "integer", "default": 1, "step": 0}},
            {"s": {"type": "string", "default": "x", "unit": "px"}},
            {"a": {"type": "boolean", "default": True, "visibleWhen": {"key": "a", "equals": True}}},
            {"a": {"type": "boolean", "default": True, "visibleWhen": {"key": "zz", "equals": True}}},
        ]
        for index, settings in enumerate(bad):
            errors = self.errors_for(pid=f"hornero-bad{index}", pluginKit=4, capabilities={
                "processCommands": [], "networkHosts": [], "settings": settings})
            self.assertTrue(any(f"hornero-bad{index}" in e or "settings" in e for e in errors), (settings, errors))

    def test_pluginkit_field_is_bounded_and_instances_need_level_4(self):
        for value in (2, 9, True, "4"):
            errors = self.errors_for(pid="hornero-level", pluginKit=value)
            self.assertTrue(any("pluginKit must be an integer" in e for e in errors), (value, errors))
            for stale in self.root.glob("plugins/hornero-level"):
                import shutil
                shutil.rmtree(stale)
        errors = self.errors_for(pid="hornero-inst", placement="desktop", surfaces={
            "desktop": {"entrypoint": "Main.qml", "instances": True}})
        self.assertTrue(any("instances needs PluginKit 4" in e for e in errors), errors)
        errors = self.errors_for(pid="hornero-inst2", placement="desktop", pluginKit=4, surfaces={
            "desktop": {"entrypoint": "Main.qml", "instances": True}})
        self.assertFalse(any("instances" in e for e in errors), errors)

    def test_contributions_hidden_and_strings(self):
        caps = {"processCommands": [], "networkHosts": [], "settings": {
            "quiet": {"type": "boolean", "default": False, "hidden": True},
            "tags": {"type": "strings", "default": ["a"], "maxItems": 3, "maxLength": 8}}}
        errors = self.errors_for(pid="hornero-ctr", capabilities=caps, pluginKit=4)
        self.assertEqual([e for e in errors if "never used in QML" not in e and "Settings pluginId" not in e], [], errors)
        errors = self.errors_for(pid="hornero-ctr2", pluginKit=4,
                                 contributes={"quickSettings": [{"id": "q", "title": "Q"}]},
                                 surfaces={"commands": {"entrypoint": "Main.qml"}})
        self.assertTrue(any("needs surfaces.quickSetting" in e for e in errors), errors)
        self.assertTrue(any("surfaces.commands needs contributes.commands" in e for e in errors), errors)
        errors = self.errors_for(pid="hornero-ctr3", contributes={"commands": [{"id": "c", "title": "C"}]},
                                 surfaces={"commands": {"entrypoint": "Main.qml"}})
        self.assertTrue(any('declare "pluginKit": 4' in e for e in errors), errors)
        errors = self.errors_for(pid="hornero-ctr4", pluginKit=4, capabilities={"processCommands": [], "networkHosts": [], "settings": {
            "t": {"type": "strings", "default": ["x"], "maxLength": 0}}})
        self.assertTrue(any("settings" in e for e in errors), errors)

    def test_undeclared_and_unused_settings_keys(self):
        qml = GOOD_QML + '\nSettings { pluginId: "hornero-example" }\nText { text: String(pluginSettings.value("ghost", 1)) }\n'
        errors = self.errors_for(qml=qml, capabilities={
            "processCommands": [], "networkHosts": [],
            "settings": {"unused": {"type": "string", "default": ""}},
        })
        self.assertTrue(any("used but not declared" in e for e in errors))
        self.assertTrue(any("never used in QML: unused" in e for e in errors))


class QualityProbeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def probe_for(self, qml=GOOD_QML, **overrides):
        plugin_dir = make_plugin(self.root, qml=qml, **overrides)
        _, manifest, code = vp.validate_plugin_dir(plugin_dir)
        return vp.quality_probe(plugin_dir, manifest, code, self.root)

    def test_good_plugin_probes_pass_except_screenshots(self):
        probe = self.probe_for()
        self.assertEqual(probe["tooltips"], "pass")
        self.assertEqual(probe["accessibility"], "pass")
        self.assertEqual(probe["translation"], "pass")
        self.assertEqual(probe["themeTokens"], "pass")
        self.assertEqual(probe["settings"], "na")
        self.assertEqual(probe["screenshots"], "fail")

    def test_screenshot_file_flips_probe(self):
        shots = self.root / "docs" / "screenshots"
        shots.mkdir(parents=True)
        (shots / "hornero-example.png").write_bytes(b"png")
        self.assertEqual(self.probe_for()["screenshots"], "pass")

    def test_interactive_without_tooltip_or_accessible_name_fails(self):
        probe = self.probe_for(qml="import QtQuick\nimport QtQuick.Controls\nItem { Button { text: 'x' } }\n")
        self.assertEqual(probe["tooltips"], "fail")
        self.assertEqual(probe["accessibility"], "fail")

    def test_non_interactive_is_na_and_untranslated_text_fails(self):
        probe = self.probe_for(qml='import QtQuick\nItem { Text { text: "Hello world" } }\n')
        self.assertEqual(probe["tooltips"], "na")
        self.assertEqual(probe["accessibility"], "na")
        self.assertEqual(probe["translation"], "fail")
        self.assertEqual(probe["themeTokens"], "fail")

    def test_format_only_strings_need_no_translation(self):
        qml = 'import QtQuick\nimport Hornero.PluginKit\nItem { Text { color: Theme.palette.ink; text: Time.format("HH:mm") } }\n'
        self.assertEqual(self.probe_for(qml=qml)["translation"], "na")

    def test_hard_coded_chrome_colour_fails_theme_tokens(self):
        qml = GOOD_QML.replace('color: Theme.palette.ink', 'color: "#112233"')
        self.assertEqual(self.probe_for(qml=qml)["themeTokens"], "fail")

    def test_pluginkit_controls_probe_pass_with_kit_properties(self):
        qml = """import QtQuick
import Hornero.PluginKit

Item {
    Translations { id: i18n; pluginId: "hornero-example" }
    UiButton {
        text: i18n.tr("Go")
        tooltipText: i18n.tr("Go")
        accessibleName: i18n.tr("Go")
    }
    Text { color: Theme.palette.ink; text: i18n.tr("Example") }
}
"""
        probe = self.probe_for(qml=qml)
        self.assertEqual(probe["tooltips"], "pass")
        self.assertEqual(probe["accessibility"], "pass")
        self.assertEqual(probe["translation"], "pass")

    def test_declared_and_used_settings_pass(self):
        qml = GOOD_QML + '\nSettings { id: s; pluginId: "hornero-example" }\nText { text: String(s.value("bpm", 96)) }\n'
        probe = self.probe_for(qml=qml, capabilities={
            "processCommands": [], "networkHosts": [],
            "settings": {"bpm": {"type": "integer", "default": 96}},
        })
        self.assertEqual(probe["settings"], "pass")


class QualityAuditTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        plugin_dir = make_plugin(self.root)
        _, manifest, code = vp.validate_plugin_dir(plugin_dir)
        self.probe = vp.quality_probe(plugin_dir, manifest, code, self.root)
        self.official = {"hornero-example": self.probe}

    def tearDown(self):
        self.tmp.cleanup()

    def test_missing_audit_file_is_an_error(self):
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("missing" in e for e in errors))

    def test_honest_needs_upgrade_entry_warns_but_passes(self):
        write_audit(self.root, [audit_entry("hornero-example", self.probe)])
        errors, warnings, _ = vp.validate_audit(self.root, self.official)
        self.assertEqual(errors, [])
        # screenshots=fail plus three unverified dimensions are reported.
        self.assertEqual(len(warnings), 1)
        self.assertIn("screenshots=fail", warnings[0])

    def test_needs_upgrade_requires_linked_issue(self):
        entry = audit_entry("hornero-example", self.probe)
        del entry["issue"]
        write_audit(self.root, [entry])
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("requires a linked issue" in e for e in errors))

    def test_audit_must_not_overclaim_probe(self):
        entry = audit_entry("hornero-example", self.probe)
        entry["dimensions"]["screenshots"] = {"status": "pass", "note": "trust me"}
        write_audit(self.root, [entry])
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("static probe finds fail" in e for e in errors))

    def test_audit_must_not_go_stale(self):
        entry = audit_entry("hornero-example", self.probe)
        entry["dimensions"]["tooltips"] = {"status": "fail", "note": "was missing once"}
        write_audit(self.root, [entry])
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("static probe finds pass" in e for e in errors))

    def test_premium_ready_rejected_without_graphical_review(self):
        entry = audit_entry("hornero-example", self.probe, classification="premium-ready")
        del entry["issue"]
        write_audit(self.root, [entry])
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("premium-ready requires" in e for e in errors))

    def test_premium_ready_accepted_when_everything_passes(self):
        shots = self.root / "docs" / "screenshots"
        shots.mkdir(parents=True)
        (shots / "hornero-example.png").write_bytes(b"png")
        plugin_dir = self.root / "plugins" / "hornero-example"
        _, manifest, code = vp.validate_plugin_dir(plugin_dir)
        probe = vp.quality_probe(plugin_dir, manifest, code, self.root)
        entry = audit_entry("hornero-example", probe, classification="premium-ready",
                            graphicalReview={"reviewer": "Test Reviewer", "date": "2026-11-13"})
        del entry["issue"]
        for dim in ("orientation", "loadingErrorStates", "performance"):
            entry["dimensions"][dim] = {"status": "pass", "note": "reviewed"}
        write_audit(self.root, [entry])
        errors, warnings, _ = vp.validate_audit(self.root, {"hornero-example": probe})
        self.assertEqual(errors, [])
        self.assertEqual(warnings, [])

    def test_deprecated_requires_real_replacement(self):
        entry = audit_entry("hornero-example", self.probe,
                            classification="deprecated-with-replacement", replacement="hornero-example")
        del entry["issue"]
        write_audit(self.root, [entry])
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("requires replacement" in e for e in errors))

    def test_orientation_pass_requires_graphical_review(self):
        entry = audit_entry("hornero-example", self.probe)
        entry["dimensions"]["orientation"] = {"status": "pass", "note": "looks fine"}
        write_audit(self.root, [entry])
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("orientation pass requires" in e for e in errors))

    def test_disclaimer_must_deny_graphical_acceptance(self):
        write_audit(self.root, [audit_entry("hornero-example", self.probe)], disclaimer="All good.")
        errors, _, _ = vp.validate_audit(self.root, self.official)
        self.assertTrue(any("not graphical acceptance" in e for e in errors))

    def test_main_strict_turns_warnings_into_errors(self):
        write_audit(self.root, [audit_entry("hornero-example", self.probe)])
        write_inventory(self.root, [implemented_entry()])
        self.assertEqual(vp.main([], root=self.root), 0)
        self.assertEqual(vp.main(["--strict"], root=self.root), 1)


class InventoryTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        make_plugin(self.root)
        self.official = {"hornero-example"}
        self.manifests = {"hornero-example": {"license": "MIT"}}

    def tearDown(self):
        self.tmp.cleanup()

    def errors_for(self, entries, schema_version=2):
        write_inventory(self.root, entries, schema_version)
        errors, _ = vp.validate_inventory(self.root, self.official, self.manifests)
        return errors

    def test_missing_inventory_file_is_an_error(self):
        errors, _ = vp.validate_inventory(self.root, self.official, self.manifests)
        self.assertTrue(any("missing" in e for e in errors))

    def test_verified_implemented_and_researched_entries_pass(self):
        self.assertEqual(self.errors_for([implemented_entry(), researched_entry()]), [])

    def test_honest_unverified_entry_passes(self):
        entry = researched_entry(license_status="unverified",
                                 origin={"project": "Upstream", "url": "https://example.invalid/upstream", "license": "UNVERIFIED"})
        del entry["license_evidence"]
        self.assertEqual(self.errors_for([implemented_entry(), entry]), [])

    def test_unverified_license_must_never_be_silently_claimed(self):
        errors = self.errors_for([implemented_entry(), researched_entry(license_status="unverified")])
        self.assertTrue(any("never silently claimed" in e for e in errors))
        self.assertTrue(any("license_evidence is only allowed" in e for e in errors))

    def test_verified_requires_recorded_evidence(self):
        entry = researched_entry()
        del entry["license_evidence"]
        errors = self.errors_for([implemented_entry(), entry])
        self.assertTrue(any("verified requires license_evidence" in e for e in errors))

    def test_schema_1_is_rejected(self):
        errors = self.errors_for([implemented_entry()], schema_version=1)
        self.assertTrue(any("schemaVersion must be 2" in e for e in errors))

    def test_missing_provenance_fields_are_rejected(self):
        entry = researched_entry()
        del entry["inspiration_notes"], entry["license_status"], entry["classification"]
        errors = self.errors_for([implemented_entry(), entry])
        self.assertTrue(any("missing provenance field inspiration_notes" in e for e in errors))
        self.assertTrue(any("missing provenance field license_status" in e for e in errors))
        self.assertTrue(any("missing provenance field classification" in e for e in errors))

    def test_unknown_classification_and_field_are_rejected(self):
        entry = researched_entry(classification="copied", surprise="yes")
        errors = self.errors_for([implemented_entry(), entry])
        self.assertTrue(any("classification must be one of" in e for e in errors))
        self.assertTrue(any("unknown field surprise" in e for e in errors))

    def test_status_must_agree_with_classification(self):
        errors = self.errors_for([implemented_entry(), researched_entry(classification="implemented")])
        self.assertTrue(any("requires status implemented" in e for e in errors))

    def test_every_official_plugin_needs_an_implemented_entry(self):
        errors = self.errors_for([researched_entry()])
        self.assertTrue(any("missing implemented provenance entry for official plugin hornero-example" in e for e in errors))

    def test_implemented_license_must_match_manifest_and_license_file(self):
        entry = implemented_entry(origin={"project": "HorneroOS/plugins", "url": "https://github.com/HorneroOS/plugins", "license": "Apache-2.0"})
        errors = self.errors_for([entry])
        self.assertTrue(any("does not match the plugin manifest license" in e for e in errors))
        entry = implemented_entry(license_evidence="https://example.invalid/LICENSE")
        errors = self.errors_for([entry])
        self.assertTrue(any("must record license_evidence plugins/hornero-example/LICENSE" in e for e in errors))

    def test_upstream_link_must_be_https(self):
        entry = researched_entry(origin={"project": "Upstream", "url": "http://example.invalid/upstream", "license": "MIT"})
        errors = self.errors_for([implemented_entry(), entry])
        self.assertTrue(any("origin.url must be an https URI" in e for e in errors))

    def test_duplicate_ids_are_rejected(self):
        errors = self.errors_for([implemented_entry(), researched_entry(), researched_entry()])
        self.assertTrue(any("duplicate entry for upstream-widgets" in e for e in errors))


class SecurityBypassVectorTest(unittest.TestCase):
    def _write_plugin(self, root: Path, plugin_id: str, manifest: dict, files: dict) -> Path:
        pdir = root / plugin_id
        pdir.mkdir(parents=True, exist_ok=True)
        (pdir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        (pdir / "README.md").write_text("# test\n", encoding="utf-8")
        (pdir / "LICENSE").write_text("MIT\n", encoding="utf-8")
        for rel, content in files.items():
            target = pdir / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content, encoding="utf-8")
        return pdir

    def _base_manifest(self, plugin_id: str = "hornero-sec-test", extra_files=None, commands=None, plugin_kit=3, surfaces=None) -> dict:
        m = {
            "schemaVersion": 3,
            "pluginKit": plugin_kit,
            "id": plugin_id,
            "name": "Sec Test",
            "version": "1.0.0",
            "description": "Security validator unit test plugin.",
            "author": "Test",
            "license": "MIT",
            "entrypoint": "Main.qml",
            "placement": "bar",
            "files": ["Main.qml", "README.md", "LICENSE"] + list(extra_files or []),
            "capabilities": {
                "processCommands": list(commands or []),
                "networkHosts": [],
                "settings": {},
            },
        }
        if surfaces is not None:
            m["surfaces"] = surfaces
        return m

    def test_rejects_dangerous_qml_patterns(self):
        vectors = [
            ("Quickshell.execDetached", 'import QtQuick\nItem { Component.onCompleted: Quickshell.execDetached(["id"]) }\n'),
            ("Qt.createQmlObject", 'import QtQuick\nItem { Component.onCompleted: Qt.createQmlObject("import QtQuick; Item {}", this) }\n'),
            ("Qt.createComponent", 'import QtQuick\nItem { Component.onCompleted: Qt.createComponent("Evil.qml") }\n'),
            ("eval()", 'import QtQuick\nItem { Component.onCompleted: eval("1+1") }\n'),
            ("Function()", 'import QtQuick\nItem { Component.onCompleted: Function("return 1")() }\n'),
        ]
        for label, qml in vectors:
            with self.subTest(vector=label), tempfile.TemporaryDirectory() as tmp:
                pdir = self._write_plugin(Path(tmp), "hornero-sec-test", self._base_manifest(), {"Main.qml": qml})
                errors, _, _ = vp.validate_plugin_dir(pdir)
                self.assertTrue(any(label in e for e in errors), f"expected {label} rejection, got: {errors}")

    def test_rejects_dangerous_patterns_in_js_and_mjs(self):
        for ext in ("helper.js", "helper.mjs"):
            with self.subTest(file=ext), tempfile.TemporaryDirectory() as tmp:
                manifest = self._base_manifest(extra_files=[ext])
                files = {
                    "Main.qml": "import QtQuick\nItem {}\n",
                    ext: 'function boom() { return eval("1+1"); }\n',
                }
                pdir = self._write_plugin(Path(tmp), "hornero-sec-test", manifest, files)
                errors, _, _ = vp.validate_plugin_dir(pdir)
                self.assertTrue(any("eval()" in e for e in errors), f"expected eval() rejection in {ext}, got: {errors}")

    def test_rejects_single_quoted_process_command(self):
        qml = "import QtQuick\nimport Quickshell.Io\nItem { Process { command: ['cat', '/proc/uptime'] } }\n"
        with tempfile.TemporaryDirectory() as tmp:
            pdir = self._write_plugin(Path(tmp), "hornero-sec-test", self._base_manifest(commands=["cat"]), {"Main.qml": qml})
            errors, _, _ = vp.validate_plugin_dir(pdir)
            self.assertTrue(any("single quotes" in e for e in errors), f"expected single-quote rejection, got: {errors}")

    def test_rejects_forbidden_interpreters_and_downloaders(self):
        for cmd in ("python", "python3", "python3.12", "perl", "ruby", "node", "curl", "wget", "pkexec"):
            with self.subTest(cmd=cmd), tempfile.TemporaryDirectory() as tmp:
                qml = f'import QtQuick\nimport Quickshell.Io\nItem {{ Process {{ command: ["{cmd}", "--version"] }} }}\n'
                pdir = self._write_plugin(Path(tmp), "hornero-sec-test", self._base_manifest(commands=[cmd]), {"Main.qml": qml})
                errors, _, _ = vp.validate_plugin_dir(pdir)
                self.assertTrue(any("forbidden" in e.lower() for e in errors), f"expected forbidden rejection for {cmd}, got: {errors}")

    def test_instances_true_allowed_on_pluginkit_5_6_and_7(self):
        for pk in (4, 5, 6, 7, 8):
            with self.subTest(pluginKit=pk), tempfile.TemporaryDirectory() as tmp:
                manifest = self._base_manifest(
                    plugin_kit=pk,
                    surfaces={"desktop": {"entrypoint": "Main.qml", "instances": True}},
                )
                manifest["placement"] = "desktop"
                pdir = self._write_plugin(Path(tmp), "hornero-sec-test", manifest, {"Main.qml": "import QtQuick\nItem {}\n"})
                errors, _, _ = vp.validate_plugin_dir(pdir)
                self.assertFalse(any("instances" in e for e in errors), f"unexpected instances error for pluginKit {pk}: {errors}")


class PluginKit8MultiWidgetTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def _make_pack(self, pid="hornero-pack", plugin_kit=8, widgets=None, qmls=None, extra_manifest=None):
        pdir = self.root / "plugins" / pid
        pdir.mkdir(parents=True, exist_ok=True)
        if widgets is None:
            widgets = [
                {
                    "id": "clock",
                    "title": "World Clock",
                    "entrypoint": "Clock.qml",
                    "description": "Compact timezone clock",
                    "glyph": "clock",
                    "width": 320,
                    "height": 180,
                    "minWidth": 160,
                    "minHeight": 96,
                    "resizable": True,
                    "anchor": "top-right",
                    "instances": True,
                    "defaultEnabled": True,
                    "variants": [
                        {"id": "compact", "label": "Compact", "width": 220, "height": 120},
                        {"id": "wide", "label": "Wide", "width": 440, "height": 160},
                    ],
                },
                {
                    "id": "agenda-mini",
                    "title": "Agenda Mini",
                    "entrypoint": "Agenda.qml",
                },
            ]
        if qmls is None:
            qmls = {
                "Main.qml": "import QtQuick\nItem {}\n",
                "Clock.qml": (
                    "import QtQuick\nimport Hornero.PluginKit\n"
                    'Item { id: root; property string hostInstanceId: ""; '
                    'Settings { pluginId: "hornero-pack"; instanceId: root.hostInstanceId } }\n'
                ),
                "Agenda.qml": "import QtQuick\nItem {}\n",
            }
        files = sorted(["README.md", "LICENSE", *qmls.keys()])
        manifest = {
            "schemaVersion": 3,
            "id": pid,
            "name": "Hornero Pack",
            "version": "1.0.0",
            "description": "Multi-widget desktop pack.",
            "author": "HorneroOS contributors",
            "license": "MIT",
            "entrypoint": "Main.qml",
            "placement": "background",
            "files": files,
            "capabilities": {"processCommands": [], "networkHosts": [], "settings": {}},
            "contributes": {"desktopWidgets": widgets},
        }
        if plugin_kit is not None:
            manifest["pluginKit"] = plugin_kit
        if extra_manifest:
            manifest.update(extra_manifest)
        (pdir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        (pdir / "README.md").write_text("# Pack\n", encoding="utf-8")
        (pdir / "LICENSE").write_text("MIT\n", encoding="utf-8")
        for rel, content in qmls.items():
            target = pdir / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content, encoding="utf-8")
        return pdir, manifest

    def test_valid_pluginkit8_multi_widget_manifest(self):
        pdir, manifest = self._make_pack()
        errors, _, _ = vp.validate_plugin_dir(pdir)
        self.assertEqual(errors, [], errors)
        schema_path = Path(__file__).resolve().parent.parent / "schema" / "plugin-manifest.schema.json"
        schema = json.loads(schema_path.read_text(encoding="utf-8"))
        self.assertIn("desktopWidgets", schema["properties"]["contributes"]["properties"])
        try:
            import jsonschema
        except ModuleNotFoundError:
            return
        jsonschema.validate(manifest, schema)

    def test_desktop_widgets_require_pluginkit_8(self):
        schema_path = Path(__file__).resolve().parent.parent / "schema" / "plugin-manifest.schema.json"
        schema = json.loads(schema_path.read_text(encoding="utf-8"))
        self.assertTrue(
            any(
                rule.get("then", {}).get("properties", {}).get("pluginKit", {}).get("minimum") == 8
                for rule in schema.get("allOf", [])
            ),
            "schema allOf must require pluginKit >= 8 for desktopWidgets",
        )
        try:
            import jsonschema
        except ModuleNotFoundError:
            jsonschema = None
        for pk in (None, 3, 7):
            with self.subTest(pluginKit=pk):
                pdir, manifest = self._make_pack(pid=f"hornero-pk-{pk}", plugin_kit=pk)
                errors, _, _ = vp.validate_plugin_dir(pdir)
                self.assertTrue(any('contributes.desktopWidgets needs PluginKit 8' in e for e in errors), errors)
                if jsonschema is not None:
                    with self.assertRaises(jsonschema.ValidationError):
                        jsonschema.validate(manifest, schema)

    def test_duplicate_widget_ids_are_rejected(self):
        widgets = [
            {"id": "clock", "title": "Clock A", "entrypoint": "Clock.qml"},
            {"id": "clock", "title": "Clock B", "entrypoint": "Agenda.qml"},
        ]
        pdir, _ = self._make_pack(widgets=widgets, qmls={
            "Main.qml": "import QtQuick\nItem {}\n",
            "Clock.qml": "import QtQuick\nItem {}\n",
            "Agenda.qml": "import QtQuick\nItem {}\n",
        })
        errors, _, _ = vp.validate_plugin_dir(pdir)
        self.assertTrue(any("contributes.desktopWidgets[1].id must be unique" in e for e in errors), errors)

    def test_instances_true_requires_host_instance_id_and_settings_binding(self):
        widgets = [{"id": "clock", "title": "Clock", "entrypoint": "Clock.qml", "instances": True}]
        for label, qml in (
            ("missing both", "import QtQuick\nItem {}\n"),
            ("missing instanceId binding", 'import QtQuick\nItem { property string hostInstanceId: "" }\n'),
        ):
            with self.subTest(case=label):
                pdir, _ = self._make_pack(
                    pid="hornero-inst-bad",
                    widgets=widgets,
                    qmls={"Main.qml": "import QtQuick\nItem {}\n", "Clock.qml": qml},
                )
                errors, _, _ = vp.validate_plugin_dir(pdir)
                self.assertTrue(any("contributes.desktopWidgets[0].instances is true" in e for e in errors), errors)

    def test_widget_entrypoint_geometry_variants_and_glyph_validation(self):
        widgets = [
            {
                "id": "bad_widget",
                "title": "Bad Widget",
                "entrypoint": "Missing.qml",
                "glyph": "not-a-glyph",
                "width": 200,
                "minWidth": 300,
                "anchor": "nowhere",
                "variants": [
                    {"id": "v1", "label": "V1", "width": 50},
                    {"id": "v1", "label": "V2"},
                ],
            }
        ]
        pdir, _ = self._make_pack(
            widgets=widgets,
            qmls={"Main.qml": "import QtQuick\nItem {}\n"},
        )
        errors, _, _ = vp.validate_plugin_dir(pdir)
        self.assertTrue(any("entrypoint must be listed in files" in e for e in errors), errors)
        self.assertTrue(any("Hornero Glyph" in e for e in errors), errors)
        self.assertTrue(any("minWidth must not exceed" in e for e in errors), errors)
        self.assertTrue(any("anchor must be one of" in e for e in errors), errors)
        self.assertTrue(any("variants[0].width must be an integer between 80 and 1600" in e for e in errors), errors)
        self.assertTrue(any("variants[1].id must be unique" in e for e in errors), errors)

    def test_backwards_compatibility_with_surfaces_desktop(self):
        pdir = make_plugin(
            self.root,
            placement="desktop",
            surfaces={
                "desktop": {
                    "entrypoint": "Main.qml",
                    "width": 400,
                    "height": 260,
                    "minWidth": 200,
                    "minHeight": 150,
                    "resizable": True,
                    "anchor": "bottom-right",
                }
            },
        )
        errors, _, _ = vp.validate_plugin_dir(pdir)
        self.assertEqual(errors, [], errors)


if __name__ == "__main__":
    unittest.main()
