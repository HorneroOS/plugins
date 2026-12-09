#!/usr/bin/env python3
"""Synchronize or verify the 4-file plugin metadata dance (#114).

Unifies updates across:
  1. plugins/<id>/manifest.json (optional patch version bump + changelog)
  2. inventory.yaml (implemented provenance entry)
  3. quality-audit.json (probed dimensions aligned with validate_plugins.quality_probe)
  4. scripts/gen_catalog.py CATEGORIES + catalog.json regeneration

Usage:
  python3 scripts/sync_plugin_metadata.py --check
  python3 scripts/sync_plugin_metadata.py --sync --plugin <id> [--category utilities] [--issue 114]
  python3 scripts/sync_plugin_metadata.py --sync --plugin <id> --bump "Polish tooltips and copy"
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import gen_catalog  # noqa: E402
import validate_plugins  # noqa: E402

ROOT = SCRIPTS_DIR.parent
DEFAULT_ISSUE = "https://github.com/HorneroOS/plugins/issues/114"
VALID_CATEGORIES = ("companions", "developer", "gaming", "media", "productivity", "system", "utilities")


def _load_plugin_code(plugin_dir: Path, manifest: dict) -> str:
    code = ""
    for name in manifest.get("files", []):
        if isinstance(name, str) and name.endswith(".qml") and (plugin_dir / name).is_file():
            code += (plugin_dir / name).read_text(encoding="utf-8", errors="replace") + "\n"
    return code


def _bump_manifest_version(manifest_path: Path, note: str) -> str:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)", str(manifest.get("version", "")))
    if not match:
        raise ValueError(f"{manifest_path}: version {manifest.get('version')!r} is not plain X.Y.Z semver")
    major, minor, patch = (int(part) for part in match.groups())
    version = f"{major}.{minor}.{patch + 1}"
    manifest["version"] = version
    marketplace = manifest.setdefault("marketplace", {})
    marketplace["changelog"] = [{"version": version, "notes": note}] + list(marketplace.get("changelog", []))[:19]
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return version


def _yaml_quote(value: str) -> str:
    single_line = re.sub(r"\s+", " ", value).strip()
    escaped = single_line.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def _format_inventory_entry(plugin_id: str, manifest: dict, category: str) -> str:
    name = str(manifest.get("name") or plugin_id)
    lic = str(manifest.get("license") or "MIT")
    desc = str(manifest.get("description") or f"First-party HorneroOS plugin {plugin_id}.")
    lines = [
        f"  - id: {plugin_id}",
        f"    name: {_yaml_quote(name)}",
        f"    category: {category}",
        f'    origin: {{project: HorneroOS/plugins, url: "{validate_plugins.OFFICIAL_REPO_URL}", license: {lic}}}',
        "    classification: hornero-original",
        "    license_status: verified",
        f"    license_evidence: plugins/{plugin_id}/LICENSE",
        f'    inspiration_notes: {_yaml_quote(f"First-party HorneroOS plugin: {desc} No upstream code is copied.")}',
        f'    hornero_equivalent: "plugins/{plugin_id}"',
        "    status: implemented",
    ]
    return "\n".join(lines) + "\n"


def _default_probe_note(dim: str, status: str) -> str:
    if status == "na":
        return f"Not applicable to this plugin ({dim} static probe)."
    if status == "pass":
        return f"Verified by static probe ({dim})."
    return f"Pending {dim} remediation (static probe)."


def _scaffold_audit_entry(plugin_id: str, manifest: dict, probe: dict, issue: str) -> dict:
    desc = str(manifest.get("description") or f"Official HorneroOS extension {plugin_id}.")
    if len(desc.strip()) < 10:
        desc = f"{desc.strip()} (HorneroOS official extension)."
    dims = {}
    for dim in validate_plugins.DIMENSIONS:
        if dim in probe:
            status = probe[dim]
            dims[dim] = {"status": status, "note": _default_probe_note(dim, status)}
        else:
            dims[dim] = {"status": "unverified", "note": f"Pending live-shell {dim} verification."}
    return {
        "id": plugin_id,
        "classification": "needs-upgrade",
        "issue": issue,
        "valueProposition": desc,
        "nativeOverlap": "Standalone extension surface complementing native shell capabilities.",
        "dimensions": dims,
    }


def _sync_audit_entry(entry: dict, probe: dict) -> bool:
    changed = False
    dims = entry.setdefault("dimensions", {})
    for dim in validate_plugins.PROBED_DIMENSIONS:
        expected = probe[dim]
        current = dims.get(dim)
        if not isinstance(current, dict) or current.get("status") != expected:
            dims[dim] = {"status": expected, "note": _default_probe_note(dim, expected)}
            changed = True
    return changed


def _parse_categories_from_gen_catalog(gen_catalog_path: Path) -> dict[str, str]:
    text = gen_catalog_path.read_text(encoding="utf-8")
    match = re.search(r"CATEGORIES\s*=\s*\{(?P<body>.*?)\n\}", text, re.DOTALL)
    if not match:
        return {}
    cats: dict[str, str] = {}
    for line in match.group("body").splitlines():
        m = re.match(r'\s*"([^"]+)"\s*:\s*"([^"]+)"\s*,?', line)
        if m:
            cats[m.group(1)] = m.group(2)
    return cats


def _upsert_category_in_gen_catalog(gen_catalog_path: Path, plugin_id: str, category: str) -> bool:
    text = gen_catalog_path.read_text(encoding="utf-8")
    match = re.search(r"(CATEGORIES\s*=\s*\{\n)(?P<body>.*?)(\n\})", text, re.DOTALL)
    if not match:
        raise ValueError(f"Could not locate CATEGORIES dict in {gen_catalog_path}")
    cats = _parse_categories_from_gen_catalog(gen_catalog_path)
    if cats.get(plugin_id) == category:
        return False
    cats[plugin_id] = category
    body = "\n".join(f'    "{pid}": "{cats[pid]}",' for pid in sorted(cats))
    updated = text[: match.start("body")] + body + text[match.end("body") :]
    gen_catalog_path.write_text(updated, encoding="utf-8")
    return True


def check_metadata(root: Path, plugin_id: str | None = None) -> list[str]:
    errors: list[str] = []
    plugins_dir = root / "plugins"
    if not plugins_dir.is_dir():
        return [f"plugins directory missing: {plugins_dir}"]
    target_dirs = (
        [plugins_dir / plugin_id]
        if plugin_id is not None
        else sorted(p for p in plugins_dir.iterdir() if p.is_dir())
    )
    official_ids = {p.name for p in plugins_dir.iterdir() if p.is_dir()}
    manifests: dict[str, dict] = {}
    probes: dict[str, dict] = {}
    for pdir in target_dirs:
        if not pdir.is_dir():
            errors.append(f"plugin directory missing: {pdir}")
            continue
        found, manifest, code = validate_plugins.validate_plugin_dir(pdir)
        errors.extend(found)
        if manifest is not None:
            manifests[pdir.name] = manifest
            probes[pdir.name] = validate_plugins.quality_probe(pdir, manifest, code, root)

    # Check inventory.yaml coverage for target plugins
    inv_path = root / validate_plugins.INVENTORY_FILE
    if not inv_path.is_file():
        errors.append(f"missing {validate_plugins.INVENTORY_FILE}")
    else:
        data, parse_errs = validate_plugins.parse_inventory(inv_path.read_text(encoding="utf-8"))
        errors.extend(parse_errs)
        by_id = {e.get("id"): e for e in data["capabilities"] if isinstance(e, dict) and e.get("id")}
        for pid in sorted(manifests):
            entry = by_id.get(pid)
            if entry is None or entry.get("status") != "implemented":
                errors.append(f"inventory.yaml: missing implemented entry for {pid}")
            else:
                errors.extend(validate_plugins.validate_inventory_entry(root, pid, entry, official_ids, manifests))

    # Check quality-audit.json probed dimensions for target plugins
    audit_path = root / validate_plugins.AUDIT_FILE
    if not audit_path.is_file():
        errors.append(f"missing {validate_plugins.AUDIT_FILE}")
    else:
        audit = json.loads(audit_path.read_text(encoding="utf-8"))
        by_id = {e.get("id"): e for e in audit.get("entries", []) if isinstance(e, dict) and e.get("id")}
        official_probe_map = {oid: probes.get(oid, {}) for oid in official_ids}
        for pid in sorted(probes):
            entry = by_id.get(pid)
            if entry is None:
                errors.append(f"quality-audit.json: missing entry for {pid}")
            else:
                errors.extend(validate_plugins.validate_audit_entry(pid, entry, official_probe_map))

    # Check gen_catalog.py CATEGORIES coverage
    gen_cat_path = root / "scripts" / "gen_catalog.py"
    if gen_cat_path.is_file():
        cats = _parse_categories_from_gen_catalog(gen_cat_path)
        for pid in sorted(manifests):
            if pid not in cats:
                errors.append(f"scripts/gen_catalog.py: CATEGORIES missing entry for {pid}")

    # Check catalog.json freshness (only when checking repo root with gen_catalog)
    if root == ROOT:
        built = gen_catalog.build()
        cat_path = root / "catalog.json"
        if not cat_path.is_file() or not gen_catalog.catalog_is_current(cat_path.read_text(encoding="utf-8"), built):
            errors.append("catalog.json: stale (run scripts/gen_catalog.py or sync_plugin_metadata.py --sync)")

    return errors


def sync_metadata(
    root: Path,
    *,
    plugin_id: str | None = None,
    category: str | None = None,
    issue: str = DEFAULT_ISSUE,
    bump_note: str | None = None,
    write_catalog: bool = True,
) -> list[str]:
    if bump_note is not None and plugin_id is None:
        raise ValueError("--bump requires --plugin <id>")
    if category is not None and category not in VALID_CATEGORIES:
        raise ValueError(f"--category must be one of {VALID_CATEGORIES}")
    resolved_category = category or "utilities"

    plugins_dir = root / "plugins"
    target_dirs = (
        [plugins_dir / plugin_id]
        if plugin_id is not None
        else sorted(p for p in plugins_dir.iterdir() if p.is_dir())
    )
    for pdir in target_dirs:
        if not pdir.is_dir():
            raise FileNotFoundError(f"plugin directory missing: {pdir}")

    # Preflight inventory.yaml and quality-audit.json before mutating manifest.json.
    inv_path = root / validate_plugins.INVENTORY_FILE
    inv_text = inv_path.read_text(encoding="utf-8") if inv_path.is_file() else "schemaVersion: 2\ncapabilities:\n"
    inv_data, parse_errs = validate_plugins.parse_inventory(inv_text)
    if parse_errs:
        raise ValueError("; ".join(parse_errs))
    existing_inv_by_id = {
        e.get("id"): e for e in inv_data["capabilities"] if isinstance(e, dict) and e.get("id")
    }
    for pdir in target_dirs:
        existing_entry = existing_inv_by_id.get(pdir.name)
        if existing_entry is not None and existing_entry.get("status") != "implemented":
            raise ValueError(
                f"inventory.yaml: {pdir.name} already exists with status {existing_entry.get('status')!r}; "
                "official plugins cannot reuse researched entry IDs"
            )

    audit_path = root / validate_plugins.AUDIT_FILE
    if audit_path.is_file():
        audit = json.loads(audit_path.read_text(encoding="utf-8"))
    else:
        audit = {
            "schemaVersion": 1,
            "disclaimer": "Static quality gate only; passing is NOT graphical acceptance.",
            "entries": [],
        }

    summary: list[str] = []

    if bump_note is not None and plugin_id is not None:
        new_ver = _bump_manifest_version(plugins_dir / plugin_id / "manifest.json", bump_note)
        summary.append(f"manifest: bumped {plugin_id} to {new_ver}")

    manifests: dict[str, dict] = {}
    probes: dict[str, dict] = {}
    for pdir in target_dirs:
        manifest = json.loads((pdir / "manifest.json").read_text(encoding="utf-8"))
        code = _load_plugin_code(pdir, manifest)
        manifests[pdir.name] = manifest
        probes[pdir.name] = validate_plugins.quality_probe(pdir, manifest, code, root)

    # 1. inventory.yaml
    inv_additions = []
    for pid in sorted(manifests):
        if pid not in existing_inv_by_id:
            inv_cat = "companion" if resolved_category == "companions" else resolved_category
            inv_additions.append(_format_inventory_entry(pid, manifests[pid], inv_cat))
            summary.append(f"inventory.yaml: added {pid}")
    if inv_additions:
        base = inv_text.rstrip("\n") + "\n"
        inv_path.write_text(base + "".join(inv_additions), encoding="utf-8")

    # 2. quality-audit.json
    entries_by_id = {e["id"]: e for e in audit["entries"] if isinstance(e, dict) and "id" in e}
    audit_changed = False
    for pid in sorted(probes):
        if pid not in entries_by_id:
            entries_by_id[pid] = _scaffold_audit_entry(pid, manifests[pid], probes[pid], issue)
            audit_changed = True
            summary.append(f"quality-audit.json: added {pid}")
        elif _sync_audit_entry(entries_by_id[pid], probes[pid]):
            audit_changed = True
            summary.append(f"quality-audit.json: synced probes for {pid}")
    if audit_changed:
        audit["entries"] = [entries_by_id[pid] for pid in sorted(entries_by_id)]
        audit_path.write_text(json.dumps(audit, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    # 3. scripts/gen_catalog.py CATEGORIES
    gen_cat_path = root / "scripts" / "gen_catalog.py"
    if gen_cat_path.is_file():
        cats = _parse_categories_from_gen_catalog(gen_cat_path)
        for pid in sorted(manifests):
            if pid not in cats or (plugin_id is not None and category is not None and cats.get(pid) != category):
                target_cat = resolved_category
                if _upsert_category_in_gen_catalog(gen_cat_path, pid, target_cat):
                    if root == ROOT:
                        gen_catalog.CATEGORIES[pid] = target_cat
                    summary.append(f"scripts/gen_catalog.py: set CATEGORIES[{pid!r}] = {target_cat!r}")

    # 4. catalog.json
    if write_catalog and root == ROOT:
        catalog = gen_catalog.build()
        (root / "catalog.json").write_text(
            json.dumps(catalog, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        summary.append(f"catalog.json: wrote {len(catalog['plugins'])} plugins")

    return summary


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="verify metadata & probes are in sync")
    mode.add_argument("--sync", action="store_true", help="scaffold/sync metadata files and regenerate catalog.json")
    parser.add_argument("--plugin", default=None, help="single plugin id (default: all under plugins/)")
    parser.add_argument("--category", default=None, choices=VALID_CATEGORIES, help="catalog category for new plugins (default: utilities)")
    parser.add_argument("--issue", default=DEFAULT_ISSUE, help="tracking issue URL for needs-upgrade entries")
    parser.add_argument("--bump", default=None, help="optional patch bump changelog note (requires --plugin)")
    parser.add_argument("--no-catalog", action="store_true", help="skip regenerating catalog.json during --sync")
    parser.add_argument("--root", type=Path, default=ROOT, help="repository root (for testing)")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if args.check:
        errors = check_metadata(args.root, plugin_id=args.plugin)
        if errors:
            print("\n".join(errors), file=sys.stderr)
            return 1
        scope = args.plugin or "all plugins"
        print(f"metadata sync OK ({scope})")
        return 0

    try:
        changes = sync_metadata(
            args.root,
            plugin_id=args.plugin,
            category=args.category,
            issue=args.issue,
            bump_note=args.bump,
            write_catalog=not args.no_catalog,
        )
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"sync_plugin_metadata: {exc}", file=sys.stderr)
        return 1
    if changes:
        print("\n".join(changes))
    else:
        print("metadata already in sync")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
