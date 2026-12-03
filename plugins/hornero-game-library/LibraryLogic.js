.pragma library

// Pure JS parsers and shared in-memory cache for hornero-game-library.
// Zero network calls, zero background timers; scans only on explicit load/refresh.
// Strictly read-only manifest parsing: never reads or retains auth tokens,
// cookies, refresh tokens, or credentials.

var cachedGames = [];
var hasScanned = false;
var scanning = false;
var truncated = false;
var scanningOwner = 0;
var _nextId = 1;
var lastScanMs = 0;
var listeners = [];

function nextOwnerId() {
    return _nextId++;
}

function subscribe(cb) {
    if (listeners.indexOf(cb) < 0)
        listeners.push(cb);
    return { games: cachedGames, hasScanned: hasScanned, scanning: scanning, truncated: truncated, lastScanMs: lastScanMs };
}

function unsubscribe(cb) {
    const idx = listeners.indexOf(cb);
    if (idx >= 0)
        listeners.splice(idx, 1);
}

function notifyAll() {
    const state = { games: cachedGames, hasScanned: hasScanned, scanning: scanning, truncated: truncated, lastScanMs: lastScanMs };
    for (let i = 0; i < listeners.length; i++) {
        try {
            listeners[i](state);
        } catch (e) {
        }
    }
}

function releaseOwner(ownerId) {
    if (scanningOwner !== ownerId)
        return;
    scanningOwner = 0;
    scanning = false;
    notifyAll();
}

// Parse Steam libraryfolders.vdf to discover all local Steam library roots.
function parseVdfLibraries(text) {
    const libs = [];
    const seen = {};
    const re = /"path"\s+"([^"]+)"/g;
    let m;
    while ((m = re.exec(String(text || ""))) !== null) {
        const p = m[1].replace(/\\\\/g, "/").replace(/\/+$/, "");
        if (p.length > 0 && p.charAt(0) === "/" && p.indexOf("..") < 0 && !seen[p]) {
            seen[p] = true;
            libs.push(p);
        }
    }
    return libs;
}

// Parse a single Steam appmanifest_<appid>.acf file.
function parseSteamAcf(text) {
    const src = String(text || "");
    function field(key) {
        const m = new RegExp('"' + key + '"\\s+"([^"]*)"').exec(src);
        return m ? m[1] : "";
    }
    const appid = field("appid").trim();
    const name = field("name").trim();
    const stateFlags = parseInt(field("StateFlags"), 10);
    if (!/^\d+$/.test(appid) || !name)
        return null;
    // Skip Steamworks Common Redistributables / Proton runtimes when clearly marked as tools.
    if (appid === "228980" || /^Proton\s+\d|^Proton Experimental|^Steam Linux Runtime/i.test(name))
        return null;
    const sizeBytes = parseInt(field("SizeOnDisk"), 10);
    const lastPlayed = parseInt(field("LastPlayed"), 10);
    const userConfigMatch = /"UserConfig"\s*\{([^}]*)\}/.exec(src);
    let runtime = "";
    if (userConfigMatch) {
        const plat = /"platform_override_dest"\s+"([^"]*)"/.exec(userConfigMatch[1]);
        if (plat && plat[1])
            runtime = plat[1] === "linux" ? "Proton" : plat[1];
    }
    return {
        id: appid,
        title: name,
        store: "steam",
        storeLabel: "Steam",
        runner: "steam",
        runtime: runtime,
        installed: isNaN(stateFlags) ? true : (stateFlags & 4) === 4,
        sizeBytes: isFinite(sizeBytes) && sizeBytes > 0 ? sizeBytes : 0,
        lastPlayed: isFinite(lastPlayed) && lastPlayed > 0 ? lastPlayed : 0
    };
}

// Split concatenated `head -v` output (`==> /path/to/file <==`) into { path, body } records.
function splitHeadSections(text) {
    const sections = [];
    const lines = String(text || "").split("\n");
    let curPath = "";
    let buf = [];
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        const hdr = /^==>\s+(.+?)\s+<==$/.exec(line);
        if (hdr) {
            if (curPath)
                sections.push({ path: curPath, body: buf.join("\n") });
            curPath = hdr[1];
            buf = [];
        } else if (curPath) {
            buf.push(line);
        }
    }
    if (curPath)
        sections.push({ path: curPath, body: buf.join("\n") });
    return sections;
}

