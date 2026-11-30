.pragma library

// Shared in-memory store and pure JS parsers for hornero-gaming-hud.
// Never emits notifications or overlays; polling stops in Gaming mode or when hidden.

var snapshot = {
    loaded: false,
    gameModeAvailable: false,
    gameModeActive: false,
    gamescopeVersion: "",
    mangohudVersion: "",
    controllers: [],
    lastUpdatedMs: 0
};
var lastAttemptMs = 0;
var inFlightOwner = 0;
var _nextId = 1;
var listeners = [];

function nextOwnerId() {
    return _nextId++;
}

function subscribe(cb) {
    if (listeners.indexOf(cb) < 0)
        listeners.push(cb);
    return snapshot;
}

function unsubscribe(cb) {
    const idx = listeners.indexOf(cb);
    if (idx >= 0)
        listeners.splice(idx, 1);
}

function canStartFetch(ownerId, nowMs, minIntervalMs, force) {
    if (inFlightOwner !== 0)
        return false;
    if (!force && lastAttemptMs > 0 && (nowMs - lastAttemptMs) < minIntervalMs)
        return false;
    inFlightOwner = ownerId;
    lastAttemptMs = nowMs;
    return true;
}

function finishFetch(ownerId, nextSnapshot) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
    if (nextSnapshot) {
        snapshot = nextSnapshot;
        for (let i = 0; i < listeners.length; i++) {
            try {
                listeners[i](snapshot);
            } catch (e) {
            }
        }
    }
}

function releaseOwner(ownerId) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
}

function parseGameModeStatus(code, stdoutText) {
    if (code !== 0)
        return { available: false, active: false };
    const low = String(stdoutText || "").toLowerCase();
    return {
        available: true,
        active: low.indexOf("is active") >= 0 && low.indexOf("inactive") < 0
    };
}

function parseToolVersion(code, stdoutText) {
    if (code !== 0)
        return "";
    const line = String(stdoutText || "").trim().split("\n")[0] || "";
    const m = /([0-9]+(?:\.[0-9]+)+[^\s]*)/.exec(line);
    return m ? m[1] : (line.length > 0 ? line.slice(0, 32) : "installed");
}

function parseControllers(upowerText) {
    const out = [];
    let cur = null;
    const lines = String(upowerText || "").split("\n");
    for (let i = 0; i < lines.length; i++) {
        const l = lines[i];
        if (l.indexOf("Device:") === 0) {
            cur = {
                path: l.slice(7).trim(),
                type: "",
                model: "",
                percent: -1,
                state: "",
                present: true
            };
            out.push(cur);
            continue;
        }
        if (l.indexOf("Daemon:") === 0) {
            cur = null;
            continue;
        }
        if (!cur)
            continue;
        let m = /^  ([a-z][a-z-]*)\s*$/.exec(l);
        if (m) {
            cur.type = m[1];
            continue;
        }
        m = /^\s+([a-z -]+):\s+(.*)$/.exec(l);
        if (!m)
            continue;
        const key = m[1].trim();
        const val = m[2].trim();
        if (key === "model")
            cur.model = val;
        else if (key === "present")
            cur.present = val === "yes";
        else if (key === "state")
            cur.state = val;
        else if (key === "percentage") {
            const n = parseFloat(val);
            if (isFinite(n))
                cur.percent = Math.round(n);
        }
    }
    return out.filter(d => d.present && d.type === "gaming-input");
}
