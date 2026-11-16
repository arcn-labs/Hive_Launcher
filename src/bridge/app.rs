// SPDX-License-Identifier: GPL-3.0-or-later
//! `AppController`: Central state and controls for the Nectar Minecraft Launcher.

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
        #[qproperty(QString, status)]
        #[qproperty(QString, error)]
        #[qproperty(QString, current_page)]
        #[qproperty(QString, highlight_target)]
        #[qproperty(QString, system_accent)]
        #[qproperty(bool, system_dark)]
        #[qproperty(bool, reduce_motion)]
        #[qproperty(bool, power_saver)]
        #[qproperty(i32, current_device)]
        #[qproperty(QString, ringing_from)]
        #[qproperty(QString, version)]
        #[qproperty(bool, notifications_paused)]
        #[qproperty(bool, toasts_enabled)]
        #[qproperty(bool, has_devices)]
        #[qproperty(bool, command_palette_open)]
        #[qproperty(QString, command_palette_results)]
        #[qproperty(f32, command_palette_open_ms)]
        #[qproperty(bool, pc_mirror_active)]
        #[qproperty(QString, pc_mirror_device_name)]
        #[qproperty(QString, remote_prompt_device_id)]
        #[qproperty(QString, remote_prompt_device_name)]
        #[qproperty(QString, pc_mirror_prompt_device_id)]
        #[qproperty(QString, pc_mirror_prompt_device_name)]
        #[qproperty(bool, continuity_paste_prompt_visible)]
        #[qproperty(QString, continuity_paste_prompt_title)]
        #[qproperty(QString, continuity_paste_prompt_body)]
        #[qproperty(QString, pending_dial)]
        #[qproperty(bool, doctor_busy)]
        #[qproperty(bool, localsend_enabled)]
        #[qproperty(QString, localsend_peers_json)]
        #[qproperty(i32, caps_revision)]
        #[qproperty(i32, toggles_revision)]
        #[qproperty(i32, phone_toggles_revision)]

        // Minecraft Launcher Properties
        #[qproperty(QString, active_instance_name)]
        #[qproperty(QString, active_instance_version)]
        #[qproperty(QString, active_instance_loader)]
        #[qproperty(bool, is_launching)]
        #[qproperty(QString, launch_status)]
        #[qproperty(f32, launch_progress)]
        #[qproperty(QString, wallpaper_colors)]

        // Minecraft Account & Auth Properties
        #[qproperty(QString, active_account_name)]
        #[qproperty(QString, active_account_avatar)]
        #[qproperty(QString, active_account_kind)]
        #[qproperty(QString, auth_status)]
        #[qproperty(i32, device_total_ram_mb)]
        #[qproperty(f32, device_total_ram_gb)]
        #[qproperty(QString, device_total_ram_display)]
        type AppController = super::AppControllerRust;

        #[qinvokable]
        #[cxx_name = "refreshWallpaperColors"]
        fn refresh_wallpaper_colors(self: Pin<&mut AppController>);

        #[qinvokable]
        fn clear_highlight(self: Pin<&mut AppController>);

        #[qinvokable]
        fn trigger_highlight(self: Pin<&mut AppController>, target: &QString);

        #[qinvokable]
        fn open_command_palette(self: Pin<&mut AppController>);

        #[qinvokable]
        fn close_command_palette(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "noteCommandPaletteShown"]
        fn note_command_palette_shown(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "searchCommandPalette"]
        fn search_command_palette(self: Pin<&mut AppController>, query: &QString);

        #[qinvokable]
        #[cxx_name = "runCommandPalette"]
        fn run_command_palette(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        fn run_doctor(self: Pin<&mut AppController>);

        #[qinvokable]
        fn sync_now(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "refreshToastsEnabled"]
        fn refresh_toasts_enabled(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "stopPcMirror"]
        fn stop_pc_mirror(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "stopRinging"]
        fn stop_ringing(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "dismissRemotePrompt"]
        fn dismiss_remote_prompt(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "allowRemoteInput"]
        fn allow_remote_input(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "dismissPcMirrorPrompt"]
        fn dismiss_pc_mirror_prompt(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "allowPcMirrorOnce"]
        fn allow_pc_mirror_once(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "allowPcMirrorDevice"]
        fn allow_pc_mirror_device(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "dismissContinuityPaste"]
        fn dismiss_continuity_paste(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "confirmContinuityPaste"]
        fn confirm_continuity_paste(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "runClipSuggestion"]
        fn run_clip_suggestion(self: Pin<&mut AppController>);

        #[qinvokable]
        fn launch_game(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "loginMicrosoft"]
        fn login_microsoft(self: Pin<&mut AppController>) -> QString;

        #[qinvokable]
        #[cxx_name = "addOfflineAccount"]
        fn add_offline_account(self: Pin<&mut AppController>, username: QString);

        #[qsignal]
        fn toast(self: Pin<&mut AppController>, message: QString);

        #[qsignal]
        #[cxx_name = "toastWithAction"]
        fn toast_with_action(self: Pin<&mut AppController>, message: QString, action_label: QString);

        #[qsignal]
        #[cxx_name = "doctorRequested"]
        fn doctor_requested(self: Pin<&mut AppController>);

        #[qsignal]
        fn activate_requested(self: Pin<&mut AppController>);

        #[qsignal]
        fn quit_requested(self: Pin<&mut AppController>);
    }

    impl cxx_qt::Threading for AppController {}
    impl cxx_qt::Initialize for AppController {}
}

