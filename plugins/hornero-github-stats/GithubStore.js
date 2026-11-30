.pragma library

// Shared in-memory store for hornero-github-stats so Bar, Dashboard, and
// DevPulse surfaces never duplicate horneroctl subprocess polling.

var snapshot = null;
var lastAttemptMs = 0;
var inFlight = false;
var listeners = [];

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

function canStartFetch(nowMs, minIntervalMs, force, needAgent, hasAgentData) {
    if (inFlight)
        return false;
    if (!force && lastAttemptMs > 0 && (nowMs - lastAttemptMs) < minIntervalMs) {
        if (!needAgent || hasAgentData)
            return false;
    }
    inFlight = true;
    lastAttemptMs = nowMs;
    return true;
}

function finishFetch(nextSnapshot) {
    inFlight = false;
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
