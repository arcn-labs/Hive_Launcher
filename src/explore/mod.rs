// SPDX-License-Identifier: GPL-3.0-or-later
//! Explore and content browsing module for Modrinth and CurseForge.

pub mod curseforge;
pub mod installer;
pub mod markdown;
pub mod modpack;
pub mod modrinth;
pub mod types;
pub mod updates;

use anyhow::Result;
use std::collections::HashMap;
use std::sync::{OnceLock, RwLock};
use std::time::{Duration, Instant};
use types::{ExploreSearchQuery, ProjectDetail, SearchPageResult, VersionFileItem};

struct CacheEntry {
    result: SearchPageResult,
    inserted_at: Instant,
}

static SEARCH_CACHE: OnceLock<RwLock<HashMap<String, CacheEntry>>> = OnceLock::new();

fn get_search_cache() -> &'static RwLock<HashMap<String, CacheEntry>> {
    SEARCH_CACHE.get_or_init(|| RwLock::new(HashMap::new()))
}

fn normalize_content_type(content_type: &str) -> &'static str {
    match content_type.to_lowercase().as_str() {
        "mod" | "mods" => "mod",
        "modpack" | "modpacks" => "modpack",
        "resourcepack" | "resourcepacks" => "resourcepack",
        "shader" | "shaders" => "shader",
        "datapack" | "datapacks" => "datapack",
        _ => "mod",
    }
}

fn effective_loader<'a>(content_type: &str, loader: Option<&'a str>) -> &'a str {
    if !matches!(content_type, "mod" | "modpack") {
        return "";
    }
    match loader {
        Some(l) if !l.is_empty() && l != "all" && l != "vanilla" => l,
        _ => "",
    }
}

fn sorted_joined(items: &[String]) -> String {
    let mut v: Vec<String> = items
        .iter()
        .map(|s| s.trim().to_lowercase())
        .filter(|s| !s.is_empty())
        .collect();
    v.sort();
    v.dedup();
    v.join(",")
}

fn build_cache_key(query: &ExploreSearchQuery) -> String {
    let ct = normalize_content_type(&query.content_type);
    let ldr = if matches!(ct, "mod" | "modpack") {
        let mut inc_loaders: Vec<String> = query.loaders.clone();
        if let Some(l) = query.loader.as_deref() {
            let eff = effective_loader(ct, Some(l));
            if !eff.is_empty() {
                inc_loaders.push(eff.to_string());
            }
        }
        sorted_joined(&inc_loaders)
    } else {
        String::new()
    };
    let ex_ldr = if matches!(ct, "mod" | "modpack") {
        sorted_joined(&query.exclude_loaders)
    } else {
        String::new()
    };
    let mut vers = query.game_versions.clone();
    if let Some(v) = query
        .game_version
        .as_deref()
        .filter(|v| !v.is_empty() && *v != "all")
    {
        vers.push(v.to_string());
    }
    let ver = sorted_joined(&vers);
    let mut inc_cats = query.categories.clone();
    if let Some(c) = query.category.as_deref().filter(|c| !c.is_empty() && *c != "all") {
        inc_cats.push(c.to_string());
    }
    let cat = sorted_joined(&inc_cats);
    let ex_cat = sorted_joined(&query.exclude_categories);
    let envs = sorted_joined(&query.environments);
    let deps = sorted_joined(&query.depends_on);
    let discs = sorted_joined(&query.exclude_disclosures);
    format!(
        "{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}",
        query.source.to_lowercase(),
        ct,
        query.query.trim().to_lowercase(),
        query.sort.to_lowercase(),
        query.page,
        query.page_size,
        ver,
        ldr,
        ex_ldr,
        cat,
        ex_cat,
        envs,
        deps,
        if query.open_source { "1" } else { "0" },
        if query.additional_files { "1" } else { "0" },
        discs,
    )
}

fn spawn_prefetch(mut alt_query: ExploreSearchQuery) {
    let alt_key = build_cache_key(&alt_query);
    tokio::spawn(async move {
        let is_fresh = {
            let cache = get_search_cache().read().unwrap_or_else(|e| e.into_inner());
            cache
                .get(&alt_key)
                .map(|e| e.inserted_at.elapsed() < Duration::from_secs(300))
                .unwrap_or(false)
        };
        if is_fresh {
            return;
        }
        alt_query.request_id = 0;
        let res = match alt_query.source.to_lowercase().as_str() {
            "curseforge" => curseforge::search(&alt_query).await,
            _ => modrinth::search(&alt_query).await,
        };
        if let Ok(mut alt_res) = res {
            alt_res.cache_key = alt_key.clone();
            if let Ok(mut cache) = get_search_cache().write() {
                if cache.len() > 300 {
                    cache.retain(|_, v| v.inserted_at.elapsed() < Duration::from_secs(300));
                }
                cache.insert(
                    alt_key,
                    CacheEntry {
                        result: alt_res,
                        inserted_at: Instant::now(),
                    },
                );
            }
        }
    });
}

