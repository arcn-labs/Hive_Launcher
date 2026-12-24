// SPDX-License-Identifier: GPL-3.0-or-later
//! Unified modpack installer supporting Modrinth (.mrpack), CurseForge (.zip),
//! and Prism/MultiMC exported (.zip) archives.

use anyhow::{Context, Result};
use reqwest::header::{HeaderMap, HeaderValue, USER_AGENT};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs::File;
use std::io::{self, Read};
use std::path::{Component, Path, PathBuf};
use std::time::Duration;
use zip::ZipArchive;

use crate::explore::curseforge::{CURSEFORGE_API_KEY, CURSEFORGE_API_URL};
use crate::explore::modrinth;
use crate::instance::{global_instance_service, CreateInstanceParams, InstanceData, LoaderType};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ModpackInstallResult {
    pub instance_id: String,
    pub name: String,
    pub format: String,
    pub mc_version: String,
    pub loader: String,
    pub files_downloaded: usize,
    pub files_failed: usize,
    pub overrides_extracted: usize,
}

#[derive(Deserialize)]
struct MrIndex {
    name: String,
    #[serde(default)]
    dependencies: HashMap<String, String>,
    #[serde(default)]
    files: Vec<MrIndexFile>,
}

#[derive(Deserialize)]
struct MrIndexFile {
    path: String,
    #[serde(default)]
    downloads: Vec<String>,
    #[serde(default)]
    env: Option<MrIndexEnv>,
}

