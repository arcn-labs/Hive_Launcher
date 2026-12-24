// SPDX-License-Identifier: GPL-3.0-or-later
//! Real Minecraft launch pipeline: resolves Vanilla/Fabric/Quilt metadata,
//! downloads client JAR, libraries, natives, and assets into `~/.local/share/nectar/meta/`,
//! builds the JVM command line, and spawns the game process with live log streaming.

use anyhow::{anyhow, bail, Context, Result};
use reqwest::Client;
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::process::Command;
use tokio::sync::{Mutex, Semaphore};

use super::data::{InstanceData, LoaderType};
use super::java;
use super::service::InstanceService;
use crate::auth::data::{AccountKind, MinecraftAccount};

const VERSION_MANIFEST_URL: &str =
    "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json";
const RESOURCES_BASE_URL: &str = "https://resources.download.minecraft.net";
const FABRIC_META_BASE: &str = "https://meta.fabricmc.net/v2";
const QUILT_META_BASE: &str = "https://meta.quiltmc.org/v3";

/// Shared runtime metadata directory: `~/.local/share/nectar/meta/`
pub fn meta_dir() -> PathBuf {
    dirs::data_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("nectar")
        .join("meta")
}

fn current_os_name() -> &'static str {
    if cfg!(target_os = "windows") {
        "windows"
    } else if cfg!(target_os = "macos") {
        "osx"
    } else {
        "linux"
    }
}

fn current_os_arch() -> &'static str {
    if cfg!(target_arch = "aarch64") {
        "arm64"
    } else if cfg!(target_arch = "x86") {
        "x86"
    } else {
        "x64"
    }
}

fn classpath_sep() -> &'static str {
    if cfg!(windows) {
        ";"
    } else {
        ":"
    }
}

fn log_ts() -> String {
    chrono::Local::now().format("%H:%M:%S").to_string()
}

async fn log_line(svc: &InstanceService, id: &str, level: &str, msg: impl AsRef<str>) {
    svc.append_live_log(
        id,
        format!("[{}] [Nectar/{}]: {}", log_ts(), level, msg.as_ref()),
    )
    .await;
}

/// Evaluate Mojang `rules` array on a library or argument entry.
fn rules_allow(rules: Option<&Value>) -> bool {
    let Some(arr) = rules.and_then(|v| v.as_array()) else {
        return true;
    };
    if arr.is_empty() {
        return true;
    }
    let os = current_os_name();
    let arch = current_os_arch();
    let mut allowed = false;
    for rule in arr {
        let action = rule
            .get("action")
            .and_then(|v| v.as_str())
            .unwrap_or("allow");
        let mut matches = true;
        if let Some(os_obj) = rule.get("os") {
            if let Some(req_name) = os_obj.get("name").and_then(|v| v.as_str()) {
                if req_name != os {
                    matches = false;
                }
            }
            if let Some(req_arch) = os_obj.get("arch").and_then(|v| v.as_str()) {
                if req_arch != arch && !(req_arch == "x86_64" && arch == "x64") {
                    matches = false;
                }
            }
        }
        // Skip feature-gated args (demo, custom_resolution, quick_play, etc.)
        if let Some(features) = rule.get("features").and_then(|v| v.as_object()) {
            if !features.is_empty() {
                matches = false;
            }
        }
        if matches {
            allowed = action == "allow";
        }
    }
    allowed
}

/// Convert Maven coordinate `group:artifact:version[:classifier][@ext]` to relative path.
fn maven_coord_to_path(coord: &str) -> Option<(String, String)> {
    let (base, ext) = match coord.split_once('@') {
        Some((b, e)) => (b, e),
        None => (coord, "jar"),
    };
    let parts: Vec<&str> = base.split(':').collect();
    if parts.len() < 3 {
        return None;
    }
    let group = parts[0].replace('.', "/");
    let artifact = parts[1];
    let version = parts[2];
    let classifier = parts.get(3).copied();
    let file = match classifier {
        Some(c) if !c.is_empty() => format!("{artifact}-{version}-{c}.{ext}"),
        _ => format!("{artifact}-{version}.{ext}"),
    };
    let rel = format!("{group}/{artifact}/{version}/{file}");
    let key = match classifier {
        Some(c) if !c.is_empty() => format!("{}:{}:{}", parts[0], artifact, c),
        _ => format!("{}:{}", parts[0], artifact),
    };
    Some((key, rel))
}

