import QtQuick
import Quickshell
import Quickshell.Io
import Hornero.PluginKit
import "UsageStore.js" as Store

// Shared data layer for every Agent Deck surface. Consumes ONLY the
// normalized records from `horneroctl agent usage --json` (schema v2,
// hornero#407): one record per discovered agent, each degrading
// independently. horneroctl is the single data service — its own
// short result cache collapses this component's per-surface timers
// into one backend collection, and quota probes are cached there
// too. This component never reads credentials, never touches the
// network, and never invents a quota: unknown stays unknown.
//
// Derived values never mix scopes: token totals sum machine-local
// records only (account-global figures are never added in), and the
// "tightest quota" is the single most constrained *verified* window,
// never an average across providers.
Item {
    id: root

    property var records: []
    property bool hasData: false
    property bool loading: false
    property bool failed: false
    property bool stale: false
    property string sourceKind: ""
    property int okCount: 0
    property int subCount: 0
    property int totalTokensLocal: 0
    property double worstPercent: -1
    property string worstLabel: ""
    property double nextResetUnix: 0
    property double lastUpdatedMs: 0
    readonly property bool anyOk: root.okCount > 0

    // Live Veasel local daemon telemetry (127.0.0.1:4097).
    property bool veaselChecked: false
    property bool veaselOnline: false
    property string veaselVersion: ""
    property int veaselSessions: 0
    property int veaselCompletedTurns: 0
    property double veaselInputTokens: 0
    property double veaselOutputTokens: 0
    property double veaselCacheReadTokens: 0
    property double veaselCacheWriteTokens: 0
    property double veaselTotalTokens: 0
    property bool veaselUsageReported: false
    property string veaselModels: ""
    property int veaselPendingApprovals: 0
    property var veaselApprovalItems: []
    property double veaselLastUpdatedMs: 0
    readonly property bool hasPendingApprovals: root.veaselOnline && root.veaselPendingApprovals > 0

    property bool active: true
    property var _storeCb: null
    property var _veaselStoreCb: null
    readonly property int _ownerId: Store.nextOwnerId()
    property bool _worstSeen: false
    property double _prevWorst: -1
    property string _agentBuffer: ""
    property string _legacyBuffer: ""
    property bool _agentPending: false
    property bool _legacyPending: false
    property int _backoff: 1

    Translations {
        id: i18n

        pluginId: "hornero-ai-usage"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-ai-usage"
    }

    readonly property int refreshSeconds: {
        const value = Number(pluginSettings.value("refreshSeconds", 180));
        return isFinite(value) && value >= 30 ? Math.min(3600, Math.floor(value)) : 180;
    }

    // Activity window for daily statistics, persisted as a setting
    // ("7" | "30" | "60" | "90" | "all"). Filtering is client-side
    // over the already-collected records — changing it never costs
    // a provider call.
    property string statsWindow: "30"
    readonly property int statsWindowDays: statsWindow === "all" ? 0 : Number(statsWindow)

    function setStatsWindow(w: string): void {
        if (!["7", "30", "60", "90", "all"].includes(w))
            return;
        root.statsWindow = w;
        pluginSettings.setValue("statsWindow", w);
    }

    readonly property int warningPercent: {
        const value = Number(pluginSettings.value("warningPercent", 80));
        return isFinite(value) && value >= 50 ? Math.min(99, Math.floor(value)) : 80;
    }

    // Tightest verified quota first, then healthy without quota,
    // then unavailable/error — the order the pages lead with.
    readonly property var sortedRecords: {
        const rank = r => {
            if (r && r.status === "ok" && root.maxPercent(r) >= 0)
                return 0;
            if (r && r.status === "ok")
                return 1;
            if (r && r.status === "unavailable")
                return 2;
            return 3;
        };
        return root.records.slice().sort((a, b) => {
            const d = rank(a) - rank(b);
            return d !== 0 ? d : root.maxPercent(b) - root.maxPercent(a);
        });
    }

    function windowsOf(record: var): var {
        // Records crossing QML property boundaries lose Array
        // identity (QVariantList), so test for a numeric length —
        // Array.isArray would silently drop every real window.
        if (record && record.quotaWindows && typeof record.quotaWindows.length === "number")
            return record.quotaWindows;
        // Legacy (schema v1) single-window mirror.
        if (record && record.quota === "available")
            return [{
                "id": "quota",
                "label": "Quota",
                "usedPercent": Number(record.quotaUsedPercent || 0),
                "resetsAtUnix": Number(record.quotaResetsAtUnix || 0)
            }];
        return [];
    }

    // Real per-day token buckets from the backend's recentDays
    // ('YYYY-MM-DD:tokens,...'), oldest first. Empty when the
    // provider's source carries no timestamps — no chart then.
    function dailyEntries(record: var): var {
        if (!record || typeof record.recentDays !== "string" || record.recentDays.length === 0)
            return [];
        const out = [];
        for (const part of record.recentDays.split(",")) {
            const bits = part.split(":");
            const n = Number(bits[1]);
            const ms = Date.parse(bits[0] + "T00:00:00Z");
            if (isFinite(n) && isFinite(ms))
                out.push({ "date": bits[0], "tokens": n, "ms": ms });
        }
        return out;
    }

    function _inWindow(entries: var, days: int): var {
        if (days <= 0)
            return entries;
        const startToday = Math.floor(Date.now() / 86400000) * 86400000;
        const cutoff = startToday - (days - 1) * 86400000;
        return entries.filter(e => e.ms >= cutoff);
    }

    function dailyValues(record: var, days: int): var {
        return root._inWindow(root.dailyEntries(record), days || 0).map(e => e.tokens);
    }

    function windowTokens(record: var, days: int): double {
        let total = 0;
        for (const e of root._inWindow(root.dailyEntries(record), days || 0))
            total += e.tokens;
        return total;
    }

    // Holistic daily activity across local harnesses: same-date
    // buckets summed over machine-local records only. Account-scope
    // figures never join (they are not this machine's activity and
    // carry no daily series), and days a provider did not report
    // contribute nothing rather than an invented zero.
    function holisticSeries(days: int): var {
        const byDate = ({});
        let providers = 0;
        for (const record of root.records) {
            if (!record || record.status !== "ok" || record.scope === "account")
                continue;
            const entries = root._inWindow(root.dailyEntries(record), days || 0);
            if (entries.length === 0)
                continue;
            providers += 1;
            for (const e of entries)
                byDate[e.date] = (byDate[e.date] || 0) + e.tokens;
        }
        const dates = Object.keys(byDate).sort();
        let total = 0;
        let peak = 0;
        let peakDate = "";
        const values = dates.map(d => {
            total += byDate[d];
            if (byDate[d] > peak) {
                peak = byDate[d];
                peakDate = d;
            }
            return byDate[d];
        });
        return { "values": values, "total": total, "peak": peak, "peakDate": peakDate, "providers": providers, "activeDays": dates.length };
    }

    function maxPercent(record: var): double {
        let best = -1;
        for (const w of root.windowsOf(record))
            best = Math.max(best, Number(w.usedPercent ?? -1));
        return best;
    }

    // Joined record errors, or "" — QVariantList-safe like windowsOf.
    function errorsText(record: var): string {
        if (!record || !record.errors || typeof record.errors.length !== "number" || record.errors.length === 0)
            return "";
        const parts = [];
        for (let i = 0; i < record.errors.length; i++)
            parts.push(String(record.errors[i]));
        return parts.join("; ");
    }

    function recordName(record: var): string {
        return String((record && (record.name || record.provider)) || "");
    }

    function statusText(status: string): string {
        if (status === "ok")
            return i18n.tr("Available");
        if (status === "error")
            return i18n.tr("Error");
        return i18n.tr("Unavailable");
    }

    function freshnessText(freshness: string): string {
        if (freshness === "fresh")
            return i18n.tr("Fresh");
        if (freshness === "stale")
            return i18n.tr("Stale");
        return i18n.tr("Freshness unknown");
    }

    // "in 4h 12m" from a provider reset timestamp; "" when the
    // provider reported no reset. Pure local arithmetic.
    function resetInText(resetsAtUnix: double, nowMs: double): string {
        if (!(resetsAtUnix > 0))
            return "";
        const secs = Math.round(resetsAtUnix - nowMs / 1000);
        if (secs <= 0)
            return i18n.tr("reset due");
        if (secs < 3600)
            return i18n.tr("in %1m").arg(Math.max(1, Math.round(secs / 60)));
        if (secs < 86400)
            return i18n.tr("in %1h %2m").arg(Math.floor(secs / 3600)).arg(Math.round(secs % 3600 / 60));
        return i18n.tr("in %1d %2h").arg(Math.floor(secs / 86400)).arg(Math.round(secs % 86400 / 3600));
    }

    function _syncFromSnapshot(snap: var): void {
        if (!snap)
            return;
        root.records = snap.records;
        root.okCount = snap.okCount;
        root.subCount = snap.subCount;
        root.totalTokensLocal = snap.totalTokensLocal;
        root.worstPercent = snap.worstPercent;
        root.worstLabel = snap.worstLabel;
        root.nextResetUnix = snap.nextResetUnix;
        root.sourceKind = snap.sourceKind;
        root.hasData = snap.hasData;
        root.failed = snap.failed;
        root.stale = snap.stale;
        root.loading = false;
        root.lastUpdatedMs = snap.lastUpdatedMs;
    }

    function _syncVeaselSnapshot(snap: var): void {
        if (!snap)
            return;
        root.veaselChecked = !!snap.checked;
        root.veaselOnline = !!snap.online;
        root.veaselVersion = String(snap.version || "");
        root.veaselSessions = Number(snap.sessions || 0);
        root.veaselCompletedTurns = Number(snap.completedTurns || 0);
        root.veaselInputTokens = Number(snap.inputTokens || 0);
        root.veaselOutputTokens = Number(snap.outputTokens || 0);
        root.veaselCacheReadTokens = Number(snap.cacheReadTokens || 0);
        root.veaselCacheWriteTokens = Number(snap.cacheWriteTokens || 0);
        root.veaselTotalTokens = Number(snap.totalTokens || 0);
        root.veaselUsageReported = !!snap.usageReported;
        root.veaselModels = String(snap.models || "");
        root.veaselPendingApprovals = Number(snap.pendingApprovals || 0);
        root.veaselApprovalItems = snap.approvalItems || [];
        root.veaselLastUpdatedMs = Number(snap.lastUpdatedMs || 0);
    }

    function _veaselTokenPath(): string {
        const xdg = String(Quickshell.env("XDG_DATA_HOME") || "").trim();
        if (xdg.length > 0)
            return xdg.replace(/\/+$/, "") + "/veasel/api-token";
        const home = String(Quickshell.env("HOME") || "").trim();
        return home.length > 0 ? home.replace(/\/+$/, "") + "/.local/share/veasel/api-token" : "";
    }

    function _veaselToken(): string {
        const envToken = String(Quickshell.env("VEASEL_API_TOKEN") || "").trim();
        if (envToken.length > 0)
            return envToken;
        return String(veaselTokenFile.text() || "").trim();
    }

    function _veaselRequest(path: string, token: string, onDone: var): void {
        const req = new XMLHttpRequest();
        let settled = false;
        req.onreadystatechange = () => {
            if (req.readyState !== XMLHttpRequest.DONE || settled)
                return;
            settled = true;
            let parsed = null;
            if (req.status >= 200 && req.status < 300) {
                try {
                    parsed = JSON.parse(req.responseText || "");
                } catch (e) {
                    parsed = null;
                }
            }
            onDone(req.status, parsed);
        };
        req.open("GET", "http://127.0.0.1:4097" + path);
        req.setRequestHeader("Accept", "application/json");
        if (token.length > 0)
            req.setRequestHeader("Authorization", "Bearer " + token);
        req.send();
    }

    function refreshVeasel(force: bool): void {
        if (!force && !root.active)
            return;
        if (!Store.canStartVeaselFetch(root._ownerId, Date.now(), 15000, force)) {
            if (Store.veaselSnapshot)
                root._syncVeaselSnapshot(Store.veaselSnapshot);
            return;
        }
        const token = root._veaselToken();
        root._veaselRequest("/v1/health", token, (status, health) => {
            if (status !== 200 || !health || health.healthy !== true) {
                const offlineSnap = {
                    "checked": true,
                    "online": false,
                    "version": "",
                    "sessions": 0,
                    "completedTurns": 0,
                    "inputTokens": 0,
                    "outputTokens": 0,
                    "cacheReadTokens": 0,
                    "cacheWriteTokens": 0,
                    "totalTokens": 0,
                    "usageReported": false,
                    "models": "",
                    "pendingApprovals": 0,
                    "approvalItems": [],
                    "lastUpdatedMs": Date.now()
                };
                root._syncVeaselSnapshot(offlineSnap);
                Store.finishVeaselFetch(root._ownerId, offlineSnap);
                return;
            }
            const next = {
                "checked": true,
                "online": true,
                "version": typeof health.version === "string" ? health.version : "",
                "sessions": root.veaselSessions,
                "completedTurns": root.veaselCompletedTurns,
                "inputTokens": root.veaselInputTokens,
                "outputTokens": root.veaselOutputTokens,
                "cacheReadTokens": root.veaselCacheReadTokens,
                "cacheWriteTokens": root.veaselCacheWriteTokens,
                "totalTokens": root.veaselTotalTokens,
                "usageReported": root.veaselUsageReported,
                "models": root.veaselModels,
                "pendingApprovals": 0,
                "approvalItems": [],
                "lastUpdatedMs": Date.now()
            };
            let remaining = 2;
            const commitIfDone = () => {
                remaining -= 1;
                if (remaining > 0)
                    return;
                next.lastUpdatedMs = Date.now();
                root._syncVeaselSnapshot(next);
                Store.finishVeaselFetch(root._ownerId, next);
            };
            root._veaselRequest("/v1/usage", token, (uStatus, usageData) => {
                if (uStatus === 200 && usageData && typeof usageData === "object") {
                    const input = Number(usageData.input_tokens || 0);
                    const output = Number(usageData.output_tokens || 0);
                    const cacheRead = Number(usageData.cache_read_tokens || 0);
                    const cacheWrite = Number(usageData.cache_creation_tokens || 0);
                    next.sessions = Number(usageData.sessions || 0);
                    next.completedTurns = Number(usageData.completed_turns || 0);
                    next.inputTokens = input;
                    next.outputTokens = output;
                    next.cacheReadTokens = cacheRead;
                    next.cacheWriteTokens = cacheWrite;
                    next.totalTokens = input + output;
                    next.usageReported = usageData.usage_reported === true;
                    const modelNames = [];
                    if (usageData.models && typeof usageData.models.length === "number") {
                        for (let i = 0; i < usageData.models.length; i++) {
                            const m = usageData.models[i];
                            const label = m && typeof m.model === "string" ? m.model.trim() : "";
                            if (label.length > 0 && modelNames.indexOf(label) < 0)
                                modelNames.push(label);
                        }
                    }
                    next.models = modelNames.join(", ");
                }
                commitIfDone();
            });
            root._veaselRequest("/v1/attention?status=pending", token, (aStatus, attn) => {
                if (aStatus === 200 && attn && typeof attn === "object" && attn.items && typeof attn.items.length === "number") {
                    next.pendingApprovals = attn.items.length;
                    next.approvalItems = attn.items;
                }
                commitIfDone();
            });
        });
    }

    property bool binaryMissing: false

    function refresh(force: bool): void {
        if (!force && !root.active)
            return;
        root.refreshVeasel(force);
        if (force)
            root.binaryMissing = false;
        if (root.binaryMissing)
            return;
        if (agentProc.running || legacyProc.running)
            return;
        if (!Store.canStartFetch(root._ownerId, Date.now(), Math.max(15000, root.refreshSeconds * 1000 * root._backoff), force)) {
            if (Store.snapshot)
                root._syncFromSnapshot(Store.snapshot);
            return;
        }
        root._agentBuffer = "";
        root.loading = true;
        root._agentPending = true;
        agentProc.command = force ? ["horneroctl", "agent", "usage", "--force-refresh", "--json"] : ["horneroctl", "agent", "usage", "--json"];
        agentProc.running = true;
    }

    function _finishAgent(exitCode: int): void {
        if (!root._agentPending)
            return;
        root._agentPending = false;
        let recordsIn = null;
        if (exitCode === 0) {
            try {
                recordsIn = root._parseNormalized(root._agentBuffer.trim());
            } catch (e) {
                recordsIn = null;
            }
        }
        if (recordsIn) {
            root._apply(recordsIn, "normalized");
        } else {
            root._legacyBuffer = "";
            root._legacyPending = true;
            legacyProc.running = true;
        }
    }

    function _finishLegacy(exitCode: int): void {
        if (!root._legacyPending)
            return;
        root._legacyPending = false;
        let recordsIn = null;
        if (exitCode === 0) {
            try {
                recordsIn = root._parseLegacy(root._legacyBuffer.trim());
            } catch (e) {
                recordsIn = null;
            }
        }
        if (recordsIn)
            root._apply(recordsIn, "legacy");
        else
            root._fail();
    }

    function _apply(recordsIn: var, kind: string): void {
        let ok = 0;
        let subs = 0;
        let total = 0;
        let worst = -1;
        let worstText = "";
        let nextReset = 0;
        const nowSec = Date.now() / 1000;
        for (const record of recordsIn) {
            if (!record || record.status !== "ok")
                continue;
            ok += 1;
            if (record.billing === "subscription")
                subs += 1;
            if (record.scope !== "account" && record.totalTokens !== undefined)
                total += Number(record.totalTokens || 0);
            for (const w of root.windowsOf(record)) {
                const pct = Number(w.usedPercent ?? -1);
                if (pct > worst) {
                    worst = pct;
                    worstText = root.recordName(record) + " · " + String(w.label || "");
                }
                const reset = Number(w.resetsAtUnix || 0);
                if (reset > nowSec && (nextReset === 0 || reset < nextReset))
                    nextReset = reset;
            }
        }
        root.records = recordsIn;
        root.okCount = ok;
        root.subCount = subs;
        root.totalTokensLocal = total;
        root.worstPercent = worst;
        root.worstLabel = worstText;
        // Governed quota alert: only a verified window crossing the
        // user's warning threshold, once per crossing. The shell's
        // reaction policy (kind/mode/quiet hours/cooldown/route)
        // still decides whether anything is shown. Unknown quota
        // (worst < 0) can never raise it.
        if (Store.worstSeen && Store.prevWorst < root.warningPercent && worst >= root.warningPercent)
            Companion.react("hornero-ai-usage", "agent.quota", i18n.tr("%1 at %2%").arg(worstText).arg(Math.round(worst)));
        else if (root._worstSeen && root._prevWorst < root.warningPercent && worst >= root.warningPercent && !Store.worstSeen)
            Companion.react("hornero-ai-usage", "agent.quota", i18n.tr("%1 at %2%").arg(worstText).arg(Math.round(worst)));
        Store.prevWorst = worst;
        Store.worstSeen = true;
        root._prevWorst = worst;
        root._worstSeen = true;
        root.nextResetUnix = nextReset;
        root.sourceKind = kind;
        root.hasData = recordsIn.length > 0;
        root.failed = false;
        root.stale = false;
        root.loading = false;
        root.lastUpdatedMs = Date.now();
        root._backoff = 1;
        Store.finishFetch(root._ownerId, {
            "records": root.records,
            "okCount": root.okCount,
            "subCount": root.subCount,
            "totalTokensLocal": root.totalTokensLocal,
            "worstPercent": root.worstPercent,
            "worstLabel": root.worstLabel,
            "nextResetUnix": root.nextResetUnix,
            "sourceKind": root.sourceKind,
            "hasData": root.hasData,
            "failed": false,
            "stale": false,
            "lastUpdatedMs": root.lastUpdatedMs
        });
    }

    function _fail(): void {
        root.loading = false;
        root._backoff = Math.min(4, root._backoff * 2);
        if (root.hasData) {
            // Keep last-known-good records; say they are stale.
            root.stale = true;
        } else {
            root.records = [];
            root.okCount = 0;
            root.subCount = 0;
            root.totalTokensLocal = 0;
            root.worstPercent = -1;
            root.failed = true;
        }
        Store.finishFetch(root._ownerId, {
            "records": root.records,
            "okCount": root.okCount,
            "subCount": root.subCount,
            "totalTokensLocal": root.totalTokensLocal,
            "worstPercent": root.worstPercent,
            "worstLabel": root.worstLabel,
            "nextResetUnix": root.nextResetUnix,
            "sourceKind": root.sourceKind,
            "hasData": root.hasData,
            "failed": root.failed,
            "stale": root.stale,
            "lastUpdatedMs": root.lastUpdatedMs
        });
    }

    function _parseNormalized(text: string): var {
        if (!text || text.length === 0)
            return null;
        try {
            const parsed = JSON.parse(text);
            if (!parsed || typeof parsed !== "object" || parsed.ok === false)
                return null;
            const data = parsed.data || {};
            let recordsIn = data.records;
            if (typeof recordsIn === "string")
                recordsIn = JSON.parse(recordsIn);
            if (!Array.isArray(recordsIn))
                return null;
            const valid = recordsIn.filter(r => r && typeof r.provider === "string" && typeof r.status === "string");
            return valid.length > 0 ? valid : null;
        } catch (e) {
            return null;
        }
    }

    function _parseLegacy(text: string): var {
        try {
            const parsed = JSON.parse(text);
            if (parsed && parsed.ok === false)
                return null;
            const data = (parsed && parsed.data) || parsed || {};
            if (data.inputTokens === undefined && data.outputTokens === undefined && data.totalTokens === undefined)
                return null;
            const input = Number(data.inputTokens || 0);
            const output = Number(data.outputTokens || 0);
            const record = {
                "provider": "javi-hermes",
                "name": "Javi (Hermes)",
                "account": "unknown",
                "source": "assistant-usage-legacy",
                "status": "ok",
                "freshness": "unknown",
                "inputTokens": input,
                "outputTokens": output,
                "totalTokens": Number(data.totalTokens || (input + output)),
                "quota": "unknown",
                "balance": "unknown",
                "errors": []
            };
            if (data.sessions !== undefined)
                record["sessions"] = Number(data.sessions);
            if (data.apiCalls !== undefined)
                record["apiCalls"] = Number(data.apiCalls);
            if (typeof data.models === "string" && data.models.length > 0)
                record["models"] = data.models;
            return [record];
        } catch (e) {
            return null;
        }
    }

    Component.onCompleted: {
        const stored = String(pluginSettings.value("statsWindow", "30"));
        if (["7", "30", "60", "90", "all"].includes(stored))
            root.statsWindow = stored;
        root._storeCb = snap => root._syncFromSnapshot(snap);
        const existing = Store.subscribe(root._storeCb);
        if (existing)
            root._syncFromSnapshot(existing);
        root._veaselStoreCb = snap => root._syncVeaselSnapshot(snap);
        const existingVeasel = Store.subscribeVeasel(root._veaselStoreCb);
        if (existingVeasel)
            root._syncVeaselSnapshot(existingVeasel);
        if (root.active && Theme.experience !== "gaming")
            refresh(false);
    }

    Component.onDestruction: {
        if (root._storeCb)
            Store.unsubscribe(root._storeCb);
        if (root._veaselStoreCb)
            Store.unsubscribeVeasel(root._veaselStoreCb);
        Store.releaseOwner(root._ownerId);
        Store.releaseVeaselOwner(root._ownerId);
    }

    onActiveChanged: {
        if (root.active && Theme.experience !== "gaming")
            root.refresh(false);
    }

    FileView {
        id: veaselTokenFile

        path: root._veaselTokenPath()
        printErrors: false
    }

    Timer {
        interval: 20000
        repeat: true
        running: root.active && Theme.experience !== "gaming"
        onTriggered: root.refreshVeasel(false)
    }

    Timer {
        interval: root.refreshSeconds * 1000 * root._backoff
        repeat: true
        running: root.active && Theme.experience !== "gaming" && !root.binaryMissing
        onTriggered: root.refresh(false)
    }

    Timer {
        id: lostExit

        interval: 400
        onTriggered: {
            if (root._agentPending && !agentProc.running) {
                root.binaryMissing = true;
                root._finishAgent(-1);
            }
            if (root._legacyPending && !legacyProc.running) {
                root.binaryMissing = true;
                root._finishLegacy(-1);
            }
        }
    }

    Process {
        id: agentProc

        command: ["horneroctl", "agent", "usage", "--json"]

        // A missing executable never reports an exit: fall back and fail cleanly.
        onRunningChanged: if (!running && root._agentPending)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._agentBuffer += data;
            }
        }
        onExited: exitCode => root._finishAgent(exitCode)
    }

    Process {
        id: legacyProc

        command: ["horneroctl", "assistant", "usage", "--json"]

        onRunningChanged: if (!running && root._legacyPending)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._legacyBuffer += data;
            }
        }
        onExited: exitCode => root._finishLegacy(exitCode)
    }
}
