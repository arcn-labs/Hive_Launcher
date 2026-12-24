// SPDX-License-Identifier: GPL-3.0-or-later
//! Hash-based (SHA-512) mod update checker and version switcher via Modrinth API.

use anyhow::{Context, Result};
use reqwest::header::{HeaderMap, HeaderValue, USER_AGENT};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha512};
use std::collections::HashMap;
use std::io::Read;
use std::path::Path;
use std::time::Duration;

use crate::explore::modrinth;
use crate::instance::global_instance_service;

const MODRINTH_API: &str = "https://api.modrinth.com/v2";

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ModUpdateInfo {
    pub filename: String,
    pub project_id: String,
    pub current_version_id: String,
    pub latest_version_id: String,
    pub latest_version_number: String,
    pub latest_filename: String,
    pub download_url: String,
    pub size_bytes: u64,
}

#[derive(Deserialize)]
struct MrUpdateVersion {
    id: String,
    project_id: String,
    version_number: String,
    files: Vec<MrUpdateFile>,
}

#[derive(Deserialize)]
struct MrUpdateFile {
    url: String,
    filename: String,
    primary: bool,
    size: u64,
}

fn http_client() -> reqwest::Client {
    let mut headers = HeaderMap::new();
    headers.insert(
        USER_AGENT,
        HeaderValue::from_static("ARC/Nectar-Minecraft-Launcher/0.1.0"),
    );
    reqwest::Client::builder()
        .default_headers(headers)
        .timeout(Duration::from_secs(20))
        .build()
        .unwrap_or_default()
}