// Parse Heroic Nile library.json to map Amazon/Nile app ids to human titles.
function parseNileLibrary(text) {
    let data;
    try {
        data = JSON.parse(String(text || ""));
    } catch (e) {
        return {};
    }
    if (!data || typeof data !== "object")
        return {};
    let items = [];
    if (Array.isArray(data)) {
        items = data;
    } else if (Array.isArray(data.library)) {
        items = data.library;
    } else if (Array.isArray(data.games)) {
        items = data.games;
    } else {
        const keys = Object.keys(data);
        for (let i = 0; i < keys.length; i++) {
            const entry = data[keys[i]];
            if (entry && typeof entry === "object")
                items.push(entry);
        }
    }
    const titles = {};
    for (let i = 0; i < items.length; i++) {
        const item = items[i];
        if (!item || typeof item !== "object")
            continue;
        const prod = (item.product && typeof item.product === "object") ? item.product : {};
        const id = String(item.id || item.app_name || item.appName || prod.id || "").trim();
        const title = String(item.title || item.app_title || prod.title || "").trim();
        if (id && title)
            titles[id] = title;
    }
    return titles;
}

// Parse Heroic installed.json (Legendary array/map, GOG { games: [...] }, or Nile array).
function parseHeroicInstalled(text, storeKind, titleMap) {
    let data;
    try {
        data = JSON.parse(String(text || ""));
    } catch (e) {
        return [];
    }
    if (!data || typeof data !== "object")
        return [];
    let items = [];
    if (Array.isArray(data)) {
        items = data;
    } else if (Array.isArray(data.games)) {
        items = data.games;
    } else if (Array.isArray(data.installed)) {
        items = data.installed;
    } else {
        const keys = Object.keys(data);
        for (let i = 0; i < keys.length; i++) {
            const entry = data[keys[i]];
            if (entry && typeof entry === "object")
                items.push(entry);
        }
    }
    const out = [];
    for (let i = 0; i < items.length; i++) {
        const item = items[i];
        if (!item || typeof item !== "object")
            continue;
        const appName = String(item.app_name || item.appName || item.id || "").trim();
        const rawTitle = String(item.title || item.app_title || "").trim();
        const mappedTitle = (titleMap && typeof titleMap === "object" && titleMap[appName]) ? String(titleMap[appName]).trim() : "";
        const title = rawTitle || mappedTitle || appName;
        if (!appName || !title || !/^[A-Za-z0-9_.-]+$/.test(appName))
            continue;
        if (item.is_dlc === true)
            continue;
        const runner = storeKind === "gog" ? "gog" : storeKind === "nile" ? "nile" : storeKind === "legendary-cli" ? "legendary-cli" : "legendary";
        const platform = String(item.platform || item.install_platform || "").toLowerCase();
        const runtime = platform === "linux" ? "Native" : platform === "windows" ? "Wine/Proton" : "";
        out.push({
            id: appName,
            title: title,
            store: "heroic",
            storeLabel: runner === "legendary-cli" ? "Legendary" : "Heroic",
            runner: runner,
            runtime: runtime,
            installed: true,
            sizeBytes: Number(item.install_size || 0) || 0,
            lastPlayed: 0
        });
    }
    return out;
}

// Parse an Epic Games Launcher local `.item` manifest (ProgramData/Epic/EpicGamesLauncher/Data/Manifests/*.item).
// Strictly read-only: extracts display/install metadata only, never tokens or credentials.
function parseEpicItem(text, filePath) {
    let data;
    try {
        data = JSON.parse(String(text || ""));
    } catch (e) {
        return null;
    }
    if (!data || typeof data !== "object")
        return null;
    if (data.bIsIncompleteInstall === true || data.bIsApplication === false)
        return null;
    const appName = String(data.AppName || "").trim();
    const title = String(data.DisplayName || appName).trim();
    if (!appName || !title || !/^[A-Za-z0-9_.-]+$/.test(appName))
        return null;
    // Skip DLC / add-on manifests when MainGameAppName differs from AppName.
    const mainApp = String(data.MainGameAppName || "").trim();
    if (mainApp && mainApp !== appName)
        return null;
    // Skip Epic runtime prerequisites and launcher self-updates.
    if (/^(?:LauncherPrerequisites|EpicOnlineServices|UnrealEngineLauncher|UE_)/i.test(appName))
        return null;
    const sizeBytes = Number(data.InstallSize || 0);
    return {
        id: appName,
        title: title,
        store: "epic",
        storeLabel: "Epic",
        runner: "epic-launcher",
        runtime: "Wine/Proton",
        installed: true,
        sizeBytes: isFinite(sizeBytes) && sizeBytes > 0 ? sizeBytes : 0,
        lastPlayed: 0
    };
}

