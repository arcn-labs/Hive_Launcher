// SPDX-License-Identifier: GPL-3.0-or-later
//! Modrinth API client for exploring and resolving packages.

use anyhow::{Context, Result};
use reqwest::header::{HeaderMap, HeaderValue, USER_AGENT};
use serde::Deserialize;
use std::time::Duration;

use super::types::{ContentItem, ExploreSearchQuery, SearchPageResult, VersionFileItem};

const MODRINTH_API: &str = "https://api.modrinth.com/v2";

fn get_client() -> &'static reqwest::Client {
    static CLIENT: std::sync::OnceLock<reqwest::Client> = std::sync::OnceLock::new();
    CLIENT.get_or_init(|| {
        let mut headers = HeaderMap::new();
        headers.insert(
            USER_AGENT,
            HeaderValue::from_static("ARC/Nectar-Minecraft-Launcher/0.1.0"),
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
struct MrSearchResponse {
    hits: Vec<MrHit>,
    offset: u64,
    limit: u64,
    total_hits: u64,
}

#[derive(Deserialize)]
struct MrHit {
    project_id: String,
    slug: String,
    title: String,
    description: String,
    categories: Option<Vec<String>>,
    client_side: Option<String>,
    server_side: Option<String>,
    downloads: Option<u64>,
    follows: Option<u64>,
    icon_url: Option<String>,
    author: Option<String>,
    versions: Option<Vec<String>>,
    date_modified: Option<String>,
}

#[derive(Deserialize, Clone)]
pub struct MrVersion {
    pub id: String,
    pub project_id: String,
    pub name: String,
    pub version_number: String,
    pub game_versions: Vec<String>,
    pub loaders: Vec<String>,
    pub files: Vec<MrFile>,
    #[serde(default)]
    pub dependencies: Vec<MrDependency>,
}

#[derive(Deserialize, Clone)]
pub struct MrFile {
    pub url: String,
    pub filename: String,
    pub primary: bool,
    pub size: u64,
}

#[derive(Deserialize, Clone)]
pub struct MrDependency {
    pub project_id: Option<String>,
    pub version_id: Option<String>,
    pub dependency_type: String, // "required", "optional", "incompatible"
}

pub async fn search(query: &ExploreSearchQuery) -> Result<SearchPageResult> {
    let client = get_client();
    let limit = query.page_size.clamp(1, 50);
    let offset = (query.page.saturating_sub(1) as u64) * (limit as u64);

    let mut facets: Vec<Vec<String>> = Vec::new();

    // Map content type to Modrinth project_type
    let project_type = match query.content_type.to_lowercase().as_str() {
        "mod" | "mods" => "mod",
        "modpack" | "modpacks" => "modpack",
        "resourcepack" | "resourcepacks" => "resourcepack",
        "shader" | "shaders" => "shader",
        "datapack" | "datapacks" => "datapack",
        _ => "mod",
    };
    facets.push(vec![format!("project_type:{project_type}")]);

    if let Some(v) = &query.game_version {
        if !v.is_empty() && v != "all" {
            facets.push(vec![format!("versions:{v}")]);
        }
    }

    if let Some(l) = &query.loader {
        if !l.is_empty() && l != "all" {
            facets.push(vec![format!("categories:{}", l.to_lowercase())]);
        }
    }

    if let Some(c) = &query.category {
        if !c.is_empty() && c != "all" {
            facets.push(vec![format!("categories:{}", c.to_lowercase())]);
        }
    }

    let facets_json = serde_json::to_string(&facets).unwrap_or_default();

    let index_sort = match query.sort.to_lowercase().as_str() {
        "downloads" => "downloads",
        "follows" => "follows",
        "newest" => "newest",
        "updated" => "updated",
        _ => "relevance",
    };

    let mut req = client
        .get(format!("{MODRINTH_API}/search"))
        .query(&[
            ("query", query.query.trim()),
            ("limit", &limit.to_string()),
            ("offset", &offset.to_string()),
            ("index", index_sort),
        ]);

    if !facets.is_empty() {
        req = req.query(&[("facets", &facets_json)]);
    }

    let res = req.send().await.context("failed to reach Modrinth API")?;
    let search_res: MrSearchResponse = res.json().await.context("parse Modrinth search result")?;

    let items = search_res
        .hits
        .into_iter()
        .map(|hit| {
            let env = match (
                hit.client_side.as_deref().unwrap_or(""),
                hit.server_side.as_deref().unwrap_or(""),
            ) {
                ("required", "required") | ("optional", "optional") | ("required", "optional") => {
                    "client_and_server"
                }
                ("required", "unsupported") | ("optional", "unsupported") => "client",
                ("unsupported", "required") | ("unsupported", "optional") => "server",
                _ => "client_and_server",
            };

            let all_cats = hit.categories.unwrap_or_default();
            let loaders: Vec<String> = all_cats
                .iter()
                .filter(|c| {
                    matches!(
                        c.as_str(),
                        "fabric" | "forge" | "neoforge" | "quilt" | "liteloader"
                    )
                })
                .cloned()
                .collect();

            let categories: Vec<String> = all_cats
                .into_iter()
                .filter(|c| {
                    !matches!(
                        c.as_str(),
                        "fabric" | "forge" | "neoforge" | "quilt" | "liteloader"
                    )
                })
                .collect();

            ContentItem {
                id: hit.project_id,
                slug: hit.slug,
                title: hit.title,
                author: hit.author.unwrap_or_else(|| "Unknown".to_string()),
                description: hit.description,
                icon_url: hit.icon_url.unwrap_or_default(),
                downloads: hit.downloads.unwrap_or(0),
                follows: hit.follows.unwrap_or(0),
                date_modified: hit.date_modified.unwrap_or_default(),
                categories,
                loaders,
                game_versions: hit.versions.unwrap_or_default(),
                environment: env.to_string(),
                source: "modrinth".to_string(),
                is_installed: false,
            }
        })
        .collect();

    let total = search_res.total_hits;
    let has_more = offset + (limit as u64) < total;

    Ok(SearchPageResult {
        source: "modrinth".to_string(),
        items,
        total,
        page: query.page,
        page_size: limit,
        has_more,
    })
}

/// Fetch project versions compatible with a given MC version and loader
pub async fn get_project_versions(
    project_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
) -> Result<Vec<MrVersion>> {
    let client = get_client();
    let url = format!("{MODRINTH_API}/project/{project_id}/version");

    let mut req = client.get(&url);
    if let Some(v) = mc_version {
        if !v.is_empty() && v != "all" {
            let json = serde_json::to_string(&[v]).unwrap_or_default();
            req = req.query(&[("game_versions", &json)]);
        }
    }
    if let Some(l) = loader {
        if !l.is_empty() && l != "all" {
            let json = serde_json::to_string(&[l.to_lowercase()]).unwrap_or_default();
            req = req.query(&[("loaders", &json)]);
        }
    }

    let res = req.send().await.context("fetch Modrinth versions")?;
    let versions: Vec<MrVersion> = res.json().await.context("parse Modrinth versions")?;
    Ok(versions)
}

/// Resolves required and optional dependencies for a chosen version
pub async fn resolve_dependencies(
    version_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
) -> Result<Vec<VersionFileItem>> {
    let client = get_client();
    let version_url = format!("{MODRINTH_API}/version/{version_id}");
    let v_res = client
        .get(&version_url)
        .send()
        .await?
        .json::<MrVersion>()
        .await?;

    let mut resolved = Vec::new();

    for dep in v_res.dependencies {
        if dep.dependency_type != "required" && dep.dependency_type != "optional" {
            continue;
        }

        let is_required = dep.dependency_type == "required";

        if let Some(dep_proj_id) = dep.project_id {
            // Find compatible version for this dependency
            if let Ok(dep_versions) = get_project_versions(&dep_proj_id, mc_version, loader).await {
                if let Some(best_v) = dep_versions.first() {
                    let file = best_v
                        .files
                        .iter()
                        .find(|f| f.primary)
                        .or_else(|| best_v.files.first());

                    if let Some(file) = file {
                        resolved.push(VersionFileItem {
                            id: best_v.id.clone(),
                            project_id: dep_proj_id.clone(),
                            project_title: best_v.name.clone(),
                            project_icon: String::new(),
                            name: best_v.name.clone(),
                            version_number: best_v.version_number.clone(),
                            filename: file.filename.clone(),
                            download_url: file.url.clone(),
                            size_bytes: file.size,
                            content_type: "mod".to_string(),
                            source: "modrinth".to_string(),
                            is_dependency: true,
                            required: is_required,
                            is_installed: false,
                        });
                    }
                }
            }
        }
    }

    Ok(resolved)
}
