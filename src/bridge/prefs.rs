// SPDX-License-Identifier: GPL-3.0-or-later
//! Persistent Preferences singleton for QML (`~/.config/nectar/preferences.json`).

use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct PersistedPrefs {
    pub theme: String,
    pub seed: String,
    pub color_mode: String,
    pub amoled: bool,
    pub backdrop: bool,
    pub comb_motion: bool,
    pub walkthrough_completed: bool,
    pub walkthrough_step: i32,
    pub game_directory: String,
    pub window_width: i32,
    pub window_height: i32,
    pub window_x: i32,
    pub window_y: i32,
    pub has_window_position: bool,
    pub window_maximized: bool,
    pub window_screen: String,
    pub command_palette_hotkey: String,
    pub allocated_ram_mb: i32,
    pub java_path: String,
    pub jvm_args: String,
    pub force_fullscreen: bool,
    pub game_width: i32,
    pub game_height: i32,
    pub wrapper_cmd: String,
    pub pre_launch_cmd: String,
    pub post_exit_cmd: String,
    pub ui_scale: i32,
    pub discord_rpc: bool,
    pub hide_on_launch: bool,
    pub window_controls_style: String,
    pub homepage_wallpaper: String,
}

impl Default for PersistedPrefs {
    fn default() -> Self {
        let default_instances_dir = dirs::data_dir()
            .unwrap_or_else(|| PathBuf::from("."))
            .join("nectar")
            .join("instances")
            .to_string_lossy()
            .to_string();
        Self {
            theme: "bloom".to_string(),
            seed: "wallpaper".to_string(),
            color_mode: "system".to_string(),
            amoled: false,
            backdrop: false,
            comb_motion: true,
            walkthrough_completed: false,
            walkthrough_step: 0,
            game_directory: default_instances_dir,
            window_width: 1120,
            window_height: 740,
            window_x: 100,
            window_y: 100,
            has_window_position: false,
            window_maximized: false,
            window_screen: String::new(),
            command_palette_hotkey: "Ctrl+K".to_string(),
            allocated_ram_mb: 6144,
            java_path: String::new(),
            jvm_args: "-XX:+UseG1GC -XX:+ParallelRefProcEnabled".to_string(),
            force_fullscreen: false,
            game_width: 1920,
            game_height: 1080,
            wrapper_cmd: String::new(),
            pre_launch_cmd: String::new(),
            post_exit_cmd: String::new(),
            ui_scale: 100,
            discord_rpc: true,
            hide_on_launch: false,
            window_controls_style: "modern".to_string(),
            homepage_wallpaper: "cherry_rainbow.jpg".to_string(),
        }
    }
}

pub fn prefs_file_path() -> PathBuf {
    dirs::config_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("nectar")
        .join("preferences.json")
}

pub fn load_persisted_prefs() -> PersistedPrefs {
    let path = prefs_file_path();
    let mut p = if let Ok(text) = std::fs::read_to_string(&path) {
        serde_json::from_str::<PersistedPrefs>(&text).unwrap_or_default()
    } else {
        PersistedPrefs::default()
    };

    // Allow env var overrides for testing/debugging
    if let Ok(v) = std::env::var("NECTAR_THEME") { p.theme = v; }
    if let Ok(v) = std::env::var("NECTAR_SEED") { p.seed = v; }
    if let Ok(v) = std::env::var("NECTAR_COLOR_MODE") { p.color_mode = v; }
    if let Ok(v) = std::env::var("NECTAR_WINDOW_CONTROLS_STYLE") { p.window_controls_style = v; }
    if let Ok(v) = std::env::var("NECTAR_WALLPAPER") { p.homepage_wallpaper = v; }
    if let Ok(v) = std::env::var("NECTAR_GAME_DIR") { p.game_directory = v; }
    if let Ok(v) = std::env::var("NECTAR_WALKTHROUGH_COMPLETED") {
        p.walkthrough_completed = v == "1" || v == "true";
    }
    if let Ok(v) = std::env::var("NECTAR_WALKTHROUGH_STEP").and_then(|s| s.parse::<i32>().map_err(|_| std::env::VarError::NotPresent)) {
        p.walkthrough_step = v;
    }
    if let Ok(v) = std::env::var("NECTAR_ALLOCATED_RAM_MB").and_then(|s| s.parse::<i32>().map_err(|_| std::env::VarError::NotPresent)) {
        p.allocated_ram_mb = v;
    }
    p
}

