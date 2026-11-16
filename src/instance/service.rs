// SPDX-License-Identifier: GPL-3.0-or-later
//! Manages instances on the local filesystem.

use std::path::PathBuf;
use std::sync::Arc;
use tokio::sync::RwLock;

use chrono::Utc;

use super::data::{CreateInstanceParams, InstanceData, LoaderType};
use super::icon::{load_symbol_bytes, random_icon_config, render_generated_icon};
use super::version::VersionService;

#[derive(Clone)]
pub struct InstanceService {
    instances_dir: Arc<RwLock<PathBuf>>,
    versions: VersionService,
}

impl InstanceService {
    pub fn new(instances_dir: PathBuf, cache_dir: PathBuf) -> Self {
        Self {
            instances_dir: Arc::new(RwLock::new(instances_dir)),
            versions: VersionService::new(cache_dir),
        }
    }

    pub fn versions(&self) -> &VersionService {
        &self.versions
    }

    pub async fn set_instances_dir(&self, dir: PathBuf) {
        *self.instances_dir.write().await = dir;
    }

    pub async fn get_instances_dir(&self) -> PathBuf {
        self.instances_dir.read().await.clone()
    }

    /// Lists all valid instances found in the instances directory.
    pub async fn list_instances(&self) -> Vec<InstanceData> {
        let root = self.get_instances_dir().await;
        let mut instances = Vec::new();

        let Ok(mut entries) = tokio::fs::read_dir(&root).await else {
            return instances;
        };

        while let Ok(Some(entry)) = entries.next_entry().await {
            let path = entry.path();
            if !path.is_dir() {
                continue;
            }

            let manifest_path = path.join("instance.json");
            if let Ok(content) = tokio::fs::read_to_string(&manifest_path).await
                && let Ok(mut data) = serde_json::from_str::<InstanceData>(&content)
            {
                let icon_file = path.join("icon.png");
                if icon_file.exists() {
                    data.icon_path = Some(icon_file.to_string_lossy().to_string());
                }
                instances.push(data);
            }
        }

        // Sort by last_played descending, then created_at descending
        instances.sort_by(|a, b| {
            b.last_played
                .cmp(&a.last_played)
                .then_with(|| b.created_at.cmp(&a.created_at))
        });

        instances
    }

    /// Returns a single instance by its ID.
    pub async fn get_instance(&self, id: &str) -> Option<InstanceData> {
        let root = self.get_instances_dir().await;
        let path = root.join(id).join("instance.json");
        let content = tokio::fs::read_to_string(&path).await.ok()?;
        let mut data = serde_json::from_str::<InstanceData>(&content).ok()?;
        let icon_file = root.join(id).join("icon.png");
        if icon_file.exists() {
            data.icon_path = Some(icon_file.to_string_lossy().to_string());
        }
        Some(data)
    }

    /// Creates a brand new instance on disk.
    pub async fn create_instance(&self, params: CreateInstanceParams) -> Result<InstanceData, String> {
        let root = self.get_instances_dir().await;
        tokio::fs::create_dir_all(&root)
            .await
            .map_err(|e| format!("Failed to create instances directory: {e}"))?;

        // Generate folder slug
        let base_slug = slugify(&params.name);
        let mut id = base_slug.clone();
        let mut counter = 1;
        while root.join(&id).exists() {
            counter += 1;
            id = format!("{base_slug}-{counter}");
        }

        let instance_dir = root.join(&id);
        let mc_dir = instance_dir.join("minecraft");
        tokio::fs::create_dir_all(&mc_dir)
            .await
            .map_err(|e| format!("Failed to create instance directory: {e}"))?;

        // Icon configuration
        let icon_config = params.icon_config.unwrap_or_else(|| {
            random_icon_config(Some(params.loader.as_str()))
        });

        // Render 256x256 icon
        let symbol_bytes = load_symbol_bytes(&icon_config.symbol).unwrap_or_default();
        if let Ok(icon_png) = render_generated_icon(&icon_config, &symbol_bytes) {
            let icon_dest = instance_dir.join("icon.png");
            let _ = tokio::fs::write(&icon_dest, icon_png).await;
        }

        let now = Utc::now();
        let instance = InstanceData {
            id: id.clone(),
            name: params.name,
            mc_version: params.mc_version,
            loader: params.loader,
            loader_version: params.loader_version,
            icon_config: Some(icon_config),
            icon_path: Some(instance_dir.join("icon.png").to_string_lossy().to_string()),
            java_path: None,
            ram_mb: params.ram_mb,
            jvm_args: None,
            created_at: now,
            last_played: None,
            playtime_secs: 0,
        };

        // Write instance.json
        let json_str = serde_json::to_string_pretty(&instance)
            .map_err(|e| format!("Failed to serialize instance: {e}"))?;
        let manifest_dest = instance_dir.join("instance.json");
        tokio::fs::write(&manifest_dest, json_str)
            .await
            .map_err(|e| format!("Failed to write instance.json: {e}"))?;

        tracing::info!(id = %id, name = %instance.name, "Created new Minecraft instance");
        Ok(instance)
    }

