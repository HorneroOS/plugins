.pragma library

// Shared in-memory store for hornero-ai-usage so Bar, Dashboard, and Agents
// surfaces never duplicate horneroctl subprocess polling or local Veasel probes.

var snapshot = null;
var lastAttemptMs = 0;
var inFlightOwner = 0;
var _nextId = 1;
var worstSeen = false;
var prevWorst = -1;
var listeners = [];

var veaselSnapshot = null;
var veaselLastAttemptMs = 0;
var veaselInFlightOwner = 0;
var veaselListeners = [];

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

function subscribeVeasel(cb) {
    if (veaselListeners.indexOf(cb) < 0)
        veaselListeners.push(cb);
    return veaselSnapshot;
}

function unsubscribeVeasel(cb) {
    const idx = veaselListeners.indexOf(cb);
    if (idx >= 0)
        veaselListeners.splice(idx, 1);
}

function canStartVeaselFetch(ownerId, nowMs, minIntervalMs, force) {
    if (veaselInFlightOwner !== 0)
        return false;
    if (!force && veaselLastAttemptMs > 0 && (nowMs - veaselLastAttemptMs) < minIntervalMs)
        return false;
    veaselInFlightOwner = ownerId;
    veaselLastAttemptMs = nowMs;
    return true;
}

function finishVeaselFetch(ownerId, nextSnapshot) {
    if (veaselInFlightOwner === ownerId)
        veaselInFlightOwner = 0;
    if (nextSnapshot) {
        veaselSnapshot = nextSnapshot;
        for (let i = 0; i < veaselListeners.length; i++) {
            try {
                veaselListeners[i](veaselSnapshot);
            } catch (e) {
            }
        }
    }
}

function releaseVeaselOwner(ownerId) {
    if (veaselInFlightOwner === ownerId)
        veaselInFlightOwner = 0;
}