pub fn save_persisted_prefs(p: &PersistedPrefs) {
    let path = prefs_file_path();
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    if let Ok(json) = serde_json::to_string_pretty(p) {
        let _ = std::fs::write(&path, json);
    }
}

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, theme)]
        #[qproperty(QString, seed)]
        #[qproperty(QString, color_mode)]
        #[qproperty(bool, amoled)]
        #[qproperty(bool, backdrop)]
        #[qproperty(bool, comb_motion)]
        #[qproperty(bool, walkthrough_completed)]
        #[qproperty(i32, walkthrough_step)]
        #[qproperty(QString, game_directory)]
        #[qproperty(QString, default_game_directory)]
        #[qproperty(i32, window_width)]
        #[qproperty(i32, window_height)]
        #[qproperty(i32, window_x)]
        #[qproperty(i32, window_y)]
        #[qproperty(bool, has_window_position)]
        #[qproperty(bool, window_maximized)]
        #[qproperty(QString, window_screen)]
        #[qproperty(QString, command_palette_hotkey)]
        #[qproperty(i32, allocated_ram_mb)]
        #[qproperty(QString, java_path)]
        #[qproperty(QString, jvm_args)]
        #[qproperty(bool, force_fullscreen)]
        #[qproperty(i32, game_width)]
        #[qproperty(i32, game_height)]
        #[qproperty(QString, wrapper_cmd)]
        #[qproperty(QString, pre_launch_cmd)]
        #[qproperty(QString, post_exit_cmd)]
        #[qproperty(i32, ui_scale)]
        #[qproperty(bool, discord_rpc)]
        #[qproperty(bool, hide_on_launch)]
        #[qproperty(QString, window_controls_style)]
        #[qproperty(QString, homepage_wallpaper)]
        type Preferences = super::PreferencesRust;

        #[qinvokable]
        fn save_window_geometry(
            self: Pin<&mut Preferences>,
            screen: &QString,
            has_position: bool,
            x: i32,
            y: i32,
            width: i32,
            height: i32,
            maximized: bool,
        );

        #[qinvokable]
        fn restart_walkthrough(self: Pin<&mut Preferences>);
    }

    impl cxx_qt::Threading for Preferences {}
    impl cxx_qt::Initialize for Preferences {}
}

pub struct PreferencesRust {
    pub theme: QString,
    pub seed: QString,
    pub color_mode: QString,
    pub amoled: bool,
    pub backdrop: bool,
    pub comb_motion: bool,
    pub walkthrough_completed: bool,
    pub walkthrough_step: i32,
    pub game_directory: QString,
    pub default_game_directory: QString,
    pub window_width: i32,
    pub window_height: i32,
    pub window_x: i32,
    pub window_y: i32,
    pub has_window_position: bool,
    pub window_maximized: bool,
    pub window_screen: QString,
    pub command_palette_hotkey: QString,
    pub allocated_ram_mb: i32,
    pub java_path: QString,
    pub jvm_args: QString,
    pub force_fullscreen: bool,
    pub game_width: i32,
    pub game_height: i32,
    pub wrapper_cmd: QString,
    pub pre_launch_cmd: QString,
    pub post_exit_cmd: QString,
    pub ui_scale: i32,
    pub discord_rpc: bool,
    pub hide_on_launch: bool,
    pub window_controls_style: QString,
    pub homepage_wallpaper: QString,
}

impl Default for PreferencesRust {
    fn default() -> Self {
        let p = load_persisted_prefs();
        let default_instances_dir = dirs::data_dir()
            .unwrap_or_else(|| PathBuf::from("."))
            .join("nectar")
            .join("instances")
            .to_string_lossy()
            .to_string();
        Self {
            theme: QString::from(p.theme.as_str()),
            seed: QString::from(p.seed.as_str()),
            color_mode: QString::from(p.color_mode.as_str()),
            amoled: p.amoled,
            backdrop: p.backdrop,
            comb_motion: p.comb_motion,
            walkthrough_completed: p.walkthrough_completed,
            walkthrough_step: p.walkthrough_step,
            game_directory: QString::from(p.game_directory.as_str()),
            default_game_directory: QString::from(default_instances_dir.as_str()),
            window_width: p.window_width,
            window_height: p.window_height,
            window_x: p.window_x,
            window_y: p.window_y,
            has_window_position: p.has_window_position,
            window_maximized: p.window_maximized,
            window_screen: QString::from(p.window_screen.as_str()),
            command_palette_hotkey: QString::from(p.command_palette_hotkey.as_str()),
            allocated_ram_mb: p.allocated_ram_mb,
            java_path: QString::from(p.java_path.as_str()),
            jvm_args: QString::from(p.jvm_args.as_str()),
            force_fullscreen: p.force_fullscreen,
            game_width: p.game_width,
            game_height: p.game_height,
            wrapper_cmd: QString::from(p.wrapper_cmd.as_str()),
            pre_launch_cmd: QString::from(p.pre_launch_cmd.as_str()),
            post_exit_cmd: QString::from(p.post_exit_cmd.as_str()),
            ui_scale: p.ui_scale,
            discord_rpc: p.discord_rpc,
            hide_on_launch: p.hide_on_launch,
            window_controls_style: QString::from(p.window_controls_style.as_str()),
            homepage_wallpaper: QString::from(p.homepage_wallpaper.as_str()),
        }
    }
}

