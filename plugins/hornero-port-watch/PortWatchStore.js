.pragma library

var _nextOwnerId = 1;
var _inFlightOwner = 0;
var _snapshot = { sockets: [], loaded: false, failed: false };
var _lastAttemptMs = 0;
var _binaryMissing = false;
var _listeners = [];

function nextOwnerId() {
    return _nextOwnerId++;
}

function subscribe(cb) {
    if (_listeners.indexOf(cb) < 0)
        _listeners.push(cb);
    return _snapshot;
}

function unsubscribe(cb) {
    const idx = _listeners.indexOf(cb);
    if (idx >= 0)
        _listeners.splice(idx, 1);
}

function isBinaryMissing() {
    return _binaryMissing;
}

function markBinaryMissing() {
    _binaryMissing = true;
}

function tryStartFetch(ownerId, nowMs, minIntervalMs, force) {
    if (_binaryMissing && !force)
        return false;
    if (_inFlightOwner !== 0 && _inFlightOwner !== ownerId)
        return false;
    if (!force && _lastAttemptMs > 0 && (nowMs - _lastAttemptMs) < minIntervalMs)
        return false;
    _inFlightOwner = ownerId;
    _lastAttemptMs = nowMs;
    return true;
}

function finishFetch(ownerId, snap) {
    if (_inFlightOwner === ownerId)
        _inFlightOwner = 0;
    _snapshot = snap;
    for (let i = 0; i < _listeners.length; i++) {
        try {
            _listeners[i](snap);
        } catch (e) {
        }
    }
}

function releaseOwner(ownerId) {
    if (_inFlightOwner === ownerId)
        _inFlightOwner = 0;
}

function splitAddr(text) {
    const i = String(text).lastIndexOf(":");
    if (i < 0)
        return null;
    let addr = text.slice(0, i);
    const port = parseInt(text.slice(i + 1), 10);
    if (!isFinite(port) || port < 1 || port > 65535)
        return null;
    const pct = addr.indexOf("%");
    if (pct >= 0)
        addr = addr.slice(0, pct) + (addr.charAt(addr.length - 1) === "]" ? "]" : "");
    return { addr: addr, port: port };
}

function reach(addr) {
    if (addr === "*" || addr === "0.0.0.0" || addr === "[::]")
        return 2;
    if (addr.indexOf("127.") === 0 || addr === "[::1]")
        return 0;
    return 1;
}

function parseSockets(text) {
    const map = {};
    const lines = String(text).split("\n");
    for (let i = 0; i < lines.length; i++) {
        const f = lines[i].trim().split(/\s+/);
        if (f.length < 5)
            continue;
        const proto = f[0];
        if (proto !== "tcp" && proto !== "udp")
            continue;
        const state = f[1];
        if (proto === "tcp" && state !== "LISTEN")
            continue;
        const local = splitAddr(f[4]);
        if (!local)
            continue;
        const m = /\(\("([^"]*)",pid=(\d+)/.exec(lines[i]);
        const key = proto + ":" + local.port;
        const r = reach(local.addr);
        if (!map[key]) {
            map[key] = {
                proto: proto,
                port: local.port,
                reach: r,
                process: m ? m[1] : "",
                pid: m ? parseInt(m[2], 10) : 0,
                listening: true
            };
        } else {
            if (r > map[key].reach)
                map[key].reach = r;
            if (!map[key].process && m) {
                map[key].process = m[1];
                map[key].pid = parseInt(m[2], 10);
            }
        }
    }
    const out = [];
    for (const k in map)
        out.push(map[k]);
    return out;
}

function parseWatch(text) {
    const out = [];
    const parts = String(text).split(/[\s,;]+/);
    for (let i = 0; i < parts.length && out.length < 12; i++) {
        if (!/^\d{1,5}$/.test(parts[i]))
            continue;
        const n = parseInt(parts[i], 10);
        if (n >= 1 && n <= 65535 && out.indexOf(n) < 0)
            out.push(n);
    }
    return out;
}

function compose(sockets, watched, protoMode, scopeMode, max) {
    const rows = sockets.filter(function (s) {
        if (protoMode !== "both" && s.proto !== protoMode)
            return false;
        if (scopeMode === "exposed" && s.reach < 2)
            return false;
        if (scopeMode === "local" && s.reach > 0)
            return false;
        return true;
    });
    const present = {};
    for (let i = 0; i < sockets.length; i++)
        present[sockets[i].port] = true;
    for (let i = 0; i < watched.length; i++) {
        if (!present[watched[i]]) {
            rows.push({
                proto: protoMode === "udp" ? "udp" : "tcp",
                port: watched[i],
                reach: 0,
                process: "",
                pid: 0,
                listening: false
            });
        }
    }
    rows.sort(function (a, b) {
        const wa = watched.indexOf(a.port) >= 0 ? 0 : 1;
        const wb = watched.indexOf(b.port) >= 0 ? 0 : 1;
        if (wa !== wb)
            return wa - wb;
        return a.port - b.port || (a.proto < b.proto ? -1 : 1);
    });
    return rows.slice(0, max);
}

function watchedStatuses(sockets, watched, protoMode) {
    const out = [];
    for (let i = 0; i < watched.length; i++) {
        const port = watched[i];
        let match = null;
        for (let j = 0; j < sockets.length; j++) {
            const s = sockets[j];
            if (s.port === port && (protoMode === "both" || s.proto === protoMode)) {
                match = s;
                break;
            }
        }
        out.push({
            port: port,
            listening: match !== null,
            proto: match ? match.proto : (protoMode === "udp" ? "udp" : "tcp"),
            reach: match ? match.reach : 0,
            process: match ? match.process : ""
        });
    }
    return out;
}
