.pragma library

// Shared in-memory store for hornero-studio-audio so Bar, Dashboard, and
// QuickSetting surfaces never duplicate horneroctl studio mode polling.

var snapshot = null;
var lastAttemptMs = 0;
var inFlightOwner = 0;
var pendingForce = false;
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

// Returns "start", "queued" (if forced while another fetch is in flight), or "skip".
function tryStartFetch(ownerId, nowMs, minIntervalMs, force) {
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

function _notify(snap, followUpNeeded) {
    for (let i = 0; i < listeners.length; i++) {
        try {
            listeners[i](snap, followUpNeeded);
        } catch (e) {
        }
    }
}

function finishFetch(ownerId, nextSnapshot) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
    const followUp = pendingForce;
    pendingForce = false;
    if (nextSnapshot)
        snapshot = nextSnapshot;
    _notify(snapshot, followUp);
}

function releaseOwner(ownerId) {
    if (inFlightOwner !== ownerId)
        return;
    inFlightOwner = 0;
    const followUp = pendingForce;
    pendingForce = false;
    if (followUp)
        _notify(snapshot, true);
}