fn sha512_hex(path: &Path) -> Result<String> {
    let mut file = std::fs::File::open(path)?;
    let mut hasher = Sha512::new();
    let mut buf = [0u8; 8192];
    loop {
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    let digest = hasher.finalize();
    let mut out = String::with_capacity(digest.len() * 2);
    for byte in digest {
        out.push_str(&format!("{byte:02x}"));
    }
    Ok(out)
}

/// Check all installed mods in an instance for newer compatible Modrinth versions using SHA-512.
pub async fn check_instance_updates(
    instance_id: &str,
    mc_version: &str,
    loader: &str,
) -> Result<Vec<ModUpdateInfo>> {
    let inst = global_instance_service()
        .get_instance(instance_id)
        .await
        .context("instance not found")?;
    let mods_dir = Path::new(inst.game_dir.as_deref().unwrap_or_default())
        .join("minecraft")
        .join("mods");

    if !mods_dir.is_dir() {
        return Ok(Vec::new());
    }

    let mut hash_to_file: HashMap<String, String> = HashMap::new();
    let Ok(mut entries) = tokio::fs::read_dir(&mods_dir).await else {
        return Ok(Vec::new());
    };
    while let Ok(Some(entry)) = entries.next_entry().await {
        let p = entry.path();
        if !p.is_file() {
            continue;
        }
        let fname = entry.file_name().to_string_lossy().to_string();
        if !fname.ends_with(".jar") && !fname.ends_with(".jar.disabled") {
            continue;
        }
        if let Ok(h) = sha512_hex(&p) {
            hash_to_file.insert(h, fname);
        }
    }

    if hash_to_file.is_empty() {
        return Ok(Vec::new());
    }

    let hashes: Vec<String> = hash_to_file.keys().cloned().collect();
    let loader_norm = loader.to_lowercase();
    let loaders: Vec<String> = if loader_norm == "vanilla" || loader_norm.is_empty() {
        Vec::new()
    } else {
        vec![loader_norm]
    };

    let body = serde_json::json!({
        "hashes": hashes,
        "algorithm": "sha512",
        "loaders": loaders,
        "game_versions": if mc_version.is_empty() { Vec::<String>::new() } else { vec![mc_version.to_string()] },
    });

    let client = http_client();
    let res = client
        .post(format!("{MODRINTH_API}/version_files/update"))
        .json(&body)
        .send()
        .await
        .context("failed to reach Modrinth update API")?;

    if !res.status().is_success() {
        anyhow::bail!("Modrinth update API returned HTTP {}", res.status());
    }

    let map: HashMap<String, MrUpdateVersion> = res.json().await.unwrap_or_default();
    let mut updates = Vec::new();

    for (hash, latest) in map {
        let Some(old_filename) = hash_to_file.get(&hash) else {
            continue;
        };
        let Some(file) = latest
            .files
            .iter()
            .find(|f| f.primary)
            .or_else(|| latest.files.first())
        else {
            continue;
        };
        if &file.filename == old_filename {
            continue;
        }
        updates.push(ModUpdateInfo {
            filename: old_filename.clone(),
            project_id: latest.project_id,
            current_version_id: hash,
            latest_version_id: latest.id,
            latest_version_number: latest.version_number,
            latest_filename: file.filename.clone(),
            download_url: file.url.clone(),
            size_bytes: file.size,
        });
    }

    updates.sort_by(|a, b| a.filename.to_lowercase().cmp(&b.filename.to_lowercase()));
    Ok(updates)
}

/// Swap an installed mod file with a newer or different version from Modrinth.
pub async fn apply_mod_update(
    instance_id: &str,
    old_filename: &str,
    download_url: &str,
    new_filename: &str,
) -> Result<()> {
    let inst = global_instance_service()
        .get_instance(instance_id)
        .await
        .context("instance not found")?;
    let mods_dir = Path::new(inst.game_dir.as_deref().unwrap_or_default())
        .join("minecraft")
        .join("mods");

    let client = http_client();
    let res = client.get(download_url).send().await?;
    if !res.status().is_success() {
        anyhow::bail!("Download returned HTTP {}", res.status());
    }
    let bytes = res.bytes().await?;
    let new_path = mods_dir.join(new_filename);
    tokio::fs::write(&new_path, bytes).await?;

    if old_filename != new_filename {
        let old_path = mods_dir.join(old_filename);
        let _ = tokio::fs::remove_file(old_path).await;
    }
    Ok(())
}

/// Resolve a mod's compatible versions for the in-instance Version Switcher.
pub async fn list_compatible_versions_by_hash(
    instance_id: &str,
    filename: &str,
    mc_version: &str,
    loader: &str,
) -> Result<Vec<crate::explore::types::ProjectVersionItem>> {
    let inst = global_instance_service()
        .get_instance(instance_id)
        .await
        .context("instance not found")?;
    let path = Path::new(inst.game_dir.as_deref().unwrap_or_default())
        .join("minecraft")
        .join("mods")
        .join(filename);
    let hash = sha512_hex(&path)?;

    let client = http_client();
    let res = client
        .get(format!("{MODRINTH_API}/version_file/{hash}?algorithm=sha512"))
        .send()
        .await?;
    if !res.status().is_success() {
        anyhow::bail!("Project not found on Modrinth");
    }
    let val: serde_json::Value = res.json().await?;
    let project_id = val
        .get("project_id")
        .and_then(|v| v.as_str())
        .context("missing project_id")?;

    let vers = modrinth::get_project_versions(
        project_id,
        if mc_version.is_empty() { None } else { Some(mc_version) },
        if loader.is_empty() || loader == "vanilla" { None } else { Some(loader) },
    )
    .await?;

    let out = vers
        .into_iter()
        .filter_map(|v| {
            let f = v.files.iter().find(|f| f.primary).or_else(|| v.files.first())?;
            Some(crate::explore::types::ProjectVersionItem {
                id: v.id,
                name: v.name,
                version_number: v.version_number,
                game_versions: v.game_versions,
                loaders: v.loaders,
                date_published: v.date_published.unwrap_or_default(),
                changelog: v.changelog,
                filename: f.filename.clone(),
                download_url: f.url.clone(),
                size_bytes: f.size,
            })
        })
        .collect();
    Ok(out)
}
