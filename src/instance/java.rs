// SPDX-License-Identifier: GPL-3.0-or-later
//! Hive-managed isolated Java runtime manager (`~/.local/share/hive/java/`).
//! Downloads official Eclipse Temurin JREs from Adoptium so Hive never depends on system Java.

use anyhow::{anyhow, bail, Context, Result};
use reqwest::Client;
use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::time::Duration;

pub const SUPPORTED_JAVA_MAJORS: &[u32] = &[25, 21, 17, 8];

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ManagedJavaInfo {
    pub major: u32,
    pub path: String,
    pub managed: bool,
}

/// Returns the isolated Java directory: `~/.local/share/hive/java`
pub fn managed_java_dir() -> PathBuf {
    dirs::data_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("hive")
        .join("java")
}

/// Determine the recommended Java major version for a given Minecraft version string.
pub fn recommended_java_major(mc_version: &str) -> u32 {
    let parts: Vec<u32> = mc_version
        .split('.')
        .filter_map(|s| s.parse::<u32>().ok())
        .collect();
    if parts.len() >= 2 {
        let major = parts[0];
        let minor = parts[1];
        let patch = parts.get(2).copied().unwrap_or(0);
        // Minecraft 26.x+ requires Java 25
        if major >= 26 {
            return 25;
        }
        // Minecraft 1.20.5+ and 1.21.x require Java 21
        if major == 1 && (minor >= 21 || (minor == 20 && patch >= 5)) {
            return 21;
        }
        // Minecraft 1.17 – 1.20.4 require Java 17
        if major == 1 && minor >= 17 {
            return 17;
        }
    }
    8
}

/// Parse Java major version from a directory name like `java-21-temurin-jdk` or `temurin-17`.
fn parse_java_major_from_name(name: &str) -> u32 {
    let lower = name.to_ascii_lowercase();
    for token in lower.split(|c: char| !c.is_ascii_digit()) {
        if let Ok(n) = token.parse::<u32>() {
            if (8..=30).contains(&n) {
                return n;
            }
        }
    }
    0
}

fn java_bin_name() -> &'static str {
    if cfg!(windows) {
        "java.exe"
    } else {
        "java"
    }
}

/// List all Java runtimes managed by Hive under `~/.local/share/hive/java/`.
pub fn list_managed_javas() -> Vec<ManagedJavaInfo> {
    let root = managed_java_dir();
    let mut out = Vec::new();
    let Ok(entries) = std::fs::read_dir(&root) else {
        return out;
    };
    for entry in entries.flatten() {
        let p = entry.path();
        if !p.is_dir() {
            continue;
        }
        let bin = p.join("bin").join(java_bin_name());
        if bin.is_file() {
            let name = entry.file_name().to_string_lossy().to_string();
            let major = parse_java_major_from_name(&name);
            if major > 0 {
                out.push(ManagedJavaInfo {
                    major,
                    path: bin.to_string_lossy().to_string(),
                    managed: true,
                });
            }
        }
    }
    out.sort_by(|a, b| b.major.cmp(&a.major));
    out
}

/// Scan `/usr/lib/jvm/` on Linux for installed JDK/JRE runtimes.
fn list_system_jvms() -> Vec<ManagedJavaInfo> {
    #[allow(unused_mut)]
    let mut out: Vec<ManagedJavaInfo> = Vec::new();
    #[cfg(target_os = "linux")]
    {
        if let Ok(entries) = std::fs::read_dir("/usr/lib/jvm") {
            for entry in entries.flatten() {
                let p = entry.path();
                if !p.is_dir() {
                    continue;
                }
                let bin = p.join("bin").join("java");
                if bin.is_file() {
                    let name = entry.file_name().to_string_lossy().to_string();
                    let major = parse_java_major_from_name(&name);
                    if major > 0 {
                        out.push(ManagedJavaInfo {
                            major,
                            path: bin.to_string_lossy().to_string(),
                            managed: false,
                        });
                    }
                }
            }
        }
    }
    out.sort_by(|a, b| b.major.cmp(&a.major));
    out
}

/// Resolve the best Java binary for a specific required Java major version.
pub fn find_java_for_major(target: u32) -> Option<ManagedJavaInfo> {
    // 1. Exact match in Hive-managed directory (preferred)
    if let Some(found) = list_managed_javas().into_iter().find(|j| j.major == target) {
        return Some(found);
    }
    // 2. Exact match in system JVMs (e.g. /usr/lib/jvm/java-25-temurin-jdk)
    let sys_jvms = list_system_jvms();
    if let Some(found) = sys_jvms.iter().find(|j| j.major == target) {
        return Some(found.clone());
    }
    // 3. Nearest newer compatible system JVM if exact major isn't installed
    if let Some(found) = sys_jvms
        .iter()
        .filter(|j| j.major >= target)
        .min_by_key(|j| j.major)
    {
        return Some(found.clone());
    }
    // 4. Fallback to `which java`
    if let Ok(output) = std::process::Command::new("which").arg("java").output() {
        if output.status.success() {
            let path = String::from_utf8_lossy(&output.stdout).trim().to_string();
            if !path.is_empty() {
                return Some(ManagedJavaInfo {
                    major: target,
                    path,
                    managed: false,
                });
            }
        }
    }
    None
}

/// Resolve the best Java binary for a Minecraft version string.
pub fn find_java_for_mc(mc_version: &str) -> Option<ManagedJavaInfo> {
    find_java_for_major(recommended_java_major(mc_version))
}

