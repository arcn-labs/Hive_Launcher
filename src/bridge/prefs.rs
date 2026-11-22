// SPDX-License-Identifier: GPL-3.0-or-later
//! Preferences singleton for QML.

use std::pin::Pin;
use cxx_qt_lib::QString;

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
        let theme = std::env::var("NECTAR_THEME").unwrap_or_else(|_| "bloom".to_string());
        let seed = std::env::var("NECTAR_SEED").unwrap_or_else(|_| "wallpaper".to_string());
        let color_mode = std::env::var("NECTAR_COLOR_MODE").unwrap_or_else(|_| "system".to_string());
        let window_controls_style = std::env::var("NECTAR_WINDOW_CONTROLS_STYLE").unwrap_or_else(|_| "modern".to_string());
        let wallpaper = std::env::var("NECTAR_WALLPAPER").unwrap_or_else(|_| "cherry_rainbow.jpg".to_string());
        let default_instances_dir = dirs::data_dir()
            .unwrap_or_else(|| std::path::PathBuf::from("."))
            .join("nectar")
            .join("instances")
            .to_string_lossy()
            .to_string();
        let game_dir = std::env::var("NECTAR_GAME_DIR")
            .unwrap_or_else(|_| default_instances_dir.clone());
        let walkthrough_completed = std::env::var("NECTAR_WALKTHROUGH_COMPLETED")
            .map(|v| v == "1" || v == "true")
            .unwrap_or(false);
        let walkthrough_step = std::env::var("NECTAR_WALKTHROUGH_STEP")
            .ok()
            .and_then(|v| v.parse::<i32>().ok())
            .unwrap_or(0);
        let allocated_ram_mb = std::env::var("NECTAR_ALLOCATED_RAM_MB")
            .ok()
            .and_then(|v| v.parse::<i32>().ok())
            .unwrap_or(6144);
        Self {
            theme: QString::from(theme.as_str()),
            seed: QString::from(seed.as_str()),
            color_mode: QString::from(color_mode.as_str()),
            amoled: false,
            backdrop: false,
            comb_motion: true,
            walkthrough_completed,
            walkthrough_step,
            game_directory: QString::from(game_dir.as_str()),
            default_game_directory: QString::from(default_instances_dir.as_str()),
            window_width: 1120,
            window_height: 740,
            window_x: 100,
            window_y: 100,
            has_window_position: false,
            window_maximized: false,
            window_screen: QString::from(""),
            command_palette_hotkey: QString::from("Ctrl+K"),
            allocated_ram_mb,
            java_path: QString::from(""),
            jvm_args: QString::from("-XX:+UseG1GC -XX:+ParallelRefProcEnabled"),
            force_fullscreen: false,
            game_width: 1920,
            game_height: 1080,
            wrapper_cmd: QString::from(""),
            pre_launch_cmd: QString::from(""),
            post_exit_cmd: QString::from(""),
            ui_scale: 100,
            discord_rpc: true,
            hide_on_launch: false,
            window_controls_style: QString::from(window_controls_style.as_str()),
            homepage_wallpaper: QString::from(wallpaper.as_str()),
        }
    }
}

impl cxx_qt::Initialize for qobject::Preferences {
    fn initialize(self: Pin<&mut Self>) {
        // Defaults already populated by PreferencesRust::default()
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
    }

    pub fn restart_walkthrough(mut self: Pin<&mut Self>) {
        self.as_mut().set_walkthrough_completed(false);
        self.as_mut().set_walkthrough_step(0);
    }
}
