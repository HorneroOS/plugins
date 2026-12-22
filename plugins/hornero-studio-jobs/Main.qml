import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Hornero.PluginKit

// Hornero Studio Jobs — render/export monitor and direct job control card
// over the typed `horneroctl --json studio jobs` contract (list, log,
// cancel, and two-step armed run --yes).
Item {
    id: root

    property string hostSurface: "dashboard"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    property var jobs: []
    property bool loaded: false
    property bool available: true
    property bool busy: false
    property string actionError: ""
    property string armedRunId: ""
    property string activeLogJobId: ""
    property string _logRequestJobId: ""
    property string jobLogText: ""
    property bool logLoading: false
    property string buffer: ""
    property string actionBuffer: ""
    property string logBuffer: ""
    property bool _pendingRun: false
    property bool _pendingAction: false
    property bool _pendingLog: false
    property bool _queuedRefresh: false

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 320

    implicitWidth: contentWidth
    implicitHeight: content.implicitHeight

    function refresh(): void {
        root.armedRunId = "";
        if (binaryMissing)
            return;
        if (listProc.running) {
            root._queuedRefresh = true;
            return;
        }
        root._queuedRefresh = false;
        root.buffer = "";
        root._pendingRun = true;
        listProc.running = true;
    }

    function runJob(id: string): void {
        if (!id || root.busy || root.binaryMissing || actionProc.running)
            return;
        if (root.armedRunId !== id) {
            root.armedRunId = id;
            return;
        }
        root.armedRunId = "";
        root.actionError = "";
        root.busy = true;
        root._pendingAction = true;
        root.actionBuffer = "";
        actionProc.command = ["horneroctl", "--json", "studio", "jobs", "run", id, "--yes"];
        actionProc.running = true;
    }

    function cancelJob(id: string): void {
        if (!id || root.busy || root.binaryMissing || actionProc.running)
            return;
        root.armedRunId = "";
        root.actionError = "";
        root.busy = true;
        root._pendingAction = true;
        root.actionBuffer = "";
        actionProc.command = ["horneroctl", "--json", "studio", "jobs", "cancel", id];
        actionProc.running = true;
    }

    function toggleJobLog(id: string): void {
        if (!id || root.binaryMissing)
            return;
        if (root.activeLogJobId === id) {
            root.activeLogJobId = "";
            root.jobLogText = "";
            root.logLoading = false;
            return;
        }
        if (logProc.running || root._pendingLog)
            return;
        root.activeLogJobId = id;
        root._logRequestJobId = id;
        root.jobLogText = "";
        root.logLoading = true;
        root._pendingLog = true;
        root.logBuffer = "";
        logProc.command = ["horneroctl", "--json", "studio", "jobs", "log", id];
        logProc.running = true;
    }

    function basename(path) {
        if (path === undefined || path === null)
            return "";
        const parts = String(path).split("/");
        return parts[parts.length - 1] || String(path);
    }

    Component.onCompleted: if (root.visible && Theme.experience !== "gaming")
        refresh()

    Translations {
        id: i18n

        pluginId: "hornero-studio-jobs"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-studio-jobs"
    }

    readonly property int maxRows: Math.max(1, Math.min(8, Number(pluginSettings.value("maxRows", 4)) || 4))
    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 30)) || 30))
    readonly property bool showAdapter: pluginSettings.value("showAdapter", true) !== false
    readonly property bool showFinished: pluginSettings.value("showFinished", true) !== false

    property bool binaryMissing: false

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.visible && Theme.experience !== "gaming" && !root.binaryMissing
        onTriggered: root.refresh()
    }

    onVisibleChanged: if (visible && Theme.experience !== "gaming" && !root.binaryMissing)
        refresh()

    Timer {
        id: armTimeout

        interval: 8000
        onTriggered: root.armedRunId = ""
    }

    onArmedRunIdChanged: {
        if (armedRunId !== "")
            armTimeout.restart();
        else
            armTimeout.stop();
    }

    Timer {
        id: lostExit

        interval: 400
        onTriggered: {
            if (root._pendingRun && !listProc.running) {
                root.binaryMissing = true;
                root.finishRun(-1);
            }
            if (root._pendingAction && !actionProc.running) {
                root.binaryMissing = true;
                root.finishAction(-1);
            }
            if (root._pendingLog && !logProc.running) {
                root.binaryMissing = true;
                root.finishLog(-1);
            }
        }
    }

    function finishRun(code: int): void {
        if (!root._pendingRun)
            return;
        root._pendingRun = false;
        if (!root._pendingAction && !root._pendingLog)
            lostExit.stop();
        root.loaded = true;
        if (code !== 0) {
            root.jobs = [];
            root.available = false;
            root.armedRunId = "";
            if (root._queuedRefresh && !root.binaryMissing) {
                root._queuedRefresh = false;
                root.refresh();
            }
            return;
        }
        try {
            const env = JSON.parse(root.buffer.trim());
            const data = (env && env.data) || {};
            const count = parseInt(data.count || "0", 10);
            const rows = [];
            for (let i = 0; i < count && rows.length < root.maxRows; i++) {
                const parts = String(data["job_" + i] || "").split("\t");
                const finished = parts[1] === "succeeded" || parts[1] === "failed" || parts[1] === "cancelled";
                if (parts.length === 5 && (root.showFinished || !finished)) {
                    rows.push({
                        "id": parts[0],
                        "state": parts[1],
                        "adapter": parts[2],
                        "output": parts[4]
                    });
                }
            }
            root.jobs = rows;
            root.available = env.ok === true;
            if (!root.available) {
                root.armedRunId = "";
            } else if (root.armedRunId !== "") {
                let stillQueued = false;
                for (let i = 0; i < rows.length; i++) {
                    if (rows[i].id === root.armedRunId && rows[i].state === "queued") {
                        stillQueued = true;
                        break;
                    }
                }
                if (!stillQueued)
                    root.armedRunId = "";
            }
        } catch (e) {
            root.jobs = [];
            root.available = false;
            root.armedRunId = "";
        }
        if (root._queuedRefresh && !root.binaryMissing) {
            root._queuedRefresh = false;
            root.refresh();
        }
    }

    function finishAction(code: int): void {
        if (!root._pendingAction)
            return;
        root._pendingAction = false;
        if (!root._pendingRun && !root._pendingLog)
            lostExit.stop();
        root.busy = false;
        try {
            const env = JSON.parse(root.actionBuffer.trim());
            if (code !== 0 || !env || env.ok !== true)
                root.actionError = (env && env.message) ? String(env.message) : i18n.tr("Could not update Studio job.");
        } catch (e) {
            root.actionError = i18n.tr("Could not update Studio job.");
        }
        if (!root.binaryMissing)
            root.refresh();
    }

    function finishLog(code: int): void {
        if (!root._pendingLog)
            return;
        root._pendingLog = false;
        if (!root._pendingRun && !root._pendingAction)
            lostExit.stop();
        if (root.activeLogJobId !== root._logRequestJobId) {
            root.logLoading = false;
            return;
        }
        root.logLoading = false;
        if (code !== 0) {
            try {
                const env = JSON.parse(root.logBuffer.trim());
                root.jobLogText = (env && env.message) ? String(env.message) : i18n.tr("Job log is unavailable.");
            } catch (e) {
                root.jobLogText = i18n.tr("Job log is unavailable.");
            }
            return;
        }
        try {
            const env = JSON.parse(root.logBuffer.trim());
            root.jobLogText = (env && env.message) ? String(env.message) : i18n.tr("No log output.");
        } catch (e) {
            root.jobLogText = i18n.tr("Job log is unavailable.");
        }
    }

    Process {
        id: listProc

        command: ["horneroctl", "--json", "studio", "jobs", "list"]

        // A missing executable never reports an exit: treat a stop without
        // one as a failed run so the card reaches its error state cleanly.
        onRunningChanged: if (!running && root._pendingRun)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root.buffer += data;
            }
        }
        onExited: (code, status) => root.finishRun(code)
    }

    Process {
        id: actionProc

        command: ["horneroctl", "--json", "studio", "jobs", "list"]

        onRunningChanged: if (!running && root._pendingAction)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root.actionBuffer += data;
            }
        }
        onExited: (code, status) => root.finishAction(code)
    }

    Process {
        id: logProc

        command: ["horneroctl", "--json", "studio", "jobs", "list"]

        onRunningChanged: if (!running && root._pendingLog)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root.logBuffer += data;
            }
        }
        onExited: (code, status) => root.finishLog(code)
    }

    function stateName(state: string): string {
        if (state === "succeeded")
            return i18n.tr("succeeded");
        if (state === "failed")
            return i18n.tr("failed");
        if (state === "cancelled")
            return i18n.tr("cancelled");
        if (state === "running")
            return i18n.tr("running");
        if (state === "queued")
            return i18n.tr("queued");
        return state;
    }

    function stateIcon(state: string): string {
        if (state === "succeeded")
            return "circle-check";
        if (state === "failed" || state === "cancelled")
            return "alert-circle";
        if (state === "running")
            return "player-play";
        return "clock";
    }

    function stateColor(state: string): color {
        if (state === "succeeded")
            return Theme.palette.phosphor;
        if (state === "failed" || state === "cancelled")
            return Theme.palette.alert;
        if (state === "running")
            return Theme.palette.signal;
        return Theme.palette.inkMuted;
    }

    UiCard {
        id: content

        width: parent.width
        title: i18n.tr("Studio jobs")
        glyph: "movie"
        channel: 7
        Accessible.name: i18n.tr("Studio jobs")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "caption"
                    text: root.loaded && root.available ? i18n.tr("%1 listed").arg(root.jobs.length) : ""
                }

                UiButton {
                    variant: "quiet"
                    glyph: "refresh"
                    enabled: !root.busy
                    tooltipText: i18n.tr("Refresh Studio jobs")
                    accessibleName: i18n.tr("Refresh Studio jobs")
                    onClicked: root.refresh()
                }
            }

            UiState {
                visible: !root.loaded
                width: parent.width
                kind: "loading"
                message: i18n.tr("Loading Studio jobs…")
            }

            UiState {
                visible: root.loaded && !root.available
                width: parent.width
                kind: "error"
                message: i18n.tr("Studio jobs are unavailable.")
            }

            UiState {
                visible: root.actionError.length > 0
                width: parent.width
                kind: "error"
                message: root.actionError
            }

            UiState {
                visible: root.loaded && root.available && root.jobs.length === 0
                width: parent.width
                kind: "empty"
                message: i18n.tr("No Studio jobs yet.")
            }

            Repeater {
                model: root.jobs

                delegate: Column {
                    id: jobCol

                    required property var modelData
                    readonly property bool isQueued: modelData.state === "queued"
                    readonly property bool isArmed: root.armedRunId === modelData.id
                    readonly property bool logOpen: root.activeLogJobId === modelData.id

                    width: parent.width
                    spacing: Theme.spacing.smaller

                    Row {
                        width: parent.width
                        spacing: Theme.spacing.small
                        Accessible.name: i18n.tr("%1, %2").arg(root.basename(modelData.output)).arg(root.stateName(modelData.state))

                        UiIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: root.stateIcon(modelData.state)
                            color: root.stateColor(modelData.state)
                        }

                        Column {
                            width: parent.width - Theme.font.size.larger * 2 - Theme.spacing.small - (modelData.state === "running" ? liveChip.width + Theme.spacing.small : 0)
                            spacing: 0

                            UiText {
                                width: parent.width
                                text: root.basename(modelData.output)
                                elide: Text.ElideMiddle
                                wrapMode: Text.NoWrap
                            }

                            UiText {
                                width: parent.width
                                role: "caption"
                                text: (root.showAdapter ? modelData.adapter + " · " : "") + root.stateName(modelData.state)
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                            }
                        }

                        // On-air chip only while a job is really running.
                        UiChip {
                            id: liveChip

                            visible: modelData.state === "running"
                            anchors.verticalCenter: parent.verticalCenter
                            text: i18n.tr("running")
                            tone: "live"
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.spacing.smaller

                        UiButton {
                            variant: jobCol.isArmed ? "primary" : "secondary"
                            glyph: "player-play"
                            visible: jobCol.isQueued
                            enabled: !root.busy && !root.binaryMissing
                            text: jobCol.isArmed ? i18n.tr("Confirm run") : i18n.tr("Run")
                            tooltipText: jobCol.isArmed ? i18n.tr("Confirm running this queued job") : i18n.tr("Arm job to run")
                            accessibleName: jobCol.isArmed ? i18n.tr("Confirm run for %1").arg(root.basename(modelData.output)) : i18n.tr("Run %1").arg(root.basename(modelData.output))
                            onClicked: root.runJob(modelData.id)
                        }

                        UiButton {
                            variant: "quiet"
                            glyph: "x"
                            visible: jobCol.isQueued
                            enabled: !root.busy && !root.binaryMissing
                            text: i18n.tr("Cancel")
                            tooltipText: i18n.tr("Cancel queued job")
                            accessibleName: i18n.tr("Cancel %1").arg(root.basename(modelData.output))
                            onClicked: root.cancelJob(modelData.id)
                        }

                        UiButton {
                            variant: jobCol.logOpen ? "secondary" : "quiet"
                            glyph: "file-text"
                            enabled: !root.binaryMissing && (jobCol.logOpen || (!root.logLoading && !root._pendingLog))
                            text: i18n.tr("Log")
                            tooltipText: jobCol.logOpen ? i18n.tr("Hide job log") : i18n.tr("View job log")
                            accessibleName: jobCol.logOpen ? i18n.tr("Hide log for %1").arg(root.basename(modelData.output)) : i18n.tr("View log for %1").arg(root.basename(modelData.output))
                            onClicked: root.toggleJobLog(modelData.id)
                        }
                    }

                    UiWell {
                        visible: jobCol.logOpen
                        width: parent.width

                        UiText {
                            width: parent.width
                            role: "caption"
                            font.family: Theme.font.family.mono
                            wrapMode: Text.Wrap
                            text: root.logLoading ? i18n.tr("Loading log…") : root.jobLogText
                        }
                    }
                }
            }
        }
    }
}
