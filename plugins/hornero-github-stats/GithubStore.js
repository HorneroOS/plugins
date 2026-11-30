.pragma library

// Shared in-memory store for hornero-github-stats so Bar, Dashboard, and
// DevPulse surfaces never duplicate horneroctl subprocess polling.

var snapshotsByKey = {};
var lastAttemptByKey = {};
var lastAgentRecords = [];
var lastAgentUpdatedMs = 0;
var inFlightOwner = 0;
var _nextId = 1;
var listeners = [];

function nextOwnerId() {
    return _nextId++;
}

function makeKey(statsWindow, orgFilter, repoFilter) {
    return String(statsWindow || "30") + "|" + String(orgFilter || "") + "|" + String(repoFilter || "");
}

function subscribe(cb, key) {
    if (listeners.indexOf(cb) < 0)
        listeners.push(cb);
    return snapshotsByKey[key] || null;
}

function unsubscribe(cb) {
    const idx = listeners.indexOf(cb);
    if (idx >= 0)
        listeners.splice(idx, 1);
}

function canStartFetch(ownerId, key, nowMs, minIntervalMs, force, needAgent) {
    if (inFlightOwner !== 0)
        return false;
    const last = lastAttemptByKey[key] || 0;
    const coreFresh = !force && last > 0 && (nowMs - last) < minIntervalMs;
    const agentFresh = !needAgent || (lastAgentUpdatedMs > 0 && (nowMs - lastAgentUpdatedMs) < minIntervalMs);
    if (coreFresh && agentFresh)
        return false;
    inFlightOwner = ownerId;
    lastAttemptByKey[key] = nowMs;
    if (needAgent)
        lastAgentUpdatedMs = nowMs;
    return true;
}

function finishFetch(ownerId, nextSnapshot) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
    if (nextSnapshot && nextSnapshot.requestKey) {
        if (nextSnapshot.agentFetched) {
            lastAgentRecords = nextSnapshot.agentRecords || [];
            lastAgentUpdatedMs = Date.now();
        }
        nextSnapshot.agentRecords = lastAgentRecords;
        nextSnapshot.agentUpdatedMs = lastAgentUpdatedMs;
        snapshotsByKey[nextSnapshot.requestKey] = nextSnapshot;
        for (let i = 0; i < listeners.length; i++) {
            try {
                listeners[i](nextSnapshot);
            } catch (e) {
            }
        }
    }
}

function releaseOwner(ownerId) {
    if (inFlightOwner === ownerId)
        inFlightOwner = 0;
}