async fn download_to_file(client: &Client, url: &str, dest: &Path) -> Result<()> {
    if dest.is_file() && dest.metadata().map(|m| m.len() > 0).unwrap_or(false) {
        return Ok(());
    }
    if let Some(parent) = dest.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    let tmp = dest.with_extension(format!("part-{}", std::process::id()));
    let mut last_err: Option<anyhow::Error> = None;
    for attempt in 0..4u32 {
        let res: Result<()> = async {
            let resp = client
                .get(url)
                .send()
                .await
                .with_context(|| format!("GET {url}"))?
                .error_for_status()
                .with_context(|| format!("HTTP error for {url}"))?;
            let bytes = resp
                .bytes()
                .await
                .with_context(|| format!("Reading body from {url}"))?;
            tokio::fs::write(&tmp, &bytes).await?;
            tokio::fs::rename(&tmp, dest).await?;
            Ok(())
        }
        .await;
        match res {
            Ok(()) => return Ok(()),
            Err(e) => {
                let _ = tokio::fs::remove_file(&tmp).await;
                last_err = Some(e);
                if attempt < 3 {
                    tokio::time::sleep(Duration::from_millis(250 * (1u64 << attempt))).await;
                }
            }
        }
    }
    Err(last_err.unwrap_or_else(|| anyhow!("Download failed for {url}")))
}

async fn fetch_json_cached(client: &Client, url: &str, cache_path: &Path) -> Result<Value> {
    if cache_path.is_file() {
        if let Ok(text) = tokio::fs::read_to_string(cache_path).await {
            if let Ok(val) = serde_json::from_str::<Value>(&text) {
                return Ok(val);
            }
        }
    }
    if let Some(parent) = cache_path.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    let text = client
        .get(url)
        .send()
        .await
        .with_context(|| format!("GET {url}"))?
        .error_for_status()?
        .text()
        .await?;
    let val: Value = serde_json::from_str(&text)?;
    let _ = tokio::fs::write(cache_path, &text).await;
    Ok(val)
}

async fn fetch_vanilla_version_json(
    client: &Client,
    meta: &Path,
    mc_version: &str,
) -> Result<Value> {
    let ver_path = meta
        .join("versions")
        .join(mc_version)
        .join(format!("{mc_version}.json"));
    if ver_path.is_file() {
        if let Ok(text) = tokio::fs::read_to_string(&ver_path).await {
            if let Ok(val) = serde_json::from_str::<Value>(&text) {
                return Ok(val);
            }
        }
    }
    let manifest: Value = client
        .get(VERSION_MANIFEST_URL)
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    let url = manifest
        .get("versions")
        .and_then(|v| v.as_array())
        .and_then(|arr| {
            arr.iter()
                .find(|e| e.get("id").and_then(|id| id.as_str()) == Some(mc_version))
        })
        .and_then(|e| e.get("url"))
        .and_then(|u| u.as_str())
        .ok_or_else(|| anyhow!("Minecraft version '{mc_version}' not found in Mojang manifest"))?;
    fetch_json_cached(client, url, &ver_path).await
}

