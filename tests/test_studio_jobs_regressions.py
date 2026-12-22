"""Regression tests for hornero-studio-jobs direct controls (Gate 2)."""

import json
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAIN_QML = ROOT / "plugins" / "hornero-studio-jobs" / "Main.qml"
NODE = shutil.which("node")


def _extract_js_function(src: str, name: str) -> str:
    """Extract a QML function body and convert typed signature to plain JS."""
    m = re.search(rf"function\s+{re.escape(name)}\s*\(([^)]*)\)\s*:\s*\w+\s*\{{", src)
    if not m:
        raise AssertionError(f"Could not find function {name} in {MAIN_QML}")
    params = [p.split(":")[0].strip() for p in m.group(1).split(",") if p.strip()]
    start = m.end() - 1
    depth = 0
    end = start
    for idx in range(start, len(src)):
        ch = src[idx]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                end = idx + 1
                break
    return f"function {name}({', '.join(params)}) {src[start:end]}"


@unittest.skipUnless(NODE, "node is required to run extracted QML JS state-machine tests")
class StudioJobsRegressionTests(unittest.TestCase):
    def _run_qml_logic(self, script_body: str) -> dict:
        src = MAIN_QML.read_text(encoding="utf-8")
        refresh_fn = _extract_js_function(src, "refresh")
        run_fn = _extract_js_function(src, "runJob")
        finish_run_fn = _extract_js_function(src, "finishRun")
        finish_action_fn = _extract_js_function(src, "finishAction")

        harness = f"""
const i18n = {{ tr: (s) => s }};
const lostExit = {{ stop: () => {{}} }};
const listProc = {{ running: false }};
const actionProc = {{ running: false, command: [] }};
const root = {{
    binaryMissing: false,
    buffer: "",
    actionBuffer: "",
    _pendingRun: false,
    _pendingAction: false,
    loaded: false,
    available: true,
    busy: false,
    actionError: "",
    armedRunId: "",
    jobs: [],
    maxRows: 4,
    showFinished: true,
    refresh: null,
    runJob: null,
    finishRun: null,
    finishAction: null,
}};
with (root) {{
{refresh_fn}
{run_fn}
{finish_run_fn}
{finish_action_fn}
root.refresh = refresh;
root.runJob = runJob;
root.finishRun = finishRun;
root.finishAction = finishAction;
{script_body}
}}
"""
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "jobs_regression.js"
            p.write_text(harness, encoding="utf-8")
            res = subprocess.run([NODE, str(p)], capture_output=True, text=True, check=True)
        return json.loads(res.stdout)

    def test_refresh_disarms_pending_run_confirmation(self):
        got = self._run_qml_logic("""
root._pendingRun = true;
root.buffer = JSON.stringify({
    ok: true,
    data: { count: "1", job_0: "job-1\\tqueued\\tffmpeg-export\\t/tmp/in.mp4\\t/tmp/out.mp4" }
});
root.finishRun(0);
root.runJob("job-1");
const armedBeforeRefresh = root.armedRunId;
root.refresh();
const armedAfterRefresh = root.armedRunId;
process.stdout.write(JSON.stringify({ armedBeforeRefresh, armedAfterRefresh }));
""")
        self.assertEqual(got["armedBeforeRefresh"], "job-1")
        self.assertEqual(got["armedAfterRefresh"], "")

    def test_finish_run_disarms_when_job_disappears_or_leaves_queued(self):
        got = self._run_qml_logic("""
root._pendingRun = true;
root.buffer = JSON.stringify({
    ok: true,
    data: { count: "1", job_0: "job-1\\tqueued\\tffmpeg-export\\t/tmp/in.mp4\\t/tmp/out.mp4" }
});
root.finishRun(0);
root.runJob("job-1");
// Job transitions externally to running / disappears
root._pendingRun = true;
root.buffer = JSON.stringify({
    ok: true,
    data: { count: "1", job_0: "job-1\\trunning\\tffmpeg-export\\t/tmp/in.mp4\\t/tmp/out.mp4" }
});
root.finishRun(0);
const armedAfterRunning = root.armedRunId;

// Arm again and have the job disappear completely
root.armedRunId = "job-1";
root._pendingRun = true;
root.buffer = JSON.stringify({ ok: true, data: { count: "0" } });
root.finishRun(0);
const armedAfterMissing = root.armedRunId;

process.stdout.write(JSON.stringify({ armedAfterRunning, armedAfterMissing }));
""")
        self.assertEqual(got["armedAfterRunning"], "")
        self.assertEqual(got["armedAfterMissing"], "")

    def test_finish_action_reports_error_on_non_json_stdout_even_with_exit_zero(self):
        got = self._run_qml_logic("""
root._pendingAction = true;
root.actionBuffer = "unexpected plain-text output";
root.finishAction(0);
process.stdout.write(JSON.stringify({ actionError: root.actionError }));
""")
        self.assertTrue(len(got["actionError"]) > 0)


if __name__ == "__main__":
    unittest.main()
