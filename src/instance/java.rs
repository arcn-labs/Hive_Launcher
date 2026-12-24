// SPDX-License-Identifier: GPL-3.0-or-later
//! Nectar-managed isolated Java runtime manager (`~/.local/share/nectar/java/`).

use serde::{Deserialize, Serialize};
use std::path::PathBuf;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ManagedJavaInfo {
    pub major: u32,
    pub path: String,
    pub managed: bool,
}

/// Returns the isolated Java directory: `~/.local/share/nectar/java`
pub fn managed_java_dir() -> PathBuf {
    dirs::data_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("nectar")
        .join("java")
}

/// Determine the recommended Java major version for a given Minecraft version string.
pub fn recommended_java_major(mc_version: &str) -> u32 {
    let parts: Vec<u32> = mc_version
        .split('.')
        .filter_map(|s| s.parse::<u32>().ok())
        .collect();
    if parts.len() >= 2 {
        let minor = parts[1];
        let patch = parts.get(2).copied().unwrap_or(0);
        if parts[0] >= 26 || (parts[0] == 1 && (minor >= 21 || (minor == 20 && patch >= 5))) {
            return 21;
        }
        if parts[0] == 1 && minor >= 17 {
            return 17;
        }
    }
    8
}

/// List all Java runtimes managed by Nectar under `~/.local/share/nectar/java/`.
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
        let bin = p.join("bin").join(if cfg!(windows) { "java.exe" } else { "java" });
        if bin.is_file() {
            let name = entry.file_name().to_string_lossy().to_string();
            let major = name
                .trim_start_matches("java-")
                .trim_start_matches("temurin-")
                .parse::<u32>()
                .unwrap_or(0);
            out.push(ManagedJavaInfo {
                major,
                path: bin.to_string_lossy().to_string(),
                managed: true,
            });
        }
    }
    out.sort_by(|a, b| b.major.cmp(&a.major));
    out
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

/// Scan `/usr/lib/jvm/` on Linux for installed JDK/JRE runtimes.
fn list_system_jvms() -> Vec<ManagedJavaInfo> {
    let mut out = Vec::new();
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

/// Resolve the best Java binary for a Minecraft version (managed runtime first, then matching system JVM, then PATH).
pub fn find_java_for_mc(mc_version: &str) -> Option<ManagedJavaInfo> {
    let target = recommended_java_major(mc_version);
    // 1. Exact match in Nectar-managed directory
    if let Some(found) = list_managed_javas().into_iter().find(|j| j.major == target) {
        return Some(found);
    }
    // 2. Exact match in system JVMs (e.g. /usr/lib/jvm/java-21-temurin-jdk)
    let sys_jvms = list_system_jvms();
    if let Some(found) = sys_jvms.iter().find(|j| j.major == target) {
        return Some(found.clone());
    }
    // 3. Nearest newer compatible system JVM if exact major isn't installed
    if let Some(found) = sys_jvms.iter().filter(|j| j.major >= target).min_by_key(|j| j.major) {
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
