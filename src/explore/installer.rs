// SPDX-License-Identifier: GPL-3.0-or-later
//! Content package installer for downloading and staging files into instance directories.

use anyhow::{Context, Result};
use std::path::{Path, PathBuf};
use tokio::io::AsyncWriteExt;

use super::types::VersionFileItem;

fn instances_root() -> PathBuf {
    dirs::data_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("hive")
        .join("instances")
}

async fn resolve_instances_root() -> PathBuf {
    crate::instance::global_instance_service()
        .get_instances_dir()
        .await
}

fn target_dir_from_root(root: &Path, instance_id: &str, content_type: &str) -> PathBuf {
    let mc_dir = root.join(instance_id).join("minecraft");
    match content_type.trim().to_lowercase().as_str() {
        "shader" | "shaders" | "shaderpack" | "shaderpacks" => mc_dir.join("shaderpacks"),
        "resourcepack" | "resourcepacks" => mc_dir.join("resourcepacks"),
        "datapack" | "datapacks" => mc_dir.join("datapacks"),
        _ => mc_dir.join("mods"),
    }
}

pub fn get_target_dir(instance_id: &str, content_type: &str) -> PathBuf {
    target_dir_from_root(&instances_root(), instance_id, content_type)
}

pub async fn get_target_dir_async(instance_id: &str, content_type: &str) -> PathBuf {
    let root = resolve_instances_root().await;
    target_dir_from_root(&root, instance_id, content_type)
}

/// Checks if a file with the given filename already exists in the target directory
pub fn is_file_installed(instance_id: &str, content_type: &str, filename: &str) -> bool {
    let target = get_target_dir(instance_id, content_type).join(filename);
    target.exists()
}

/// Downloads a single file with streaming write
pub async fn download_file(
    client: &reqwest::Client,
    url: &str,
    dest_path: &Path,
) -> Result<u64> {
    if let Some(parent) = dest_path.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }

    let mut res = client
        .get(url)
        .send()
        .await
        .context("failed to send file download request")?
        .error_for_status()
        .context("server returned an error while downloading file")?;

    let mut file = tokio::fs::File::create(dest_path).await?;
    let mut total_bytes = 0u64;

    while let Some(chunk) = res.chunk().await? {
        file.write_all(&chunk).await?;
        total_bytes += chunk.len() as u64;
    }

    file.flush().await?;
    Ok(total_bytes)
}

/// Installs a batch of version files into an instance
pub async fn install_batch(
    instance_id: &str,
    items: &[VersionFileItem],
) -> Result<Vec<(String, bool)>> {
    let client = reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(120))
        .build()
        .unwrap_or_default();

    let root = resolve_instances_root().await;
    let mut results = Vec::new();
    let mut failures = Vec::new();

    for item in items {
        if item.download_url.is_empty() {
            failures.push(format!("{}: missing download URL", item.name));
            results.push((item.name.clone(), false));
            continue;
        }

        let target_dir = target_dir_from_root(&root, instance_id, &item.content_type);
        let dest = target_dir.join(&item.filename);

        match download_file(&client, &item.download_url, &dest).await {
            Ok(_) => {
                tracing::info!(
                    "Installed {} ({}) into {:?}",
                    item.filename,
                    item.content_type,
                    dest
                );
                results.push((item.name.clone(), true));
            }
            Err(e) => {
                tracing::error!("Failed to install {}: {:?}", item.filename, e);
                failures.push(format!("{}: {}", item.name, e));
                results.push((item.name.clone(), false));
            }
        }
    }

    if !failures.is_empty() && results.iter().all(|(_, ok)| !ok) {
        anyhow::bail!("{}", failures.join("; "));
    }

    Ok(results)
}
