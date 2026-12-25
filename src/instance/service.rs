// SPDX-License-Identifier: GPL-3.0-or-later
//! Manages instances on the local filesystem.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;
use tokio::sync::RwLock;

use chrono::{DateTime, Local, Utc};

use super::data::{ContentItem, CreateInstanceParams, FileEntry, InstanceData, LoaderType};
use super::icon::{load_symbol_bytes, random_icon_config, render_generated_icon};
use super::version::VersionService;

#[derive(Clone)]
pub struct InstanceService {
    instances_dir: Arc<RwLock<PathBuf>>,
    cache_dir: PathBuf,
    versions: VersionService,
    live_logs: Arc<RwLock<HashMap<String, Vec<String>>>>,
    content_meta_cache: Arc<RwLock<HashMap<String, ExtractedContentMeta>>>,
}

impl InstanceService {
    pub fn new(instances_dir: PathBuf, cache_dir: PathBuf) -> Self {
        Self {
            instances_dir: Arc::new(RwLock::new(instances_dir)),
            cache_dir: cache_dir.clone(),
            versions: VersionService::new(cache_dir),
            live_logs: Arc::new(RwLock::new(HashMap::new())),
            content_meta_cache: Arc::new(RwLock::new(HashMap::new())),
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
                if let Some(ref cfg) = data.icon_config {
                    let should_heal = if !icon_file.exists() {
                        true
                    } else if let Ok(existing_bytes) = tokio::fs::read(&icon_file).await {
                        super::icon::icon_matches_blank_background(&existing_bytes, cfg)
                    } else {
                        false
                    };
                    if should_heal {
                        if let Some(sym_bytes) = load_symbol_bytes(&cfg.symbol)
                            && let Ok(rebuilt) = render_generated_icon(cfg, &sym_bytes)
                        {
                            let _ = tokio::fs::write(&icon_file, rebuilt).await;
                            data.icon_rev = data.icon_rev.saturating_add(1);
                        }
                    }
                }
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
            icon_rev: 1,
            override_java_memory: false,
            java_path: None,
            ram_mb: params.ram_mb,
            jvm_args: None,
            override_window: false,
            force_fullscreen: None,
            game_width: None,
            game_height: None,
            override_hooks: false,
            wrapper_cmd: None,
            pre_launch_cmd: None,
            post_exit_cmd: None,
            created_at: now,
            last_played: None,
            playtime_secs: 0,
            favorite: false,
            author: None,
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
            icon_rev: 1,
            override_java_memory: original.override_java_memory,
            java_path: original.java_path,
            ram_mb: original.ram_mb,
            jvm_args: original.jvm_args,
            override_window: original.override_window,
            force_fullscreen: original.force_fullscreen,
            game_width: original.game_width,
            game_height: original.game_height,
            override_hooks: original.override_hooks,
            wrapper_cmd: original.wrapper_cmd,
            pre_launch_cmd: original.pre_launch_cmd,
            post_exit_cmd: original.post_exit_cmd,
            created_at: now,
            last_played: None,
            playtime_secs: 0,
            favorite: false,
            author: original.author,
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
            instance.icon_rev = instance.icon_rev.saturating_add(1);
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

    /// Full update for instance settings supporting overrides for Java/Memory, Window, and Hooks.
    #[allow(clippy::too_many_arguments)]
    pub async fn update_instance_settings_full(
        &self,
        id: &str,
        name: Option<String>,
        author: Option<String>,
        override_java_memory: bool,
        ram_mb: Option<u32>,
        java_path: Option<String>,
        jvm_args: Option<String>,
        override_window: bool,
        force_fullscreen: Option<bool>,
        game_width: Option<u32>,
        game_height: Option<u32>,
        override_hooks: bool,
        wrapper_cmd: Option<String>,
        pre_launch_cmd: Option<String>,
        post_exit_cmd: Option<String>,
    ) -> Result<InstanceData, String> {
        let mut instance = self.get_instance(id).await.ok_or("Instance not found")?;
        let root = self.get_instances_dir().await;
        let instance_dir = root.join(id);

        if let Some(n) = name {
            if !n.trim().is_empty() {
                instance.name = n.trim().to_string();
            }
        }
        if let Some(a) = author {
            instance.author = if a.trim().is_empty() { None } else { Some(a.trim().to_string()) };
        }
        instance.override_java_memory = override_java_memory;
        if override_java_memory {
            instance.ram_mb = ram_mb;
            instance.java_path = java_path.filter(|s| !s.trim().is_empty());
            instance.jvm_args = jvm_args.filter(|s| !s.trim().is_empty());
        } else {
            instance.ram_mb = None;
            instance.java_path = None;
            instance.jvm_args = None;
        }

        instance.override_window = override_window;
        if override_window {
            instance.force_fullscreen = force_fullscreen;
            instance.game_width = game_width;
            instance.game_height = game_height;
        } else {
            instance.force_fullscreen = None;
            instance.game_width = None;
            instance.game_height = None;
        }

        instance.override_hooks = override_hooks;
        if override_hooks {
            instance.wrapper_cmd = wrapper_cmd.filter(|s| !s.trim().is_empty());
            instance.pre_launch_cmd = pre_launch_cmd.filter(|s| !s.trim().is_empty());
            instance.post_exit_cmd = post_exit_cmd.filter(|s| !s.trim().is_empty());
        } else {
            instance.wrapper_cmd = None;
            instance.pre_launch_cmd = None;
            instance.post_exit_cmd = None;
        }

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

    /// Resolves a relative path safely inside `<instances_dir>/<id>/minecraft/`.
    pub async fn resolve_instance_path(&self, id: &str, rel_path: &str) -> Result<PathBuf, String> {
        if id.trim().is_empty() || id.contains('/') || id.contains('\\') || id.contains("..") {
            return Err("Invalid instance ID".into());
        }
        let root = self.get_instances_dir().await;
        let mc_dir = root.join(id).join("minecraft");
        if !mc_dir.exists() {
            let _ = tokio::fs::create_dir_all(&mc_dir).await;
        }

        let mut target = mc_dir.clone();
        for part in rel_path.split('/') {
            let trimmed = part.trim();
            if trimmed.is_empty() || trimmed == "." {
                continue;
            }
            if trimmed == ".." || trimmed.contains('\\') {
                return Err("Invalid path segment".into());
            }
            target.push(trimmed);
        }

        // Verify the resolved target remains inside mc_dir
        if !target.starts_with(&mc_dir) {
            return Err("Path escapes instance directory".into());
        }
        Ok(target)
    }

    /// Lists files and subdirectories inside `<instance>/minecraft/<rel_path>`.
    pub async fn list_instance_files(&self, id: &str, rel_path: &str) -> Vec<FileEntry> {
        let Ok(target_dir) = self.resolve_instance_path(id, rel_path).await else {
            return Vec::new();
        };
        if !target_dir.exists() || !target_dir.is_dir() {
            return Vec::new();
        }

        let clean_prefix: String = rel_path
            .split('/')
            .map(|p| p.trim())
            .filter(|p| !p.is_empty() && *p != "." && *p != "..")
            .collect::<Vec<_>>()
            .join("/");

        let mut list = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&target_dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                let name = entry.file_name().to_string_lossy().to_string();
                let path = entry.path();
                let Ok(meta) = entry.metadata().await else {
                    continue;
                };
                let is_dir = meta.is_dir();
                let size_bytes = if is_dir { 0 } else { meta.len() };

                let item_count = if is_dir {
                    let mut count = 0usize;
                    if let Ok(mut sub) = tokio::fs::read_dir(&path).await {
                        while let Ok(Some(_)) = sub.next_entry().await {
                            count += 1;
                        }
                    }
                    count
                } else {
                    0
                };

                let (created_ts, created_at) = meta
                    .created()
                    .or_else(|_| meta.modified())
                    .map(format_system_time)
                    .unwrap_or((0, String::new()));

                let (modified_ts, modified_at) = meta
                    .modified()
                    .map(format_system_time)
                    .unwrap_or((0, String::new()));

                let extension = if is_dir {
                    String::new()
                } else {
                    path.extension()
                        .and_then(|e| e.to_str())
                        .unwrap_or("")
                        .to_ascii_lowercase()
                };

                let is_editable = !is_dir
                    && size_bytes <= 2 * 1024 * 1024
                    && is_editable_text_ext(&extension, &name);

                let entry_rel = if clean_prefix.is_empty() {
                    name.clone()
                } else {
                    format!("{clean_prefix}/{name}")
                };

                list.push(FileEntry {
                    name,
                    rel_path: entry_rel,
                    is_dir,
                    size_bytes,
                    item_count,
                    created_ts,
                    modified_ts,
                    created_at,
                    modified_at,
                    extension,
                    is_editable,
                });
            }
        }

        // Default order: directories first, then alphabetical
        list.sort_by(|a, b| match (a.is_dir, b.is_dir) {
            (true, false) => std::cmp::Ordering::Less,
            (false, true) => std::cmp::Ordering::Greater,
            _ => a.name.to_lowercase().cmp(&b.name.to_lowercase()),
        });

        list
    }

    /// Creates a new directory inside `<instance>/minecraft/<rel_path>`.
    pub async fn create_instance_dir(
        &self,
        id: &str,
        rel_path: &str,
        dir_name: &str,
    ) -> Result<(), String> {
        let name = validate_entry_name(dir_name)?;
        let parent = self.resolve_instance_path(id, rel_path).await?;
        let dest = parent.join(name);
        if dest.exists() {
            return Err("A file or folder with that name already exists".into());
        }
        tokio::fs::create_dir_all(&dest)
            .await
            .map_err(|e| format!("Failed to create folder: {e}"))
    }

    /// Creates a new empty file inside `<instance>/minecraft/<rel_path>`.
    pub async fn create_instance_file(
        &self,
        id: &str,
        rel_path: &str,
        file_name: &str,
    ) -> Result<(), String> {
        let name = validate_entry_name(file_name)?;
        let parent = self.resolve_instance_path(id, rel_path).await?;
        let dest = parent.join(name);
        if dest.exists() {
            return Err("A file or folder with that name already exists".into());
        }
        tokio::fs::write(&dest, "")
            .await
            .map_err(|e| format!("Failed to create file: {e}"))
    }

    /// Renames a file or folder inside `<instance>/minecraft/`.
    pub async fn rename_instance_path(
        &self,
        id: &str,
        rel_path: &str,
        new_name: &str,
    ) -> Result<(), String> {
        let name = validate_entry_name(new_name)?;
        let target = self.resolve_instance_path(id, rel_path).await?;
        let root = self.resolve_instance_path(id, "").await?;
        if target == root {
            return Err("Cannot rename instance root directory".into());
        }
        let Some(parent) = target.parent() else {
            return Err("Invalid parent directory".into());
        };
        let dest = parent.join(name);
        if dest.exists() {
            return Err("Target name already exists".into());
        }
        tokio::fs::rename(&target, &dest)
            .await
            .map_err(|e| format!("Failed to rename: {e}"))
    }

    /// Deletes a file or directory inside `<instance>/minecraft/`.
    pub async fn delete_instance_path(&self, id: &str, rel_path: &str) -> Result<(), String> {
        let target = self.resolve_instance_path(id, rel_path).await?;
        let root = self.resolve_instance_path(id, "").await?;
        if target == root {
            return Err("Cannot delete instance root directory".into());
        }
        if !target.exists() {
            return Ok(());
        }
        if target.is_dir() {
            tokio::fs::remove_dir_all(&target)
                .await
                .map_err(|e| format!("Failed to delete folder: {e}"))
        } else {
            tokio::fs::remove_file(&target)
                .await
                .map_err(|e| format!("Failed to delete file: {e}"))
        }
    }

    /// Reads a UTF-8 text file inside `<instance>/minecraft/` (up to 2 MB).
    pub async fn read_instance_text_file(&self, id: &str, rel_path: &str) -> Result<String, String> {
        let target = self.resolve_instance_path(id, rel_path).await?;
        if !target.exists() || target.is_dir() {
            return Err("File not found".into());
        }
        let meta = tokio::fs::metadata(&target)
            .await
            .map_err(|e| format!("Failed to inspect file: {e}"))?;
        if meta.len() > 2 * 1024 * 1024 {
            return Err("File is too large to edit in-app (> 2 MB)".into());
        }
        tokio::fs::read_to_string(&target)
            .await
            .map_err(|e| format!("File is not valid UTF-8 text: {e}"))
    }

    /// Writes UTF-8 text content back to a file inside `<instance>/minecraft/`.
    pub async fn write_instance_text_file(
        &self,
        id: &str,
        rel_path: &str,
        content: &str,
    ) -> Result<(), String> {
        let target = self.resolve_instance_path(id, rel_path).await?;
        if target.is_dir() {
            return Err("Cannot write text to a folder".into());
        }
        tokio::fs::write(&target, content)
            .await
            .map_err(|e| format!("Failed to save file: {e}"))
    }

    /// Appends a line to the in-memory live log ring buffer (max 3000 lines per instance).
    pub async fn append_live_log(&self, id: &str, line: String) {
        let mut map = self.live_logs.write().await;
        let buf = map.entry(id.to_string()).or_default();
        buf.push(line);
        if buf.len() > 3000 {
            let drain_count = buf.len() - 3000;
            buf.drain(0..drain_count);
        }
    }

    /// Clears the in-memory live log buffer for an instance.
    pub async fn clear_live_log(&self, id: &str) {
        let mut map = self.live_logs.write().await;
        map.remove(id);
    }

    /// Lists available log sources for an instance (`Live Log`, `latest.log`, `.log` files, crash reports).
    pub async fn list_instance_logs(&self, id: &str) -> Vec<String> {
        let mut list = vec!["Live Log".to_string()];
        let Ok(mc_dir) = self.resolve_instance_path(id, "").await else {
            return list;
        };
        let logs_dir = mc_dir.join("logs");
        let crash_dir = mc_dir.join("crash-reports");

        if logs_dir.join("latest.log").exists() {
            list.push("latest.log".to_string());
        }

        let mut other_logs = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&logs_dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                let name = entry.file_name().to_string_lossy().to_string();
                if name != "latest.log" && name.ends_with(".log") {
                    other_logs.push(name);
                }
            }
        }
        other_logs.sort_by(|a, b| b.cmp(a));
        list.extend(other_logs);