#[derive(Deserialize)]
struct MrIndexEnv {
    #[serde(default)]
    client: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfManifest {
    name: Option<String>,
    minecraft: CfMinecraft,
    #[serde(default)]
    files: Vec<CfManifestFile>,
    #[serde(default = "default_overrides")]
    overrides: String,
}

fn default_overrides() -> String {
    "overrides".to_string()
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfMinecraft {
    version: String,
    #[serde(default)]
    mod_loaders: Vec<CfModLoader>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfModLoader {
    id: String,
    #[serde(default)]
    primary: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CfManifestFile {
    #[serde(rename = "projectID")]
    project_id: u32,
    #[serde(rename = "fileID")]
    file_id: u32,
    #[serde(default = "default_true")]
    required: bool,
}

fn default_true() -> bool {
    true
}

fn http_client() -> reqwest::Client {
    let mut headers = HeaderMap::new();
    headers.insert(
        USER_AGENT,
        HeaderValue::from_static("ARC/Nectar-Minecraft-Launcher/0.1.0"),
    );
    reqwest::Client::builder()
        .default_headers(headers)
        .timeout(Duration::from_secs(45))
        .build()
        .unwrap_or_default()
}

fn cf_http_client() -> reqwest::Client {
    let mut headers = HeaderMap::new();
    headers.insert(
        USER_AGENT,
        HeaderValue::from_static("ARC/Nectar-Minecraft-Launcher/0.1.0"),
    );
    headers.insert("x-api-key", HeaderValue::from_static(CURSEFORGE_API_KEY));
    reqwest::Client::builder()
        .default_headers(headers)
        .timeout(Duration::from_secs(45))
        .build()
        .unwrap_or_default()
}

/// Sanitize a relative archive path to prevent zip-slip traversal attacks.
fn safe_join(base: &Path, rel: &str) -> Option<PathBuf> {
    let normalized = rel.replace('\\', "/");
    let mut out = base.to_path_buf();
    let mut has_normal = false;
    for comp in Path::new(&normalized).components() {
        match comp {
            Component::Normal(p) => {
                out.push(p);
                has_normal = true;
            }
            Component::CurDir => {}
            _ => return None,
        }
    }
    has_normal.then_some(out)
}

fn parse_mr_loader(deps: &HashMap<String, String>) -> (String, Option<String>) {
    if let Some(v) = deps.get("neoforge") {
        ("neoforge".to_string(), Some(v.clone()))
    } else if let Some(v) = deps.get("fabric-loader") {
        ("fabric".to_string(), Some(v.clone()))
    } else if let Some(v) = deps.get("quilt-loader") {
        ("quilt".to_string(), Some(v.clone()))
    } else if let Some(v) = deps.get("forge") {
        ("forge".to_string(), Some(v.clone()))
    } else {
        ("vanilla".to_string(), None)
    }
}

fn parse_cf_loader(loaders: &[CfModLoader]) -> (String, Option<String>) {
    let chosen = loaders
        .iter()
        .find(|l| l.primary)
        .or_else(|| loaders.first());
    let Some(loader) = chosen else {
        return ("vanilla".to_string(), None);
    };
    let id = loader.id.to_lowercase();
    if let Some(v) = id.strip_prefix("neoforge-") {
        ("neoforge".to_string(), Some(v.to_string()))
    } else if let Some(v) = id.strip_prefix("fabric-") {
        ("fabric".to_string(), Some(v.to_string()))
    } else if let Some(v) = id.strip_prefix("quilt-") {
        ("quilt".to_string(), Some(v.to_string()))
    } else if let Some(v) = id.strip_prefix("forge-") {
        ("forge".to_string(), Some(v.to_string()))
    } else {
        ("vanilla".to_string(), None)
    }
}

fn extract_overrides_from_archive(
    archive: &mut ZipArchive<File>,
    prefixes: &[&str],
    mc_dir: &Path,
) -> usize {
    let mut count = 0usize;
    for i in 0..archive.len() {
        let Ok(mut file) = archive.by_index(i) else {
            continue;
        };
        if file.is_dir() {
            continue;
        }
        let name = file.name().replace('\\', "/");
        for prefix in prefixes {
            if let Some(rel) = name.strip_prefix(prefix) {
                if let Some(dest) = safe_join(mc_dir, rel) {
                    if let Some(parent) = dest.parent() {
                        let _ = std::fs::create_dir_all(parent);
                    }
                    if let Ok(mut out) = File::create(&dest) {
                        if io::copy(&mut file, &mut out).is_ok() {
                            count += 1;
                        }
                    }
                }
                break;
            }
        }
    }
    count
}

async fn download_to_path(client: &reqwest::Client, url: &str, dest: &Path) -> Result<()> {
    if let Some(parent) = dest.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    let res = client.get(url).send().await?;
    if !res.status().is_success() {
        anyhow::bail!("HTTP {}", res.status());
    }
    let bytes = res.bytes().await?;
    tokio::fs::write(dest, bytes).await?;
    Ok(())
}

async fn create_instance_for_pack(
    name: String,
    mc_version: String,
    loader: String,
    loader_version: Option<String>,
) -> Result<InstanceData> {
    let svc = global_instance_service();
    let params = CreateInstanceParams {
        name,
        mc_version,
        loader: LoaderType::parse(&loader),
        loader_version,
        ram_mb: Some(4096),
        icon_config: None,
    };
    svc.create_instance(params)
        .await
        .map_err(|e| anyhow::anyhow!(e))
}

async fn apply_instance_metadata(
    client: &reqwest::Client,
    instance_dir: &Path,
    icon_url: Option<&str>,
    author: Option<&str>,
) {
    let mut updated_icon = false;
    if let Some(url) = icon_url.filter(|u| !u.trim().is_empty()) {
        let icon_dest = instance_dir.join("icon.png");
        if download_to_path(client, url.trim(), &icon_dest).await.is_ok() {
            updated_icon = true;
        }
    }

    let manifest_path = instance_dir.join("instance.json");
    if let Ok(content) = tokio::fs::read_to_string(&manifest_path).await {
        if let Ok(mut data) = serde_json::from_str::<InstanceData>(&content) {
            let mut changed = false;
            if let Some(a) = author.filter(|s| !s.trim().is_empty()) {
                data.author = Some(a.trim().to_string());
                changed = true;
            }
            if updated_icon {
                data.icon_path = Some(instance_dir.join("icon.png").to_string_lossy().to_string());
                data.icon_rev = data.icon_rev.saturating_add(1);
                changed = true;
            }
            if changed {
                if let Ok(json_str) = serde_json::to_string_pretty(&data) {
                    let _ = tokio::fs::write(&manifest_path, json_str).await;
                }
            }
        }
    }
}

/// Auto-detect and install a local modpack archive (.mrpack, CurseForge .zip, or Prism/MultiMC .zip).
pub async fn install_modpack_from_archive<F>(
    archive_path: &Path,
    name_override: Option<&str>,
    icon_url: Option<&str>,
    author: Option<&str>,
    on_progress: F,
) -> Result<ModpackInstallResult>
where
    F: Fn(f32, &str) + Send + Sync,
{
    if !archive_path.exists() {
        anyhow::bail!("Modpack file not found: {}", archive_path.display());
    }

    let file = File::open(archive_path).context("open modpack archive")?;
    let mut archive = ZipArchive::new(file).context("read zip archive")?;

    let has_mr = archive.by_name("modrinth.index.json").is_ok();
    let has_cf = archive.by_name("manifest.json").is_ok();
    let has_prism =
        archive.by_name("mmc-pack.json").is_ok() || archive.by_name("instance.cfg").is_ok();

    if has_mr {
        install_mrpack(&mut archive, name_override, icon_url, author, on_progress).await
    } else if has_cf {
        install_curseforge_zip(&mut archive, name_override, icon_url, author, on_progress).await
    } else if has_prism {
        install_prism_zip(&mut archive, archive_path, name_override, author, on_progress).await
    } else {
        anyhow::bail!("Unrecognized modpack format. Expected .mrpack (modrinth.index.json), CurseForge zip (manifest.json), or Prism/MultiMC zip.");
    }
}

async fn install_mrpack<F>(
    archive: &mut ZipArchive<File>,
    name_override: Option<&str>,
    icon_url: Option<&str>,
    author: Option<&str>,
    on_progress: F,
) -> Result<ModpackInstallResult>
where
    F: Fn(f32, &str) + Send + Sync,
{
    let mut index_str = String::new();
    archive
        .by_name("modrinth.index.json")?
        .read_to_string(&mut index_str)?;
    let index: MrIndex = serde_json::from_str(&index_str).context("parse modrinth.index.json")?;

    let mc_version = index
        .dependencies
        .get("minecraft")
        .cloned()
        .unwrap_or_else(|| "1.21.4".to_string());
    let (loader, loader_version) = parse_mr_loader(&index.dependencies);
    let pack_name = name_override
        .filter(|s| !s.trim().is_empty())
        .unwrap_or(&index.name)
        .to_string();

    on_progress(0.05, &format!("Creating instance {pack_name}…"));
    let instance = create_instance_for_pack(
        pack_name.clone(),
        mc_version.clone(),
        loader.clone(),
        loader_version,
    )
    .await?;

    let inst_dir = PathBuf::from(instance.game_dir.unwrap_or_default());
    let mc_dir = inst_dir.join("minecraft");
    let client = http_client();
    apply_instance_metadata(&client, &inst_dir, icon_url, author).await;

    on_progress(0.12, "Extracting overrides…");
    let overrides_extracted =
        extract_overrides_from_archive(archive, &["overrides/", "client-overrides/"], &mc_dir);

    let mut downloaded = 0usize;
    let mut failed = 0usize;

    let to_download: Vec<(String, PathBuf)> = index
        .files
        .into_iter()
        .filter(|f| {
            f.env
                .as_ref()
                .map(|e| e.client != "unsupported")
                .unwrap_or(true)
        })
        .filter_map(|f| {
            let url = f.downloads.into_iter().next()?;
            let dest = safe_join(&mc_dir, &f.path)?;
            Some((url, dest))
        })
        .collect();

    let total_files = to_download.len().max(1);
    for chunk in to_download.chunks(8) {
        let mut set = tokio::task::JoinSet::new();
        for (url, dest) in chunk {
            let c = client.clone();
            let u = url.clone();
            let d = dest.clone();
            set.spawn(async move { download_to_path(&c, &u, &d).await });
        }
        while let Some(res) = set.join_next().await {
            if matches!(res, Ok(Ok(()))) {
                downloaded += 1;
            } else {
                failed += 1;
            }
            let done_cnt = downloaded + failed;
            let pct = 0.15 + 0.85 * (done_cnt as f32 / total_files as f32);
            on_progress(pct, &format!("Downloading files ({done_cnt}/{total_files})…"));
        }
    }

    Ok(ModpackInstallResult {
        instance_id: instance.id,
        name: pack_name,
        format: "mrpack".to_string(),
        mc_version,
        loader,
        files_downloaded: downloaded,
        files_failed: failed,
        overrides_extracted,
    })
}

async fn install_curseforge_zip<F>(
    archive: &mut ZipArchive<File>,
    name_override: Option<&str>,
    icon_url: Option<&str>,
    author: Option<&str>,
    on_progress: F,
) -> Result<ModpackInstallResult>
where
    F: Fn(f32, &str) + Send + Sync,
{
    let mut manifest_str = String::new();
    archive
        .by_name("manifest.json")?
        .read_to_string(&mut manifest_str)?;
    let manifest: CfManifest = serde_json::from_str(&manifest_str).context("parse manifest.json")?;

    let mc_version = manifest.minecraft.version.clone();
    let (loader, loader_version) = parse_cf_loader(&manifest.minecraft.mod_loaders);
    let pack_name = name_override
        .filter(|s| !s.trim().is_empty())
        .or(manifest.name.as_deref())
        .unwrap_or("CurseForge Modpack")
        .to_string();

    on_progress(0.05, &format!("Creating instance {pack_name}…"));
    let instance = create_instance_for_pack(
        pack_name.clone(),
        mc_version.clone(),
        loader.clone(),
        loader_version,
    )
    .await?;

    let inst_dir = PathBuf::from(instance.game_dir.unwrap_or_default());
    let mc_dir = inst_dir.join("minecraft");
    let mods_dir = mc_dir.join("mods");
    let _ = tokio::fs::create_dir_all(&mods_dir).await;

    let dl_client = http_client();
    apply_instance_metadata(&dl_client, &inst_dir, icon_url, author).await;

    on_progress(0.12, "Extracting overrides…");
    let ov_prefix = format!("{}/", manifest.overrides.trim_end_matches('/'));
    let overrides_extracted = extract_overrides_from_archive(archive, &[&ov_prefix], &mc_dir);

    let cf_client = cf_http_client();
    let mut downloaded = 0usize;
    let mut failed = 0usize;

    let file_ids: Vec<u32> = manifest
        .files
        .iter()
        .filter(|f| f.required)
        .map(|f| f.file_id)
        .collect();

    if !file_ids.is_empty() {
        let mut to_download: Vec<(String, PathBuf)> = Vec::new();
        for batch in file_ids.chunks(50) {
            let body = serde_json::json!({ "fileIds": batch });
            let res = cf_client
                .post(format!("{CURSEFORGE_API_URL}/mods/files"))
                .json(&body)
                .send()
                .await;
            if let Ok(r) = res {
                if let Ok(val) = r.json::<serde_json::Value>().await {
                    if let Some(arr) = val.get("data").and_then(|d| d.as_array()) {
                        for item in arr {
                            let Some(fname) = item.get("fileName").and_then(|v| v.as_str()) else {
                                continue;
                            };
                            if let Some(url) = item.get("downloadUrl").and_then(|v| v.as_str()) {
                                if !url.is_empty() {
                                    to_download.push((url.to_string(), mods_dir.join(fname)));
                                } else {
                                    failed += 1;
                                }
                            } else {
                                failed += 1;
                            }
                        }
                    }
                }
            }
        }

        let total_files = to_download.len().max(1);
        for chunk in to_download.chunks(8) {
            let mut set = tokio::task::JoinSet::new();
            for (url, dest) in chunk {
                let c = dl_client.clone();
                let u = url.clone();
                let d = dest.clone();
                set.spawn(async move { download_to_path(&c, &u, &d).await });
            }
            while let Some(res) = set.join_next().await {
                if matches!(res, Ok(Ok(()))) {
                    downloaded += 1;
                } else {
                    failed += 1;
                }
                let done_cnt = downloaded + failed;
                let pct = 0.2 + 0.8 * (done_cnt as f32 / total_files as f32);
                on_progress(pct, &format!("Downloading mods ({done_cnt}/{total_files})…"));
            }
        }
    }

    Ok(ModpackInstallResult {
        instance_id: instance.id,
        name: pack_name,
        format: "curseforge".to_string(),
        mc_version,
        loader,
        files_downloaded: downloaded,
        files_failed: failed,
        overrides_extracted,
    })
}

async fn install_prism_zip<F>(
    archive: &mut ZipArchive<File>,
    archive_path: &Path,
    name_override: Option<&str>,
    author: Option<&str>,
    on_progress: F,
) -> Result<ModpackInstallResult>
where
    F: Fn(f32, &str) + Send + Sync,
{
    let mut mc_version = "1.21.4".to_string();
    let mut loader = "vanilla".to_string();
    let mut loader_version: Option<String> = None;

    if let Ok(mut f) = archive.by_name("mmc-pack.json") {
        let mut s = String::new();
        if f.read_to_string(&mut s).is_ok() {
            if let Ok(val) = serde_json::from_str::<serde_json::Value>(&s) {
                if let Some(comps) = val.get("components").and_then(|c| c.as_array()) {
                    for comp in comps {
                        let uid = comp.get("uid").and_then(|u| u.as_str()).unwrap_or("");
                        let ver = comp.get("version").and_then(|v| v.as_str()).unwrap_or("");
                        match uid {
                            "net.minecraft" => mc_version = ver.to_string(),
                            "net.fabricmc.fabric-loader" => {
                                loader = "fabric".to_string();
                                loader_version = Some(ver.to_string());
                            }
                            "net.neoforged" => {
                                loader = "neoforge".to_string();
                                loader_version = Some(ver.to_string());
                            }
                            "net.minecraftforge" => {
                                loader = "forge".to_string();
                                loader_version = Some(ver.to_string());
                            }
                            "org.quiltmc.quilt-loader" => {
                                loader = "quilt".to_string();
                                loader_version = Some(ver.to_string());
                            }
                            _ => {}
                        }
                    }
                }
            }
        }
    }

    let fallback_name = archive_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("Imported Modpack");
    let pack_name = name_override
        .filter(|s| !s.trim().is_empty())
        .unwrap_or(fallback_name)
        .to_string();

    on_progress(0.15, &format!("Creating instance {pack_name}…"));
    let instance = create_instance_for_pack(
        pack_name.clone(),
        mc_version.clone(),
        loader.clone(),
        loader_version,
    )
    .await?;

    let inst_dir = PathBuf::from(instance.game_dir.unwrap_or_default());
    let mc_dir = inst_dir.join("minecraft");

    // Extract bundled icon.png if present in archive
    if let Ok(mut icon_file) = archive.by_name("icon.png") {
        if let Ok(mut out) = File::create(inst_dir.join("icon.png")) {
            let _ = io::copy(&mut icon_file, &mut out);
        }
    }
    let dl_client = http_client();
    apply_instance_metadata(&dl_client, &inst_dir, None, author).await;

    on_progress(0.5, "Extracting instance files…");
    let overrides_extracted =
        extract_overrides_from_archive(archive, &[".minecraft/", "minecraft/"], &mc_dir);

    Ok(ModpackInstallResult {
        instance_id: instance.id,
        name: pack_name,
        format: "prism".to_string(),
        mc_version,
        loader,
        files_downloaded: 0,
        files_failed: 0,
        overrides_extracted,
    })
}

/// Download a remote modpack (.mrpack from Modrinth or .zip from CurseForge) and install it
/// with its real icon, creator/source attribution, and live progress reporting.
pub async fn install_modpack_from_remote<F>(
    source: &str,
    project_id: &str,
    name_override: Option<&str>,
    on_progress: F,
) -> Result<ModpackInstallResult>
where
    F: Fn(f32, &str) + Send + Sync,
{
    let client = http_client();
    on_progress(0.02, "Fetching modpack info…");

    let (download_url, ext, icon_url, author_label) = match source.to_lowercase().as_str() {
        "curseforge" => {
            let detail = crate::explore::curseforge::get_project_detail(project_id).await.ok();
            let icon = detail.as_ref().map(|d| d.icon_url.clone()).filter(|s| !s.is_empty());
            let author = detail
                .as_ref()
                .map(|d| d.author.clone())
                .filter(|s| !s.is_empty())
                .map(|a| format!("{a} (CurseForge)"))
                .or_else(|| Some("CurseForge".to_string()));
            let files = crate::explore::curseforge::get_project_versions(project_id, None, None).await?;
            let best = files.first().context("no CurseForge modpack files found")?;
            let url = best
                .download_url
                .clone()
                .context("CurseForge modpack file has no direct download URL")?;
            (url, "zip", icon, author)
        }
        _ => {
            let detail = modrinth::get_project_detail(project_id).await.ok();
            let icon = detail.as_ref().map(|d| d.icon_url.clone()).filter(|s| !s.is_empty());
            let author = Some("Modrinth".to_string());
            let versions = modrinth::get_project_versions(project_id, None, None).await?;
            let best = versions.first().context("no Modrinth modpack versions found")?;
            let file = best
                .files
                .iter()
                .find(|f| f.primary)
                .or_else(|| best.files.first())
                .context("no .mrpack file found in latest version")?;
            (file.url.clone(), "mrpack", icon, author)
        }
    };

    on_progress(0.08, "Downloading modpack archive…");
    let tmp_path = std::env::temp_dir().join(format!(
        "nectar-modpack-{}-{}.{ext}",
        project_id,
        uuid::Uuid::new_v4()
    ));
    download_to_path(&client, &download_url, &tmp_path).await?;
    let res = install_modpack_from_archive(
        &tmp_path,
        name_override,
        icon_url.as_deref(),
        author_label.as_deref(),
        on_progress,
    )
    .await;
    let _ = tokio::fs::remove_file(&tmp_path).await;
    res
}
