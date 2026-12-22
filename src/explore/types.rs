// SPDX-License-Identifier: GPL-3.0-or-later
//! Shared domain types for content browsing across Modrinth and CurseForge.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ContentItem {
    pub id: String,
    pub slug: String,
    pub title: String,
    pub author: String,
    pub description: String,
    pub icon_url: String,
    pub downloads: u64,
    pub follows: u64,
    pub date_modified: String,
    pub categories: Vec<String>,
    pub loaders: Vec<String>,
    pub game_versions: Vec<String>,
    pub environment: String, // "client_and_server", "client", "server"
    pub source: String,      // "modrinth", "curseforge"
    pub is_installed: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SearchPageResult {
    #[serde(default)]
    pub source: String,
    #[serde(default)]
    pub content_type: String,
    #[serde(default)]
    pub request_id: u64,
    #[serde(default)]
    pub cache_key: String,
    pub items: Vec<ContentItem>,
    pub total: u64,
    pub page: u32,
    pub page_size: u32,
    pub has_more: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct VersionFileItem {
    pub id: String,
    pub project_id: String,
    pub project_title: String,
    pub project_icon: String,
    pub name: String,
    pub version_number: String,
    pub filename: String,
    pub download_url: String,
    pub size_bytes: u64,
    pub content_type: String, // "mod", "shader", "resourcepack", "datapack", "modpack"
    pub source: String,       // "modrinth", "curseforge"
    pub is_dependency: bool,
    pub required: bool,
    pub is_installed: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct ExploreSearchQuery {
    pub query: String,
    #[serde(default = "default_source")]
    pub source: String, // "modrinth" or "curseforge"
    #[serde(default = "default_content_type")]
    pub content_type: String, // "mod", "modpack", "resourcepack", "shader", "datapack"
    pub game_version: Option<String>,
    #[serde(default)]
    pub game_versions: Vec<String>,
    pub loader: Option<String>,
    #[serde(default)]
    pub loaders: Vec<String>,
    pub category: Option<String>,
    #[serde(default = "default_sort")]
    pub sort: String, // "relevance", "downloads", "follows", "updated", "newest"
    #[serde(default = "default_page")]
    pub page: u32,
    #[serde(default = "default_page_size")]
    pub page_size: u32,
    pub instance_id: Option<String>,
    #[serde(default)]
    pub request_id: u64,
    // Modrinth-style advanced sidebar filters
    #[serde(default)]
    pub exclude_loaders: Vec<String>,
    #[serde(default)]
    pub categories: Vec<String>,
    #[serde(default)]
    pub exclude_categories: Vec<String>,
    #[serde(default)]
    pub environments: Vec<String>, // "client", "server"
    #[serde(default)]
    pub depends_on: Vec<String>, // project IDs / slugs
    #[serde(default)]
    pub open_source: bool,
    #[serde(default)]
    pub additional_files: bool,
    #[serde(default)]
    pub exclude_disclosures: Vec<String>,
}

fn default_source() -> String {
    "modrinth".to_string()
}

fn default_content_type() -> String {
    "mod".to_string()
}

fn default_sort() -> String {
    "relevance".to_string()
}

fn default_page() -> u32 {
    1
}

fn default_page_size() -> u32 {
    20
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct GalleryItem {
    pub url: String,
    pub title: String,
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct ProjectVersionItem {
    pub id: String,
    pub name: String,
    pub version_number: String,
    pub game_versions: Vec<String>,
    pub loaders: Vec<String>,
    pub date_published: String,
    pub changelog: Option<String>,
    pub filename: String,
    pub download_url: String,
    pub size_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct ProjectDetail {
    pub id: String,
    pub slug: String,
    pub title: String,
    pub author: String,
    pub description: String,
    pub body: String,
    pub icon_url: String,
    pub downloads: u64,
    pub follows: u64,
    pub date_modified: String,
    pub categories: Vec<String>,
    pub loaders: Vec<String>,
    pub game_versions: Vec<String>,
    pub source: String,
    pub gallery: Vec<GalleryItem>,
    pub versions: Vec<ProjectVersionItem>,
}
