# Nectar

<div align="center">
  <h3>A modern, lightning-fast Minecraft launcher crafted with Rust & Qt 6 (QML).</h3>
  <p>Clean aesthetics, isolated instances, seamless online & offline accounts, and native performance.</p>
</div>

---

## 🌟 Overview

**Nectar** is a next-generation desktop Minecraft launcher designed from the ground up for speed, visual elegance, and simplicity. Powered by a high-concurrency **Rust** core and a fluid **Qt 6 / QML** interface inspired by the *Hive* and *Glass* design systems, Nectar offers a clutter-free alternative to bloated commercial launchers and outdated utility tools.

---

## ✨ Features

- 🎨 **Modern Native UI**: Crafted with Qt 6 Quick / QML featuring translucent glass surfaces, dynamic theme tokens (*Hive*, *Glass*, *Graphite*, *Bloom*), and smooth 60/120 FPS animations.
- ⚡ **Rust Core Engine**: Ultra-fast asynchronous asset and library downloads using Tokio, zero-overhead file hashing, and reliable JVM process management.
- 👤 **Dual Account Support**:
  - **Online**: Full Microsoft OAuth 2.0 & Xbox Live / Mojang authentication with automatic token refresh and player skin loading.
  - **Offline / Local**: Instant offline player profile creation for local play and testing.
- 📦 **Isolated Instances**: Complete separation of game directories—each instance maintains its own mods, configs, saves, resource packs, and shaders.
- 🧩 **Mod & Loader Ecosystem**: Native support for **Fabric**, **Forge**, **NeoForge**, and **Quilt**, along with integrated **Modrinth** browsing and 1-click installations.
- ☕ **Smart Java Detection**: Automatic discovery and validation of installed Java runtimes (Java 8, 17, 21+) with fine-grained RAM allocation controls.
- ⌨️ **Command Palette (`Ctrl+K`)**: Rapid navigation to launch any instance, search mods, or adjust settings instantly.

---

## 🏗️ Architecture

```
Nectar/
├── reference/                # Cloned reference UI & components (git-ignored)
├── core/                     # Rust backend crates
│   ├── nectar-core/          # Game instance, version manifest, and launcher state
│   ├── nectar-auth/          # Microsoft OAuth, Xbox Live, Mojang & Offline auth
│   ├── nectar-download/      # Concurrent asset & library downloader
│   └── nectar-runner/        # Java detector, JVM classpath builder & process supervisor
├── desktop/                  # Desktop application frontend
│   ├── app/                  # CXX-Qt bridge & desktop entry point
│   ├── qml/                  # QML UI views, navigation rail, and pages
│   └── shaders/              # Glass rim and custom visual shaders
└── README.md
```

### Tech Stack

- **Backend**: Rust 2024 (Tokio, Reqwest, Serde, SHA-1 / SHA-256)
- **GUI Framework**: Qt 6.11+ / QML via [CXX-Qt](https://github.com/KDAB/cxx-qt)
- **Authentication**: Microsoft OAuth 2.0 Device Code Flow + Mojang Services API
- **Mod Index**: Modrinth API v2

---

## 🔐 Authentication Details

### 1. Online Authentication (Microsoft & Mojang)
1. **Device Authorization Flow (RFC 8628)**: Users receive a short code (e.g. `ABCD-EFGH`) to authenticate in their default browser at `microsoft.com/link`.
2. **Xbox Live & XSTS Handshake**: Exchanges the Microsoft token for an Xbox Live user token and XSTS token for `rp://api.minecraftservices.com/`.
3. **Mojang Login & Entitlements**: Obtains the Minecraft session token, verifies Java Edition ownership, and fetches the player's Gamertag and skin.
4. **Encrypted Refresh**: Refresh tokens are stored securely to re-authenticate seamlessly without interrupting gameplay.

### 2. Offline / Local Mode
- Generates an RFC 4122 v3 MD5 offline UUID (`OfflinePlayer:<username>`) matching vanilla Minecraft server behavior.
- Instant launch with no internet connection required.

---

## 🚀 Getting Started

### Prerequisites

- **Rust**: `rustc` and `cargo` 1.85+
- **Qt 6**: `Qt6Core`, `Qt6Gui`, `Qt6Qml`, `Qt6Quick` (6.8+)
- **Build Tools**: `cmake`, `gcc` / `g++` (or `clang`), `pkg-config`
- **Java**: Java 17 or 21 (for running modern Minecraft versions)

### Building from Source

```bash
# Clone the repository
git clone https://github.com/ARCns09/Nectar.git
cd Nectar

# Build the project
cargo build --release
```

---

## 📄 License

GPL-3.0-or-later
