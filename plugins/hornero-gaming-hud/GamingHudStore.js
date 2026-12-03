.pragma library

// Shared in-memory store and pure JS parsers for hornero-gaming-hud.
// Never emits notifications or overlays, never injects into games, never
// fabricates FPS/latency metrics, and stops polling in Gaming mode or when hidden.

var snapshot = {
    loaded: false,
    gameModeAvailable: false,
    gameModeActive: false,
    gamescopeVersion: "",
    mangohudVersion: "",
    controllers: [],
    perfProfile: "",
    scxState: "unavailable",
    scxScheduler: "",
    kernelRelease: "",
    kernelId: "",
    kernelEacSigned: false,
    kernelSchedExt: false,
    kernelNtsync: false,
    kernelRebootRequired: false,
    doctor: {
        available: false,
        ok: false,
        passed: 0,
        total: 0,
        warned: 0,
        failed: 0,
        ntsync: "",
        secureBoot: "",
        tpm2: "",
        eacSignature: "",
        scx: ""
    },
    lastUpdatedMs: 0
};
var lastAttemptMs = 0;
var inFlightOwner = 0;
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

function parseGameModeStatus(code, stdoutText) {
    if (code !== 0)
        return { available: false, active: false };
    const low = String(stdoutText || "").toLowerCase();
    return {
        available: true,
        active: low.indexOf("is active") >= 0 && low.indexOf("inactive") < 0
    };
}

function parseToolVersion(code, stdoutText) {
    if (code !== 0)
        return "";
    const line = String(stdoutText || "").trim().split("\n")[0] || "";
    const m = /([0-9]+(?:\.[0-9]+)+[^\s]*)/.exec(line);
    return m ? m[1] : (line.length > 0 ? line.slice(0, 32) : "installed");
}

