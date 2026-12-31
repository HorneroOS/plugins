.pragma library

var _nextOwnerId = 1;
var _inFlightByKey = {};
var _snapshotsByKey = {};
var _lastAttemptByKey = {};
var _missingGh = false;
var _listeners = [];

function nextOwnerId() {
    return _nextOwnerId++;
}

function makeKey(repoSetting, maxRepos, showPullRequests, maxPullRequests) {
    return String(repoSetting || "") + "|" + String(maxRepos || 4) + "|" + (showPullRequests ? "1" : "0") + "|" + String(maxPullRequests || 3);
}

function emptySnapshot() {
    return {
        rows: [],
        loaded: false,
        authProblem: false,
        missingGh: false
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

function isMissingGh() {
    return _missingGh;
}

function markMissingGh() {
    _missingGh = true;
}

function resetMissingGh() {
    _missingGh = false;
}

function tryStartFetch(ownerId, key, nowMs, minIntervalMs, force) {
    if (force)
        _missingGh = false;
    else if (_missingGh)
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
    const parts = String(text).split(/[;,\n\s]+/);
    for (let i = 0; i < parts.length && out.length < max; i++) {
        const p = parts[i].trim();
        if (/^[A-Za-z0-9][A-Za-z0-9-]{0,38}\/[A-Za-z0-9._-]{1,100}$/.test(p) && out.indexOf(p) < 0)
            out.push(p);
    }
    return out;
}

function parseRun(text) {
    let arr;
    try {
        arr = JSON.parse(String(text));
    } catch (e) {
        return { state: "unknown" };
    }
    if (!Array.isArray(arr) || arr.length === 0)
        return { state: "none" };
    const r = arr[0];
    const state = r.status !== "completed" ? "running" : r.conclusion === "success" ? "pass" : (r.conclusion === "skipped" || r.conclusion === "neutral" || r.conclusion === "cancelled") ? "none" : "fail";
    return { state: state, title: String(r.displayTitle || r.name || ""), branch: String(r.headBranch || "") };
}

function checkState(rollup) {
    if (!Array.isArray(rollup) || rollup.length === 0)
        return "none";
    let pending = false;
    for (let i = 0; i < rollup.length; i++) {
        const c = rollup[i];
        const s = c.conclusion || c.state || "";
        if (c.status && c.status !== "COMPLETED") {
            pending = true;
            continue;
        }
        if (s === "FAILURE" || s === "ERROR" || s === "TIMED_OUT" || s === "ACTION_REQUIRED" || s === "STARTUP_FAILURE")
            return "fail";
        if (s === "PENDING" || s === "EXPECTED")
            pending = true;
    }
    return pending ? "running" : "pass";
}

function parsePrs(text, max) {
    let arr;
    try {
        arr = JSON.parse(String(text));
    } catch (e) {
        return [];
    }
    if (!Array.isArray(arr))
        return [];
    const out = [];
    for (let i = 0; i < arr.length && out.length < max; i++) {
        const p = arr[i];
        out.push({
            number: p.number,
            title: String(p.title || ""),
            draft: p.isDraft === true,
            review: String(p.reviewDecision || ""),
            checks: checkState(p.statusCheckRollup)
        });
    }
    return out;
}

function worst(states) {
    const rank = { fail: 0, running: 1, unknown: 2, none: 3, pass: 4 };
    let best = "pass";
    for (let i = 0; i < states.length; i++) {
        const s = states[i];
        if ((rank[s] === undefined ? 2 : rank[s]) < rank[best])
            best = s;
    }
    return best;
}
