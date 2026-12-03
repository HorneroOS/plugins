# Hornero Game Library

Local-only, read-only game discovery across **Steam**, **Heroic** (Epic, GOG, Amazon) / **Legendary**, **Lutris**, and **Epic Games Launcher** local manifests.

- Scans local manifests on demand only (`libraryfolders.vdf`, `appmanifest_*.acf`, Heroic/Legendary `installed.json`, Lutris `*.yml` & `pga.db`, and Epic Games Launcher `*.item` manifests).
- Strictly read-only: never reads, stores, or exposes auth tokens, cookies, refresh tokens, or credentials.
- Zero background polling and zero network calls.
- Displays store badges, Proton/runtime hints when declared, instant search filtering, and safe URI launching via `xdg-open` (without inventing unverified deep links).
