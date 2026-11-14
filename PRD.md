# Product Requirements Document (PRD) — Nectar

**Project Name**: Nectar  
**Document Version**: 1.0.0  
**Status**: Approved & Active  
**Author**: ARC & Antigravity  
**Repository**: [ItsARCn/Nectar](https://github.com/ItsARCn/Nectar)  

---

## 1. Executive Summary & Vision

**Nectar** is a high-performance, modern Minecraft launcher built with a **Rust** backend and a **Qt 6 (QML)** frontend. 

It directly adopts the award-winning design language, component hierarchy, and styling from [NectarLink](reference/nectar) (*Hive*, *Glass*, *Graphite*, *Bloom* themes), combined with the battle-tested authentication and Minecraft runtime architecture from [OneLauncher](reference/onelauncher).

### Core Value Proposition
- **Lightning Performance**: Sub-second startup, low memory footprint (<60 MB idle), and multi-threaded parallel asset downloads in Rust.
- **Breathtaking UI**: Frosted glass surfaces with lit rims, amber honey glows, fluid 60/120 FPS animations, and a distraction-free navigation rail.
- **Seamless Dual Authentication**: Equal first-class support for both **Offline (Local)** and **Online (Microsoft OAuth 2.0 / Xbox Live / Mojang)** accounts.
- **Strict Instance Isolation**: Every instance is completely sandboxed with independent mods, configs, saves, resource packs, and shaders.

---

## 2. Target Audience & Personas

1. **The Casual Player**: Wants a clean, beautiful launcher that boots into Minecraft in one click without ads or lag.
2. **The Modpack / Mod Enthusiast**: Requires seamless browsing of Modrinth mods, shaders, and packs, with automatic dependency handling and version switching.
3. **The Offline / Local Network Player**: Needs zero-friction local player profiles without requiring constant online internet checks.
4. **The Power User**: Wants fine-grained control over JVM arguments, garbage collection flags, dedicated RAM sliders, and real-time game logs.

---

## 3. System Architecture & Tech Stack

```
Nectar Workspace
├── reference/
│   ├── nectar/                 # Reference UI, QML components, shaders & tokens
│   └── onelauncher/            # Reference Minecraft auth & launch logic
├── core/
│   ├── nectar-common/          # Shared models (Instance, Account, Version)
│   ├── nectar-auth/            # Dual Auth: Offline (MD5 v3) & Microsoft (OAuth/XBL/Mojang)
│   ├── nectar-manifest/        # Mojang, Fabric, Quilt, Forge/NeoForge metadata
│   ├── nectar-downloader/      # Async concurrent chunk downloader with SHA verification
│   └── nectar-runner/          # Java runtime detector, classpath builder & supervisor
├── desktop/
│   ├── app/                    # CXX-Qt bridge & desktop entry point
│   ├── qml/
│   │   ├── components/         # Reused NectarLink cards, buttons, sliders, sheets
│   │   ├── pages/              # Instances, Home, Mods, Accounts, Settings
│   │   ├── Theme.qml           # Palette provider (Hive, Glass, Graphite, Fluent)
│   │   └── MainWindow.qml      # Main window shell & navigation rail
│   └── shaders/                # glassrim.frag & hive.frag
```

### Technology Breakdown
* **Language & Runtime**: Rust (2024 edition) with `tokio`, `reqwest`, `serde`, `md5`, `sha1`, `sha256`.
* **GUI Engine**: Qt 6.11+ / QML via `cxx-qt` (0.10).
* **Styling**: Material 3 tokens, custom GLSL fragment shaders (`glassrim.frag`, `hive.frag`), SVG vector assets.

---

## 4. UI/UX Strategy: Baseline Replication & Adaptation

### Approach
We copy the entire NectarLink desktop UI structure as a baseline to ensure an immediate running, fully styled native window. From this baseline, we adapt and specialize each page:

| NectarLink Source Page | Nectar Minecraft Launcher View | Purpose / Content |
| :--- | :--- | :--- |
| `MainWindow.qml` + Rail | Main Shell | Navigation rail: Home, Instances, Mods & Packs, Accounts, Settings. |
| `HomePage.qml` | Launch Dashboard | Hero card for active instance, big "Play" button, quick RAM allocation preview, recent game activity. |
| `CallsPage.qml` / `AppsPage.qml` | Instances Library | Grid/list of installed Minecraft instances with version tags, mod counts, and "Add Instance" modal sheet. |
| `PhotosPage.qml` | Screenshots Gallery | In-game screenshot browser with quick open, copy, and export. |
| `PairingPanel.qml` | Accounts Manager | Manage Microsoft and Offline accounts; player skin avatars; active profile toggle. |
| `CommandPalette.qml` | Quick Launcher (`Ctrl+K`) | Search instances, jump to settings, search Modrinth mods directly from keyboard. |
| `SettingsPage.qml` | Global Settings | Java runtime selector, default RAM slider, resolution, themes (*Hive*, *Glass*, *Graphite*, *Fluent*). |

---

## 5. Detailed Functional Specifications

### 5.1. Authentication Subsystem (`nectar-auth`)
Inspired by `oneclient_auth` from OneLauncher:

#### A. Offline Accounts
* Validates username (3–16 characters, alphanumeric + underscores).
* Generates an RFC 4122 v3 MD5 namespace UUID: `OfflinePlayer:<username>`.
* Immediately available for local play with `--userType legacy --accessToken "0"`.

#### B. Online Accounts (Microsoft OAuth 2.0 + Xbox Live + Mojang)
* **Device Authorization Flow (RFC 8628)**:
  1. Requests device code from Microsoft Identity endpoint (`scope: XboxLive.signin offline_access`).
  2. Displays the 8-character code in the UI using NectarLink's `CodeDigits.qml` component with a 1-click "Copy & Open Browser" button.
  3. Background task polls Microsoft token endpoint with exponential backoff.
* **Xbox Live & XSTS Handshake**:
  1. Authenticates against `user.auth.xboxlive.com`.
  2. Acquires XSTS token for `rp://api.minecraftservices.com/`.
* **Mojang Login & Entitlements**:
  1. Authenticates with Mojang services (`/launcher/login`) using the XSTS token and user hash.
  2. Queries `/entitlements/mcstore` to verify Java Edition game ownership.
  3. Queries `/minecraft/profile` to retrieve player UUID, Gamertag, and skin texture URL.
* **Persistent Token Storage**:
  1. Stores encrypted refresh token locally.
  2. Silently refreshes expired 24h Mojang tokens on launcher startup or game launch.

### 5.2. Instance Management Subsystem (`nectar-manifest` & `nectar-common`)
* **Instance Sandbox**: Each instance resides in `instances/<id>/`:
  * `.minecraft/mods/`
  * `.minecraft/config/`
  * `.minecraft/saves/`
  * `.minecraft/resourcepacks/`
  * `.minecraft/shaderpacks/`
* **Version Support**:
  * Vanilla releases & snapshots (Mojang Version Manifest v2).
  * Fabric Loader (Fabric Meta API).
  * Quilt Loader.
  * Forge & NeoForge.

### 5.3. High-Speed Download Subsystem (`nectar-downloader`)
* Asynchronous chunk downloads via `reqwest` and `tokio`.
* Verifies SHA-1 / SHA-256 hashes against Mojang/Fabric manifests.
* Extracts platform-specific native libraries (`.so`, `.dll`, `.dylib`) with rule filtering (OS, arch).
* UI progress reporting via CXX-Qt signals to smooth progress rings and status toasts.

### 5.4. Java Runtime & Process Supervision (`nectar-runner`)
* Auto-detects installed Java installations across system paths (`/usr/lib/jvm`, Windows registry, standard Linux paths).
* Validates Java version compatibility (e.g. Java 8 for Minecraft $\le 1.16$, Java 17 for $1.17-1.20.4$, Java 21 for $1.20.5+$).
* Constructs JVM classpath (`libraries/*.jar:client.jar`), natives directory path, and game arguments.
* Spawns game child process; captures and pipes stdout/stderr into an in-launcher live console with crash diagnosis.

### 5.5. Content & Mod Management (`nectar-content`)
* Direct integration with the **Modrinth API v2**:
  * Search mods, modpacks, resource packs, shaders.
  * Filter by Minecraft version and mod loader (Fabric/Forge/NeoForge).
  * 1-click download directly into the instance's `mods/` or `shaderpacks/` folder with dependency resolution.

---

## 6. Non-Functional Requirements

* **Startup Latency**: Launcher interface interactive in $< 1.5$ seconds.
* **Memory Footprint**: $< 60$ MB resident memory when idle.
* **UI Responsiveness**: 60 FPS (or display refresh rate up to 144Hz) with hardware-accelerated QtQuick SceneGraph.
* **Reliability & Crash Safety**: Isolated child process prevents game crashes from closing the launcher.
* **Security**: No clear-text storage of passwords or auth secrets; credentials stored via secure local keyring or encrypted storage.

---

## 7. Phased Implementation Roadmap

```mermaid
flowchart LR
    M1["Milestone 1:<br/>UI Shell Baseline"] --> M2["Milestone 2:<br/>Dual Auth Engine"]
    M2 --> M3["Milestone 3:<br/>Instance Manager"]
    M3 --> M4["Milestone 4:<br/>Launch & Downloader"]
    M4 --> M5["Milestone 5:<br/>Modrinth Integration"]
```

* **Milestone 1: UI Shell Baseline (Immediate Next Step)**
  * Scaffold Rust + CXX-Qt project workspace.
  * Copy NectarLink UI tokens, theme system, shaders, and core components into `desktop/`.
  * Verify native window compiles, launches, and renders the Nectar shell cleanly.
* **Milestone 2: Dual Auth Engine (`nectar-auth`)**
  * Implement offline account generator (MD5 UUID).
  * Implement Microsoft OAuth Device Code flow using `oneclient_auth` patterns.
  * Connect Account Manager QML page with skin rendering.
* **Milestone 3: Version Manifest & Instance Architecture**
  * Mojang Version Manifest parsing.
  * Create/edit/delete instance wizard with Fabric/Vanilla loader selection.
* **Milestone 4: Concurrent Downloader & Java Process Launcher**
  * Multi-threaded asset/library downloading.
  * Java detection and execution engine.
  * Live console log viewer.
* **Milestone 5: Mod & Modpack Browser (Modrinth)**
  * Mod search, details, and 1-click install.

---

## 8. Sign-off & Next Steps
With the PRD documented, the next immediate action is to copy and adapt the UI baseline to establish our running window shell, followed by committing the PRD to the private GitHub repository.