async fn fetch_loader_profile_json(
    client: &Client,
    meta: &Path,
    loader: LoaderType,
    mc_version: &str,
    loader_version: Option<&str>,
) -> Result<Option<Value>> {
    match loader {
        LoaderType::Vanilla => Ok(None),
        LoaderType::Fabric => {
            let lv = match loader_version.filter(|s| !s.is_empty()) {
                Some(v) => v.to_string(),
                None => {
                    let list: Value = client
                        .get(format!("{FABRIC_META_BASE}/versions/loader/{mc_version}"))
                        .send()
                        .await?
                        .error_for_status()?
                        .json()
                        .await?;
                    list.as_array()
                        .and_then(|a| a.first())
                        .and_then(|e| e.get("loader"))
                        .and_then(|l| l.get("version"))
                        .and_then(|v| v.as_str())
                        .ok_or_else(|| anyhow!("No Fabric loader found for MC {mc_version}"))?
                        .to_string()
                }
            };
            let url = format!("{FABRIC_META_BASE}/versions/loader/{mc_version}/{lv}/profile/json");
            let cache = meta
                .join("versions")
                .join(format!("fabric-loader-{lv}-{mc_version}"))
                .join(format!("fabric-loader-{lv}-{mc_version}.json"));
            Ok(Some(fetch_json_cached(client, &url, &cache).await?))
        }
        LoaderType::Quilt => {
            let lv = match loader_version.filter(|s| !s.is_empty()) {
                Some(v) => v.to_string(),
                None => {
                    let list: Value = client
                        .get(format!("{QUILT_META_BASE}/versions/loader/{mc_version}"))
                        .send()
                        .await?
                        .error_for_status()?
                        .json()
                        .await?;
                    list.as_array()
                        .and_then(|a| a.first())
                        .and_then(|e| e.get("loader"))
                        .and_then(|l| l.get("version"))
                        .and_then(|v| v.as_str())
                        .ok_or_else(|| anyhow!("No Quilt loader found for MC {mc_version}"))?
                        .to_string()
                }
            };
            let url = format!("{QUILT_META_BASE}/versions/loader/{mc_version}/{lv}/profile/json");
            let cache = meta
                .join("versions")
                .join(format!("quilt-loader-{lv}-{mc_version}"))
                .join(format!("quilt-loader-{lv}-{mc_version}.json"));
            Ok(Some(fetch_json_cached(client, &url, &cache).await?))
        }
        LoaderType::Forge | LoaderType::NeoForge => {
            bail!(
                "{} launch installer is not implemented yet. Vanilla, Fabric, and Quilt launch directly.",
                loader.display_name()
            )
        }
    }
}

struct DownloadTask {
    url: String,
    dest: PathBuf,
}

async fn run_download_batch<F>(
    client: &Client,
    tasks: Vec<DownloadTask>,
    concurrency: usize,
    label: &str,
    progress_start: f32,
    progress_end: f32,
    is_first_launch: bool,
    on_progress: Arc<F>,
) -> Result<()>
where
    F: Fn(f32, String) + Send + Sync + 'static,
{
    let total = tasks.len();
    if total == 0 {
        return Ok(());
    }
    let sem = Arc::new(Semaphore::new(concurrency));
    let done = Arc::new(AtomicUsize::new(0));
    let last_emit = Arc::new(Mutex::new(Instant::now() - Duration::from_secs(1)));
    let failed: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(Vec::new()));
    let mut handles = Vec::with_capacity(total);
    let prefix = if is_first_launch {
        "First launch (takes a bit once) • "
    } else {
        ""
    };

    for task in tasks {
        let c = client.clone();
        let s = sem.clone();
        let done_c = done.clone();
        let last_c = last_emit.clone();
        let failed_c = failed.clone();
        let label_s = label.to_string();
        let prefix_s = prefix.to_string();
        let cb = on_progress.clone();
        handles.push(tokio::spawn(async move {
            let _permit = match s.acquire().await {
                Ok(p) => p,
                Err(_) => return,
            };
            let res = download_to_file(&c, &task.url, &task.dest).await;
            if let Err(e) = res {
                let mut f = failed_c.lock().await;
                if f.len() < 5 {
                    f.push(format!("{}: {e}", task.url));
                }
            }
            let d = done_c.fetch_add(1, Ordering::Relaxed) + 1;
            let should_emit = {
                let mut last = last_c.lock().await;
                if d == total || last.elapsed() >= Duration::from_millis(120) {
                    *last = Instant::now();
                    true
                } else {
                    false
                }
            };
            if should_emit {
                let frac = (d as f32) / (total as f32);
                let pct = (frac * 100.0).round() as u32;
                let msg = format!("{prefix_s}{label_s} {d}/{total} ({pct}%)");
                cb(progress_start + (progress_end - progress_start) * frac, msg);
            }
        }));
    }

    for h in handles {
        let _ = h.await;
    }

    let errs = failed.lock().await;
    if !errs.is_empty() {
        bail!(
            "Failed to download {} file(s). First error: {}",
            errs.len(),
            errs[0]
        );
    }
    Ok(())
}