pub struct AppControllerRust {
    pub status: QString,
    pub error: QString,
    pub current_page: QString,
    pub highlight_target: QString,
    pub system_accent: QString,
    pub system_dark: bool,
    pub reduce_motion: bool,
    pub power_saver: bool,
    pub current_device: i32,
    pub ringing_from: QString,
    pub version: QString,
    pub notifications_paused: bool,
    pub toasts_enabled: bool,
    pub has_devices: bool,
    pub command_palette_open: bool,
    pub command_palette_results: QString,
    pub command_palette_open_ms: f32,
    pub pc_mirror_active: bool,
    pub pc_mirror_device_name: QString,
    pub remote_prompt_device_id: QString,
    pub remote_prompt_device_name: QString,
    pub pc_mirror_prompt_device_id: QString,
    pub pc_mirror_prompt_device_name: QString,
    pub continuity_paste_prompt_visible: bool,
    pub continuity_paste_prompt_title: QString,
    pub continuity_paste_prompt_body: QString,
    pub pending_dial: QString,
    pub doctor_busy: bool,
    pub localsend_enabled: bool,
    pub localsend_peers_json: QString,
    pub caps_revision: i32,
    pub toggles_revision: i32,
    pub phone_toggles_revision: i32,
    pub active_instance_name: QString,
    pub active_instance_version: QString,
    pub active_instance_loader: QString,
    pub is_launching: bool,
    pub launch_status: QString,
    pub launch_progress: f32,
    pub wallpaper_colors: QString,
    pub active_account_name: QString,
    pub active_account_avatar: QString,
    pub active_account_kind: QString,
    pub auth_status: QString,
    pub device_total_ram_mb: i32,
    pub device_total_ram_gb: f32,
    pub device_total_ram_display: QString,
}

fn detect_system_ram() -> (i32, f32, String) {
    #[cfg(target_os = "linux")]
    {
        if let Ok(content) = std::fs::read_to_string("/proc/meminfo") {
            for line in content.lines() {
                if line.starts_with("MemTotal:") {
                    let parts: Vec<&str> = line.split_whitespace().collect();
                    if parts.len() >= 2 {
                        if let Ok(kb) = parts[1].parse::<u64>() {
                            let mb = (kb / 1024) as i32;
                            let gb = (kb as f32) / (1024.0 * 1024.0);
                            let display = format!("{:.1} GB", gb);
                            return (mb, gb, display);
                        }
                    }
                }
            }
        }
    }
    (16384, 16.0, "16.0 GB".to_string())
}

impl Default for AppControllerRust {
    fn default() -> Self {
        let wallpaper_json = crate::wallpaper::scheme_json().unwrap_or_default();
        let (ram_mb, ram_gb, ram_display) = detect_system_ram();
        Self {
            status: QString::from("ready"),
            error: QString::from(""),
            current_page: QString::from("home"),
            highlight_target: QString::from(""),
            system_accent: QString::from(""),
            system_dark: true,
            reduce_motion: false,
            power_saver: false,
            current_device: 0,
            ringing_from: QString::from(""),
            version: QString::from(env!("CARGO_PKG_VERSION")),
            notifications_paused: false,
            toasts_enabled: true,
            has_devices: false,
            command_palette_open: false,
            command_palette_results: QString::from("[]"),
            command_palette_open_ms: 0.0,
            pc_mirror_active: false,
            pc_mirror_device_name: QString::from(""),
            remote_prompt_device_id: QString::from(""),
            remote_prompt_device_name: QString::from(""),
            pc_mirror_prompt_device_id: QString::from(""),
            pc_mirror_prompt_device_name: QString::from(""),
            continuity_paste_prompt_visible: false,
            continuity_paste_prompt_title: QString::from(""),
            continuity_paste_prompt_body: QString::from(""),
            pending_dial: QString::from(""),
            doctor_busy: false,
            localsend_enabled: false,
            localsend_peers_json: QString::from("[]"),
            caps_revision: 0,
            toggles_revision: 0,
            phone_toggles_revision: 0,
            active_instance_name: QString::from("1.21.4 Fabric"),
            active_instance_version: QString::from("1.21.4"),
            active_instance_loader: QString::from("Fabric"),
            is_launching: false,
            launch_status: QString::from("Ready to play"),
            launch_progress: 0.0,
            wallpaper_colors: QString::from(wallpaper_json.as_str()),
            active_account_name: QString::from("Steve"),
            active_account_avatar: QString::from("https://minotar.net/avatar/Steve/64.png"),
            active_account_kind: QString::from("offline"),
            auth_status: QString::from("idle"),
            device_total_ram_mb: ram_mb,
            device_total_ram_gb: ram_gb,
            device_total_ram_display: QString::from(ram_display.as_str()),
        }
    }
}

