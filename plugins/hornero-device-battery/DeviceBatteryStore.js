.pragma library

var _nextOwnerId = 1;
var _inFlightOwner = 0;
var _snapshot = { all: [], loaded: false, failed: false };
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

function parseDevices(text) {
    const out = [];
    let cur = null;
    const lines = String(text).split("\n");
    for (let i = 0; i < lines.length; i++) {
        const l = lines[i];
        if (l.indexOf("Device:") === 0) {
            cur = {
                path: l.slice(7).trim(),
                type: "",
                model: "",
                percent: -1,
                state: "",
                supply: false,
                present: true
            };
            out.push(cur);
            continue;
        }
        if (l.indexOf("Daemon:") === 0) {
            cur = null;
            continue;
        }
        if (!cur)
            continue;
        let m = /^  ([a-z][a-z-]*)\s*$/.exec(l);
        if (m) {
            cur.type = m[1];
            continue;
        }
        m = /^\s+([a-z -]+):\s+(.*)$/.exec(l);
        if (!m)
            continue;
        const key = m[1].trim();
        const val = m[2].trim();
        if (key === "model")
            cur.model = val;
        else if (key === "power supply")
            cur.supply = val === "yes";
        else if (key === "present")
            cur.present = val === "yes";
        else if (key === "state")
            cur.state = val;
        else if (key === "percentage") {
            const n = parseFloat(val);
            if (isFinite(n))
                cur.percent = Math.round(n);
        }
    }
    return out;
}

function label(d) {
    const names = {
        "mouse": "Mouse",
        "keyboard": "Keyboard",
        "gaming-input": "Game controller",
        "headset": "Headset",
        "headphones": "Headphones",
        "touchpad": "Touchpad",
        "tablet": "Tablet",
        "pen": "Pen",
        "phone": "Phone",
        "media-player": "Media player",
        "battery": "Battery",
        "ups": "UPS",
        "monitor": "Display"
    };
    return names[d.type] || d.type;
}

function pick(devices, includeInternal) {
    return devices.filter(function (d) {
        if (!d.present || d.type === "line-power" || d.type === "" || d.type === "unknown")
            return false;
        if (d.type === "battery" || d.type === "ups")
            return includeInternal && d.supply;
        if (d.supply)
            return false;
        return true;
    });
}

function arrange(devices, mode) {
    const copy = devices.slice();
    copy.sort(function (a, b) {
        if (mode === "lowest") {
            const pa = a.percent < 0 ? 1000 : a.percent;
            const pb = b.percent < 0 ? 1000 : b.percent;
            if (pa !== pb)
                return pa - pb;
        }
        return a.type < b.type ? -1 : a.type > b.type ? 1 : 0;
    });
    return copy;
}

function glyphFor(d) {
    if (d.type === "gaming-input")
        return "device-gamepad";
    if (d.type === "keyboard")
        return "keyboard";
    if (d.type === "mouse")
        return "mouse";
    if (d.type === "headset" || d.type === "headphones")
        return "headphones";
    if (d.type === "phone")
        return "device-mobile";
    if (d.type === "battery")
        return "battery";
    return "plug-connected";
}
