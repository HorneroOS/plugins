# Hornero Toolbox

Eight everyday tools in one Signal dashboard card plus a **`>toolbox` launcher provider** (`schemaVersion: 3`, `pluginKit: 4`): **Calculator** (expression field and keypad), **Units** (length, mass, data sizes, temperature), **Base** (decimal to binary/octal/hex and hex to decimal), **Colour** (hex to RGB/HSL with WCAG contrast on white and black), **Dates** (days between, add days, UTC arithmetic), **JSON** (format and minify with the parser's error), **Text** (case transforms, counts), and an optional offline-graceful **Currency** tab (refreshes only when clicked).

It replaces Calculator, Unit Converter, Base Converter, Colour Converter, Date Calculator, JSON Tools and Text Tools, which are deprecated in the catalogue and keep working for anyone who has them installed. Their stored settings do not carry over (new id); every setting has a typed default here.

## Launcher quick actions (`>toolbox`)

Open the Hornero Shell launcher and type `>toolbox <query>`:

- Arithmetic: `>toolbox (2 + 3) * 4`
- Units: `>toolbox 10 km to mi`, `>toolbox 100 C in F`, `>toolbox 2 GiB to MiB`
- Bases: `>toolbox 255`, `>toolbox 0xff`, `>toolbox 0b101010`
- Colours: `>toolbox #E8A33D`
- Dates: `>toolbox 2026-01-01 + 30`, `>toolbox 2026-01-01 to 2026-01-31`
- JSON: `>toolbox {"a": 1}`
- Text: `>toolbox upper hello`, `>toolbox title hello world`, `>toolbox count hello world`

Everything is local arithmetic (`ToolboxLauncher.js` and `Main.qml`). No process, no eval, and network is used only if you explicitly click Refresh rates in the Currency tab.

## Settings

`defaultTool`, `showKeypad`, `precision` (0-10), `defaultCategory`,
`uppercaseHex`, `defaultHex`, `showUtcNote`, `indentSpaces` (0-8),
`defaultTextMode`, `showCounts`.

## Enable

```sh
horneroctl plugin catalog install hornero-toolbox --yes
horneroctl plugin enable hornero-toolbox --yes
```

Plugin QML runs with your user privileges inside Quickshell; it is not
sandboxed. Original HorneroOS code, MIT licensed.

## PluginKit 4

Colours, type, spacing and glyphs come from the shared Theme tokens.
