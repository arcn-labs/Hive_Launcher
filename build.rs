// SPDX-License-Identifier: GPL-3.0-or-later
//! Builds the QML module `app.hive`, compiles in bundled fonts and shaders,
//! and links the C++ native window helpers and Qt 6.

use std::{
    fs,
    path::{Path, PathBuf},
};

use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

#[path = "src/mark.rs"]
mod mark;

const QML: &[&str] = &[
    "qml/MainWindow.qml",
    "qml/components/AppsSheet.qml",
    "qml/components/Avatar.qml",
    "qml/components/Button.qml",
    "qml/components/CallCard.qml",
    "qml/components/CaptionButtons.qml",
    "qml/components/Card.qml",
    "qml/components/Chip.qml",
    "qml/components/CodeDigits.qml",
    "qml/components/CommandPalette.qml",
    "qml/components/Divider.qml",
    "qml/components/DoctorSheet.qml",
    "qml/components/Dropdown.qml",
    "qml/components/GlassRim.qml",
    "qml/components/HistoryItem.qml",
    "qml/components/HiveBackdrop.qml",
    "qml/components/Icon.qml",
    "qml/components/IconButton.qml",
    "qml/components/IconEditorModal.qml",
    "qml/components/CreateInstanceModal.qml",
    "qml/components/CreateInstanceWizardModal.qml",
    "qml/components/InstanceContentPanel.qml",
    "qml/components/InstanceContextMenu.qml",
    "qml/components/InstanceFileBrowser.qml",
    "qml/components/InstanceLogTerminal.qml",
    "qml/components/InstanceScreenshotsPanel.qml",
    "qml/components/ListRow.qml",
    "qml/components/LockChip.qml",
    "qml/components/NavItem.qml",
    "qml/components/NotificationItem.qml",
    "qml/components/NowPlaying.qml",
    "qml/components/PhoneInstallPane.qml",
    "qml/components/QrCode.qml",
    "qml/components/RelaySheet.qml",
    "qml/components/RoundedImage.qml",
    "qml/components/SkinViewer3D.qml",
    "qml/components/Segmented.qml",
    "qml/components/Sheet.qml",
    "qml/components/Spinner.qml",
    "qml/components/StarPrompt.qml",
    "qml/components/StatusDot.qml",
    "qml/components/SwitchBar.qml",
    "qml/components/Toast.qml",
    "qml/components/Toggle.qml",
    "qml/components/TransferItem.qml",
    "qml/components/Txt.qml",
    "qml/components/ValueSlider.qml",
    "qml/components/WindowPlacement.qml",
    "qml/pages/AccountsPage.qml",
    "qml/pages/SkinsPage.qml",
    "qml/pages/AppsPage.qml",
    "qml/pages/CallsPage.qml",
    "qml/pages/DeckPage.qml",
    "qml/pages/ExplorePage.qml",
    "qml/pages/FeaturesGuidePage.qml",
    "qml/pages/HomePage.qml",
    "qml/pages/InstancesPage.qml",
    "qml/pages/InstanceDetailPage.qml",
    "qml/pages/MessagesPage.qml",
    "qml/pages/PairingPanel.qml",
    "qml/pages/PhotosPage.qml",
    "qml/pages/SettingsPage.qml",
    "qml/pages/TimelinePage.qml",
    "qml/pages/WalkthroughPage.qml",
    "qml/pages/WelcomePage.qml",
    "qml/setup/SadBee.qml",
    "qml/setup/SetupButton.qml",
    "qml/setup/SetupWindow.qml",
];

const QML_SINGLETONS: &[&str] = &[
    "qml/Tokens.qml",
    "qml/Theme.qml",
    "qml/Icons.qml",
];

const FONTS: &[&str] = &[
    "Figtree.ttf",
    "InstrumentSerif-Regular.ttf",
    "SpaceMono-Regular.ttf",
    "SpaceMono-Bold.ttf",
];

const SHADERS: &[&str] = &[
    "glassrim.frag",
    "hive.frag",
];