/// Search either Modrinth or CurseForge based on the query parameter
pub async fn search_content(query: ExploreSearchQuery) -> Result<SearchPageResult> {
    let normalized_ct = normalize_content_type(&query.content_type).to_string();
    let cache_key = build_cache_key(&query);

    let cached_opt = {
        let cache = get_search_cache().read().unwrap_or_else(|e| e.into_inner());
        if let Some(entry) = cache.get(&cache_key) {
            if entry.inserted_at.elapsed() < Duration::from_secs(300) {
                Some(entry.result.clone())
            } else {
                None
            }
        } else {
            None
        }
    };

    let mut result = match cached_opt {
        Some(res) => res,
        None => {
            let fetched = match query.source.to_lowercase().as_str() {
                "curseforge" => curseforge::search(&query).await?,
                _ => modrinth::search(&query).await?,
            };

            if let Ok(mut cache) = get_search_cache().write() {
                if cache.len() > 300 {
                    cache.retain(|_, v| v.inserted_at.elapsed() < Duration::from_secs(300));
                }
                cache.insert(
                    cache_key.clone(),
                    CacheEntry {
                        result: fetched.clone(),
                        inserted_at: Instant::now(),
                    },
                );
            }

            // Background pre-fetch for fast switching on initial page-1 browse
            if query.page == 1 && query.query.trim().is_empty() {
                let other_source = if query.source.eq_ignore_ascii_case("modrinth") {
                    "curseforge"
                } else {
                    "modrinth"
                };
                // Prefetch the opposite platform for the current content type
                let mut alt_source_query = query.clone();
                alt_source_query.source = other_source.to_string();
                spawn_prefetch(alt_source_query);

                // Prefetch sibling content types for the active platform
                for ct in ["mod", "resourcepack", "datapack", "shader", "modpack"] {
                    if ct != normalized_ct {
                        let mut sibling = query.clone();
                        sibling.content_type = ct.to_string();
                        if !matches!(ct, "mod" | "modpack") {
                            sibling.loader = None;
                        }
                        spawn_prefetch(sibling);
                    }
                }
            }

            fetched
        }
    };

    // Always stamp exact metadata so QML never associates a response with the wrong tab/source
    result.content_type = normalized_ct.clone();
    result.request_id = query.request_id;
    result.cache_key = cache_key;

    // If target instance provided, check installed state for items
    if let Some(inst_id) = &query.instance_id {
        if !inst_id.is_empty() {
            let target_dir = installer::get_target_dir(inst_id, &normalized_ct);
            if let Ok(mut entries) = tokio::fs::read_dir(&target_dir).await {
                let mut installed_names = Vec::new();
                while let Ok(Some(entry)) = entries.next_entry().await {
                    let name = entry.file_name().to_string_lossy().to_lowercase();
                    installed_names.push(name);
                }

                for item in &mut result.items {
                    let slug_lower = item.slug.to_lowercase();
                    let title_lower = item.title.to_lowercase();
                    item.is_installed = installed_names.iter().any(|f| {
                        f.contains(&slug_lower) || f.contains(&title_lower)
                    });
                }
            }
        }
    }

    Ok(result)
}