fn collect_libraries(
    json: &Value,
    libs_dir: &Path,
    cp_map: &mut HashMap<String, PathBuf>,
    cp_order: &mut Vec<String>,
    downloads: &mut Vec<DownloadTask>,
    natives_zips: &mut Vec<PathBuf>,
) {
    let Some(libs) = json.get("libraries").and_then(|v| v.as_array()) else {
        return;
    };
    let os_key = format!("natives-{}", current_os_name());

    for lib in libs {
        if !rules_allow(lib.get("rules")) {
            continue;
        }
        let Some(name) = lib.get("name").and_then(|v| v.as_str()) else {
            continue;
        };

        // 1. Artifact jar
        if let Some(artifact) = lib.get("downloads").and_then(|d| d.get("artifact")) {
            if let (Some(url), Some(rel)) = (
                artifact.get("url").and_then(|v| v.as_str()),
                artifact.get("path").and_then(|v| v.as_str()),
            ) {
                let dest = libs_dir.join(rel);
                if !dest.is_file() {
                    downloads.push(DownloadTask {
                        url: url.to_string(),
                        dest: dest.clone(),
                    });
                }
                if let Some((key, _)) = maven_coord_to_path(name) {
                    if !cp_map.contains_key(&key) {
                        cp_order.push(key.clone());
                    }
                    cp_map.insert(key, dest);
                }
            }
        } else if let Some(base_url) = lib.get("url").and_then(|v| v.as_str()) {
            // Fabric / Quilt style library entry (`name` + `url` base)
            if let Some((key, rel)) = maven_coord_to_path(name) {
                let dest = libs_dir.join(&rel);
                let base = base_url.trim_end_matches('/');
                if !dest.is_file() {
                    downloads.push(DownloadTask {
                        url: format!("{base}/{rel}"),
                        dest: dest.clone(),
                    });
                }
                if !cp_map.contains_key(&key) {
                    cp_order.push(key.clone());
                }
                cp_map.insert(key, dest);
            }
        }

        // 2. Legacy native classifiers (older MC versions)
        if let Some(classifiers) = lib.get("downloads").and_then(|d| d.get("classifiers")) {
            if let Some(native_art) = classifiers.get(&os_key) {
                if let (Some(url), Some(rel)) = (
                    native_art.get("url").and_then(|v| v.as_str()),
                    native_art.get("path").and_then(|v| v.as_str()),
                ) {
                    let dest = libs_dir.join(rel);
                    if !dest.is_file() {
                        downloads.push(DownloadTask {
                            url: url.to_string(),
                            dest: dest.clone(),
                        });
                    }
                    natives_zips.push(dest);
                }
            }
        }
    }
}

fn extract_natives(zips: &[PathBuf], natives_dir: &Path) -> Result<()> {
    std::fs::create_dir_all(natives_dir)?;
    for zip_path in zips {
        if !zip_path.is_file() {
            continue;
        }
        let Ok(file) = std::fs::File::open(zip_path) else {
            continue;
        };
        let Ok(mut archive) = zip::ZipArchive::new(file) else {
            continue;
        };
        for i in 0..archive.len() {
            let Ok(mut entry) = archive.by_index(i) else {
                continue;
            };
            let name = entry.name().to_string();
            if entry.is_dir() || name.starts_with("META-INF/") {
                continue;
            }
            let out_path = natives_dir.join(&name);
            if let Some(parent) = out_path.parent() {
                let _ = std::fs::create_dir_all(parent);
            }
            if let Ok(mut out_file) = std::fs::File::create(&out_path) {
                let _ = std::io::copy(&mut entry, &mut out_file);
            }
        }
    }
    Ok(())
}

fn substitute_vars(template: &str, vars: &HashMap<&str, String>) -> String {
    let mut out = template.to_string();
    for (k, v) in vars {
        let needle = format!("${{{k}}}");
        if out.contains(&needle) {
            out = out.replace(&needle, v);
        }
    }
    out
}

fn collect_args(json: &Value, section: &str, vars: &HashMap<&str, String>, out: &mut Vec<String>) {
    let Some(arr) = json
        .get("arguments")
        .and_then(|a| a.get(section))
        .and_then(|v| v.as_array())
    else {
        return;
    };
    for item in arr {
        if let Some(s) = item.as_str() {
            out.push(substitute_vars(s, vars));
        } else if item.is_object() {
            if !rules_allow(item.get("rules")) {
                continue;
            }
            if let Some(val) = item.get("value") {
                if let Some(s) = val.as_str() {
                    out.push(substitute_vars(s, vars));
                } else if let Some(vs) = val.as_array() {
                    for v in vs {
                        if let Some(s) = v.as_str() {
                            out.push(substitute_vars(s, vars));
                        }
                    }
                }
            }
        }
    }
}

