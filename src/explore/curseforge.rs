// SPDX-License-Identifier: GPL-3.0-or-later
//! CurseForge Core API v1 client for exploring and resolving packages.

use anyhow::{Context, Result};
use reqwest::header::{HeaderMap, HeaderValue, USER_AGENT};
use serde::Deserialize;
use std::time::Duration;

use super::types::{
    ContentItem, ExploreSearchQuery, GalleryItem, ProjectDetail, ProjectVersionItem,
    SearchPageResult, VersionFileItem,
};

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
            HeaderValue::from_static("ARC/Hive-Minecraft-Launcher/0.1.0"),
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
    pub file_date: Option<String>,
    #[serde(default)]
    pub dependencies: Vec<CfDependency>,
}

fn extract_loaders_and_versions(raw_versions: &[String]) -> (Vec<String>, Vec<String>) {
    let mut loaders = Vec::new();
    let mut gvs = Vec::new();
    for gv in raw_versions {
        let lower = gv.to_lowercase();
        if lower == "fabric" || lower == "forge" || lower == "neoforge" || lower == "quilt" {
            if !loaders.contains(gv) {
                loaders.push(gv.clone());
            }
        } else if !gvs.contains(gv) {
            gvs.push(gv.clone());
        }
    }
    (loaders, gvs)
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
    let limit = query.page_size.clamp(1, 100);
    let index = (query.page.saturating_sub(1) as u64) * (limit as u64);

    // CurseForge Core API enforces index + pageSize <= 10,000
    if index >= 10_000 {
        return Ok(SearchPageResult {
            source: "curseforge".to_string(),
            content_type: query.content_type.to_lowercase(),
            request_id: query.request_id,
            cache_key: String::new(),
            items: Vec::new(),
            total: 10_000,
            page: query.page,
            page_size: limit,
            has_more: false,
        });
    }

    let normalized_type = match query.content_type.to_lowercase().as_str() {
        "mod" | "mods" => "mod",
        "modpack" | "modpacks" => "modpack",
        "resourcepack" | "resourcepacks" => "resourcepack",
        "shader" | "shaders" => "shader",
        "datapack" | "datapacks" => "datapack",
        _ => "mod",
    };

    let class_id = cf_class_id(normalized_type);
    let sort_field = match query.sort.to_lowercase().as_str() {
        "downloads" => 6, // TotalDownloads
        "updated" => 3,   // LastUpdated
        "newest" => 11,   // ReleasedDate (4 was Name)
        "follows" => 2,   // Popularity
        _ => 2,           // Popularity (matches CurseForge default high-signal ordering)
    };

    // Build reusable query parameters for CurseForge Core API (max 50 per single request)
    let trimmed = query.query.trim().to_string();
    let effective_version = query
        .game_version
        .as_deref()
        .filter(|v| !v.is_empty() && *v != "all")
        .or_else(|| {
            query
                .game_versions
                .iter()
                .map(|s| s.as_str())
                .find(|v| !v.is_empty() && *v != "all")
        })
        .map(|s| s.to_string());

    let supports_mod_loader = matches!(normalized_type, "mod" | "modpack");
    let mut loader_ids: Vec<u32> = Vec::new();
    if supports_mod_loader {
        if let Some(l) = &query.loader {
            if let Some(lid) = cf_loader_id(l) {
                if !loader_ids.contains(&lid) {
                    loader_ids.push(lid);
                }
            }
        }
        for l in &query.loaders {
            if let Some(lid) = cf_loader_id(l) {
                if !loader_ids.contains(&lid) {
                    loader_ids.push(lid);
                }
            }
        }
    }

    let fetch_chunk = |chunk_index: u64, chunk_size: u32| {
        let mut req = client
            .get(format!("{CURSEFORGE_API_URL}/mods/search"))
            .query(&[
                ("gameId", CURSEFORGE_GAME_ID.to_string()),
                ("classId", class_id.to_string()),
                ("pageSize", chunk_size.to_string()),
                ("index", chunk_index.to_string()),
                ("sortField", sort_field.to_string()),
                ("sortOrder", "desc".to_string()),
            ]);

        if !trimmed.is_empty() {
            req = req.query(&[("searchFilter", trimmed.as_str())]);
        }
        if let Some(v) = effective_version.as_deref() {
            req = req.query(&[("gameVersion", v)]);
        }
        if loader_ids.len() == 1 {
            req = req.query(&[("modLoaderType", loader_ids[0].to_string())]);
        } else if loader_ids.len() > 1 {
            let json = serde_json::to_string(&loader_ids).unwrap_or_default();
            req = req.query(&[("modLoaderTypes", json)]);
        }

        async move {
            let res = req.send().await.context("failed to reach CurseForge API")?;
            let status = res.status();
            if !status.is_success() {
                let body = res.text().await.unwrap_or_default();
                anyhow::bail!("CurseForge API returned HTTP {status}: {body}");
            }
            let cf_res: CfPaged<Vec<CfMod>> =
                res.json().await.context("parse CurseForge search result")?;
            Ok::<CfPaged<Vec<CfMod>>, anyhow::Error>(cf_res)
        }
    };

    let (raw_mods, raw_total) = if limit <= 50 {
        let r = fetch_chunk(index, limit).await?;
        (r.data, r.pagination.total_count)
    } else {
        // CurseForge caps single requests at 50; fetch 2 chunks in parallel for 51..=100
        let first_size = 50u32;
        let second_size = (limit - first_size).min(50);
        let second_index = index + first_size as u64;
        if second_index < 10_000 {
            let (r1, r2) = tokio::join!(
                fetch_chunk(index, first_size),
                fetch_chunk(second_index, second_size)
            );
            let r1 = r1?;
            let total_count = r1.pagination.total_count;
            let mut mods = r1.data;
            if let Ok(r2) = r2 {
                mods.extend(r2.data);
            }
            (mods, total_count)
        } else {
            let r = fetch_chunk(index, first_size).await?;
            (r.data, r.pagination.total_count)
        }
    };

    let items: Vec<ContentItem> = raw_mods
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

    let total = raw_total.min(10_000);
    let next_index = index + (items.len() as u64);
    let has_more = next_index < total && next_index < 10_000 && !items.is_empty();

    Ok(SearchPageResult {
        source: "curseforge".to_string(),
        content_type: normalized_type.to_string(),
        request_id: query.request_id,
        cache_key: String::new(),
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

/// Fetch normalized content type from a CurseForge mod's classId
pub async fn get_project_content_type(mod_id: &str) -> Result<String> {
    let client = get_client();
    let url = format!("{CURSEFORGE_API_URL}/mods/{mod_id}");
    let val = client
        .get(&url)
        .send()
        .await?
        .json::<serde_json::Value>()
        .await?;
    let class_id = val
        .get("data")
        .and_then(|d| d.get("classId"))
        .and_then(|v| v.as_u64())
        .unwrap_or(6);
    let ct = match class_id {
        4471 => "modpack",
        12 => "resourcepack",
        6552 => "shader",
        6945 => "datapack",
        _ => "mod",
    };
    Ok(ct.to_string())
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
        if rel_type != 3 {
            continue; // Only install required dependencies (3 = Required)
        }
        let dep_mod_id = match d.get("modId").and_then(|v| v.as_u64()) {
            Some(id) => id.to_string(),
            None => continue,
        };

        let mod_url = format!("{CURSEFORGE_API_URL}/mods/{dep_mod_id}");
        let (files_res, mod_res) = tokio::join!(
            get_project_versions(&dep_mod_id, mc_version, loader),
            client.get(&mod_url).send()
        );

        let (dep_title, dep_icon) = match mod_res {
            Ok(r) if r.status().is_success() => {
                if let Ok(val) = r.json::<serde_json::Value>().await {
                    let data = val.get("data");
                    let t = data
                        .and_then(|d| d.get("name"))
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();
                    let i = data
                        .and_then(|d| d.get("logo"))
                        .and_then(|l| {
                            l.get("thumbnailUrl")
                                .and_then(|u| u.as_str())
                                .or_else(|| l.get("url").and_then(|u| u.as_str()))
                        })
                        .unwrap_or("")
                        .to_string();
                    (t, i)
                } else {
                    (String::new(), String::new())
                }
            }
            _ => (String::new(), String::new()),
        };

        if let Ok(files) = files_res {
            if let Some(best) = files.first() {
                resolved.push(VersionFileItem {
                    id: best.id.to_string(),
                    project_id: dep_mod_id.clone(),
                    project_title: if dep_title.is_empty() { best.display_name.clone() } else { dep_title },
                    project_icon: dep_icon,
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

/// Fetch complete CurseForge mod detail, HTML description, screenshots, and version files
pub async fn get_project_detail(mod_id: &str) -> Result<ProjectDetail> {
    let client = get_client();
    let mod_url = format!("{CURSEFORGE_API_URL}/mods/{mod_id}");
    let mod_res = client
        .get(&mod_url)
        .send()
        .await
        .context("fetch CurseForge mod")?;
    let cf_mod_val: serde_json::Value = mod_res.json().await.context("parse CurseForge mod")?;
    let data = cf_mod_val.get("data").context("missing data field")?;

    let id = data.get("id").and_then(|v| v.as_u64()).unwrap_or(0);
    let name = data.get("name").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let slug = data.get("slug").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let summary = data.get("summary").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let download_count = data.get("downloadCount").and_then(|v| v.as_u64()).unwrap_or(0);
    let thumbs_up = data.get("thumbsUpCount").and_then(|v| v.as_u64()).unwrap_or(0);
    let date_modified = data.get("dateModified").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let icon_url = data
        .get("logo")
        .and_then(|l| l.get("url"))
        .and_then(|u| u.as_str())
        .unwrap_or("")
        .to_string();

    let author = data
        .get("authors")
        .and_then(|a| a.as_array())
        .and_then(|arr| arr.first())
        .and_then(|au| au.get("name"))
        .and_then(|n| n.as_str())
        .unwrap_or("")
        .to_string();

    let mut gallery = Vec::new();
    if let Some(screenshots) = data.get("screenshots").and_then(|s| s.as_array()) {
        for s in screenshots {
            if let Some(url) = s.get("url").and_then(|u| u.as_str()) {
                gallery.push(GalleryItem {
                    url: url.to_string(),
                    title: s.get("title").and_then(|t| t.as_str()).unwrap_or("").to_string(),
                    description: s.get("description").and_then(|d| d.as_str()).unwrap_or("").to_string(),
                });
            }
        }
    }

    // Fetch description HTML
    let desc_url = format!("{CURSEFORGE_API_URL}/mods/{mod_id}/description");
    let desc_body = match client.get(&desc_url).send().await {
        Ok(r) => {
            if let Ok(v) = r.json::<serde_json::Value>().await {
                v.get("data").and_then(|d| d.as_str()).unwrap_or("").to_string()
            } else {
                summary.clone()
            }
        }
        Err(_) => summary.clone(),
    };

    // Fetch files (versions)
    let files = get_project_versions(&mod_id.to_string(), None, None).await.unwrap_or_default();
    let mut versions_list = Vec::new();
    let mut all_loaders = std::collections::HashSet::new();
    let mut all_game_versions = std::collections::HashSet::new();

    for f in files {
        let (loaders, gvs) = extract_loaders_and_versions(&f.game_versions);
        for l in &loaders {
            all_loaders.insert(l.clone());
        }
        for g in &gvs {
            all_game_versions.insert(g.clone());
        }

        if let Some(dl) = f.download_url {
            versions_list.push(ProjectVersionItem {
                id: f.id.to_string(),
                name: f.display_name,
                version_number: f.file_name.clone(),
                game_versions: gvs,
                loaders,
                date_published: f.file_date.unwrap_or_default(),
                changelog: None,
                filename: f.file_name,
                download_url: dl,
                size_bytes: f.file_length,
            });
        }
    }

    Ok(ProjectDetail {
        id: id.to_string(),
        slug,
        title: name,
        author,
        description: summary,
        body: desc_body,
        icon_url,
        downloads: download_count,
        follows: thumbs_up,
        date_modified,
        categories: Vec::new(),
        loaders: all_loaders.into_iter().collect(),
        game_versions: all_game_versions.into_iter().collect(),
        source: "curseforge".to_string(),
        gallery,
        versions: versions_list,
    })
}