        let mut crashes = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&crash_dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                let name = entry.file_name().to_string_lossy().to_string();
                if name.ends_with(".txt") || name.ends_with(".log") {
                    crashes.push(format!("crash-reports/{name}"));
                }
            }
        }
        crashes.sort_by(|a, b| b.cmp(a));
        list.extend(crashes);

        list
    }

    /// Reads content for a log source (`Live Log` checks live buffer first, falling back to `logs/latest.log`).
    pub async fn read_instance_log_file(&self, id: &str, source: &str) -> String {
        if source.is_empty() || source == "Live Log" {
            let map = self.live_logs.read().await;
            if let Some(buf) = map.get(id) {
                if !buf.is_empty() {
                    return buf.join("\n");
                }
            }
            drop(map);
            // Fall back to logs/latest.log if no live buffer lines exist yet
            if let Ok(path) = self.resolve_instance_path(id, "logs/latest.log").await {
                return read_tail_lines(&path, 2000).await;
            }
            return String::new();
        }

        let rel = if source.starts_with("crash-reports/") {
            source.to_string()
        } else {
            format!("logs/{source}")
        };

        if let Ok(path) = self.resolve_instance_path(id, &rel).await {
            return read_tail_lines(&path, 2000).await;
        }
        String::new()
    }

    /// Lists all installed content across `mods/`, `resourcepacks/`, `shaderpacks/`, and `datapacks/`,
    /// extracting embedded metadata (name, version, author) and icons from `.jar` / `.zip` / folders.
    pub async fn list_content(&self, id: &str) -> Vec<ContentItem> {
        let Ok(mc_dir) = self.resolve_instance_path(id, "").await else {
            return Vec::new();
        };

        let icon_cache_dir = self.cache_dir.join("content-icons");
        let _ = tokio::fs::create_dir_all(&icon_cache_dir).await;

        let sources = [
            ("mods", "mod"),
            ("resourcepacks", "resourcepack"),
            ("shaderpacks", "shaderpack"),
            ("datapacks", "datapack"),
        ];

        let mut items = Vec::new();

        for (subfolder, content_type) in sources {
            let dir = mc_dir.join(subfolder);
            if !dir.exists() || !dir.is_dir() {
                continue;
            }
            if let Ok(mut entries) = tokio::fs::read_dir(&dir).await {
                while let Ok(Some(entry)) = entries.next_entry().await {
                    let filename = entry.file_name().to_string_lossy().to_string();
                    if filename.starts_with('.') {
                        continue;
                    }
                    let Ok(meta) = entry.metadata().await else {
                        continue;
                    };
                    let is_dir = meta.is_dir();
                    let lower = filename.to_ascii_lowercase();

                    let is_valid = match content_type {
                        "mod" => {
                            !is_dir
                                && (lower.ends_with(".jar")
                                    || lower.ends_with(".jar.disabled")
                                    || lower.ends_with(".litemod")
                                    || lower.ends_with(".litemod.disabled"))
                        }
                        _ => {
                            is_dir
                                || lower.ends_with(".zip")
                                || lower.ends_with(".zip.disabled")
                        }
                    };

                    if !is_valid {
                        continue;
                    }

                    let enabled = !lower.ends_with(".disabled");
                    let fallback_name = clean_content_display_name(&filename);
                    let size_bytes = if is_dir { 0 } else { meta.len() };
                    let modified_ts = meta
                        .modified()
                        .map(|st| format_system_time(st).0)
                        .unwrap_or(0);

                    let path = entry.path();
                    let cache_key = content_meta_cache_key(
                        is_dir,
                        content_type,
                        &fallback_name,
                        size_bytes,
                        modified_ts,
                    );
                    let mem_hit = if !is_dir {
                        self.content_meta_cache.read().await.get(&cache_key).cloned()
                    } else {
                        None
                    };
                    let extracted = if let Some(hit) = mem_hit {
                        hit
                    } else {
                        let loaded = extract_or_load_content_meta(
                            &path,
                            is_dir,
                            content_type,
                            &fallback_name,
                            size_bytes,
                            modified_ts,
                            &icon_cache_dir,
                        );
                        if !is_dir {
                            self.content_meta_cache
                                .write()
                                .await
                                .insert(cache_key, loaded.clone());
                        }
                        loaded
                    };

                    if !extracted.valid {
                        continue;
                    }

                    items.push(ContentItem {
                        name: extracted.name,
                        filename,
                        content_type: content_type.to_string(),
                        subfolder: subfolder.to_string(),
                        version: extracted.version,
                        author: extracted.author,
                        icon_path: extracted.icon_path,
                        enabled,
                        size_bytes,
                        modified_ts,
                    });
                }
            }
        }

        items.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
        items
    }

    /// Toggles an installed content item by adding or removing the `.disabled` suffix,
    /// returning `(now_enabled, new_filename)` for O(1) in-place UI updates.
    pub async fn toggle_content_detailed(
        &self,
        id: &str,
        subfolder: &str,
        filename: &str,
    ) -> Result<(bool, String), String> {
        if !matches!(subfolder, "mods" | "resourcepacks" | "shaderpacks" | "datapacks") {
            return Err("Invalid content category".into());
        }
        let clean_file = validate_entry_name(filename)?;
        let rel = format!("{subfolder}/{clean_file}");
        let src = self.resolve_instance_path(id, &rel).await?;
        if !src.exists() {
            return Err("Content item not found".into());
        }

        let (new_name, now_enabled) = if let Some(stripped) = clean_file.strip_suffix(".disabled") {
            (stripped.to_string(), true)
        } else {
            (format!("{clean_file}.disabled"), false)
        };

        let Some(parent) = src.parent() else {
            return Err("Invalid parent directory".into());
        };
        let dest = parent.join(&new_name);
        tokio::fs::rename(&src, &dest)
            .await
            .map_err(|e| format!("Failed to toggle item: {e}"))?;
        Ok((now_enabled, new_name))
    }

    /// Toggles an installed content item by adding or removing the `.disabled` suffix.
    pub async fn toggle_content(
        &self,
        id: &str,
        subfolder: &str,
        filename: &str,
    ) -> Result<bool, String> {
        self.toggle_content_detailed(id, subfolder, filename)
            .await
            .map(|(enabled, _)| enabled)
    }

    /// Deletes an installed content item from its category subfolder.
    pub async fn delete_content(
        &self,
        id: &str,
        subfolder: &str,
        filename: &str,
    ) -> Result<(), String> {
        if !matches!(subfolder, "mods" | "resourcepacks" | "shaderpacks" | "datapacks") {
            return Err("Invalid content category".into());
        }
        let clean_file = validate_entry_name(filename)?;
        let rel = format!("{subfolder}/{clean_file}");
        self.delete_instance_path(id, &rel).await
    }

    /// Lightweight directory fingerprint across `mods/`, `resourcepacks/`, `shaderpacks/`, and `datapacks/`.
    /// Returns a deterministic hash of entry names, sizes, and modification timestamps without opening any archives.
    pub async fn content_fingerprint(&self, id: &str) -> String {
        use sha2::{Digest, Sha256};

        let Ok(mc_dir) = self.resolve_instance_path(id, "").await else {
            return String::new();
        };

        let mut records: Vec<String> = Vec::new();
        for subfolder in ["mods", "resourcepacks", "shaderpacks", "datapacks"] {
            let dir = mc_dir.join(subfolder);
            if !dir.is_dir() {
                continue;
            }
            if let Ok(mut entries) = tokio::fs::read_dir(&dir).await {
                while let Ok(Some(entry)) = entries.next_entry().await {
                    let name = entry.file_name().to_string_lossy().to_string();
                    if name.starts_with('.') {
                        continue;
                    }
                    let Ok(meta) = entry.metadata().await else {
                        continue;
                    };
                    let size = if meta.is_dir() { 0 } else { meta.len() };
                    let mtime_ms = meta
                        .modified()
                        .ok()
                        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                        .map(|d| d.as_millis())
                        .unwrap_or(0);
                    records.push(format!("{subfolder}/{name}:{}:{size}:{mtime_ms}", meta.is_dir() as u8));
                }
            }
        }
        records.sort_unstable();

        let mut hasher = Sha256::new();
        for rec in &records {
            hasher.update(rec.as_bytes());
            hasher.update(b"\n");
        }
        format!("{:x}", hasher.finalize())
    }

    /// Lightweight directory fingerprint for a single directory inside `<instance>/minecraft/<rel_path>`.
    pub async fn files_fingerprint(&self, id: &str, rel_path: &str) -> String {
        use sha2::{Digest, Sha256};

        let Ok(dir) = self.resolve_instance_path(id, rel_path).await else {
            return String::new();
        };
        if !dir.is_dir() {
            return String::new();
        }

        let mut records: Vec<String> = Vec::new();
        if let Ok(mut entries) = tokio::fs::read_dir(&dir).await {
            while let Ok(Some(entry)) = entries.next_entry().await {
                let name = entry.file_name().to_string_lossy().to_string();
                let Ok(meta) = entry.metadata().await else {
                    continue;
                };
                let size = if meta.is_dir() { 0 } else { meta.len() };
                let mtime_ms = meta
                    .modified()
                    .ok()
                    .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                    .map(|d| d.as_millis())
                    .unwrap_or(0);
                records.push(format!("{name}:{}:{size}:{mtime_ms}", meta.is_dir() as u8));
            }
        }
        records.sort_unstable();

        let mut hasher = Sha256::new();
        for rec in &records {
            hasher.update(rec.as_bytes());
            hasher.update(b"\n");
        }
        format!("{:x}", hasher.finalize())
    }
}

