# Hornero Studio Jobs

A render and export monitor and controller for HorneroOS Studio, shown
as a card in the dashboard Extensions tab.

It lists the jobs recorded by the typed Hornero contract
(`horneroctl --json studio jobs list`, HorneroOS/hornero#289): state
(`queued`, `running`, `succeeded`, `failed`, `cancelled`,
`interrupted`), adapter (`blender-render`, `ffmpeg-export`) and output
file name. It refreshes every 30 seconds and on manual `Refresh`.

From the card you can inspect per-job redacted logs (`Log`), cancel
`queued` jobs (`Cancel`), and execute `queued` jobs via a two-step
armed confirmation (`Run` -> `Confirm run`, invoking `horneroctl
--json studio jobs run <id> --yes`). New jobs are still submitted from
the CLI (`horneroctl studio jobs submit`) or Control Center.

## Install

```sh
horneroctl plugin catalog install hornero-studio-jobs --yes
horneroctl plugin enable hornero-studio-jobs --yes
```

Then restart the shell (`horneroctl shell restart --yes`) and open the
dashboard Extensions tab.

## Trust note

Enabled plugin QML runs inside Quickshell with your user privileges;
it is **not sandboxed**. This plugin only runs fixed `horneroctl`
subcommands (`studio jobs list|log|cancel|run`, declared in
`capabilities.processCommands`) and displays what `horneroctl` returns
(logs are redacted by `horneroctl` on read; the plugin never reads your
project files directly).

## License

MIT — see `LICENSE`.

## PluginKit 3

This package targets PluginKit 3 on Hornero Signal (`schemaVersion: 3`): colours, type, spacing and glyphs come from the shared Theme tokens and Hornero Glyph names, and the shared data domains it reads are declared in `capabilities.providers`. Shells older than Hornero Signal cannot load it.
