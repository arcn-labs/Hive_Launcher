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
                data.game_dir = Some(path.to_string_lossy().to_string());
                let icon_file = path.join("icon.png");
                if icon_file.exists() {
                    data.icon_path = Some(icon_file.to_string_lossy().to_string());
                }
                instances.push(data);
            }
        }

        // Sort by favorite descending, then last_played descending, then created_at descending
        instances.sort_by(|a, b| {
            b.favorite
                .cmp(&a.favorite)
                .then_with(|| b.last_played.cmp(&a.last_played))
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
        data.game_dir = Some(root.join(id).to_string_lossy().to_string());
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

        for sub in &["mods", "resourcepacks", "shaderpacks", "screenshots", "saves", "logs"] {
            let _ = tokio::fs::create_dir_all(mc_dir.join(sub)).await;
        }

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
            favorite: false,
            game_dir: Some(instance_dir.to_string_lossy().to_string()),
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

    /// Duplicates an existing instance.
    pub async fn duplicate_instance(&self, id: &str) -> Result<InstanceData, String> {
        let original = self.get_instance(id).await.ok_or("Instance not found")?;
        let root = self.get_instances_dir().await;
        let orig_dir = root.join(id);

        let new_name = format!("{} (Copy)", original.name);
        let base_slug = slugify(&new_name);
        let mut new_id = base_slug.clone();
        let mut counter = 1;
        while root.join(&new_id).exists() {
            counter += 1;
            new_id = format!("{base_slug}-{counter}");
        }

        let new_dir = root.join(&new_id);
        tokio::fs::create_dir_all(&new_dir)
            .await
            .map_err(|e| format!("Failed to create directory: {e}"))?;

        // Copy icon.png if exists
        let orig_icon = orig_dir.join("icon.png");
        let new_icon = new_dir.join("icon.png");
        if orig_icon.exists() {
            let _ = tokio::fs::copy(&orig_icon, &new_icon).await;
        }

        // Create minecraft folder
        let _ = tokio::fs::create_dir_all(new_dir.join("minecraft")).await;

        let now = Utc::now();
        let copy_data = InstanceData {
            id: new_id.clone(),
            name: new_name,
            mc_version: original.mc_version,
            loader: original.loader,
            loader_version: original.loader_version,
            icon_config: original.icon_config,
            icon_path: if new_icon.exists() { Some(new_icon.to_string_lossy().to_string()) } else { None },
            java_path: original.java_path,
            ram_mb: original.ram_mb,
            jvm_args: original.jvm_args,
            created_at: now,
            last_played: None,
            playtime_secs: 0,
            favorite: false,
            game_dir: Some(new_dir.to_string_lossy().to_string()),
        };

        let json_str = serde_json::to_string_pretty(&copy_data)
            .map_err(|e| format!("Failed to serialize instance: {e}"))?;
        let _ = tokio::fs::write(new_dir.join("instance.json"), json_str).await;

        tracing::info!(id = %new_id, "Duplicated Minecraft instance");
        Ok(copy_data)
    }

    /// Toggles the favorite flag on an instance.
    pub async fn toggle_favorite(&self, id: &str) -> Result<bool, String> {
        let mut instance = self.get_instance(id).await.ok_or("Instance not found")?;
        let root = self.get_instances_dir().await;
        let instance_dir = root.join(id);

        instance.favorite = !instance.favorite;
        let new_fav = instance.favorite;

        let json_str = serde_json::to_string_pretty(&instance)
            .map_err(|e| format!("Failed to serialize instance: {e}"))?;
        let _ = tokio::fs::write(instance_dir.join("instance.json"), json_str).await;

        Ok(new_fav)
    }

    /// Marks an instance as played recently.
    pub async fn mark_played(&self, id: &str) -> Result<(), String> {
        let mut instance = self.get_instance(id).await.ok_or("Instance not found")?;
        let root = self.get_instances_dir().await;
        let instance_dir = root.join(id);

        instance.last_played = Some(Utc::now());

        let json_str = serde_json::to_string_pretty(&instance)
            .map_err(|e| format!("Failed to serialize instance: {e}"))?;
        let _ = tokio::fs::write(instance_dir.join("instance.json"), json_str).await;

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

    /// Lists installed mods in an instance's minecraft/mods directory.
    pub async fn list_mods(&self, id: &str) -> Vec<super::data::ModInfo> {
        let root = self.get_instances_dir().await;
        let mods_dir = root.join(id).join("minecraft").join("mods");
        let mut mods = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&mods_dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                let name = entry.file_name().to_string_lossy().to_string();
                let is_jar = name.ends_with(".jar");
                let is_disabled = name.ends_with(".jar.disabled");
                if is_jar || is_disabled {
                    let clean_name = if is_disabled {
                        name.trim_end_matches(".disabled").trim_end_matches(".jar")
                    } else {
                        name.trim_end_matches(".jar")
                    };
                    let meta = entry.metadata().await.ok();
                    let size = meta.map(|m| m.len()).unwrap_or(0);
                    mods.push(super::data::ModInfo {
                        name: clean_name.to_string(),
                        filename: name,
                        enabled: is_jar,
                        size_bytes: size,
                    });
                }
            }
        }
        mods.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
        mods
    }

    /// Toggles a mod between enabled (.jar) and disabled (.jar.disabled).
    pub async fn toggle_mod(&self, id: &str, filename: &str) -> Result<bool, String> {
        let root = self.get_instances_dir().await;
        let mods_dir = root.join(id).join("minecraft").join("mods");
        let old_path = mods_dir.join(filename);
        if !old_path.exists() {
            return Err("Mod file not found".into());
        }

        let (new_path, is_now_enabled) = if filename.ends_with(".jar.disabled") {
            let enabled_name = filename.trim_end_matches(".disabled");
            (mods_dir.join(enabled_name), true)
        } else if filename.ends_with(".jar") {
            let disabled_name = format!("{filename}.disabled");
            (mods_dir.join(disabled_name), false)
        } else {
            return Err("Invalid mod file extension".into());
        };

        tokio::fs::rename(&old_path, &new_path)
            .await
            .map_err(|e| format!("Failed to rename mod: {e}"))?;

        Ok(is_now_enabled)
    }

    /// Lists screenshots from an instance.
    pub async fn list_screenshots(&self, id: &str) -> Vec<super::data::ScreenshotInfo> {
        let root = self.get_instances_dir().await;
        let sc_dir = root.join(id).join("minecraft").join("screenshots");
        let mut screenshots = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&sc_dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                let name = entry.file_name().to_string_lossy().to_string();
                if name.ends_with(".png") || name.ends_with(".jpg") {
                    let meta = entry.metadata().await.ok();
                    let size = meta.map(|m| m.len()).unwrap_or(0);
                    screenshots.push(super::data::ScreenshotInfo {
                        filename: name,
                        path: entry.path().to_string_lossy().to_string(),
                        size_bytes: size,
                    });
                }
            }
        }
        screenshots.sort_by(|a, b| b.filename.cmp(&a.filename));
        screenshots
    }

    /// Lists worlds in saves directory.
    pub async fn list_worlds(&self, id: &str) -> Vec<super::data::WorldInfo> {
        let root = self.get_instances_dir().await;
        let saves_dir = root.join(id).join("minecraft").join("saves");
        let mut worlds = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&saves_dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                if let Ok(meta) = entry.metadata().await {
                    if meta.is_dir() {
                        let folder_name = entry.file_name().to_string_lossy().to_string();
                        worlds.push(super::data::WorldInfo {
                            name: folder_name.clone(),
                            folder_name,
                            last_played_str: "Saved locally".to_string(),
                        });
                    }
                }
            }
        }
        worlds
    }

    /// Reads recent lines of latest.log.
    pub async fn read_latest_log(&self, id: &str) -> String {
        let root = self.get_instances_dir().await;
        let log_file = root.join(id).join("minecraft").join("logs").join("latest.log");
        if let Ok(content) = tokio::fs::read_to_string(&log_file).await {
            let lines: Vec<&str> = content.lines().collect();
            if lines.len() > 300 {
                lines[lines.len() - 300..].join("\n")
            } else {
                content
            }
        } else {
            "No logs available yet. Launch the instance to generate game logs.".to_string()
        }
    }

    /// Updates RAM, Java path, and JVM args.
    pub async fn update_instance_settings(
        &self,
        id: &str,
        name: Option<String>,
        ram_mb: Option<u32>,
        java_path: Option<String>,
        jvm_args: Option<String>,
    ) -> Result<InstanceData, String> {
        let mut instance = self.get_instance(id).await.ok_or("Instance not found")?;
        let root = self.get_instances_dir().await;
        let instance_dir = root.join(id);

        if let Some(n) = name {
            if !n.trim().is_empty() {
                instance.name = n.trim().to_string();
            }
        }
        if let Some(ram) = ram_mb {
            instance.ram_mb = Some(ram);
        }
        instance.java_path = java_path.filter(|s| !s.trim().is_empty());
        instance.jvm_args = jvm_args.filter(|s| !s.trim().is_empty());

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

