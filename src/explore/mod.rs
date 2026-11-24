// SPDX-License-Identifier: GPL-3.0-or-later
//! Explore and content browsing module for Modrinth and CurseForge.

pub mod curseforge;
pub mod installer;
pub mod modrinth;
pub mod types;

use anyhow::Result;
use types::{ExploreSearchQuery, SearchPageResult, VersionFileItem};

/// Search either Modrinth or CurseForge based on the query parameter
pub async fn search_content(query: ExploreSearchQuery) -> Result<SearchPageResult> {
    let mut result = match query.source.to_lowercase().as_str() {
        "curseforge" => curseforge::search(&query).await?,
        _ => modrinth::search(&query).await?,
    };

    // If target instance provided, check installed state for items
    if let Some(inst_id) = &query.instance_id {
        if !inst_id.is_empty() {
            let target_dir = installer::get_target_dir(inst_id, &query.content_type);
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
    match source.to_lowercase().as_str() {
        "curseforge" => {
            let files = curseforge::get_project_versions(project_id, mc_version, loader).await?;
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
                    content_type: content_type.to_string(),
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
            let versions = modrinth::get_project_versions(project_id, mc_version, loader).await?;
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
                        content_type: content_type.to_string(),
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

/// Resolves dependencies for a project / version
pub async fn resolve_dependencies(
    source: &str,
    project_id: &str,
    version_id: &str,
    mc_version: Option<&str>,
    loader: Option<&str>,
) -> Result<Vec<VersionFileItem>> {
    let mut resolved = Vec::new();

    // 1. Get primary file item
    let primary_opt = get_best_version(source, project_id, mc_version, loader, "mod").await?;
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

    if !actual_ver_id.is_empty() {
        let deps_res = match source.to_lowercase().as_str() {
            "curseforge" => {
                curseforge::resolve_dependencies(project_id, &actual_ver_id, mc_version, loader).await
            }
            _ => {
                modrinth::resolve_dependencies(&actual_ver_id, mc_version, loader).await
            }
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