    /// Deletes an instance folder completely.
    pub async fn delete_instance(&self, id: &str) -> Result<(), String> {
        let root = self.get_instances_dir().await;
        let instance_dir = root.join(id);
        if !instance_dir.exists() {
            return Err("Instance not found".into());
        }

        tokio::fs::remove_dir_all(&instance_dir)
            .await
            .map_err(|e| format!("Failed to delete instance folder: {e}"))?;

        tracing::info!(id = %id, "Deleted Minecraft instance");
        Ok(())
    }

    /// Updates instance properties and regenerates icon if modified.
    pub async fn update_instance_icon(
        &self,
        id: &str,
        icon_config: super::icon::IconConfig,
    ) -> Result<InstanceData, String> {
        let mut instance = self.get_instance(id).await.ok_or("Instance not found")?;
        let root = self.get_instances_dir().await;
        let instance_dir = root.join(id);

        let symbol_bytes = load_symbol_bytes(&icon_config.symbol).unwrap_or_default();
        if let Ok(icon_png) = render_generated_icon(&icon_config, &symbol_bytes) {
            let icon_dest = instance_dir.join("icon.png");
            let _ = tokio::fs::write(&icon_dest, icon_png).await;
            instance.icon_path = Some(icon_dest.to_string_lossy().to_string());
        }

        instance.icon_config = Some(icon_config);
        let json_str = serde_json::to_string_pretty(&instance)
            .map_err(|e| format!("Failed to serialize instance: {e}"))?;
        let _ = tokio::fs::write(instance_dir.join("instance.json"), json_str).await;

        Ok(instance)
    }

    /// Formats all instances as a JSON string for QML ListModel.
    pub async fn instances_json(&self) -> String {
        let list = self.list_instances().await;
        serde_json::to_string(&list).unwrap_or_else(|_| "[]".into())
    }
}

fn slugify(text: &str) -> String {
    let mut slug = String::new();
    for ch in text.chars() {
        if ch.is_alphanumeric() {
            slug.push(ch.to_ascii_lowercase());
        } else if (ch == ' ' || ch == '-' || ch == '_') && !slug.ends_with('-') && !slug.is_empty() {
            slug.push('-');
        }
    }
    let trimmed = slug.trim_end_matches('-').to_string();
    if trimmed.is_empty() {
        "instance".to_string()
    } else {
        trimmed
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn test_create_and_delete_instance() {
        let tmp = std::env::temp_dir().join(format!("nectar_test_{}", uuid::Uuid::new_v4()));
        let instances_dir = tmp.join("instances");
        let cache_dir = tmp.join("cache");
        let service = InstanceService::new(instances_dir, cache_dir);

        let params = CreateInstanceParams {
            name: "Test Instance".into(),
            mc_version: "1.21.4".into(),
            loader: LoaderType::Fabric,
            loader_version: Some("0.16.9".into()),
            icon_config: None,
            ram_mb: None,
        };

        let instance = service.create_instance(params).await.expect("creation failed");
        assert_eq!(instance.name, "Test Instance");
        assert_eq!(instance.mc_version, "1.21.4");
        assert!(instance.icon_path.is_some());

        let list = service.list_instances().await;
        assert_eq!(list.len(), 1);
        assert_eq!(list[0].id, instance.id);

        let json = service.instances_json().await;
        assert!(json.contains("Test Instance"));

        service.delete_instance(&instance.id).await.expect("deletion failed");
        let list_after = service.list_instances().await;
        assert_eq!(list_after.len(), 0);

        let _ = tokio::fs::remove_dir_all(&tmp).await;
    }
}

