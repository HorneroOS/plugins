import QtQuick
import Quickshell
import Quickshell.Io
import Hornero.PluginKit
import "LibraryLogic.js" as Logic

// On-demand, read-only local game discovery across Steam, Heroic, Lutris, and
// Epic Games Launcher local manifests. Zero background timers, zero network
// calls, and never reads auth tokens, cookies, refresh tokens, or credentials.
Item {
    id: root

    property var games: []
    property bool hasScanned: false
    property bool scanning: false
    property bool truncated: false
    property double lastScanMs: 0

    property var _storeCb: null
    readonly property int _ownerId: Logic.nextOwnerId()
    property var _steamDirs: []
    property string _findBuffer: ""
    property string _epicFindBuffer: ""
    property string _headBuffer: ""
    property string _lutrisDbBuffer: ""
    property bool _findPending: false
    property bool _epicFindPending: false
    property bool _headPending: false
    property bool _lutrisDbPending: false
    property bool _launchPending: false
    property bool sqliteMissing: false
    property var _pendingFiles: []
    property var _lutrisDbQueue: []
    property var _lutrisDbGames: []

    Settings {
        id: pluginSettings

        pluginId: "hornero-game-library"
    }

    readonly property bool showSteam: pluginSettings.value("showSteam", true) !== false
    readonly property bool showHeroic: pluginSettings.value("showHeroic", true) !== false
    readonly property bool showLutris: pluginSettings.value("showLutris", true) !== false
    readonly property bool showEpic: pluginSettings.value("showEpic", true) !== false
    readonly property int maxResults: Math.max(6, Math.min(100, Number(pluginSettings.value("maxResults", 24)) || 24))

    function _homeDir(): string {
        return String(Quickshell.env("HOME") || "");
    }

    function _sync(state: var): void {
        if (!state)
            return;
        root.games = state.games;
        root.hasScanned = state.hasScanned;
        root.scanning = state.scanning;
        root.truncated = !!state.truncated;
        root.lastScanMs = state.lastScanMs;
    }

    function ensureLoaded(): void {
        if (!Logic.hasScanned && !Logic.scanning)
            root.refresh();
    }

    function refresh(): void {
        if (Logic.scanning || findProc.running || epicFindProc.running || headProc.running || lutrisDbProc.running)
            return;
        const home = root._homeDir();
        if (!home) {
            Logic.cachedGames = [];
            Logic.hasScanned = true;
            Logic.scanning = false;
            Logic.truncated = false;
            Logic.scanningOwner = 0;
            Logic.lastScanMs = Date.now();
            Logic.notifyAll();
            return;
        }
        Logic.scanningOwner = root._ownerId;
        Logic.scanning = true;
        Logic.notifyAll();
        root._lutrisDbGames = [];
        root._lutrisDbQueue = [];
        root._steamDirs = [
            home + "/.local/share/Steam",
            home + "/.steam/steam",
            home + "/.var/app/com.valvesoftware.Steam/.local/share/Steam"
        ];
        steamVdfMain.path = home + "/.local/share/Steam/steamapps/libraryfolders.vdf";
        steamVdfAlt.path = home + "/.steam/steam/steamapps/libraryfolders.vdf";
        steamVdfFlatpak.path = home + "/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/libraryfolders.vdf";
        steamVdfMain.reload();
        steamVdfAlt.reload();
        steamVdfFlatpak.reload();
        scanDelay.restart();
    }

    function _startFind(): void {
        const home = root._homeDir();
        const extraLibs = Logic.parseVdfLibraries(steamVdfMain.text())
            .concat(Logic.parseVdfLibraries(steamVdfAlt.text()))
            .concat(Logic.parseVdfLibraries(steamVdfFlatpak.text()));
        const dirSet = {};
        const searchDirs = [];
        function addDir(d: string): void {
            const clean = String(d || "").replace(/\/+$/, "");
            if (clean && !dirSet[clean]) {
                dirSet[clean] = true;
                searchDirs.push(clean);
            }
        }
        if (root.showSteam) {
            for (const base of root._steamDirs)
                addDir(base + "/steamapps");
            for (const lib of extraLibs)
                addDir(lib + "/steamapps");
        }
        if (root.showHeroic) {
            addDir(home + "/.config/heroic/legendaryConfig/legendary");
            addDir(home + "/.config/heroic/gog_store");
            addDir(home + "/.config/heroic/nile_config/nile");
            addDir(home + "/.config/legendary");
            addDir(home + "/.var/app/com.heroicgameslauncher.hgl/config/heroic/legendaryConfig/legendary");
            addDir(home + "/.var/app/com.heroicgameslauncher.hgl/config/heroic/gog_store");
            addDir(home + "/.var/app/com.heroicgameslauncher.hgl/config/heroic/nile_config/nile");
        }
        if (root.showLutris) {
            addDir(home + "/.config/lutris/games");
            addDir(home + "/.local/share/lutris/games");
            addDir(home + "/.var/app/net.lutris.Lutris/config/lutris/games");
            addDir(home + "/.var/app/net.lutris.Lutris/data/lutris/games");
            root._lutrisDbQueue = [
                home + "/.local/share/lutris/pga.db",
                home + "/.var/app/net.lutris.Lutris/data/lutris/pga.db"
            ];
        }
        if (root.showEpic)
            addDir(home + "/.wine/drive_c/ProgramData/Epic/EpicGamesLauncher/Data/Manifests");

        root._findBuffer = "";
        root._epicFindBuffer = "";
        root._findPending = false;
        root._epicFindPending = false;
        root._lutrisDbPending = false;

        if (searchDirs.length === 0 && !root.showEpic && root._lutrisDbQueue.length === 0) {
            root._finalizeGames([], false);
            return;
        }
        if (searchDirs.length > 0) {
            root._findPending = true;
            findProc.command = ["find"].concat(searchDirs).concat(["-maxdepth", "1", "-type", "f", "(", "-name", "appmanifest_*.acf", "-o", "-name", "installed.json", "-o", "-name", "library.json", "-o", "-name", "*.yml", "-o", "-name", "*.yaml", "-o", "-name", "*.item", ")"]);
            findProc.running = true;
        } else {
            root._startEpicPrefixScan();
        }
    }

    function _startEpicPrefixScan(): void {
        const home = root._homeDir();
        if (!root.showEpic || !home) {
            root._startLutrisDbNext();
            return;
        }
        const prefixRoots = [
            home + "/Games",
            home + "/.local/share/bottles/bottles",
            home + "/.var/app/com.usebottles.bottles/data/bottles/bottles",
            home + "/.local/share/Steam/steamapps/compatdata",
            home + "/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/compatdata"
        ];
        root._epicFindBuffer = "";
        root._epicFindPending = true;
        epicFindProc.command = ["find"].concat(prefixRoots).concat([
            "-maxdepth", "6",
            "(", "-name", "windows", "-o", "-name", "Program Files*", "-o", "-name", "users", "-o", "-name", "WebCache", ")", "-prune",
            "-o", "-type", "f", "-path", "*/Epic/EpicGamesLauncher/Data/Manifests/*.item", "-print"
        ]);
        epicFindProc.running = true;
    }

    function _startLutrisDbNext(): void {
        if (!root.showLutris || root.sqliteMissing || root._lutrisDbQueue.length === 0) {
            root._startHead();
            return;
        }
        const dbPath = root._lutrisDbQueue[0];
        root._lutrisDbQueue = root._lutrisDbQueue.slice(1);
        root._lutrisDbBuffer = "";
        root._lutrisDbPending = true;
        lutrisDbProc.command = [
            "sqlite3", "-readonly", "-json", dbPath,
            "SELECT name, slug, runner, installed, lastplayed FROM games WHERE installed = 1 AND COALESCE(hidden, 0) = 0;"
        ];
        lutrisDbProc.running = true;
    }

    function _finishFind(): void {
        if (!root._findPending)
            return;
        root._findPending = false;
        root._startEpicPrefixScan();
    }

    function _finishEpicFind(): void {
        if (!root._epicFindPending)
            return;
        root._epicFindPending = false;
        root._startLutrisDbNext();
    }

    function _finishLutrisDb(code: int): void {
        if (!root._lutrisDbPending)
            return;
        root._lutrisDbPending = false;
        if (code === 0) {
            const parsed = Logic.parseLutrisDbJson(root._lutrisDbBuffer);
            for (const g of parsed)
                root._lutrisDbGames.push(g);
        }
        root._startLutrisDbNext();
    }

    function _startHead(): void {
        const priorityPaths = [];
        const manifestPaths = [];
        const seen = {};
        const seenSteamApp = {};
        const combined = root._findBuffer + "\n" + root._epicFindBuffer;
        for (const raw of combined.split("\n")) {
            const p = raw.trim();
            if (!p || seen[p])
                continue;
            seen[p] = true;
            const steamMatch = /\/(appmanifest_\d+\.acf)$/.exec(p);
            if (steamMatch) {
                if (seenSteamApp[steamMatch[1]])
                    continue;
                seenSteamApp[steamMatch[1]] = true;
            }
            if (/\/(?:installed|library)\.json$/.test(p))
                priorityPaths.push(p);
            else
                manifestPaths.push(p);
        }
        const paths = priorityPaths.concat(manifestPaths);
        if (paths.length === 0) {
            root._finishHeadWithSections([]);
            return;
        }
        const wasTruncated = paths.length > 500;
        root._pendingFiles = paths.slice(0, 500);
        root._headBuffer = "";
        root._headPending = true;
        Logic.truncated = wasTruncated;
        headProc.command = ["head", "-v", "-n", "100000"].concat(root._pendingFiles);
        headProc.running = true;
    }

    function _finishHead(): void {
        if (!root._headPending)
            return;
        root._headPending = false;
        root._finishHeadWithSections(Logic.splitHeadSections(root._headBuffer));
    }

    function _finishHeadWithSections(sections: var): void {
        const nileTitlesByDir = {};
        const mergedNileTitles = {};
        for (const sec of sections) {
            const p = sec.path;
            if (/\/library\.json$/.test(p) && p.indexOf("nile") >= 0) {
                const dir = p.replace(/\/[^/]+$/, "");
                const titles = Logic.parseNileLibrary(sec.body);
                nileTitlesByDir[dir] = titles;
                for (const id of Object.keys(titles))
                    mergedNileTitles[id] = titles[id];
            }
        }
        const found = [];
        const seenIds = {};
        for (const sec of sections) {
            const p = sec.path;
            if (/\/appmanifest_\d+\.acf$/.test(p)) {
                const game = Logic.parseSteamAcf(sec.body);
                if (game && !seenIds["steam:" + game.id]) {
                    seenIds["steam:" + game.id] = true;
                    found.push(game);
                }
            } else if (/\/installed\.json$/.test(p)) {
                const kind = p.indexOf("gog_store") >= 0 ? "gog"
                    : p.indexOf("nile") >= 0 ? "nile"
                    : p.indexOf("/.config/legendary/") >= 0 ? "legendary-cli"
                    : "legendary";
                const dir = p.replace(/\/[^/]+$/, "");
                const titleMap = kind === "nile" ? (nileTitlesByDir[dir] || mergedNileTitles) : null;
                for (const game of Logic.parseHeroicInstalled(sec.body, kind, titleMap)) {
                    const key = "heroic:" + game.runner + ":" + game.id;
                    if (!seenIds[key]) {
                        seenIds[key] = true;
                        found.push(game);
                    }
                }
            } else if (/\.ya?ml$/.test(p)) {
                const game = Logic.parseLutrisYaml(sec.body, p);
                if (game && !seenIds["lutris:" + game.id]) {
                    seenIds["lutris:" + game.id] = true;
                    found.push(game);
                }
            } else if (/\.item$/.test(p)) {
                const game = Logic.parseEpicItem(sec.body, p);
                if (game && !seenIds["epic:" + game.id]) {
                    seenIds["epic:" + game.id] = true;
                    found.push(game);
                }
            }
        }
        for (const dbGame of root._lutrisDbGames) {
            const key = "lutris:" + dbGame.id;
            if (!seenIds[key]) {
                seenIds[key] = true;
                found.push(dbGame);
            }
        }
        root._finalizeGames(found, Logic.truncated);
    }

    function _finalizeGames(list: var, wasTruncated: bool): void {
        Logic.cachedGames = list;
        Logic.hasScanned = true;
        Logic.scanning = false;
        Logic.truncated = !!wasTruncated;
        if (Logic.scanningOwner === root._ownerId)
            Logic.scanningOwner = 0;
        Logic.lastScanMs = Date.now();
        Logic.notifyAll();
    }

    function launchGame(game: var): bool {
        const uri = Logic.launchUri(game);
        if (!uri)
            return false;
        launchProc.command = ["xdg-open", uri];
        root._launchPending = true;
        launchProc.running = true;
        return true;
    }

    FileView {
        id: steamVdfMain

        printErrors: false
    }

    FileView {
        id: steamVdfAlt

        printErrors: false
    }

    FileView {
        id: steamVdfFlatpak

        printErrors: false
    }

    Timer {
        id: scanDelay

        interval: 60
        repeat: false
        onTriggered: root._startFind()
    }

    Timer {
        id: lostExit

        interval: 500
        onTriggered: {
            if (root._findPending && !findProc.running)
                root._finishFind();
            if (root._epicFindPending && !epicFindProc.running)
                root._finishEpicFind();
            if (root._lutrisDbPending && !lutrisDbProc.running) {
                root.sqliteMissing = true;
                root._finishLutrisDb(-1);
            }
            if (root._headPending && !headProc.running)
                root._finishHead();
            if (root._launchPending && !launchProc.running)
                root._launchPending = false;
        }
    }

    Process {
        id: findProc

        command: ["find"]
        onRunningChanged: if (!running && root._findPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._findBuffer += data + "\n";
            }
        }
        onExited: root._finishFind()
    }

    Process {
        id: epicFindProc

        command: ["find"]
        onRunningChanged: if (!running && root._epicFindPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._epicFindBuffer += data + "\n";
            }
        }
        onExited: root._finishEpicFind()
    }

    Process {
        id: lutrisDbProc

        command: ["sqlite3", "-readonly", "-json", ""]
        onRunningChanged: if (!running && root._lutrisDbPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._lutrisDbBuffer += data + "\n";
            }
        }
        onExited: code => root._finishLutrisDb(code)
    }

    Process {
        id: headProc

        command: ["head", "-v", "-n", "100000"]
        onRunningChanged: if (!running && root._headPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._headBuffer += data + "\n";
            }
        }
        onExited: root._finishHead()
    }

    Process {
        id: launchProc

        command: ["xdg-open"]
        onRunningChanged: if (!running && root._launchPending)
            lostExit.restart()
        onExited: root._launchPending = false
    }

    Component.onCompleted: {
        root._storeCb = st => root._sync(st);
        root._sync(Logic.subscribe(root._storeCb));
    }

    Component.onDestruction: {
        if (root._storeCb)
            Logic.unsubscribe(root._storeCb);
        Logic.releaseOwner(root._ownerId);
    }
}
