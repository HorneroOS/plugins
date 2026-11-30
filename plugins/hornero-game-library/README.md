# Hornero Game Library

Local-only, read-only game discovery across **Steam**, **Heroic** (Epic, GOG, Amazon), and **Lutris**.

- Scans local manifests on demand only (`libraryfolders.vdf`, `appmanifest_*.acf`, Heroic `installed.json`, Lutris `*.yml`).
- Zero background polling and zero network calls.
- Displays store badges, Proton/runtime hints when declared, instant search filtering, and safe URI launching via `xdg-open`.