fn adoptium_os() -> &'static str {
    if cfg!(target_os = "windows") {
        "windows"
    } else if cfg!(target_os = "macos") {
        "mac"
    } else {
        "linux"
    }
}

fn adoptium_arch() -> &'static str {
    if cfg!(target_arch = "aarch64") {
        "aarch64"
    } else {
        "x64"
    }
}

/// Download and install an Eclipse Temurin JRE from Adoptium into `~/.local/share/hive/java/java-{major}/`.
pub async fn install_managed_java(major: u32) -> Result<ManagedJavaInfo> {
    install_managed_java_with_progress(major, |_, _, _| {}).await
}

/// Download and install an Eclipse Temurin JRE with streaming byte progress.
pub async fn install_managed_java_with_progress<F>(
    major: u32,
    on_progress: F,
) -> Result<ManagedJavaInfo>
where
    F: Fn(f32, u64, u64) + Send + Sync + 'static,
{
    if !SUPPORTED_JAVA_MAJORS.contains(&major) {
        bail!("Unsupported Java major version: {major}");
    }
    let root = managed_java_dir();
    let target_dir = root.join(format!("java-{major}"));
    let bin = target_dir.join("bin").join(java_bin_name());
    if bin.is_file() {
        return Ok(ManagedJavaInfo {
            major,
            path: bin.to_string_lossy().to_string(),
            managed: true,
        });
    }

    tokio::fs::create_dir_all(&root).await?;
    let os = adoptium_os();
    let arch = adoptium_arch();
    let url = format!(
        "https://api.adoptium.net/v3/binary/latest/{major}/ga/{os}/{arch}/jre/hotspot/normal/eclipse"
    );

    let client = Client::builder()
        .user_agent("HiveLauncher/0.1.0")
        .connect_timeout(Duration::from_secs(20))
        .timeout(Duration::from_secs(300))
        .build()?;

    let mut resp = client
        .get(&url)
        .send()
        .await
        .with_context(|| format!("Downloading Java {major} from Adoptium"))?
        .error_for_status()
        .with_context(|| format!("Adoptium returned error for Java {major}"))?;

    let total = resp.content_length().unwrap_or(0);
    let ext = if cfg!(windows) { "zip" } else { "tar.gz" };
    let tmp_archive = root.join(format!(".tmp-java-{major}.{ext}"));
    let mut file = tokio::fs::File::create(&tmp_archive).await?;
    let mut downloaded: u64 = 0;
    let mut last_emit = std::time::Instant::now() - Duration::from_secs(1);

    use tokio::io::AsyncWriteExt;
    while let Some(chunk) = resp
        .chunk()
        .await
        .with_context(|| format!("Reading Java {major} stream"))?
    {
        file.write_all(&chunk).await?;
        downloaded += chunk.len() as u64;
        if last_emit.elapsed() >= Duration::from_millis(120) || (total > 0 && downloaded >= total) {
            last_emit = std::time::Instant::now();
            let frac = if total > 0 {
                (downloaded as f32 / total as f32).clamp(0.0, 1.0)
            } else {
                0.0
            };
            on_progress(frac, downloaded, total);
        }
    }
    file.flush().await?;
    drop(file);
    on_progress(1.0, downloaded, total.max(downloaded));

    if target_dir.exists() {
        let _ = tokio::fs::remove_dir_all(&target_dir).await;
    }
    tokio::fs::create_dir_all(&target_dir).await?;

    // Extract archive cleanly into target_dir (strip top-level folder)
    let extract_res = tokio::task::spawn_blocking({
        let tmp_archive = tmp_archive.clone();
        let target_dir = target_dir.clone();
        move || -> Result<()> {
            if cfg!(windows) {
                let file = std::fs::File::open(&tmp_archive)?;
                let mut zip = zip::ZipArchive::new(file)?;
                for i in 0..zip.len() {
                    let mut entry = zip.by_index(i)?;
                    let name = entry.name().to_string();
                    let rel = name.split_once('/').map(|(_, r)| r).unwrap_or(&name);
                    if rel.is_empty() {
                        continue;
                    }
                    let out_path = target_dir.join(rel);
                    if entry.is_dir() {
                        std::fs::create_dir_all(&out_path)?;
                    } else {
                        if let Some(parent) = out_path.parent() {
                            std::fs::create_dir_all(parent)?;
                        }
                        let mut out_file = std::fs::File::create(&out_path)?;
                        std::io::copy(&mut entry, &mut out_file)?;
                    }
                }
            } else {
                let status = std::process::Command::new("tar")
                    .arg("-xzf")
                    .arg(&tmp_archive)
                    .arg("-C")
                    .arg(&target_dir)
                    .arg("--strip-components=1")
                    .status()
                    .context("Running tar to extract Java runtime")?;
                if !status.success() {
                    return Err(anyhow!("tar extraction failed with status {status}"));
                }
            }
            Ok(())
        }
    })
    .await?;

    let _ = tokio::fs::remove_file(&tmp_archive).await;
    extract_res?;

    if !bin.is_file() {
        bail!("Java {major} extracted, but binary not found at {}", bin.display());
    }

    Ok(ManagedJavaInfo {
        major,
        path: bin.to_string_lossy().to_string(),
        managed: true,
    })
}

/// Remove a Hive-managed Java runtime directory.
pub async fn remove_managed_java(major: u32) -> Result<()> {
    let target_dir = managed_java_dir().join(format!("java-{major}"));
    if target_dir.exists() {
        tokio::fs::remove_dir_all(&target_dir).await?;
    }
    Ok(())
}