function parseControllers(upowerText) {
    const out = [];
    let cur = null;
    const lines = String(upowerText || "").split("\n");
    for (let i = 0; i < lines.length; i++) {
        const l = lines[i];
        if (l.indexOf("Device:") === 0) {
            cur = {
                path: l.slice(7).trim(),
                type: "",
                model: "",
                percent: -1,
                state: "",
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
    return out.filter(d => d.present && d.type === "gaming-input");
}

function _parseJsonEnvelope(stdoutText) {
    const raw = String(stdoutText || "").trim();
    if (!raw)
        return null;
    try {
        const parsed = JSON.parse(raw);
        if (!parsed || typeof parsed !== "object")
            return null;
        return parsed;
    } catch (e) {
        return null;
    }
}

function _isTrue(v) {
    return v === true || v === "true" || v === "1" || v === 1;
}

// Parse `horneroctl --json perf status` with graceful fallback to Power.profile and sysfs sched_ext.
function parsePerfStatus(code, stdoutText, sysfsScxState, sysfsScxOps, powerProfile) {
    const env = code === 0 ? _parseJsonEnvelope(stdoutText) : null;
    const data = (env && env.ok === true && env.data && typeof env.data === "object") ? env.data : null;
    const fallbackProfile = String(powerProfile || "").trim();
    const rawState = String(sysfsScxState || "").trim().toLowerCase();
    const rawOps = String(sysfsScxOps || "").trim();

    if (data) {
        const profile = String(data.active_profile || data.profile || data.power_profile || data.current || fallbackProfile).trim();
        let scxState = String(data.sched_ext_state || data.scx_state || "").trim().toLowerCase();
        if (scxState === "unsupported")
            scxState = "unavailable";
        if (data.sched_ext_supported === false || data.sched_ext_supported === "false" || data.scx_available === false || data.scx_available === "false") {
            scxState = "unavailable";
        } else if (!scxState) {
            if (_isTrue(data.scx_active))
                scxState = "enabled";
            else if (rawState === "enabled" || rawState === "disabled")
                scxState = rawState;
            else
                scxState = "disabled";
        }
        const hasActiveScx = Object.prototype.hasOwnProperty.call(data, "active_scx_scheduler");
        let sched = hasActiveScx
            ? String(data.active_scx_scheduler || "").trim()
            : String(data.scheduler || data.scx_scheduler || data.scx_ops || "").trim();
        if (!sched && scxState === "enabled") {
            const eff = String(data.effective_scheduler || "").trim();
            if (eff && eff.toLowerCase().indexOf("eevdf") !== 0)
                sched = eff;
            else if (rawOps)
                sched = rawOps;
        }
        return {
            profile: profile,
            scxState: scxState,
            scxScheduler: scxState === "enabled" ? sched : ""
        };
    }

    let scxState = "unavailable";
    if (rawState === "enabled")
        scxState = "enabled";
    else if (rawState === "disabled")
        scxState = "disabled";

    return {
        profile: fallbackProfile,
        scxState: scxState,
        scxScheduler: scxState === "enabled" ? rawOps : ""
    };
}

// Parse `horneroctl --json kernel status` with graceful fallback to /proc/sys/kernel/osrelease.
function parseKernelStatus(code, stdoutText, osReleaseText) {
    const fallbackRelease = String(osReleaseText || "").trim();
    const env = code === 0 ? _parseJsonEnvelope(stdoutText) : null;
    const data = (env && env.ok === true && env.data && typeof env.data === "object") ? env.data : null;
    if (!data) {
        return {
            release: fallbackRelease,
            kernelId: "",
            eacSigned: false,
            schedExt: false,
            ntsyncAvailable: false,
            rebootRequired: false
        };
    }
    const pkgbase = String(data.running_pkgbase || data.running_id || data.kernel_id || "").trim();
    return {
        release: String(data.running_release || data.running || data.release || fallbackRelease).trim(),
        kernelId: pkgbase,
        eacSigned: _isTrue(data.eac_signed) || _isTrue(data.eacSigned) || pkgbase === "linux-cachyos-eac",
        schedExt: _isTrue(data.sched_ext_available) || _isTrue(data.sched_ext) || _isTrue(data.schedExt),
        ntsyncAvailable: _isTrue(data.ntsync_available) || _isTrue(data.ntsync),
        rebootRequired: _isTrue(data.reboot_required) || _isTrue(data.rebootRequired)
    };
}

// Parse `horneroctl --json gaming doctor` output (including non-zero exit when checks fail).
function parseGamingDoctor(code, stdoutText) {
    const empty = {
        available: false,
        ok: false,
        passed: 0,
        total: 0,
        warned: 0,
        failed: 0,
        ntsync: "",
        secureBoot: "",
        tpm2: "",
        eacSignature: "",
        scx: ""
    };
    const env = _parseJsonEnvelope(stdoutText);
    if (!env || typeof env.data !== "object" || env.data === null)
        return empty;
    if (code !== 0 && env.command !== "gaming doctor")
        return empty;
    const data = env.data;
    const keys = Object.keys(data);
    let passed = 0;
    let warned = 0;
    let failed = 0;
    for (let i = 0; i < keys.length; i++) {
        const val = String(data[keys[i]] || "").toLowerCase();
        if (val === "ok")
            passed += 1;
        else if (val === "warn")
            warned += 1;
        else if (val === "fail")
            failed += 1;
    }
    const total = passed + warned + failed;
    if (total === 0)
        return empty;
    const scxVal = Object.prototype.hasOwnProperty.call(data, "scx-scheduler")
        ? data["scx-scheduler"]
        : data["scx"];
    return {
        available: true,
        ok: env.ok === true && failed === 0,
        passed: passed,
        total: total,
        warned: warned,
        failed: failed,
        ntsync: String(data["ntsync"] || ""),
        secureBoot: String(data["secure-boot"] || ""),
        tpm2: String(data["tpm2"] || ""),
        eacSignature: String(data["eac-kernel-signature"] || data["eac"] || ""),
        scx: String(scxVal || "")
    };
}