fn fonts_qrc() -> PathBuf {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("assets/fonts");
    let mut qrc = String::from("<RCC>\n  <qresource prefix=\"/fonts\">\n");
    for font in FONTS {
        let path = dir.join(font).canonicalize().unwrap_or_else(|e| panic!("missing font {font}: {e}"));
        println!("cargo::rerun-if-changed={}", path.display());
        let path = path.display().to_string().trim_start_matches(r"\\?\").replace('\\', "/");
        qrc.push_str(&format!("    <file alias=\"{font}\">{path}</file>\n"));
    }
    qrc.push_str("  </qresource>\n</RCC>\n");
    let out = PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR")).join("fonts.qrc");
    fs::write(&out, qrc).expect("write fonts.qrc");
    out
}

fn shaders_qrc() -> PathBuf {
    let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("shaders");
    let out = PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR"));
    let mut qrc = String::from("<RCC>\n  <qresource prefix=\"/shaders\">\n");
    for shader in SHADERS {
        let committed = src.join(format!("{shader}.qsb"));
        println!("cargo::rerun-if-changed={}", committed.display());
        let path = committed.canonicalize().unwrap_or_else(|e| panic!("missing shader {committed:?}: {e}"));
        let path = path.display().to_string().trim_start_matches(r"\\?\").replace('\\', "/");
        qrc.push_str(&format!("    <file alias=\"{shader}.qsb\">{path}</file>\n"));
    }
    qrc.push_str("  </qresource>\n</RCC>\n");
    let out_qrc = out.join("shaders.qrc");
    fs::write(&out_qrc, qrc).expect("write shaders.qrc");
    out_qrc
}

fn instance_icons_qrc() -> PathBuf {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("assets/instance-icons");
    let mut qrc = String::from("<RCC>\n  <qresource prefix=\"/instance-icons\">\n");
    if let Ok(entries) = fs::read_dir(&dir) {
        let mut entries: Vec<_> = entries.flatten().collect();
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let path = entry.path();
            if path.extension().and_then(|s| s.to_str()) == Some("png") {
                let file_name = path.file_name().unwrap().to_str().unwrap().to_string();
                println!("cargo::rerun-if-changed={}", path.display());
                let clean_path = path.display().to_string().trim_start_matches(r"\\?\").replace('\\', "/");
                qrc.push_str(&format!("    <file alias=\"{file_name}\">{clean_path}</file>\n"));
            }
        }
    }
    qrc.push_str("  </qresource>\n</RCC>\n");
    let out_qrc = PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR")).join("instance_icons.qrc");
    fs::write(&out_qrc, qrc).expect("write instance_icons.qrc");
    out_qrc
}

fn wallpapers_qrc() -> PathBuf {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("assets/wallpapers");
    let mut qrc = String::from("<RCC>\n  <qresource prefix=\"/wallpapers\">\n");
    if let Ok(entries) = fs::read_dir(&dir) {
        let mut entries: Vec<_> = entries.flatten().collect();
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let path = entry.path();
            let ext = path.extension().and_then(|s| s.to_str()).unwrap_or("");
            if ext == "jpg" || ext == "jpeg" || ext == "png" {
                let file_name = path.file_name().unwrap().to_str().unwrap().to_string();
                println!("cargo::rerun-if-changed={}", path.display());
                let clean_path = path.display().to_string().trim_start_matches(r"\\?\").replace('\\', "/");
                qrc.push_str(&format!("    <file alias=\"{file_name}\">{clean_path}</file>\n"));
            }
        }
    }
    qrc.push_str("  </qresource>\n</RCC>\n");
    let out_qrc = PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR")).join("wallpapers.qrc");
    fs::write(&out_qrc, qrc).expect("write wallpapers.qrc");
    out_qrc
}

fn brand_qrc() -> PathBuf {
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join("assets/brand/hive-logo.png");
    println!("cargo::rerun-if-changed={}", path.display());
    let clean_path = path.canonicalize().unwrap_or_else(|e| panic!("missing hive-logo.png: {e}"))
        .display().to_string().trim_start_matches(r"\\?\").replace('\\', "/");
    let qrc = format!("<RCC>\n  <qresource prefix=\"/brand\">\n    <file alias=\"hive-logo.png\">{clean_path}</file>\n  </qresource>\n</RCC>\n");
    let out_qrc = PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR")).join("brand.qrc");
    fs::write(&out_qrc, qrc).expect("write brand.qrc");
    out_qrc
}

fn main() {
    println!("cargo:rerun-if-changed=src/mark.rs");
    for qml in QML.iter().chain(QML_SINGLETONS.iter()) {
        println!("cargo:rerun-if-changed={qml}");
    }

    let module = QmlModule::new("app.hive")
        .qml_files(QML.iter().map(|f| QmlFile::from(*f)))
        .qml_files(QML_SINGLETONS.iter().map(|f| QmlFile::from(*f).singleton(true)));

    let mut builder = CxxQtBuilder::new_qml_module(module).qt_module("Quick");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("linux") {
        builder = builder.qt_module("Widgets");
    }

    builder
        .include_dir("cpp")
        .cpp_files([
            "cpp/app_helpers.cpp",
            "cpp/native_window.h",
            "cpp/native_window.cpp",
        ])
        .qrc(fonts_qrc())
        .qrc(shaders_qrc())
        .qrc(brand_qrc())
        .qrc(instance_icons_qrc())
        .qrc(wallpapers_qrc())
        .files([
            "src/bridge/native.rs",
            "src/bridge/app.rs",
            "src/bridge/prefs.rs",
            "src/bridge/devices.rs",
        ])
        .build();

    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        println!("cargo:rustc-link-lib=dwmapi");
        println!("cargo:rustc-link-lib=ole32");
        println!("cargo:rustc-link-lib=shell32");
        println!("cargo:rustc-link-lib=user32");
    } else if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("linux") {
        println!("cargo:rustc-link-lib=Qt6Quick");
        println!("cargo:rustc-link-lib=Qt6Widgets");
    }

    println!("cargo:rerun-if-changed=cpp/app_helpers.h");
    println!("cargo:rerun-if-changed=cpp/app_helpers.cpp");
    println!("cargo:rerun-if-changed=cpp/native_window.h");
    println!("cargo:rerun-if-changed=cpp/native_window.cpp");
}
