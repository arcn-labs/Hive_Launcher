// SPDX-License-Identifier: GPL-3.0-or-later
//! Modrinth API client for exploring and resolving packages.

use anyhow::{Context, Result};
use reqwest::header::{HeaderMap, HeaderValue, USER_AGENT};
use serde::Deserialize;
use std::time::Duration;

use super::types::{
    ContentItem, ExploreSearchQuery, GalleryItem, ProjectDetail, ProjectVersionItem,
    SearchPageResult, VersionFileItem,
};

const MODRINTH_API: &str = "https://api.modrinth.com/v2";

fn get_client() -> &'static reqwest::Client {
    static CLIENT: std::sync::OnceLock<reqwest::Client> = std::sync::OnceLock::new();
    CLIENT.get_or_init(|| {
        let mut headers = HeaderMap::new();
        headers.insert(
            USER_AGENT,
            HeaderValue::from_static("ARC/Hive-Minecraft-Launcher/0.1.0"),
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
    pub changelog: Option<String>,
    pub date_published: Option<String>,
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
    let limit = query.page_size.clamp(1, 100);
    let offset = (query.page.saturating_sub(1) as u64) * (limit as u64);

    let mut facets: Vec<Vec<String>> = Vec::new();

    // Map content type to Modrinth project_type (1:1 parity with Modrinth web/app)
    let project_type = match query.content_type.to_lowercase().as_str() {
        "mod" | "mods" => "mod",
        "modpack" | "modpacks" => "modpack",
        "resourcepack" | "resourcepacks" => "resourcepack",
        "shader" | "shaders" => "shader",
        "datapack" | "datapacks" => "datapack",
        _ => "mod",
    };
    facets.push(vec![format!("project_type:{project_type}")]);

    let mut version_facets: Vec<String> = Vec::new();
    if let Some(v) = &query.game_version {
        let trimmed = v.trim();
        if !trimmed.is_empty() && trimmed != "all" {
            let f = format!("versions:{trimmed}");
            if !version_facets.contains(&f) {
                version_facets.push(f);
            }
        }
    }
    for v in &query.game_versions {
        let trimmed = v.trim();
        if !trimmed.is_empty() && trimmed != "all" {
            let f = format!("versions:{trimmed}");
            if !version_facets.contains(&f) {
                version_facets.push(f);
            }
        }
    }
    if !version_facets.is_empty() {
        facets.push(version_facets);
    }

    // Loader facets (fabric/forge/neoforge/quilt) only apply to mods and modpacks.
    // Sending them for resourcepacks/datapacks/shaders eliminates nearly all results.
    let supports_mod_loader = matches!(project_type, "mod" | "modpack");
    if supports_mod_loader {
        let mut inc_loaders: Vec<String> = Vec::new();
        if let Some(l) = &query.loader {
            let trimmed = l.trim().to_lowercase();
            if !trimmed.is_empty() && trimmed != "all" && trimmed != "vanilla" {
                let f = format!("categories:{trimmed}");
                if !inc_loaders.contains(&f) {
                    inc_loaders.push(f);
                }
            }
        }
        for l in &query.loaders {
            let trimmed = l.trim().to_lowercase();
            if !trimmed.is_empty() && trimmed != "all" && trimmed != "vanilla" {
                let f = format!("categories:{trimmed}");
                if !inc_loaders.contains(&f) {
                    inc_loaders.push(f);
                }
            }
        }
        if !inc_loaders.is_empty() {
            facets.push(inc_loaders);
        }
        for ex_l in &query.exclude_loaders {
            let trimmed = ex_l.trim().to_lowercase();
            if !trimmed.is_empty() {
                facets.push(vec![format!("categories!={trimmed}")]);
            }
        }
    }

    // Category include filters (OR-compatible single facet or AND per chip)
    let mut include_cats: Vec<String> = Vec::new();
    if let Some(c) = &query.category {
        let trimmed = c.trim().to_lowercase();
        if !trimmed.is_empty() && trimmed != "all" {
            include_cats.push(trimmed);
        }
    }
    for c in &query.categories {
        let trimmed = c.trim().to_lowercase();
        if !trimmed.is_empty() && trimmed != "all" && !include_cats.contains(&trimmed) {
            include_cats.push(trimmed);
        }
    }
    for c in include_cats {
        facets.push(vec![format!("categories:{c}")]);
    }

    // Category exclude filters
    for ex_c in &query.exclude_categories {
        let trimmed = ex_c.trim().to_lowercase();
        if !trimmed.is_empty() {
            facets.push(vec![format!("categories!={trimmed}")]);
        }
    }

    // Environment filters (client / server)
    for env in &query.environments {
        match env.to_lowercase().as_str() {
            "client" => facets.push(vec![
                "client_side:required".to_string(),
                "client_side:optional".to_string(),
            ]),
            "server" => facets.push(vec![
                "server_side:required".to_string(),
                "server_side:optional".to_string(),
            ]),
            _ => {}
        }
    }

    // Depends on (required dependency project IDs)
    for dep in &query.depends_on {
        let trimmed = dep.trim();
        if !trimmed.is_empty() {
            facets.push(vec![format!("required_dependency_project_ids:{trimmed}")]);
        }
    }

    // Project details
    if query.open_source {
        facets.push(vec!["open_source:true".to_string()]);
    }
    if query.additional_files {
        facets.push(vec!["file_types:any".to_string()]);
    }

    // Disclosure exclusions
    for disc in &query.exclude_disclosures {
        let trimmed = disc.trim().to_lowercase();
        if !trimmed.is_empty() {
            facets.push(vec![format!("disclosure_types!={trimmed}")]);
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
    let status = res.status();
    if !status.is_success() {
        let body = res.text().await.unwrap_or_default();
        anyhow::bail!("Modrinth API returned HTTP {status}: {body}");
    }
    let search_res: MrSearchResponse = res.json().await.context("parse Modrinth search result")?;

    let items: Vec<ContentItem> = search_res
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
    let has_more = offset + (items.len() as u64) < total && !items.is_empty();

    Ok(SearchPageResult {
        source: "modrinth".to_string(),
        content_type: project_type.to_string(),
        request_id: query.request_id,
        cache_key: String::new(),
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

/// Fetch normalized project type ("mod", "modpack", "resourcepack", "shader", "datapack")
pub async fn get_project_content_type(project_id: &str) -> Result<String> {
    let client = get_client();
    let url = format!("{MODRINTH_API}/project/{project_id}");
    let val = client
        .get(&url)
        .send()
        .await?
        .json::<serde_json::Value>()
        .await?;
    let pt = val
        .get("project_type")
        .and_then(|v| v.as_str())
        .unwrap_or("mod");
    Ok(pt.to_string())
}

/// Resolves required dependencies only for a chosen version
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
        if dep.dependency_type != "required" {
            continue;
        }

        let is_required = true;

        if let Some(dep_proj_id) = dep.project_id {
            // Fetch compatible versions AND parent project metadata in parallel (title + icon)
            let proj_url = format!("{MODRINTH_API}/project/{dep_proj_id}");
            let (vers_res, proj_res) = tokio::join!(
                get_project_versions(&dep_proj_id, mc_version, loader),
                client.get(&proj_url).send()
            );

            let (dep_title, dep_icon) = match proj_res {
                Ok(r) if r.status().is_success() => {
                    if let Ok(val) = r.json::<serde_json::Value>().await {
                        let t = val.get("title").and_then(|v| v.as_str()).unwrap_or("").to_string();
                        let i = val.get("icon_url").and_then(|v| v.as_str()).unwrap_or("").to_string();
                        (t, i)
                    } else {
                        (String::new(), String::new())
                    }
                }
                _ => (String::new(), String::new()),
            };

            if let Ok(dep_versions) = vers_res {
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
                            project_title: if dep_title.is_empty() { best_v.name.clone() } else { dep_title },
                            project_icon: dep_icon,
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

#[derive(Deserialize)]
struct MrProjectDetailResponse {
    id: String,
    slug: String,
    title: String,
    description: String,
    body: Option<String>,
    categories: Option<Vec<String>>,
    client_side: Option<String>,
    server_side: Option<String>,
    downloads: Option<u64>,
    followers: Option<u64>,
    icon_url: Option<String>,
    updated: Option<String>,
    game_versions: Option<Vec<String>>,
    loaders: Option<Vec<String>>,
    gallery: Option<Vec<MrGalleryItem>>,
}

#[derive(Deserialize)]
struct MrGalleryItem {
    url: String,
    title: Option<String>,
    description: Option<String>,
}

/// Fetch complete Modrinth project detail, full markdown body, gallery, and versions
pub async fn get_project_detail(project_id: &str) -> Result<ProjectDetail> {
    let client = get_client();
    let proj_url = format!("{MODRINTH_API}/project/{project_id}");
    let proj: MrProjectDetailResponse = client
        .get(&proj_url)
        .send()
        .await
        .context("fetch Modrinth project detail")?
        .json()
        .await
        .context("parse Modrinth project detail")?;

    let versions_url = format!("{MODRINTH_API}/project/{project_id}/version");
    let vers_res = client.get(&versions_url).send().await;
    let mut versions_list = Vec::new();

    if let Ok(res) = vers_res {
        if let Ok(raw_vers) = res.json::<Vec<MrVersion>>().await {
            for v in raw_vers {
                let primary_file = v.files.iter().find(|f| f.primary).or_else(|| v.files.first());
                if let Some(file) = primary_file {
                    versions_list.push(ProjectVersionItem {
                        id: v.id,
                        name: v.name,
                        version_number: v.version_number,
                        game_versions: v.game_versions,
                        loaders: v.loaders,
                        date_published: v.date_published.unwrap_or_default(),
                        changelog: v.changelog,
                        filename: file.filename.clone(),
                        download_url: file.url.clone(),
                        size_bytes: file.size,
                    });
                }
            }
        }
    }

    let gallery = proj
        .gallery
        .unwrap_or_default()
        .into_iter()
        .map(|g| GalleryItem {
            url: g.url,
            title: g.title.unwrap_or_default(),
            description: g.description.unwrap_or_default(),
        })
        .collect();

    Ok(ProjectDetail {
        id: proj.id,
        slug: proj.slug,
        title: proj.title,
        author: "".to_string(),
        description: proj.description,
        body: proj.body.unwrap_or_default(),
        icon_url: proj.icon_url.unwrap_or_default(),
        downloads: proj.downloads.unwrap_or(0),
        follows: proj.followers.unwrap_or(0),
        date_modified: proj.updated.unwrap_or_default(),
        categories: proj.categories.unwrap_or_default(),
        loaders: proj.loaders.unwrap_or_default(),
        game_versions: proj.game_versions.unwrap_or_default(),
        source: "modrinth".to_string(),
        gallery,
        versions: versions_list,
    })
}
