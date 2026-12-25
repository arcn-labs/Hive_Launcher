// SPDX-License-Identifier: GPL-3.0-or-later
//! Hive Minecraft Launcher — Main Entrypoint.

// Hide the console window on Windows release builds (debug builds keep console logs).
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

pub mod auth;
mod bridge;
pub mod discord;
pub mod explore;
mod i18n;
pub mod instance;
mod mark;
mod palette;
pub mod wallpaper;

use std::process::ExitCode;
use cxx_qt_lib::{QQmlApplicationEngine, QString, QUrl};

const BUNDLED_FONTS: i32 = 4;

fn main() -> ExitCode {
    // Use Qt Quick Controls "Basic" style on all platforms (especially Windows)
    // so custom dark rounded backgrounds/indicators render without native style warnings.
    if std::env::var_os("QT_QUICK_CONTROLS_STYLE").is_none() {
        unsafe {
            std::env::set_var("QT_QUICK_CONTROLS_STYLE", "Basic");
        }
    }

    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info,hive=debug")),
        )
        .init();

    tracing::info!("Starting Hive Minecraft Launcher v{}", env!("CARGO_PKG_VERSION"));
    discord::init();

    bridge::native::ffi::prepare_qt_without_log();

    #[cfg(target_os = "linux")]
    let mut app = bridge::native::ffi::create_qt_app();
    #[cfg(not(target_os = "linux"))]
    let mut app = cxx_qt_lib::QGuiApplication::new();

    if let Some(mut app) = app.as_mut() {
        app.as_mut().set_application_name(&QString::from("Hive Launcher"));
        app.as_mut().set_application_version(&QString::from(env!("CARGO_PKG_VERSION")));
    }

    // Load bundled typography
    let fonts = bridge::native::ffi::load_bundled_fonts();
    if fonts < BUNDLED_FONTS {
        tracing::warn!(loaded = fonts, expected = BUNDLED_FONTS, "Some bundled fonts could not be loaded");
    }

    // Set application & taskbar icons from official Hive Launcher logo
    const HIVE_LOGO_PNG: &[u8] = include_bytes!("../assets/brand/hive-logo.png");
    if let Ok(img) = image::load_from_memory(HIVE_LOGO_PNG) {
        for size in [16u32, 20, 24, 32, 40, 48, 64, 128, 256] {
            let resized = img
                .resize_exact(size, size, image::imageops::FilterType::Lanczos3)
                .to_rgba8();
            bridge::native::ffi::add_app_icon_image(size as i32, resized.as_raw());
        }
    } else {
        for size in [16, 20, 24, 32, 40, 48, 64, 256] {
            bridge::native::ffi::add_app_icon_image(size, &mark::render(size as usize));
        }
    }
    bridge::native::ffi::apply_app_icon();

    let mut engine = QQmlApplicationEngine::new();
    if let Some(mut engine) = engine.as_mut() {
        bridge::native::ffi::register_qml_app_engine(engine.as_mut());
        engine.load(&QUrl::from("qrc:/qt/qml/app/hive/qml/MainWindow.qml"));
        bridge::native::ffi::show_main_window();
    }

    let code = app.as_mut().map_or(1, |app| app.exec());
    drop(engine);
    drop(app);

    ExitCode::from(u8::try_from(code).unwrap_or(1))
}
