// SPDX-License-Identifier: GPL-3.0-or-later
//! Data models for Minecraft instances and loaders.

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

use super::icon::IconConfig;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum LoaderType {
    #[default]
    Vanilla,
    Fabric,
    NeoForge,
    Forge,
    Quilt,
}

impl LoaderType {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Vanilla => "vanilla",
            Self::Fabric => "fabric",
            Self::NeoForge => "neoforge",
            Self::Forge => "forge",
            Self::Quilt => "quilt",
        }
    }

    pub fn display_name(&self) -> &'static str {
        match self {
            Self::Vanilla => "Vanilla",
            Self::Fabric => "Fabric",
            Self::NeoForge => "NeoForge",
            Self::Forge => "Forge",
            Self::Quilt => "Quilt",
        }
    }

    pub fn is_modded(&self) -> bool {
        !matches!(self, Self::Vanilla)
    }

    pub fn parse(s: &str) -> Self {
        match s.trim().to_ascii_lowercase().as_str() {
            "fabric" => Self::Fabric,
            "neoforge" | "neo" => Self::NeoForge,
            "forge" => Self::Forge,
            "quilt" => Self::Quilt,
            _ => Self::Vanilla,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct InstanceData {
    pub id: String,
    pub name: String,
    pub mc_version: String,
    pub loader: LoaderType,
    #[serde(default)]
    pub loader_version: Option<String>,
    #[serde(default)]
    pub icon_config: Option<IconConfig>,
    #[serde(default)]
    pub icon_path: Option<String>,
    #[serde(default)]
    pub icon_rev: u64,
    #[serde(default)]
    pub override_java_memory: bool,
    #[serde(default)]
    pub java_path: Option<String>,
    #[serde(default)]
    pub ram_mb: Option<u32>,
    #[serde(default)]
    pub jvm_args: Option<String>,
    #[serde(default)]
    pub override_window: bool,
    #[serde(default)]
    pub force_fullscreen: Option<bool>,
    #[serde(default)]
    pub game_width: Option<u32>,
    #[serde(default)]
    pub game_height: Option<u32>,
    #[serde(default)]
    pub override_hooks: bool,
    #[serde(default)]
    pub wrapper_cmd: Option<String>,
    #[serde(default)]
    pub pre_launch_cmd: Option<String>,
    #[serde(default)]
    pub post_exit_cmd: Option<String>,
    pub created_at: DateTime<Utc>,
    #[serde(default)]
    pub last_played: Option<DateTime<Utc>>,
    #[serde(default)]
    pub playtime_secs: u64,
    #[serde(default)]
    pub favorite: bool,
    #[serde(default)]
    pub author: Option<String>,
    #[serde(default)]
    pub game_dir: Option<String>,
}

impl InstanceData {
    pub fn formatted_playtime(&self) -> String {
        if self.playtime_secs == 0 {
            return "Never played".to_string();
        }
        let hours = self.playtime_secs / 3600;
        let mins = (self.playtime_secs % 3600) / 60;
        if hours > 0 {
            format!("{hours}h {mins}m")
        } else {
            format!("{mins}m")
        }
    }

    pub fn formatted_last_played(&self) -> String {
        match self.last_played {
            Some(time) => {
                let dur = Utc::now().signed_duration_since(time);
                if dur.num_days() > 0 {
                    format!("{} days ago", dur.num_days())
                } else if dur.num_hours() > 0 {
                    format!("{} hours ago", dur.num_hours())
                } else if dur.num_minutes() > 0 {
                    format!("{} mins ago", dur.num_minutes())
                } else {
                    "Just now".to_string()
                }
            }
            None => "Never".to_string(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CreateInstanceParams {
    pub name: String,
    pub mc_version: String,
    pub loader: LoaderType,
    pub loader_version: Option<String>,
    pub icon_config: Option<IconConfig>,
    pub ram_mb: Option<u32>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ModInfo {
    pub name: String,
    pub filename: String,
    pub enabled: bool,
    pub size_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScreenshotInfo {
    pub filename: String,
    pub path: String,
    pub size_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WorldInfo {
    pub folder_name: String,
    pub name: String,
    pub last_played_str: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FileEntry {
    pub name: String,
    pub rel_path: String,
    pub is_dir: bool,
    pub size_bytes: u64,
    pub item_count: usize,
    pub created_ts: i64,
    pub modified_ts: i64,
    pub created_at: String,
    pub modified_at: String,
    pub extension: String,
    pub is_editable: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ContentItem {
    pub name: String,
    pub filename: String,
    pub content_type: String, // "mod", "resourcepack", "shaderpack", "datapack"
    pub subfolder: String,    // "mods", "resourcepacks", "shaderpacks", "datapacks"
    pub version: String,
    pub author: String,
    pub icon_path: String,
    pub enabled: bool,
    pub size_bytes: u64,
    pub modified_ts: i64,
}
