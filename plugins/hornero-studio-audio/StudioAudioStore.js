.pragma library

// Shared in-memory store for hornero-studio-audio so Bar, Dashboard, and
// QuickSetting surfaces never duplicate horneroctl studio mode polling or
// race studio mode mutations.

var snapshot = null;
var lastAttemptMs = 0;
var inFlightOwner = 0;
var pendingForce = false;
var actionOwner = 0;
var actionKind = "";
var actionMessage = "";
var actionSeq = 0;
var fetchStartActionSeq = 0;
var _nextId = 1;
var listeners = [];

function nextOwnerId() {
    return _nextId++;
}

function currentActionState() {
    return {
        inFlight: actionOwner !== 0,
        kind: actionKind,
        message: actionMessage
    };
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
    fetchStartActionSeq = actionSeq;
    return "start";
}

function _notify(snap, followUpNeeded) {
    const act = currentActionState();
    for (let i = 0; i < listeners.length; i++) {
        try {
            listeners[i](snap, followUpNeeded, act);
        } catch (e) {
        }
    }
}

function finishFetch(ownerId, nextSnapshot) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
    const stale = fetchStartActionSeq !== actionSeq;
    const followUp = pendingForce || stale;
    pendingForce = false;
    if (nextSnapshot && !stale)
        snapshot = nextSnapshot;
    _notify(snapshot, followUp);
}

function tryStartAction(ownerId, kind) {
    if (actionOwner !== 0)
        return false;
    actionOwner = ownerId;
    actionKind = String(kind || "");
    actionMessage = "";
    _notify(snapshot, false);
    return true;
}

function finishAction(ownerId, nextSnapshot, message) {
    if (actionOwner === ownerId) {
        actionOwner = 0;
        actionKind = "";
    }
    actionMessage = String(message || "");
    if (nextSnapshot) {
        actionSeq += 1;
        snapshot = nextSnapshot;
        lastAttemptMs = Date.now();
        if (inFlightOwner !== 0)
            pendingForce = true;
    }
    _notify(snapshot, false);
}

function releaseOwner(ownerId) {
    let changed = false;
    let followUp = false;
    if (inFlightOwner === ownerId) {
        inFlightOwner = 0;
        followUp = pendingForce;
        pendingForce = false;
        changed = true;
    }
    if (actionOwner === ownerId) {
        actionOwner = 0;
        actionKind = "";
        changed = true;
    }
    if (changed)
        _notify(snapshot, followUp);
}