fn clean_content_display_name(filename: &str) -> String {
    let mut s = filename;
    if let Some(stripped) = s.strip_suffix(".disabled") {
        s = stripped;
    }
    for ext in [".jar", ".zip", ".litemod"] {
        if let Some(stripped) = s.strip_suffix(ext) {
            s = stripped;
            break;
        }
    }
    s.to_string()
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
struct ExtractedContentMeta {
    valid: bool,
    name: String,
    version: String,
    author: String,
    icon_path: String,
}

fn is_valid_unpacked_folder(path: &std::path::Path, content_type: &str) -> bool {
    match content_type {
        "resourcepack" => path.join("pack.mcmeta").is_file(),
        "datapack" => path.join("pack.mcmeta").is_file() && path.join("data").is_dir(),
        "shaderpack" => {
            let shaders_dir = path.join("shaders");
            if !shaders_dir.is_dir() {
                return false;
            }
            if shaders_dir.join("shaders.properties").is_file() {
                return true;
            }
            if let Ok(entries) = std::fs::read_dir(&shaders_dir) {
                for entry in entries.flatten() {
                    let name = entry.file_name().to_string_lossy().to_ascii_lowercase();
                    if name.ends_with(".fsh")
                        || name.ends_with(".vsh")
                        || name.ends_with(".gsh")
                        || name.ends_with(".csh")
                        || name.ends_with(".glsl")
                    {
                        return true;
                    }
                }
            }
            false
        }
        _ => false,
    }
}

fn content_meta_cache_key(
    is_dir: bool,
    content_type: &str,
    fallback_name: &str,
    size_bytes: u64,
    modified_ts: i64,
) -> String {
    use sha2::{Digest, Sha256};

    let mut hasher = Sha256::new();
    hasher.update(b"v2:");
    hasher.update(if is_dir { b"d:" } else { b"f:" });
    hasher.update(content_type.as_bytes());
    hasher.update(b":");
    hasher.update(fallback_name.as_bytes());
    hasher.update(b":");
    hasher.update(size_bytes.to_le_bytes());
    hasher.update(modified_ts.to_le_bytes());
    let hash_hex = format!("{:x}", hasher.finalize());
    hash_hex[..24].to_string()
}

fn extract_or_load_content_meta(
    path: &std::path::Path,
    is_dir: bool,
    content_type: &str,
    fallback_name: &str,
    size_bytes: u64,
    modified_ts: i64,
    cache_dir: &std::path::Path,
) -> ExtractedContentMeta {
    // Unpacked folder packs: strictly validate Minecraft pack structure so random folders never appear
    if is_dir {
        if !is_valid_unpacked_folder(path, content_type) {
            return ExtractedContentMeta {
                valid: false,
                name: String::new(),
                version: String::new(),
                author: String::new(),
                icon_path: String::new(),
            };
        }
        let mut icon_path = String::new();
        for candidate in ["pack.png", "icon.png", "logo.png"] {
            let p = path.join(candidate);
            if p.exists() && p.is_file() {
                icon_path = p.to_string_lossy().to_string();
                break;
            }
        }
        return ExtractedContentMeta {
            valid: true,
            name: fallback_name.to_string(),
            version: String::new(),
            author: String::new(),
            icon_path,
        };
    }

    let short_key = content_meta_cache_key(false, content_type, fallback_name, size_bytes, modified_ts);
    let meta_cache_path = cache_dir.join(format!("{short_key}.json"));
    let icon_cache_path = cache_dir.join(format!("{short_key}.png"));

    if let Ok(cached_str) = std::fs::read_to_string(&meta_cache_path) {
        if let Ok(cached) = serde_json::from_str::<ExtractedContentMeta>(&cached_str) {
            if !cached.valid || cached.icon_path.is_empty() || std::path::Path::new(&cached.icon_path).exists() {
                return cached;
            }
        }
    }

    let extracted = extract_zip_content_meta(path, content_type, fallback_name, &icon_cache_path);
    if let Ok(json) = serde_json::to_string(&extracted) {
        let _ = std::fs::write(&meta_cache_path, json);
    }
    extracted
}

fn extract_zip_content_meta(
    zip_path: &std::path::Path,
    content_type: &str,
    fallback_name: &str,
    icon_dest: &std::path::Path,
) -> ExtractedContentMeta {
    use std::io::Read;

    let mut result = ExtractedContentMeta {
        valid: false,
        name: fallback_name.to_string(),
        version: String::new(),
        author: String::new(),
        icon_path: String::new(),
    };

    let Ok(file) = std::fs::File::open(zip_path) else {
        return result;
    };
    let Ok(mut archive) = zip::ZipArchive::new(file) else {
        // Not a valid ZIP/JAR archive (e.g. fake file, image, or corrupt)
        return result;
    };

    let mut icon_candidates: Vec<String> = Vec::new();

    if content_type == "mod" {
        // 1. Fabric: fabric.mod.json
        if let Some(json_str) = read_zip_text(&mut archive, "fabric.mod.json") {
            result.valid = true;
            if let Ok(v) = serde_json::from_str::<serde_json::Value>(&json_str) {
                if let Some(n) = v.get("name").and_then(|x| x.as_str()).filter(|s| !s.trim().is_empty()) {
                    result.name = n.trim().to_string();
                }
                if let Some(ver) = v.get("version").and_then(|x| x.as_str()).filter(|s| !s.trim().is_empty()) {
                    result.version = ver.trim().to_string();
                }
                if let Some(authors) = v.get("authors").and_then(|x| x.as_array()) {
                    let names: Vec<String> = authors
                        .iter()
                        .filter_map(|a| {
                            a.as_str()
                                .map(|s| s.to_string())
                                .or_else(|| a.get("name").and_then(|n| n.as_str()).map(|s| s.to_string()))
                        })
                        .filter(|s| !s.trim().is_empty())
                        .take(2)
                        .collect();
                    if !names.is_empty() {
                        result.author = names.join(", ");
                    }
                }
                if let Some(icon_val) = v.get("icon") {
                    if let Some(p) = icon_val.as_str() {
                        icon_candidates.push(p.to_string());
                    } else if let Some(map) = icon_val.as_object() {
                        let mut sized: Vec<(u32, String)> = map
                            .iter()
                            .filter_map(|(k, val)| {
                                val.as_str().map(|p| (k.parse::<u32>().unwrap_or(0), p.to_string()))
                            })
                            .collect();
                        sized.sort_by(|a, b| b.0.cmp(&a.0));
                        for (_, p) in sized {
                            icon_candidates.push(p);
                        }
                    }
                }
            }
        }
        // 2. Quilt: quilt.mod.json
        else if let Some(json_str) = read_zip_text(&mut archive, "quilt.mod.json") {
            result.valid = true;
            if let Ok(v) = serde_json::from_str::<serde_json::Value>(&json_str) {
                let ql = v.get("quilt_loader");
                if let Some(ver) = ql.and_then(|q| q.get("version")).and_then(|x| x.as_str()) {
                    result.version = ver.trim().to_string();
                }
                if let Some(meta) = ql.and_then(|q| q.get("metadata")) {
                    if let Some(n) = meta.get("name").and_then(|x| x.as_str()).filter(|s| !s.trim().is_empty()) {
                        result.name = n.trim().to_string();
                    }
                    if let Some(contribs) = meta.get("contributors").and_then(|x| x.as_object()) {
                        let names: Vec<String> = contribs.keys().take(2).cloned().collect();
                        if !names.is_empty() {
                            result.author = names.join(", ");
                        }
                    }
                    if let Some(icon_val) = meta.get("icon") {
                        if let Some(p) = icon_val.as_str() {
                            icon_candidates.push(p.to_string());
                        } else if let Some(map) = icon_val.as_object() {
                            for (_, val) in map {
                                if let Some(p) = val.as_str() {
                                    icon_candidates.push(p.to_string());
                                }
                            }
                        }
                    }
                }
            }
        }
        // 3. NeoForge / Forge: META-INF/neoforge.mods.toml or META-INF/mods.toml
        else if let Some(toml_str) = read_zip_text(&mut archive, "META-INF/neoforge.mods.toml")
            .or_else(|| read_zip_text(&mut archive, "META-INF/mods.toml"))
        {
            result.valid = true;
            if let Some(n) = parse_toml_string_field(&toml_str, "displayName") {
                result.name = n;
            }
            if let Some(ver) = parse_toml_string_field(&toml_str, "version") {
                if !ver.contains("${") {
                    result.version = ver;
                }
            }
            if let Some(auth) = parse_toml_string_field(&toml_str, "authors") {
                result.author = auth;
            }
            if let Some(logo) = parse_toml_string_field(&toml_str, "logoFile") {
                icon_candidates.push(logo);
            }
        }
        // 4. Legacy Forge / LiteLoader / Coremods (mcmod.info, litemod.json, or META-INF/MANIFEST.MF)
        else if archive.by_name("mcmod.info").is_ok()
            || archive.by_name("litemod.json").is_ok()
            || archive.by_name("META-INF/MANIFEST.MF").is_ok()
        {
            result.valid = true;
        }
    } else {
        // Validate Minecraft pack structure inside .zip archives
        let mut has_pack_mcmeta = false;
        let mut has_data_dir = false;
        let mut has_shader_files = false;
        let mut pack_prefix: Option<String> = None;

        for i in 0..archive.len() {
            if let Ok(entry) = archive.by_index(i) {
                let raw_name = entry.name();
                let lower = raw_name.to_ascii_lowercase();
                let parts: Vec<&str> = lower.split('/').filter(|p| !p.is_empty()).collect();

                // Match `pack.mcmeta` at root or 1 level deep (`PackName/pack.mcmeta`)
                if parts.len() == 1 && parts[0] == "pack.mcmeta" {
                    has_pack_mcmeta = true;
                    pack_prefix = Some(String::new());
                } else if parts.len() == 2 && parts[1] == "pack.mcmeta" {
                    has_pack_mcmeta = true;
                    if pack_prefix.is_none() {
                        if let Some(orig_root) = raw_name.split('/').next() {
                            pack_prefix = Some(format!("{orig_root}/"));
                        }
                    }
                }

                // Match `data/...` at root or 1 level deep
                if (parts.len() >= 2 && parts[0] == "data")
                    || (parts.len() >= 3 && parts[1] == "data")
                {
                    has_data_dir = true;
                }

                // Match `shaders/*.fsh|*.vsh|*.gsh|*.csh|*.glsl|shaders.properties` at root or 1 level deep
                let in_shaders = (parts.len() >= 2 && parts[0] == "shaders")
                    || (parts.len() >= 3 && parts[1] == "shaders");
                if in_shaders {
                    if let Some(last) = parts.last() {
                        if *last == "shaders.properties"
                            || last.ends_with(".fsh")
                            || last.ends_with(".vsh")
                            || last.ends_with(".gsh")
                            || last.ends_with(".csh")
                            || last.ends_with(".glsl")
                        {
                            has_shader_files = true;
                        }
                    }
                }
            }
        }

        result.valid = match content_type {
            "resourcepack" => has_pack_mcmeta,
            "datapack" => has_pack_mcmeta && has_data_dir,
            "shaderpack" => has_shader_files,
            _ => false,
        };

        if let Some(prefix) = pack_prefix {
            if !prefix.is_empty() {
                icon_candidates.push(format!("{prefix}pack.png"));
                icon_candidates.push(format!("{prefix}icon.png"));
            }
        }
    }

    if !result.valid {
        return result;
    }

    // Standard fallback icon candidates for validated packs & mods
    for fallback in ["pack.png", "icon.png", "logo.png"] {
        icon_candidates.push(fallback.to_string());
    }

    // Try extracting the first matching icon entry (exact, normalized, or assets/*/icon.png fallback)
    let mut found_bytes: Option<Vec<u8>> = None;
    for raw_candidate in &icon_candidates {
        let normalized = raw_candidate.trim().trim_start_matches("./").trim_start_matches('/');
        if normalized.is_empty() {
            continue;
        }
        if let Ok(mut entry) = archive.by_name(normalized) {
            if entry.size() > 0 && entry.size() <= 4 * 1024 * 1024 {
                let mut buf = Vec::with_capacity(entry.size() as usize);
                if entry.read_to_end(&mut buf).is_ok() && !buf.is_empty() {
                    found_bytes = Some(buf);
                    break;
                }
            }
        }
    }

    // Fallback scan for any `assets/<modid>/icon.png` or case-insensitive `pack.png`/`icon.png`
    if found_bytes.is_none() {
        let mut fallback_index: Option<usize> = None;
        for i in 0..archive.len() {
            if let Ok(entry) = archive.by_index(i) {
                let name = entry.name().to_ascii_lowercase();
                if (name.starts_with("assets/") && name.ends_with("/icon.png"))
                    || name == "pack.png"
                    || name == "icon.png"
                    || name == "logo.png"
                {
                    if entry.size() > 0 && entry.size() <= 4 * 1024 * 1024 {
                        fallback_index = Some(i);
                        break;
                    }
                }
            }
        }
        if let Some(idx) = fallback_index {
            if let Ok(mut entry) = archive.by_index(idx) {
                let mut buf = Vec::with_capacity(entry.size() as usize);
                if entry.read_to_end(&mut buf).is_ok() && !buf.is_empty() {
                    found_bytes = Some(buf);
                }
            }
        }
    }

    if let Some(bytes) = found_bytes {
        if std::fs::write(icon_dest, &bytes).is_ok() {
            result.icon_path = icon_dest.to_string_lossy().to_string();
        }
    }

    result
}

fn read_zip_text(archive: &mut zip::ZipArchive<std::fs::File>, name: &str) -> Option<String> {
    use std::io::Read;
    let mut entry = archive.by_name(name).ok()?;
    if entry.size() > 512 * 1024 {
        return None;
    }
    let mut s = String::new();
    entry.read_to_string(&mut s).ok()?;
    Some(s)
}

fn parse_toml_string_field(toml: &str, key: &str) -> Option<String> {
    for line in toml.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with('#') {
            continue;
        }
        if let Some(rest) = trimmed.strip_prefix(key) {
            let rest = rest.trim_start();
            if let Some(val_part) = rest.strip_prefix('=') {
                let val_part = val_part.trim();
                if let Some(after_quote) = val_part.strip_prefix('"') {
                    if let Some(end_idx) = after_quote.find('"') {
                        let val = after_quote[..end_idx].trim();
                        if !val.is_empty() {
                            return Some(val.to_string());
                        }
                    }
                } else if let Some(after_quote) = val_part.strip_prefix('\'') {
                    if let Some(end_idx) = after_quote.find('\'') {
                        let val = after_quote[..end_idx].trim();
                        if !val.is_empty() {
                            return Some(val.to_string());
                        }
                    }
                }
            }
        }
    }
    None
}

