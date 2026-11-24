// SPDX-License-Identifier: GPL-3.0-or-later
//! CurseForge Core API v1 client for exploring and resolving packages.

use anyhow::{Context, Result};
use reqwest::header::{HeaderMap, HeaderValue, USER_AGENT};
use serde::Deserialize;
use std::time::Duration;

use super::types::{ContentItem, ExploreSearchQuery, SearchPageResult, VersionFileItem};

pub const CURSEFORGE_API_URL: &str = "https://api.curseforge.com/v1";
pub const CURSEFORGE_API_KEY: &str =
    "$2a$10$6utA1UNSmFPrE/Lh7b7ndeeGmiOkjKNY8kpFB0fsmE/d42ZAfFgCe";
pub const CURSEFORGE_GAME_ID: u32 = 432;

fn get_client() -> &'static reqwest::Client {
    static CLIENT: std::sync::OnceLock<reqwest::Client> = std::sync::OnceLock::new();
    CLIENT.get_or_init(|| {
        let mut headers = HeaderMap::new();
        headers.insert(
            USER_AGENT,
            HeaderValue::from_static("ARC/Nectar-Minecraft-Launcher/0.1.0"),
        );
        headers.insert(
            "x-api-key",
            HeaderValue::from_static(CURSEFORGE_API_KEY),
        );
        reqwest::Client::builder()
            .default_headers(headers)
            .tcp_keepalive(Duration::from_secs(60))
            .pool_idle_timeout(Duration::from_secs(120))
            .pool_max_idle_per_host(10)
            .timeout(Duration::from_secs(12))
            .build()
            .unwrap_or_default()
    })
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfPaged<T> {
    data: T,
    pagination: CfPagination,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfPagination {
    index: u64,
    page_size: u64,
    total_count: u64,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfMod {
    id: u32,
    name: String,
    slug: String,
    summary: String,
    download_count: u64,
    date_modified: Option<String>,
    logo: Option<CfLogo>,
    authors: Vec<CfAuthor>,
    categories: Vec<CfCategory>,
    latest_files: Option<Vec<CfFile>>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfLogo {
    thumbnail_url: Option<String>,
    url: Option<String>,
}

#[derive(Deserialize)]
struct CfAuthor {
    name: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfCategory {
    name: String,
}

#[derive(Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
pub struct CfFile {
    pub id: u32,
    pub mod_id: u32,
    pub display_name: String,
    pub file_name: String,
    pub download_url: Option<String>,
    pub file_length: u64,
    pub game_versions: Vec<String>,
    #[serde(default)]
    pub dependencies: Vec<CfDependency>,
}

#[derive(Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
pub struct CfDependency {
    pub mod_id: u32,
    pub relation_type: u8, // 1 embedded, 2 optional, 3 required, 5 incompatible
}

fn cf_class_id(content_type: &str) -> u32 {
    match content_type.to_lowercase().as_str() {
        "mod" | "mods" => 6,
        "modpack" | "modpacks" => 4471,
        "resourcepack" | "resourcepacks" => 12,
        "shader" | "shaders" => 6552,
        "datapack" | "datapacks" => 6945, // Data Packs category in CF
        _ => 6,
    }
}

fn cf_loader_id(loader: &str) -> Option<u32> {
    match loader.to_lowercase().as_str() {
        "forge" => Some(1),
        "cauldron" => Some(2),
        "liteloader" => Some(3),
        "fabric" => Some(4),
        "quilt" => Some(5),
        "neoforge" => Some(6),
        _ => None,
    }
}

pub async fn search(query: &ExploreSearchQuery) -> Result<SearchPageResult> {
    let client = get_client();
    let limit = query.page_size.clamp(1, 50);
    let index = (query.page.saturating_sub(1) as u64) * (limit as u64);

    let class_id = cf_class_id(&query.content_type);
    let sort_field = match query.sort.to_lowercase().as_str() {
        "downloads" => 6, // TotalDownloads
        "updated" => 3,   // LastUpdated
        "newest" => 4,    // Name or DateCreated
        "follows" => 2,   // Popularity
        _ => 1,           // Featured
    };

    let mut req = client
        .get(format!("{CURSEFORGE_API_URL}/mods/search"))
        .query(&[
            ("gameId", CURSEFORGE_GAME_ID.to_string()),
            ("classId", class_id.to_string()),
            ("pageSize", limit.to_string()),
            ("index", index.to_string()),
            ("sortField", sort_field.to_string()),
            ("sortOrder", "desc".to_string()),
        ]);

    let trimmed = query.query.trim();
    if !trimmed.is_empty() {
        req = req.query(&[("searchFilter", trimmed)]);
    }

    if let Some(v) = &query.game_version {
        if !v.is_empty() && v != "all" {
            req = req.query(&[("gameVersion", v)]);
        }
    }

    if let Some(l) = &query.loader {
        if let Some(lid) = cf_loader_id(l) {
            req = req.query(&[("modLoaderType", lid.to_string())]);
        }
    }

    let res = req.send().await.context("failed to reach CurseForge API")?;
    let cf_res: CfPaged<Vec<CfMod>> = res.json().await.context("parse CurseForge search result")?;

    let items = cf_res
        .data
        .into_iter()
        .map(|m| {
            let icon_url = m
                .logo
                .and_then(|l| l.thumbnail_url.or(l.url))
                .unwrap_or_default();

            let author = m
                .authors
                .first()
                .map(|a| a.name.clone())
                .unwrap_or_else(|| "Unknown".to_string());

            let categories = m.categories.into_iter().map(|c| c.name).collect();

            // Extract game versions and loaders from latest files
            let mut game_versions = Vec::new();
            let mut loaders = Vec::new();

            if let Some(files) = m.latest_files {
                for f in files {
                    for gv in f.game_versions {
                        let lower = gv.to_lowercase();
                        if lower == "fabric" || lower == "forge" || lower == "neoforge" || lower == "quilt" {
                            if !loaders.contains(&gv) {
                                loaders.push(gv);
                            }
                        } else if !game_versions.contains(&gv) {
                            game_versions.push(gv);
                        }
                    }
                }
            }

            ContentItem {
                id: m.id.to_string(),
                slug: m.slug,
                title: m.name,
                author,
                description: m.summary,
                icon_url,
                downloads: m.download_count,
                follows: 0,
                date_modified: m.date_modified.unwrap_or_default(),
                categories,
                loaders,
                game_versions,
                environment: "client_and_server".to_string(),
                source: "curseforge".to_string(),
                is_installed: false,
            }
        })
        .collect();

    let total = cf_res.pagination.total_count;
    let has_more = index + (limit as u64) < total;

    Ok(SearchPageResult {
        source: "curseforge".to_string(),
        items,
        total,
        page: query.page,
        page_size: limit,
        has_more,
    })
}

/// Fetch CurseForge mod files for a project
pub async fn get_project_versions(
    mod_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
) -> Result<Vec<CfFile>> {
    let client = get_client();
    let url = format!("{CURSEFORGE_API_URL}/mods/{mod_id}/files");

    let mut req = client.get(&url);
    if let Some(v) = mc_version {
        if !v.is_empty() && v != "all" {
            req = req.query(&[("gameVersion", v)]);
        }
    }
    if let Some(l) = loader {
        if let Some(lid) = cf_loader_id(l) {
            req = req.query(&[("modLoaderType", lid.to_string())]);
        }
    }

    let res = req.send().await.context("fetch CurseForge files")?;
    let cf_paged: CfPaged<Vec<CfFile>> = res.json().await.context("parse CurseForge files")?;
    Ok(cf_paged.data)
}

/// Resolves dependencies for a CurseForge file
pub async fn resolve_dependencies(
    mod_id: &str,
    file_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
) -> Result<Vec<VersionFileItem>> {
    let client = get_client();
    let url = format!("{CURSEFORGE_API_URL}/mods/{mod_id}/files/{file_id}");
    let res = client.get(&url).send().await?.json::<serde_json::Value>().await?;

    let deps = res
        .get("data")
        .and_then(|d| d.get("dependencies"))
        .and_then(|d| d.as_array());

    let mut resolved = Vec::new();
    let Some(deps) = deps else { return Ok(resolved); };

    for d in deps {
        let rel_type = d.get("relationType").and_then(|v| v.as_u64()).unwrap_or(0);
        if rel_type != 3 && rel_type != 2 {
            continue; // 3 = Required, 2 = Optional
        }
        let dep_mod_id = match d.get("modId").and_then(|v| v.as_u64()) {
            Some(id) => id.to_string(),
            None => continue,
        };

        if let Ok(files) = get_project_versions(&dep_mod_id, mc_version, loader).await {
            if let Some(best) = files.first() {
                resolved.push(VersionFileItem {
                    id: best.id.to_string(),
                    project_id: dep_mod_id.clone(),
                    project_title: best.display_name.clone(),
                    project_icon: String::new(),
                    name: best.display_name.clone(),
                    version_number: best.file_name.clone(),
                    filename: best.file_name.clone(),
                    download_url: best.download_url.clone().unwrap_or_default(),
                    size_bytes: best.file_length,
                    content_type: "mod".to_string(),
                    source: "curseforge".to_string(),
                    is_dependency: true,
                    required: rel_type == 3,
                    is_installed: false,
                });
            }
        }
    }

    Ok(resolved)
}
