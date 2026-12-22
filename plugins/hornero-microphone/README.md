# Hornero Microphone

Microphone 3.1 (manifest v3, PluginKit 7 on Hornero Signal): one
package, two surfaces over the shared PluginKit `Audio` facade
(source state, event-pushed; the surfaces hold a
`Subscription { domain: "audio" }` lease and never poll, and no
PipeWire object is manipulated directly from this QML).

- **Bar** (`"placement": "bar"`, primary): a compact indicator —
  state glyph plus, on roomy horizontal bars, the percentage.
  Activating it opens a host-owned `UiPopover` with the input
  state, input volume `UiSlider`, mute control, and 1-click input
  device selector.
- **Dashboard** (`surfaces.dashboard`, `size: "standard"`,
  `category: "Audio"`): the same controls as a card.

Mutating calls (`Audio.setSourceVolume()`, `Audio.toggleSourceMute()`,
`Audio.setInputDevice()`) run only from user interactions. Privacy:
this widget displays only muted/volume/device state; it never records,
captures or transmits audio.

## Direct controls (PluginKit 7 Audio facade)

The facade exposes `sourceVolume`, `sourceMuted`, `sources`,
`defaultSourceId`, `setSourceVolume()`, `toggleSourceMute()`, and
`setInputDevice()`, allowing direct gain adjustment, muting, and
1-click input device switching directly inside the popover and
dashboard card.

## States

- **No input device** (`hasSource` false): the bar stays labelled
  as such (unless `showWhenNoSource` is off); popover and card
  show an empty state with mute disabled.
- **Muted**: labelled muted everywhere; unmuting is a user click,
  which matters because a live microphone is a privacy-relevant
  state the user should enter deliberately.

## Compatibility

- No settings existed before 2.0, so no stored values migrate.
  New typed settings default to the 1.x behaviour:
  `showPercentage` (boolean, default `true`) and
  `showWhenNoSource` (boolean, default `true`).
- 1.x kept the mute button inline in the bar; 2.0 moves it into
  the popover and dashboard card to keep the bar compact (issue
  acceptance).
- Installing this package needs a shell with PluginKit 7 (Hornero Signal): it declares
  `schemaVersion: 3`, `pluginKit: 7`, and `capabilities.providers`, and earlier shells refuse or cannot render it.

Both surfaces use PluginKit `Ui*` primitives, host context,
host-owned tooltips, accessible names, Theme tokens and an
Argentine Spanish catalog (`translations/es.json`). No processes
and no network. Original HorneroOS code, MIT licensed. Plugin QML
runs with your user privileges inside Quickshell; it is not
sandboxed.
