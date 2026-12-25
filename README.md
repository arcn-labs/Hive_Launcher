# Hive Launcher

A fast, modern Minecraft launcher crafted with **Rust** and **Qt 6 (`cxx-qt`)**.

## Features
- **Fast Launching:** Supports Vanilla, Fabric, and Quilt with parallel, auto-retrying downloads, live progress, and per-instance running/stop controls.
- **Managed Java:** Built-in Eclipse Temurin installer (Java 8 / 17 / 21 / 25) isolated from system Java.
- **Explore & Modpacks:** Browse and install mods, resource packs, shaders, data packs, and modpacks from Modrinth and CurseForge.
- **Instance Manager:** Update checker (`Update All`), version switcher, live multi-line log viewer, screenshots/worlds/files panels, and external launcher importer.
- **Skins & Capes (WIP):** Native 3D previewer with Preview/Apply flow, official Mojang skin and cape sync, and built-in default skins.
- **Dynamic Theming:** Material-inspired color schemes with desktop wallpaper accent detection and persistent preferences.

## Build from Source

### Prerequisites
- Rust (stable, edition 2024)
- Qt 6 (`Core`, `Gui`, `Qml`, `Quick`, `Quick3D`, `Widgets`)
- C++17 compiler & `pkg-config`

```bash
git clone https://github.com/arcn-labs/Hive_Launcher.git
cd Hive_Launcher
cargo build --release
./target/release/hive
```

## Releases
Releases are built manually via GitHub Actions (`.github/workflows/release.yml`) for **Linux (`amd64` / `arm64`)** and **Windows (`amd64` / `arm64`)**, tagged automatically from `Cargo.toml` with notes read from `release-notes/v<major>.<minor>.md`.

## License
Licensed under the **[Hive Source-Available Personal Use License (No Redistribution)](LICENSE)** — free to view, edit, and build for personal use, with redistribution prohibited without written permission.