impl cxx_qt::Initialize for qobject::AppController {
    fn initialize(mut self: Pin<&mut Self>) {
        if self.wallpaper_colors().is_empty() {
            if let Some(json) = crate::wallpaper::scheme_json() {
                self.as_mut().set_wallpaper_colors(QString::from(json.as_str()));
            }
        }
    }
}

impl qobject::AppController {
    pub fn clear_highlight(mut self: Pin<&mut Self>) {
        self.as_mut().set_highlight_target(QString::from(""));
    }

    pub fn trigger_highlight(mut self: Pin<&mut Self>, target: &QString) {
        self.as_mut().set_highlight_target(target.clone());
    }

    pub fn open_command_palette(mut self: Pin<&mut Self>) {
        self.as_mut().set_command_palette_open(true);
    }

    pub fn close_command_palette(mut self: Pin<&mut Self>) {
        self.as_mut().set_command_palette_open(false);
    }

    pub fn note_command_palette_shown(self: Pin<&mut Self>) {}

    pub fn search_command_palette(self: Pin<&mut Self>, _query: &QString) {}

    pub fn run_command_palette(self: Pin<&mut Self>, _id: &QString) {}

    pub fn run_doctor(self: Pin<&mut Self>) {
        tracing::info!("Diagnostics requested");
    }

    pub fn sync_now(self: Pin<&mut Self>) {
        tracing::info!("Sync requested");
    }

    pub fn refresh_toasts_enabled(self: Pin<&mut Self>) {}

    pub fn stop_pc_mirror(self: Pin<&mut Self>) {}

    pub fn stop_ringing(self: Pin<&mut Self>) {}

    pub fn dismiss_remote_prompt(self: Pin<&mut Self>) {}

    pub fn allow_remote_input(self: Pin<&mut Self>, _id: &QString) {}

    pub fn dismiss_pc_mirror_prompt(self: Pin<&mut Self>) {}

    pub fn allow_pc_mirror_once(self: Pin<&mut Self>, _id: &QString) {}

    pub fn allow_pc_mirror_device(self: Pin<&mut Self>, _id: &QString) {}

    pub fn dismiss_continuity_paste(self: Pin<&mut Self>) {}

    pub fn confirm_continuity_paste(self: Pin<&mut Self>) {}

    pub fn run_clip_suggestion(self: Pin<&mut Self>) {}

    pub fn launch_game(mut self: Pin<&mut Self>) {
        tracing::info!("Launch game requested!");
        self.as_mut().set_is_launching(true);
        self.as_mut().set_launch_status(QString::from("Launching Minecraft..."));
        self.as_mut().set_launch_progress(1.0);
    }

    pub fn login_microsoft(self: Pin<&mut Self>) -> QString {
        QString::from("")
    }

    pub fn add_offline_account(mut self: Pin<&mut Self>, username: QString) {
        let name_str = username.to_string();
        let clean = name_str.trim();
        if !clean.is_empty() {
            let avatar = format!("https://minotar.net/avatar/{clean}/64.png");
            self.as_mut().set_active_account_name(QString::from(clean));
            self.as_mut().set_active_account_avatar(QString::from(avatar.as_str()));
            self.as_mut().set_active_account_kind(QString::from("offline"));
        }
    }

    pub fn refresh_wallpaper_colors(mut self: Pin<&mut Self>) {
        if let Some(json) = crate::wallpaper::scheme_json() {
            self.as_mut().set_wallpaper_colors(QString::from(json.as_str()));
        }
    }
}
