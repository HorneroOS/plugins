.pragma library

// Shared in-memory store for hornero-tailscale so Bar, Dashboard, and
// QuickSetting surfaces never duplicate tailscale status polling.

var hasResult = false;
var lastOk = false;
var lastRaw = "";
var binaryMissing = false;
var lastAttemptMs = 0;
var inFlightOwner = 0;
var pendingForce = false;
var _nextId = 1;
var listeners = [];

function nextOwnerId() {
    return _nextId++;
}

function snapshot() {
    return {
        hasResult: hasResult,
        ok: lastOk,
        raw: lastRaw,
        binaryMissing: binaryMissing
    };
}

function subscribe(cb) {
    if (listeners.indexOf(cb) < 0)
        listeners.push(cb);
    return snapshot();
}

function unsubscribe(cb) {
    const idx = listeners.indexOf(cb);
    if (idx >= 0)
        listeners.splice(idx, 1);
}

// Returns "start", "queued" (if forced while another owner's fetch is in flight), or "skip".
function tryStartFetch(ownerId, nowMs, minIntervalMs, force) {
    if (force)
        binaryMissing = false;
    else if (binaryMissing)
        return "skip";
    if (inFlightOwner !== 0) {
        if (force) {
            pendingForce = true;
            return "queued";
        }
        return "skip";
    }
    if (!force && lastAttemptMs > 0 && (nowMs - lastAttemptMs) < minIntervalMs)
        return "skip";
    inFlightOwner = ownerId;
    lastAttemptMs = nowMs;
    pendingForce = false;
    return "start";
}

function _notify(followUpNeeded) {
    const snap = snapshot();
    for (let i = 0; i < listeners.length; i++) {
        try {
            listeners[i](snap, followUpNeeded);
        } catch (e) {
        }
    }
}

function finishFetch(ownerId, ok, rawText, missing) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
    const followUp = pendingForce;
    pendingForce = false;
    hasResult = true;
    lastOk = !!ok;
    lastRaw = ok ? String(rawText || "") : "";
    binaryMissing = !!missing;
    _notify(followUp);
}

function releaseOwner(ownerId) {
    if (inFlightOwner !== ownerId)
        return;
    inFlightOwner = 0;
    const followUp = pendingForce;
    pendingForce = false;
    if (followUp)
        _notify(true);
}