fn snapshot_and_save(prefs: &qobject::Preferences) {
    let r = prefs.rust();
    let p = PersistedPrefs {
        theme: r.theme.to_string(),
        seed: r.seed.to_string(),
        color_mode: r.color_mode.to_string(),
        amoled: r.amoled,
        backdrop: r.backdrop,
        comb_motion: r.comb_motion,
        walkthrough_completed: r.walkthrough_completed,
        walkthrough_step: r.walkthrough_step,
        game_directory: r.game_directory.to_string(),
        window_width: r.window_width,
        window_height: r.window_height,
        window_x: r.window_x,
        window_y: r.window_y,
        has_window_position: r.has_window_position,
        window_maximized: r.window_maximized,
        window_screen: r.window_screen.to_string(),
        command_palette_hotkey: r.command_palette_hotkey.to_string(),
        allocated_ram_mb: r.allocated_ram_mb,
        java_path: r.java_path.to_string(),
        jvm_args: r.jvm_args.to_string(),
        force_fullscreen: r.force_fullscreen,
        game_width: r.game_width,
        game_height: r.game_height,
        wrapper_cmd: r.wrapper_cmd.to_string(),
        pre_launch_cmd: r.pre_launch_cmd.to_string(),
        post_exit_cmd: r.post_exit_cmd.to_string(),
        ui_scale: r.ui_scale,
        discord_rpc: r.discord_rpc,
        hide_on_launch: r.hide_on_launch,
        window_controls_style: r.window_controls_style.to_string(),
        homepage_wallpaper: r.homepage_wallpaper.to_string(),
    };
    save_persisted_prefs(&p);
}

macro_rules! persist_on_change {
    ($self:ident, $connect:ident) => {
        $self.as_mut().$connect(|p| snapshot_and_save(&p)).release();
    };
}

impl cxx_qt::Initialize for qobject::Preferences {
    fn initialize(mut self: Pin<&mut Self>) {
        persist_on_change!(self, on_theme_changed);
        persist_on_change!(self, on_seed_changed);
        persist_on_change!(self, on_color_mode_changed);
        persist_on_change!(self, on_amoled_changed);
        persist_on_change!(self, on_backdrop_changed);
        persist_on_change!(self, on_comb_motion_changed);
        persist_on_change!(self, on_walkthrough_completed_changed);
        persist_on_change!(self, on_walkthrough_step_changed);
        persist_on_change!(self, on_game_directory_changed);
        persist_on_change!(self, on_allocated_ram_mb_changed);
        persist_on_change!(self, on_java_path_changed);
        persist_on_change!(self, on_jvm_args_changed);
        persist_on_change!(self, on_force_fullscreen_changed);
        persist_on_change!(self, on_game_width_changed);
        persist_on_change!(self, on_game_height_changed);
        persist_on_change!(self, on_wrapper_cmd_changed);
        persist_on_change!(self, on_pre_launch_cmd_changed);
        persist_on_change!(self, on_post_exit_cmd_changed);
        persist_on_change!(self, on_ui_scale_changed);
        persist_on_change!(self, on_discord_rpc_changed);
        persist_on_change!(self, on_hide_on_launch_changed);
        persist_on_change!(self, on_window_controls_style_changed);
        persist_on_change!(self, on_homepage_wallpaper_changed);
    }
}

impl qobject::Preferences {
    pub fn save_window_geometry(
        mut self: Pin<&mut Self>,
        screen: &QString,
        has_position: bool,
        x: i32,
        y: i32,
        width: i32,
        height: i32,
        maximized: bool,
    ) {
        self.as_mut().set_window_screen(screen.clone());
        self.as_mut().set_has_window_position(has_position);
        self.as_mut().set_window_x(x);
        self.as_mut().set_window_y(y);
        self.as_mut().set_window_width(width);
        self.as_mut().set_window_height(height);
        self.as_mut().set_window_maximized(maximized);
        snapshot_and_save(&self);
    }

    pub fn restart_walkthrough(mut self: Pin<&mut Self>) {
        self.as_mut().set_walkthrough_completed(false);
        self.as_mut().set_walkthrough_step(0);
        snapshot_and_save(&self);
    }
}