// Parse Lutris SQLite `pga.db` JSON export (`SELECT name, slug, runner, installed, lastplayed FROM games ...`).
function parseLutrisDbJson(text) {
    let rows;
    try {
        rows = JSON.parse(String(text || ""));
    } catch (e) {
        return [];
    }
    if (!Array.isArray(rows))
        return [];
    const out = [];
    for (let i = 0; i < rows.length; i++) {
        const row = rows[i];
        if (!row || typeof row !== "object")
            continue;
        if (row.installed !== 1 && row.installed !== true)
            continue;
        const slug = String(row.slug || "").trim();
        const title = String(row.name || slug).trim();
        if (!slug || !title || !/^[A-Za-z0-9_.-]+$/.test(slug))
            continue;
        const runner = String(row.runner || "").trim();
        const runtime = runner === "wine" ? "Wine" : runner === "linux" ? "Native" : runner;
        const lastPlayed = Number(row.lastplayed || 0);
        out.push({
            id: slug,
            title: title,
            store: "lutris",
            storeLabel: "Lutris",
            runner: runner || "lutris",
            runtime: runtime,
            installed: true,
            sizeBytes: 0,
            lastPlayed: isFinite(lastPlayed) && lastPlayed > 0 ? lastPlayed : 0
        });
    }
    return out;
}

// Parse a Lutris ~/.local/share/lutris/games/*.yml manifest.
function parseLutrisYaml(text, filePath) {
    const src = String(text || "");
    const lines = src.split("\n");
    let title = "";
    let slug = "";
    let runner = "";
    let proton = "";
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        let m = /^name:\s*(.+)$/.exec(line);
        if (m && !title)
            title = m[1].trim().replace(/^['"]|['"]$/g, "");
        m = /^(?:game_slug|slug):\s*(.+)$/.exec(line);
        if (m && !slug)
            slug = m[1].trim().replace(/^['"]|['"]$/g, "");
        m = /^runner:\s*(.+)$/.exec(line);
        if (m && !runner)
            runner = m[1].trim().replace(/^['"]|['"]$/g, "");
        m = /^\s+version:\s*(.+)$/.exec(line);
        if (m && !proton)
            proton = m[1].trim().replace(/^['"]|['"]$/g, "");
    }
    if (!slug && filePath) {
        const base = String(filePath).split("/").pop() || "";
        const m = /^(.+?)(?:-\d+)?\.ya?ml$/.exec(base);
        if (m)
            slug = m[1];
    }
    if (!slug || !/^[A-Za-z0-9_.-]+$/.test(slug))
        return null;
    if (!title)
        title = slug;
    const runtime = proton ? proton : (runner === "wine" ? "Wine" : runner === "linux" ? "Native" : runner);
    return {
        id: slug,
        title: title,
        store: "lutris",
        storeLabel: "Lutris",
        runner: runner || "lutris",
        runtime: runtime,
        installed: true,
        sizeBytes: 0,
        lastPlayed: 0
    };
}

// Build a validated launch URI or "" if invalid.
function launchUri(game) {
    if (!game || typeof game !== "object")
        return "";
    const id = String(game.id || "");
    if (game.store === "steam" && /^\d+$/.test(id))
        return "steam://rungameid/" + id;
    if (game.store === "heroic" && /^[A-Za-z0-9_.-]+$/.test(id)) {
        const runner = String(game.runner || "legendary");
        if (runner === "legendary" || runner === "gog" || runner === "nile" || runner === "sideload")
            return "heroic://launch/" + runner + "/" + id;
    }
    if (game.store === "lutris" && /^[A-Za-z0-9_.-]+$/.test(id))
        return "lutris:rungame/" + id;
    return "";
}

function filterAndSort(games, storeFilter, queryText, maxCount) {
    const q = String(queryText || "").trim().toLowerCase();
    const list = (games || []).filter(g => {
        if (!g || !g.installed)
            return false;
        if (storeFilter !== "all" && g.store !== storeFilter)
            return false;
        if (q.length > 0 && String(g.title || "").toLowerCase().indexOf(q) < 0)
            return false;
        return true;
    });
    list.sort((a, b) => {
        const ta = String(a.title || "").toLowerCase();
        const tb = String(b.title || "").toLowerCase();
        return ta < tb ? -1 : ta > tb ? 1 : 0;
    });
    return list.slice(0, Math.max(1, maxCount || 24));
}

function formatSizeGib(bytes) {
    const n = Number(bytes);
    if (!isFinite(n) || n <= 0)
        return "";
    const gib = n / 1073741824;
    return gib >= 10 ? gib.toFixed(0) + " GiB" : gib.toFixed(1) + " GiB";
}
