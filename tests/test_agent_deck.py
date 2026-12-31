"""Agent Deck (hornero-ai-usage 4.0, plugins#22): structural contract."""

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PKG = ROOT / "plugins" / "hornero-ai-usage"
MANIFEST = json.loads((PKG / "manifest.json").read_text())


def read(name: str) -> str:
    return (PKG / name).read_text()


class AgentDeckContractTests(unittest.TestCase):
    def test_agents_page_is_contributed_not_hardcoded(self):
        self.assertGreaterEqual(MANIFEST["pluginKit"], 5)
        self.assertEqual(
            MANIFEST["contributes"]["dashboardTabs"],
            [{"id": "agents", "title": "Agents", "glyph": "robot"}],
        )
        self.assertEqual(MANIFEST["surfaces"]["dashboardTab"]["entrypoint"], "Agents.qml")
        self.assertIn("Agents.qml", MANIFEST["files"])

    def test_ui_never_touches_credentials_or_external_network(self):
        # Only loopback (local Veasel daemon on 127.0.0.1:4097) is allowed;
        # no external hosts and no third-party provider credential files.
        self.assertEqual(MANIFEST["capabilities"]["networkHosts"], ["127.0.0.1"])
        self.assertEqual(sorted(MANIFEST["capabilities"]["processCommands"]), ["horneroctl", "qs"])
        for name in ("Bar.qml", "Main.qml", "Agents.qml", "UsageData.qml"):
            src = read(name)
            for forbidden in ("credentials.json", "accessToken", "state.vscdb", "auth.json"):
                self.assertNotIn(forbidden, src, f"{name} must not reference {forbidden}")

    def test_veasel_live_loopback_contract(self):
        data = read("UsageData.qml")
        self.assertIn("http://127.0.0.1:4097", data)
        self.assertIn("/v1/health", data)
        self.assertIn("/v1/usage", data)
        self.assertIn("/v1/attention?status=pending", data)
        self.assertIn("VEASEL_API_TOKEN", data)
        self.assertIn("/veasel/api-token", data)
        bar = read("Bar.qml")
        self.assertIn("hasPendingApprovals", bar)
        self.assertIn("veaselOnline", bar)
        agents = read("Agents.qml")
        self.assertIn("hasPendingApprovals", agents)
        self.assertIn("veaselOnline", agents)
        self.assertIn("veaselTotalTokens", agents)
        es = json.loads((PKG / "translations" / "es.json").read_text())
        for key in ("Online", "Offline", "%1 pending approval(s)", "Veasel"):
            self.assertIn(key, es)

    def test_unknown_quota_is_never_rendered_as_zero(self):
        for name in ("Bar.qml", "Main.qml", "Agents.qml"):
            src = read(name)
            self.assertIn("windowsOf", src)
            self.assertIn("Quota: unknown", src)
        data = read("UsageData.qml")
        # Windows come from quotaWindows (v2) with the v1 mirror only
        # when the provider itself reported quota "available".
        self.assertIn("quotaWindows", data)
        self.assertIn('record.quota === "available"', data)

    def test_record_arrays_survive_qml_property_boundaries(self):
        # JSON arrays become QVariantLists across QML properties;
        # Array.isArray on them is False and silently dropped every
        # quota window on the live host (4.0.1). Length checks only.
        for name in ("Bar.qml", "Main.qml", "Agents.qml", "UsageData.qml"):
            src = read(name)
            self.assertNotIn("Array.isArray(record.", src, name)
            self.assertNotIn("Array.isArray(modelData.", src, name)
            self.assertNotIn("Array.isArray(root.current.", src, name)

    def test_agents_page_scrolls_inside_offered_room(self):
        src = read("Agents.qml")
        self.assertIn("UiScrollArea", src)
        self.assertIn("hostAvailableHeight", src)
        self.assertIn("scrollHeight", src)
        # Real-data charts only: sparkline rides backend daily
        # buckets, partition rides measured token fields.
        self.assertIn("UiSparkline", src)
        self.assertIn("dailyValues(modelData, usage.statsWindowDays).length >= 2", src)
        self.assertIn("UiPartition", src)
        data = read("UsageData.qml")
        self.assertIn("recentDays", data)

    def test_window_selector_and_holistic_series(self):
        agents = read("Agents.qml")
        # Adaptable selector: segmented wide, dropdown compact.
        self.assertIn("UiComboBox", agents)
        self.assertIn("setStatsWindow", agents)
        self.assertIn("holisticSeries(usage.statsWindowDays)", agents)
        data = read("UsageData.qml")
        # Account-scope records never join the holistic series.
        self.assertIn('record.scope === "account"', data)
        self.assertIn("statsWindow", MANIFEST["capabilities"]["settings"])
        self.assertEqual(MANIFEST["capabilities"]["settings"]["statsWindow"]["options"],
                         ["7", "30", "60", "90", "all"])

    def test_quota_reaction_only_on_verified_crossing(self):
        data = read("UsageData.qml")
        self.assertIn('Companion.react("hornero-ai-usage", "agent.quota"', data)
        self.assertIn("root._prevWorst < root.warningPercent && worst >= root.warningPercent", data)
        agents = read("Agents.qml")
        self.assertIn("All available daily history (up to 90 days).", agents)

    def test_no_cross_provider_token_summing_in_bar(self):
        bar = read("Bar.qml")
        self.assertNotIn("totalTokensAll", bar)
        self.assertIn("worstPercent", bar)
        data = read("UsageData.qml")
        # Account-scope records never join the local token total.
        self.assertIn('record.scope !== "account"', data)

    def test_popover_deep_links_to_agents_page(self):
        bar = read("Bar.qml")
        self.assertIn('"drawers", "dashboardTab", "hornero-ai-usage:agents"', bar)


if __name__ == "__main__":
    unittest.main()
