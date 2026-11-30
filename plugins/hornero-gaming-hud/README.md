# Hornero Gaming Readiness

Workstation readiness indicator and dashboard card for Linux gaming on HorneroOS.

- Checks availability of **GameMode** (`gamemoded -s`), **Gamescope** (`gamescope --version`), and **MangoHud** (`mangohud --version`).
- Reads connected game controllers and battery levels from **UPower** (`upower -d`) plus the shell's active **Power** profile.
- Provides a quick toggle for Hornero's **Gaming** experience mode via `horneroctl experience set`.
- **Zero overlays, zero notifications, and zero background polling** while hidden or while Gaming mode is active.