/// Fetch best version for a project given game version and loader
pub async fn get_best_version(
    source: &str,
    project_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
    content_type: &str,
) -> Result<Option<VersionFileItem>> {
    let norm_ct = normalize_content_type(content_type);
    // For mods/modpacks use requested mod loader; for Modrinth datapacks request the "datapack"
    // loader so we get the .zip datapack instead of a Fabric/Forge .jar; skip loader for shaders/resourcepacks.
    let eff_loader = if matches!(norm_ct, "mod" | "modpack") {
        loader
    } else if norm_ct == "datapack" && source.eq_ignore_ascii_case("modrinth") {
        Some("datapack")
    } else {
        None
    };

    match source.to_lowercase().as_str() {
        "curseforge" => {
            let mut files = curseforge::get_project_versions(project_id, mc_version, eff_loader).await?;
            if files.is_empty() && !matches!(norm_ct, "mod" | "modpack") {
                files = curseforge::get_project_versions(project_id, None, None).await?;
            }
            if let Some(best) = files.first() {
                Ok(Some(VersionFileItem {
                    id: best.id.to_string(),
                    project_id: project_id.to_string(),
                    project_title: best.display_name.clone(),
                    project_icon: String::new(),
                    name: best.display_name.clone(),
                    version_number: best.file_name.clone(),
                    filename: best.file_name.clone(),
                    download_url: best.download_url.clone().unwrap_or_default(),
                    size_bytes: best.file_length,
                    content_type: norm_ct.to_string(),
                    source: "curseforge".to_string(),
                    is_dependency: false,
                    required: true,
                    is_installed: false,
                }))
            } else {
                Ok(None)
            }
        }
        _ => {
            let mut versions = modrinth::get_project_versions(project_id, mc_version, eff_loader).await?;
            if versions.is_empty() && norm_ct == "datapack" {
                // Retry datapack without mc_version first, then without loader if still empty
                versions = modrinth::get_project_versions(project_id, None, Some("datapack")).await?;
                if versions.is_empty() {
                    versions = modrinth::get_project_versions(project_id, mc_version, None).await?;
                }
            } else if versions.is_empty() && !matches!(norm_ct, "mod" | "modpack") {
                versions = modrinth::get_project_versions(project_id, None, None).await?;
            }
            if let Some(best) = versions.first() {
                let file = best
                    .files
                    .iter()
                    .find(|f| f.primary)
                    .or_else(|| best.files.first());

                if let Some(f) = file {
                    Ok(Some(VersionFileItem {
                        id: best.id.clone(),
                        project_id: project_id.to_string(),
                        project_title: best.name.clone(),
                        project_icon: String::new(),
                        name: best.name.clone(),
                        version_number: best.version_number.clone(),
                        filename: f.filename.clone(),
                        download_url: f.url.clone(),
                        size_bytes: f.size,
                        content_type: norm_ct.to_string(),
                        source: "modrinth".to_string(),
                        is_dependency: false,
                        required: true,
                        is_installed: false,
                    }))
                } else {
                    Ok(None)
                }
            } else {
                Ok(None)
            }
        }
    }
}

/// Detect a project's normalized content type from its API metadata.
async fn detect_project_content_type(source: &str, project_id: &str) -> String {
    match source.to_lowercase().as_str() {
        "curseforge" => {
            if let Ok(ct) = curseforge::get_project_content_type(project_id).await {
                return normalize_content_type(&ct).to_string();
            }
        }
        _ => {
            if let Ok(ct) = modrinth::get_project_content_type(project_id).await {
                return normalize_content_type(&ct).to_string();
            }
        }
    }
    "mod".to_string()
}

/// Resolves required dependencies for a project / version (never downloads optional ones)
pub async fn resolve_dependencies(
    source: &str,
    project_id: &str,
    version_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
    content_type_hint: Option<&str>,
) -> Result<Vec<VersionFileItem>> {
    let mut resolved = Vec::new();
    // Respect explicit content type hint (crucial for Modrinth datapacks whose project_type is "mod")
    let detected_ct = match content_type_hint.map(str::trim).filter(|s| !s.is_empty()) {
        Some(hint) => normalize_content_type(hint).to_string(),
        None => detect_project_content_type(source, project_id).await,
    };
    let eff_loader = if matches!(detected_ct.as_str(), "mod" | "modpack") {
        loader
    } else if detected_ct == "datapack" && source.eq_ignore_ascii_case("modrinth") {
        Some("datapack")
    } else {
        None
    };

    // 1. Get primary file item using the actual detected content type
    let primary_opt =
        get_best_version(source, project_id, mc_version, eff_loader, &detected_ct).await?;
    let actual_ver_id = if !version_id.is_empty() {
        version_id.to_string()
    } else if let Some(ref p) = primary_opt {
        p.id.clone()
    } else {
        String::new()
    };

    if let Some(mut p) = primary_opt {
        p.is_dependency = false;
        p.required = true;
        resolved.push(p);
    }

    if !actual_ver_id.is_empty() && matches!(detected_ct.as_str(), "mod" | "modpack") {
        let deps_res = match source.to_lowercase().as_str() {
            "curseforge" => {
                curseforge::resolve_dependencies(project_id, &actual_ver_id, mc_version, eff_loader)
                    .await
            }
            _ => modrinth::resolve_dependencies(&actual_ver_id, mc_version, eff_loader).await,
        };
        if let Ok(mut deps) = deps_res {
            for d in &mut deps {
                d.is_dependency = true;
            }
            resolved.append(&mut deps);
        }
    }

    Ok(resolved)
}

/// Fetch complete project detail (markdown description, screenshots gallery, and version files)
pub async fn get_project_detail(source: &str, project_id: &str) -> Result<ProjectDetail> {
    match source.to_lowercase().as_str() {
        "curseforge" => {
            let mut detail = curseforge::get_project_detail(project_id).await?;
            detail.body = markdown::render_markdown_to_html(&detail.body);
            Ok(detail)
        }
        _ => {
            let mut detail = modrinth::get_project_detail(project_id).await?;
            detail.body = markdown::render_markdown_to_html(&detail.body);
            Ok(detail)
        }
    }
}
