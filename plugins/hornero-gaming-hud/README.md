# Hornero Gaming Readiness

Genuine workstation readiness indicator and dashboard card for Linux gaming on HorneroOS.

- Checks availability of **GameMode** (`gamemoded -s`), **Gamescope** (`gamescope --version`), and **MangoHud** (`mangohud --version`).
- Displays active **Power / SCX scheduler** profile (`horneroctl --json perf status` with graceful fallback to PluginKit `Power.profile` and `/sys/kernel/sched_ext/*`) and **kernel / EAC local readiness** (`horneroctl --json gaming doctor` and `kernel status` with `/proc/sys/kernel/osrelease` fallback).
- Reads connected game controllers and battery levels from **UPower** (`upower -d`).
- Provides a quick toggle for Hornero's **Gaming** experience mode via `horneroctl experience set`.
- **Zero overlay or memory injection into protected games, zero fabricated FPS/latency metrics, zero notifications, and zero background polling** while hidden or while Gaming mode is active.
