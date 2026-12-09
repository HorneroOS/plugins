# Hornero Now Playing

Now Playing 3.1 (manifest v3, PluginKit 3 on Hornero Signal): one package, two surfaces over the
shared PluginKit `Media` facade (MPRIS, event-pushed; the surfaces
hold a `Subscription { domain: "media" }` lease and refresh playback position only while the popover or card is open and playing).

- **Bar** (`"placement": "bar"`, primary): a compact indicator —
  one glyph button plus, on roomy horizontal bars, the elided track
  title and artist. Activating the indicator opens a host-owned
  `UiPopover` with player identity, cover artwork (`artUrl`),
  playing/paused state, track, artist, album, track progress bar
  (`position`/`length`), and capability-gated previous / play-pause /
  next controls.
- **Dashboard** (`surfaces.dashboard`, `size: "standard"`,
  `category: "Media"`): the same metadata, artwork, progress, and
  transport as a card.

Both surfaces render with PluginKit `Ui*` primitives, host context
(`hostOrientation`/`hostCompact`/`hostAvailableWidth` via
`UiStack` and compact label-dropping), host-owned tooltips,
accessible names, Theme tokens and English source strings with an
Argentine Spanish catalog (`translations/es.json`, via PluginKit
`Translations`). Transport (`Media.previous()` / `playPause()` /
`next()`) runs only from user clicks.

## Why this is not the shell's native media component

The shell already ships a native bar media component with inline
transport that collapses to nothing while no player is active.
This extension's distinct value is that it is an opt-in,
removable indicator: it takes a single button of bar space
(instead of three inline transport buttons), can stay visible and
labelled in the no-player state so users can see why nothing is
playing, names the player and its playing/paused state explicitly
in its popover, and adds a dashboard card the native bar component
does not have. Users who keep the native component enabled do not
need this extension in the bar; its dashboard surface still works
on its own.

## Honest limits (PluginKit Media surface)

The PluginKit `Media` facade exposes `hasPlayer`, `identity`, `title`,
`artist`, `album`, `artUrl`, `isPlaying`, `position`, `length`,
`lengthSupported`, `canGoPrevious`, `canTogglePlaying`, `canGoNext`,
`previous()`, `playPause()`, `next()`, and `refreshPosition()` (shell
`docs/PLUGINS.md`). It exposes **no** player list/switcher or `seek()`
setter — so this package does not invent them:

- **Player selection** stays with the shell's active-player choice;
  the popover and card name that player via `identity`.
- **Progress** is shown only when `Media.lengthSupported` is true.
- **Transport** buttons reflect `canGoPrevious`, `canTogglePlaying`,
  and `canGoNext` rather than pretending disabled actions work.

## States

- **No player**: the bar stays labelled "No player" (the 1.x
  behaviour) unless the typed `showWhenNoPlayer` setting is turned
  off, in which case the indicator takes no bar space; the popover
  and dashboard card show an empty state explaining that starting
  playback in a media app will populate them.
- **Idle/stale player**: a player that reports no track metadata
  is named by identity and labelled as reporting no track
  information (it may be idle or stale), instead of showing blank
  fields as if they were a track.

## Compatibility

- Existing stored settings (`showArtist`, `showWhenNoPlayer`,
  `maxTitleWidth`) keep their defaults; `showArtwork` (boolean, default
  `true`) enables cover art display when `Media.artUrl` is reported.
- Installing this package needs a shell with PluginKit 3 (Hornero Signal): it declares
  `schemaVersion: 3` and `capabilities.providers`, and earlier shells refuse or cannot render it.

No processes and no network. Original HorneroOS code, MIT
licensed. Plugin QML runs with your user privileges inside
Quickshell; it is not sandboxed.