async fn read_tail_lines(path: &std::path::Path, max_lines: usize) -> String {
    if !path.exists() || path.is_dir() {
        return String::new();
    }
    match tokio::fs::read_to_string(path).await {
        Ok(content) => {
            let lines: Vec<&str> = content.lines().collect();
            if lines.len() > max_lines {
                lines[lines.len() - max_lines..].join("\n")
            } else {
                content
            }
        }
        Err(_) => String::new(),
    }
}

fn validate_entry_name(name: &str) -> Result<&str, String> {
    let trimmed = name.trim();
    if trimmed.is_empty()
        || trimmed == "."
        || trimmed == ".."
        || trimmed.contains('/')
        || trimmed.contains('\\')
        || trimmed.contains('\0')
    {
        return Err("Invalid name".into());
    }
    Ok(trimmed)
}

fn format_system_time(st: std::time::SystemTime) -> (i64, String) {
    let dt: DateTime<Local> = st.into();
    (dt.timestamp(), dt.format("%b %d, %Y %I:%M %p").to_string())
}

fn is_editable_text_ext(ext: &str, filename: &str) -> bool {
    if matches!(
        ext,
        "txt"
            | "json"
            | "json5"
            | "toml"
            | "cfg"
            | "conf"
            | "ini"
            | "yml"
            | "yaml"
            | "properties"
            | "log"
            | "md"
            | "mcmeta"
            | "options"
            | "sh"
            | "bat"
            | "xml"
            | "csv"
            | "snbt"
            | "lang"
            | "fsh"
            | "vsh"
            | "glsl"
    ) {
        return true;
    }
    let lower = filename.to_ascii_lowercase();
    lower == "options.txt" || lower == "servers.dat_old" || lower == "eula.txt"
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
        let tmp = std::env::temp_dir().join(format!("hive_test_{}", uuid::Uuid::new_v4()));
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

