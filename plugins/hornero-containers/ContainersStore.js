.pragma library

var _nextOwnerId = 1;
var _inFlightByKey = {};
var _snapshotsByKey = {};
var _lastAttemptByKey = {};
var _missingByRuntime = { podman: false, docker: false };
var _listeners = [];

function nextOwnerId() {
    return _nextOwnerId++;
}

function makeKey(runtimeMode) {
    return String(runtimeMode || "auto");
}

function emptySnapshot() {
    return {
        all: [],
        loaded: false,
        failed: false,
        podmanOk: false,
        dockerOk: false
    };
}

function subscribe(cb, runtimeMode) {
    if (_listeners.indexOf(cb) < 0)
        _listeners.push(cb);
    return _snapshotsByKey[makeKey(runtimeMode)] || emptySnapshot();
}

function unsubscribe(cb) {
    const idx = _listeners.indexOf(cb);
    if (idx >= 0)
        _listeners.splice(idx, 1);
}

function resetMissing() {
    _missingByRuntime.podman = false;
    _missingByRuntime.docker = false;
}

function isAllMissing(runtimeMode) {
    const mode = makeKey(runtimeMode);
    if (mode === "podman")
        return _missingByRuntime.podman;
    if (mode === "docker")
        return _missingByRuntime.docker;
    return _missingByRuntime.podman && _missingByRuntime.docker;
}

function isRuntimeMissing(runtime) {
    return !!_missingByRuntime[runtime];
}

function markRuntimeMissing(runtime) {
    if (runtime === "podman" || runtime === "docker")
        _missingByRuntime[runtime] = true;
}

function tryStartFetch(ownerId, runtimeMode, nowMs, minIntervalMs, force) {
    const key = makeKey(runtimeMode);
    if (!force && isAllMissing(key))
        return false;
    if (_inFlightByKey[key] && _inFlightByKey[key] !== ownerId)
        return false;
    const last = _lastAttemptByKey[key] || 0;
    if (!force && last > 0 && (nowMs - last) < minIntervalMs)
        return false;
    _inFlightByKey[key] = ownerId;
    _lastAttemptByKey[key] = nowMs;
    return true;
}

function finishFetch(ownerId, runtimeMode, snapshot) {
    const key = makeKey(runtimeMode);
    if (_inFlightByKey[key] === ownerId)
        delete _inFlightByKey[key];
    _snapshotsByKey[key] = snapshot;
    for (let i = 0; i < _listeners.length; i++) {
        try {
            _listeners[i](key, snapshot);
        } catch (e) {
        }
    }
}

function releaseOwner(ownerId) {
    for (const key in _inFlightByKey) {
        if (_inFlightByKey[key] === ownerId)
            delete _inFlightByKey[key];
    }
}

function portsText(p) {
    if (!p)
        return "";
    if (typeof p === "string")
        return p;
    if (!Array.isArray(p))
        return "";
    const out = [];
    for (let i = 0; i < p.length && out.length < 4; i++) {
        const x = p[i];
        if (x && x.host_port && x.container_port)
            out.push(x.host_port + "→" + x.container_port);
    }
    return out.join(", ");
}

function normalise(o, runtime) {
    let name = o.Names;
    if (Array.isArray(name))
        name = name[0];
    return {
        name: String(name || o.Name || o.ID || "?").replace(/^\//, ""),
        image: String(o.Image || ""),
        state: String(o.State || "").toLowerCase(),
        status: String(o.Status || ""),
        ports: portsText(o.Ports),
        runtime: runtime
    };
}

function parseList(text, runtime) {
    const t = String(text).trim();
    if (t.length === 0)
        return [];
    const out = [];
    if (t.charAt(0) === "[") {
        try {
            const arr = JSON.parse(t);
            if (Array.isArray(arr)) {
                for (let i = 0; i < arr.length; i++)
                    out.push(normalise(arr[i], runtime));
            }
        } catch (e) {
            return [];
        }
    } else {
        const lines = t.split("\n");
        for (let i = 0; i < lines.length; i++) {
            if (lines[i].trim().length > 0) {
                try {
                    out.push(normalise(JSON.parse(lines[i]), runtime));
                } catch (e) {
                }
            }
        }
    }
    return out;
}

function stateRank(s) {
    return s === "running" ? 0 : (s === "restarting" || s === "paused") ? 1 : 2;
}

function arrange(list, showStopped, max) {
    const kept = list.filter(c => showStopped || c.state === "running" || c.state === "paused" || c.state === "restarting");
    kept.sort(function (a, b) {
        const d = stateRank(a.state) - stateRank(b.state);
        return d !== 0 ? d : a.name < b.name ? -1 : a.name > b.name ? 1 : 0;
    });
    return kept.slice(0, max);
}
