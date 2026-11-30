.pragma library

// Shared in-memory store for hornero-tailscale so Bar, Dashboard, and
// QuickSetting surfaces never duplicate tailscale status polling.

var lastRaw = "";
var lastAttemptMs = 0;
var inFlight = false;
var listeners = [];

function subscribe(cb) {
    if (listeners.indexOf(cb) < 0)
        listeners.push(cb);
    return lastRaw;
}

function unsubscribe(cb) {
    const idx = listeners.indexOf(cb);
    if (idx >= 0)
        listeners.splice(idx, 1);
}

function canStartFetch(nowMs, minIntervalMs, force) {
    if (inFlight)
        return false;
    if (!force && lastAttemptMs > 0 && (nowMs - lastAttemptMs) < minIntervalMs)
        return false;
    inFlight = true;
    lastAttemptMs = nowMs;
    return true;
}

function finishFetch(ok, rawText) {
    inFlight = false;
    lastRaw = ok ? String(rawText || "") : "";
    for (let i = 0; i < listeners.length; i++) {
        try {
            listeners[i](ok, lastRaw);
        } catch (e) {
        }
    }
}
