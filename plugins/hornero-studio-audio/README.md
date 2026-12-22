# Hornero Studio Audio

Studio Audio 3.2 (manifest v3, PluginKit 7 on Hornero Signal): one
package, three surfaces (`bar`, `dashboard`, and `quickSetting` tile),
synchronized via `StudioAudioStore.js`. Studio mode (`Balanced`,
`Low Latency`, `Advanced`) and Temporary Performance are read and
switched through the typed `horneroctl --json studio mode` contract;
output volume and mute use the shared PluginKit `Audio` facade
(`Subscription { domain: "audio" }`).

- **Bar** (`"placement": "bar"`, primary): a compact mode-code
  indicator (`ST`/`PERF` captions on roomy horizontal bars).
  Activating it opens a host-owned `UiPopover` with a segmented
  Studio audio mode switcher, a `Temporary Performance` toggle,
  an output volume slider/mute control, and a refresh button.
- **Dashboard** (`surfaces.dashboard`, `size: "standard"`,
  `category: "Audio"`): the same direct interactive controls as a card.
- **Quick Setting** (`surfaces.quickSetting`): toggles `Temporary
  Performance` and stays synchronized with Bar and Dashboard.

## Direct interactive controls

- **Studio Audio Mode**: 1-click segmented control (`Balanced`,
  `Low Latency`, `Advanced`) invoking `horneroctl --json studio mode
  audio <id> [--yes]`.
- **Temporary Performance**: `UiToggle` invoking `horneroctl --json
  studio mode performance --yes` / `restore` with action locking and
  inline refusal reporting if `performance` is already active outside
  Studio.
- **Output Volume & Mute**: `UiSlider` and mute `UiButton` over
  PluginKit `Audio`.

## States

- **Unavailable** (horneroctl missing, failing or returning no
  usable mode): the bar keeps the honest 1.x `?` label (unless
  `showWhenUnavailable` is off); popover and card show an error
  state naming the failed read instead of a stale mode.
- **Unknown mode string**: shown as an unknown mode rather than
  mapped onto a known one.
- **No output device**: the popover/card output line says so
  instead of inventing a level.

## Compatibility

- No settings existed before 2.0, so no stored values migrate.
  New typed settings default to the 1.x behaviour:
  `refreshSeconds` (integer 15–3600, default `60`, the 1.x
  60-second poll — each surface polls on its own timer as the
  single 1.x surface did) and `showWhenUnavailable`
  (boolean, default `true`).
- The 1.x mouse-only click-to-refresh is replaced by the
  popover Refresh button (keyboard contract); the 60-second
  timer behaviour is unchanged at the default.
- Installing this package needs a shell with PluginKit 7 (Hornero Signal): it declares
  `schemaVersion: 3`, `pluginKit: 7`, and `capabilities.providers`, and earlier shells refuse or cannot render it.

Both surfaces use PluginKit `Ui*` primitives, host context,
host-owned tooltips, accessible names, Theme tokens (1.x used
raw palette text) and an Argentine Spanish catalog
(`translations/es.json`; mode codes `BAL`/`LL`/`ADV` and the
`ST`/`PERF` captions are codes, kept as-is). One declared
process (`horneroctl`), no network. Original HorneroOS code,
MIT licensed. Plugin QML runs with your user privileges inside
Quickshell; it is not sandboxed.
