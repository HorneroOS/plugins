.pragma library

var _nextOwnerId = 1;
var _inFlightByKey = {};
var _snapshotsByKey = {};
var _lastAttemptByKey = {};
var _binaryMissing = false;
var _listeners = [];

function nextOwnerId() {
    return _nextOwnerId++;
}

function makeKey(repoSetting, maxRepos, showLastCommit) {
    return String(repoSetting || "") + "|" + String(maxRepos || 5) + "|" + (showLastCommit ? "1" : "0");
}

function emptySnapshot() {
    return {
        rows: [],
        loaded: false,
        scanning: false
    };
}

function subscribe(cb, key) {
    if (_listeners.indexOf(cb) < 0)
        _listeners.push(cb);
    return _snapshotsByKey[key] || emptySnapshot();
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

function resetBinaryMissing() {
    _binaryMissing = false;
}

function tryStartFetch(ownerId, key, nowMs, minIntervalMs, force) {
    if (force)
        _binaryMissing = false;
    else if (_binaryMissing)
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

function finishFetch(ownerId, key, snapshot) {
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

function splitRepos(text, max) {
    const out = [];
    const seen = {};
    const parts = String(text).split(/[;\n]/);
    for (let i = 0; i < parts.length && out.length < max; i++) {
        let p = parts[i].trim();
        while (p.length > 1 && p.charAt(p.length - 1) === "/")
            p = p.slice(0, -1);
        if (p.length < 2 || p.charAt(0) !== "/" || /[\u0000-\u001f]/.test(p) || p.indexOf("..") >= 0)
            continue;
        if (seen[p])
            continue;
        seen[p] = true;
        out.push(p);
    }
    return out;
}

function baseName(path) {
    const parts = String(path).split("/");
    return parts[parts.length - 1] || String(path);
}

function parseStatus(text) {
    const r = {
        branch: "",
        upstream: "",
        ahead: 0,
        behind: 0,
        hasAb: false,
        staged: 0,
        modified: 0,
        untracked: 0,
        conflicted: 0
    };
    const lines = String(text).split("\n");
    for (let i = 0; i < lines.length; i++) {
        const l = lines[i];
        if (l.length === 0)
            continue;
        if (l.indexOf("# branch.head ") === 0) {
            r.branch = l.slice(14);
        } else if (l.indexOf("# branch.upstream ") === 0) {
            r.upstream = l.slice(18);
        } else if (l.indexOf("# branch.ab ") === 0) {
            const m = /^# branch\.ab \+(\d+) -(\d+)$/.exec(l);
            if (m) {
                r.ahead = parseInt(m[1], 10);
                r.behind = parseInt(m[2], 10);
                r.hasAb = true;
            }
        } else if (l.charAt(0) === "1" || l.charAt(0) === "2") {
            const xy = l.slice(2, 4);
            if (xy.charAt(0) !== ".")
                r.staged++;
            if (xy.charAt(1) !== ".")
                r.modified++;
        } else if (l.charAt(0) === "u") {
            r.conflicted++;
        } else if (l.charAt(0) === "?") {
            r.untracked++;
        }
    }
    return r;
}

function dirtyCount(r) {
    return r.staged + r.modified + r.untracked + r.conflicted;
}

function attentionRank(r) {
    if (r.error)
        return 0;
    if (r.conflicted > 0)
        return 1;
    if (dirtyCount(r) > 0)
        return 2;
    if (r.behind > 0 || r.ahead > 0)
        return 3;
    return 4;
}

function sortRows(list, mode) {
    const copy = list.slice();
    copy.sort(function (a, b) {
        if (mode === "attention") {
            const d = attentionRank(a) - attentionRank(b);
            if (d !== 0)
                return d;
        }
        return a.path < b.path ? -1 : a.path > b.path ? 1 : 0;
    });
    return copy;
}
