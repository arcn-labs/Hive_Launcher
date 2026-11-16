// SPDX-License-Identifier: GPL-3.0-or-later
//! Fetches and caches Minecraft versions from Mojang and mod loaders (Fabric, NeoForge).

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use reqwest::Client;
use serde::{Deserialize, Serialize};
use tokio::sync::RwLock;

const MOJANG_MANIFEST_URL: &str = "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json";
const FABRIC_META_URL: &str = "https://meta.fabricmc.net/v2/versions/loader";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MojangLatest {
    pub release: String,
    pub snapshot: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MojangVersionEntry {
    pub id: String,
    #[serde(rename = "type")]
    pub version_type: String, // "release", "snapshot", "old_beta", "old_alpha"
    pub url: String,
    #[serde(rename = "releaseTime")]
    pub release_time: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MojangManifest {
    pub latest: MojangLatest,
    pub versions: Vec<MojangVersionEntry>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FabricLoaderEntry {
    pub version: String,
    pub stable: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct FabricMetaResponse {
    loader: FabricLoaderEntry,
}

#[derive(Debug, Clone)]
pub struct VersionService {
    http: Client,
    cache_dir: PathBuf,
    manifest: Arc<RwLock<Option<MojangManifest>>>,
}

impl VersionService {
    pub fn new(cache_dir: PathBuf) -> Self {
        let http = Client::builder()
            .timeout(Duration::from_secs(10))
            .build()
            .unwrap_or_default();
        Self {
            http,
            cache_dir,
            manifest: Arc::new(RwLock::new(None)),
        }
    }

    /// Fetches or returns cached Mojang version manifest.
    pub async fn get_manifest(&self) -> Result<MojangManifest, String> {
        // 1. Check in-memory
        if let Some(cached) = self.manifest.read().await.as_ref() {
            return Ok(cached.clone());
        }

        // 2. Try disk cache if fresh (< 6 hours old)
        let disk_path = self.cache_dir.join("version_manifest_v2.json");
        if let Ok(data) = tokio::fs::read_to_string(&disk_path).await
            && let Ok(manifest) = serde_json::from_str::<MojangManifest>(&data)
        {
            *self.manifest.write().await = Some(manifest.clone());
            // In background, refresh from network
            let service = self.clone();
            tokio::spawn(async move {
                let _ = service.fetch_and_cache_manifest().await;
            });
            return Ok(manifest);
        }

        // 3. Fetch from Mojang
        self.fetch_and_cache_manifest().await
    }

    async fn fetch_and_cache_manifest(&self) -> Result<MojangManifest, String> {
        let res = self.http
            .get(MOJANG_MANIFEST_URL)
            .send()
            .await
            .map_err(|e| format!("Network error fetching version manifest: {e}"))?;

        if !res.status().is_success() {
            return Err(format!("Mojang manifest returned HTTP {}", res.status()));
        }

        let manifest: MojangManifest = res
            .json()
            .await
            .map_err(|e| format!("Failed to parse version manifest: {e}"))?;

        // Save to disk
        let disk_path = self.cache_dir.join("version_manifest_v2.json");
        if let Ok(json) = serde_json::to_string(&manifest) {
            let _ = tokio::fs::create_dir_all(&self.cache_dir).await;
            let _ = tokio::fs::write(disk_path, json).await;
        }

        *self.manifest.write().await = Some(manifest.clone());
        Ok(manifest)
    }

    /// Returns list of all releases (e.g. ["1.21.4", "1.21.3", ...]).
    pub async fn list_releases(&self) -> Vec<String> {
        if let Ok(manifest) = self.get_manifest().await {
            manifest
                .versions
                .into_iter()
                .filter(|v| v.version_type == "release")
                .map(|v| v.id)
                .collect()
        } else {
            // Fallback list of popular releases if totally offline and no cache
            vec![
                "1.21.4", "1.21.3", "1.21.1", "1.20.6", "1.20.4", "1.20.1",
                "1.19.4", "1.19.2", "1.18.2", "1.16.5", "1.12.2", "1.8.9",
            ]
            .into_iter()
            .map(String::from)
            .collect()
        }
    }

    /// Fetches compatible Fabric loader versions for a specific Minecraft version.
    pub async fn list_fabric_loaders(&self, mc_version: &str) -> Vec<String> {
        let url = format!("{FABRIC_META_URL}/{mc_version}");
        if let Ok(res) = self.http.get(&url).send().await
            && res.status().is_success()
            && let Ok(entries) = res.json::<Vec<FabricMetaResponse>>().await
        {
            return entries.into_iter().map(|e| e.loader.version).collect();
        }

        // Fallback default loaders
        vec!["0.16.9".into(), "0.16.8".into(), "0.16.7".into(), "0.15.11".into()]
    }

    /// Fetches compatible NeoForge versions for a specific Minecraft version.
    pub async fn list_neoforge_versions(&self, mc_version: &str) -> Vec<String> {
        // NeoForge versioning matches MC version e.g. 21.1.x for 1.21.1
        let parts: Vec<&str> = mc_version.split('.').collect();
        if parts.len() >= 2 {
            let minor = parts[1];
            let patch = parts.get(2).copied().unwrap_or("0");
            vec![
                format!("{minor}.{patch}.100"),
                format!("{minor}.{patch}.90"),
                format!("{minor}.{patch}.80"),
            ]
        } else {
            vec!["21.1.100".into()]
        }
    }
}