/// Prepare and spawn a Minecraft instance. Returns the spawned `tokio::process::Child`.
pub async fn launch_instance_process<F>(
    inst: &InstanceData,
    account: &MinecraftAccount,
    instance_svc: &InstanceService,
    on_progress: Arc<F>,
) -> Result<tokio::process::Child>
where
    F: Fn(f32, String) + Send + Sync + 'static,
{
    let id = &inst.id;
    let client = Client::builder()
        .user_agent("NectarLauncher/0.1.0")
        .pool_max_idle_per_host(64)
        .connect_timeout(Duration::from_secs(15))
        .timeout(Duration::from_secs(45))
        .build()?;

    let meta = meta_dir();
    let libs_dir = meta.join("libraries");
    let assets_dir = meta.join("assets");
    let natives_dir = meta.join("natives").join(&inst.mc_version);

    let inst_root = instance_svc.get_instances_dir().await.join(id);
    let mc_dir = inst_root.join("minecraft");
    tokio::fs::create_dir_all(&mc_dir).await?;

    // 1. Fetch Vanilla & Loader JSON metadata first (so we read exact `javaVersion.majorVersion`)
    log_line(
        instance_svc,
        id,
        "INFO",
        format!(
            "Resolving metadata for Minecraft {} ({})...",
            inst.mc_version,
            inst.loader.display_name()
        ),
    )
    .await;

    let vanilla_json = fetch_vanilla_version_json(&client, &meta, &inst.mc_version).await?;
    let loader_json = fetch_loader_profile_json(
        &client,
        &meta,
        inst.loader,
        &inst.mc_version,
        inst.loader_version.as_deref(),
    )
    .await?;

    // 2. Resolve Java binary using exact Mojang majorVersion (managed first, then matching system, else auto-download)
    let required_java_major = vanilla_json
        .get("javaVersion")
        .and_then(|j| j.get("majorVersion"))
        .and_then(|v| v.as_u64())
        .map(|n| n as u32)
        .unwrap_or_else(|| java::recommended_java_major(&inst.mc_version));

    let java_bin = if let Some(ref custom) = inst.java_path {
        let p = PathBuf::from(custom);
        if p.is_file() {
            custom.clone()
        } else {
            bail!("Custom Java path not found: {custom}");
        }
    } else if let Some(found) = java::find_java_for_major(required_java_major) {
        log_line(
            instance_svc,
            id,
            "INFO",
            format!(
                "Using Java {} ({}{})",
                found.major,
                found.path,
                if found.managed { ", Nectar-managed" } else { "" }
            ),
        )
        .await;
        found.path
    } else {
        log_line(
            instance_svc,
            id,
            "INFO",
            format!("Java {required_java_major} not found — downloading Eclipse Temurin JRE..."),
        )
        .await;
        on_progress(
            0.04,
            format!("Downloading Nectar Java {required_java_major}..."),
        );
        let installed = java::install_managed_java(required_java_major).await?;
        log_line(
            instance_svc,
            id,
            "INFO",
            format!("Installed Java {} at {}", installed.major, installed.path),
        )
        .await;
        installed.path
    };

    // 3. Collect client JAR + libraries + natives
    let mut downloads = Vec::new();
    let mut natives_zips = Vec::new();
    let mut cp_map: HashMap<String, PathBuf> = HashMap::new();
    let mut cp_order: Vec<String> = Vec::new();

    let client_jar = meta
        .join("versions")
        .join(&inst.mc_version)
        .join(format!("{}.jar", inst.mc_version));
    if !client_jar.is_file() {
        let url = vanilla_json
            .get("downloads")
            .and_then(|d| d.get("client"))
            .and_then(|c| c.get("url"))
            .and_then(|u| u.as_str())
            .ok_or_else(|| anyhow!("Missing client.jar download URL in version JSON"))?;
        downloads.push(DownloadTask {
            url: url.to_string(),
            dest: client_jar.clone(),
        });
    }

    collect_libraries(
        &vanilla_json,
        &libs_dir,
        &mut cp_map,
        &mut cp_order,
        &mut downloads,
        &mut natives_zips,
    );
    if let Some(ref ljson) = loader_json {
        collect_libraries(
            ljson,
            &libs_dir,
            &mut cp_map,
            &mut cp_order,
            &mut downloads,
            &mut natives_zips,
        );
    }

    let is_first_launch = !client_jar.is_file() || downloads.len() > 10;
    if is_first_launch {
        log_line(
            instance_svc,
            id,
            "INFO",
            "First launch for this version — downloading Minecraft files once (cached for future launches).",
        )
        .await;
    }

    if !downloads.is_empty() {
        log_line(
            instance_svc,
            id,
            "INFO",
            format!("Downloading {} library/client file(s)...", downloads.len()),
        )
        .await;
        on_progress(
            0.05,
            if is_first_launch {
                format!("First launch (takes a bit once) • Libraries 0/{}", downloads.len())
            } else {
                format!("Downloading libraries 0/{}", downloads.len())
            },
        );
        run_download_batch(
            &client,
            downloads,
            16,
            "Libraries",
            0.05,
            0.30,
            is_first_launch,
            on_progress.clone(),
        )
        .await?;
    }

    if !natives_zips.is_empty() {
        extract_natives(&natives_zips, &natives_dir)?;
    } else {
        tokio::fs::create_dir_all(&natives_dir).await?;
    }

    // 4. Download asset index & objects
    let asset_index_id = vanilla_json
        .get("assetIndex")
        .and_then(|a| a.get("id"))
        .and_then(|v| v.as_str())
        .unwrap_or(&inst.mc_version)
        .to_string();
    if let Some(asset_url) = vanilla_json
        .get("assetIndex")
        .and_then(|a| a.get("url"))
        .and_then(|v| v.as_str())
    {
        let idx_path = assets_dir
            .join("indexes")
            .join(format!("{asset_index_id}.json"));
        let idx_json = fetch_json_cached(&client, asset_url, &idx_path).await?;
        let mut asset_downloads = Vec::new();
        let mut seen_hashes = HashSet::new();
        if let Some(objs) = idx_json.get("objects").and_then(|o| o.as_object()) {
            for (_name, obj) in objs {
                if let Some(hash) = obj.get("hash").and_then(|h| h.as_str()) {
                    if hash.len() >= 2 && seen_hashes.insert(hash.to_string()) {
                        let prefix = &hash[..2];
                        let dest = assets_dir.join("objects").join(prefix).join(hash);
                        if !dest.is_file() {
                            asset_downloads.push(DownloadTask {
                                url: format!("{RESOURCES_BASE_URL}/{prefix}/{hash}"),
                                dest,
                            });
                        }
                    }
                }
            }
        }
        if !asset_downloads.is_empty() {
            let assets_first = is_first_launch || asset_downloads.len() > 50;
            log_line(
                instance_svc,
                id,
                "INFO",
                format!("Downloading {} game asset(s) (parallel, auto-retry)...", asset_downloads.len()),
            )
            .await;
            on_progress(
                0.30,
                if assets_first {
                    format!("First launch (takes a bit once) • Assets 0/{}", asset_downloads.len())
                } else {
                    format!("Downloading assets 0/{}", asset_downloads.len())
                },
            );
            run_download_batch(
                &client,
                asset_downloads,
                48,
                "Assets",
                0.30,
                0.95,
                assets_first,
                on_progress.clone(),
            )
            .await?;
        }
    }
    on_progress(0.97, "Starting Minecraft JVM...".to_string());

    // 5. Build classpath
    let mut cp_entries: Vec<String> = Vec::with_capacity(cp_order.len() + 1);
    for key in &cp_order {
        if let Some(p) = cp_map.get(key) {
            cp_entries.push(p.to_string_lossy().to_string());
        }
    }
    cp_entries.push(client_jar.to_string_lossy().to_string());
    let classpath = cp_entries.join(classpath_sep());

    // 6. Determine main class & version ID
    let main_class = loader_json
        .as_ref()
        .and_then(|j| j.get("mainClass"))
        .or_else(|| vanilla_json.get("mainClass"))
        .and_then(|v| v.as_str())
        .ok_or_else(|| anyhow!("Missing mainClass in version metadata"))?
        .to_string();

    let version_id = loader_json
        .as_ref()
        .and_then(|j| j.get("id"))
        .or_else(|| vanilla_json.get("id"))
        .and_then(|v| v.as_str())
        .unwrap_or(&inst.mc_version)
        .to_string();

    // 7. Variable substitution map
    let mut vars: HashMap<&str, String> = HashMap::new();
    vars.insert("auth_player_name", account.username.clone());
    vars.insert("version_name", version_id);
    vars.insert("game_directory", mc_dir.to_string_lossy().to_string());
    vars.insert("assets_root", assets_dir.to_string_lossy().to_string());
    vars.insert("assets_index_name", asset_index_id);
    vars.insert("auth_uuid", account.id.to_string());
    vars.insert(
        "auth_access_token",
        if account.kind == AccountKind::Offline || account.access_token.is_empty() {
            "0".to_string()
        } else {
            account.access_token.clone()
        },
    );
    vars.insert("clientid", "0".to_string());
    vars.insert("auth_xuid", "0".to_string());
    vars.insert(
        "user_type",
        match account.kind {
            AccountKind::Microsoft => "msa".to_string(),
            AccountKind::Offline => "legacy".to_string(),
        },
    );
    vars.insert("version_type", "release".to_string());
    vars.insert("user_properties", "{}".to_string());
    vars.insert(
        "natives_directory",
        natives_dir.to_string_lossy().to_string(),
    );
    vars.insert("launcher_name", "Nectar".to_string());
    vars.insert("launcher_version", "0.1.0".to_string());
    vars.insert("classpath", classpath.clone());
    vars.insert("library_directory", libs_dir.to_string_lossy().to_string());
    vars.insert("classpath_separator", classpath_sep().to_string());

    // 8. Assemble JVM arguments (instance override -> global Preferences RAM)
    let global_ram = crate::bridge::prefs::load_persisted_prefs()
        .allocated_ram_mb
        .max(512) as u32;
    let ram_mb = if inst.override_java_memory {
        inst.ram_mb.unwrap_or(global_ram)
    } else {
        global_ram
    };

    let mut jvm_args: Vec<String> = vec![
        format!("-Xms512M"),
        format!("-Xmx{ram_mb}M"),
    ];
    if let Some(ref extra) = inst.jvm_args {
        for tok in extra.split_whitespace() {
            jvm_args.push(tok.to_string());
        }
    }

    if vanilla_json.get("arguments").is_some() {
        collect_args(&vanilla_json, "jvm", &vars, &mut jvm_args);
        if let Some(ref ljson) = loader_json {
            collect_args(ljson, "jvm", &vars, &mut jvm_args);
        }
    } else {
        jvm_args.push(format!("-Djava.library.path={}", natives_dir.display()));
        jvm_args.push("-cp".to_string());
        jvm_args.push(classpath);
    }

    // 9. Assemble game arguments
    let mut game_args: Vec<String> = Vec::new();
    if vanilla_json.get("arguments").is_some() {
        collect_args(&vanilla_json, "game", &vars, &mut game_args);
        if let Some(ref ljson) = loader_json {
            collect_args(ljson, "game", &vars, &mut game_args);
        }
    } else if let Some(legacy) = vanilla_json
        .get("minecraftArguments")
        .and_then(|v| v.as_str())
    {
        for tok in legacy.split_whitespace() {
            game_args.push(substitute_vars(tok, &vars));
        }
    }

    if inst.override_window {
        if inst.force_fullscreen.unwrap_or(false) {
            game_args.push("--fullscreen".to_string());
        } else {
            if let Some(w) = inst.game_width {
                game_args.push("--width".to_string());
                game_args.push(w.to_string());
            }
            if let Some(h) = inst.game_height {
                game_args.push("--height".to_string());
                game_args.push(h.to_string());
            }
        }
    }

    log_line(
        instance_svc,
        id,
        "INFO",
        format!(
            "Launching {} as '{}' ({})",
            main_class,
            account.username,
            if account.is_microsoft() {
                "Microsoft"
            } else {
                "Offline"
            }
        ),
    )
    .await;

    let mut cmd = Command::new(&java_bin);
    cmd.current_dir(&mc_dir)
        .args(&jvm_args)
        .arg(&main_class)
        .args(&game_args)
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());

    let mut child = cmd
        .spawn()
        .with_context(|| format!("Failed to spawn Java process: {java_bin}"))?;

    // Stream stdout & stderr into live logs
    if let Some(stdout) = child.stdout.take() {
        let svc = instance_svc.clone();
        let inst_id = id.clone();
        tokio::spawn(async move {
            let mut lines = BufReader::new(stdout).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                svc.append_live_log(&inst_id, line).await;
            }
        });
    }
    if let Some(stderr) = child.stderr.take() {
        let svc = instance_svc.clone();
        let inst_id = id.clone();
        tokio::spawn(async move {
            let mut lines = BufReader::new(stderr).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                svc.append_live_log(&inst_id, line).await;
            }
        });
    }

    Ok(child)
}
