// SPDX-License-Identifier: GPL-3.0-or-later
//! Scans the local device for installed Minecraft launchers and imports instances safely.

use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

use crate::instance::{global_instance_service, CreateInstanceParams, LoaderType};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DetectedLauncher {
    pub id: String,
    pub name: String,
    pub instances_dir: String,
    pub instance_count: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ExternalInstance {
    pub name: String,
    pub path: String,
    pub launcher_id: String,
    pub mc_version: String,
    pub loader: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ImportSummary {
    pub imported: usize,
    pub failed: usize,
    pub new_ids: Vec<String>,
}

fn known_launchers() -> Vec<(&'static str, &'static str, Vec<PathBuf>)> {
    let home = dirs::home_dir().unwrap_or_default();
    let data = dirs::data_dir().unwrap_or_else(|| home.join(".local/share"));

    vec![
        (
            "prism",
            "Prism Launcher",
            vec![
                data.join("PrismLauncher/instances"),
                home.join(".var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher/instances"),
            ],
        ),
        (
            "modrinth",
            "Modrinth App",
            vec![
                data.join("ModrinthApp/profiles"),
                home.join(".var/app/com.modrinth.ModrinthApp/data/ModrinthApp/profiles"),
            ],
        ),
        (
            "multimc",
            "MultiMC",
            vec![data.join("multimc/instances"), home.join("MultiMC/instances")],
        ),
        (
            "curseforge",
            "CurseForge",
            vec![home.join("Documents/curseforge/minecraft/Instances")],
        ),
        (
            "atlauncher",
            "ATLauncher",
            vec![
                data.join("ATLauncher/instances"),
                home.join(".var/app/com.atlauncher.ATLauncher/data/ATLauncher/instances"),
            ],
        ),
    ]
}

fn read_prism_meta(dir: &Path) -> (String, String, String) {
    let mut name = dir
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("Instance")
        .to_string();
    let mut mc_version = "1.21.4".to_string();
    let mut loader = "vanilla".to_string();

    if let Ok(cfg) = std::fs::read_to_string(dir.join("instance.cfg")) {
        for line in cfg.lines() {
            if let Some(v) = line.strip_prefix("name=") {
                if !v.trim().is_empty() {
                    name = v.trim().to_string();
                }
            }
        }
    }
    if let Ok(s) = std::fs::read_to_string(dir.join("mmc-pack.json")) {
        if let Ok(val) = serde_json::from_str::<serde_json::Value>(&s) {
            if let Some(comps) = val.get("components").and_then(|c| c.as_array()) {
                for comp in comps {
                    let uid = comp.get("uid").and_then(|u| u.as_str()).unwrap_or("");
                    let ver = comp.get("version").and_then(|v| v.as_str()).unwrap_or("");
                    match uid {
                        "net.minecraft" => mc_version = ver.to_string(),
                        "net.fabricmc.fabric-loader" => loader = "fabric".to_string(),
                        "net.neoforged" => loader = "neoforge".to_string(),
                        "net.minecraftforge" => loader = "forge".to_string(),
                        "org.quiltmc.quilt-loader" => loader = "quilt".to_string(),
                        _ => {}
                    }
                }
            }
        }
    }
    (name, mc_version, loader)
}

fn read_curseforge_meta(dir: &Path) -> (String, String, String) {
    let fallback = dir
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("Instance")
        .to_string();
    if let Ok(s) = std::fs::read_to_string(dir.join("minecraftinstance.json")) {
        if let Ok(val) = serde_json::from_str::<serde_json::Value>(&s) {
            let name = val
                .get("name")
                .and_then(|v| v.as_str())
                .unwrap_or(&fallback)
                .to_string();
            let mc_version = val
                .get("gameVersion")
                .and_then(|v| v.as_str())
                .unwrap_or("1.21.4")
                .to_string();
            let loader_raw = val
                .get("baseModLoader")
                .and_then(|b| b.get("name"))
                .and_then(|n| n.as_str())
                .unwrap_or("")
                .to_lowercase();
            let loader = if loader_raw.contains("neoforge") {
                "neoforge"
            } else if loader_raw.contains("fabric") {
                "fabric"
            } else if loader_raw.contains("quilt") {
                "quilt"
            } else if loader_raw.contains("forge") {
                "forge"
            } else {
                "vanilla"
            }
            .to_string();
            return (name, mc_version, loader);
        }
    }
    (fallback, "1.21.4".to_string(), "vanilla".to_string())
}

fn list_dir_instances(launcher_id: &str, dir: &Path) -> Vec<ExternalInstance> {
    let mut out = Vec::new();
    let Ok(entries) = std::fs::read_dir(dir) else {
        return out;
    };
    for entry in entries.flatten() {
        let p = entry.path();
        if !p.is_dir() {
            continue;
        }
        let fname = p.file_name().and_then(|s| s.to_str()).unwrap_or("");
        if fname.starts_with('.') || fname == "_LAUNCHER_TEMP" {
            continue;
        }
        let (name, mc_version, loader) = match launcher_id {
            "prism" | "multimc" => read_prism_meta(&p),
            "curseforge" => read_curseforge_meta(&p),
            _ => (fname.to_string(), "1.21.4".to_string(), "vanilla".to_string()),
        };
        out.push(ExternalInstance {
            name,
            path: p.to_string_lossy().to_string(),
            launcher_id: launcher_id.to_string(),
            mc_version,
            loader,
        });
    }
    out.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    out
}

/// Scan the device for installed launchers that have instances available to import.
pub fn scan_launchers() -> Vec<DetectedLauncher> {
    let mut found = Vec::new();
    for (id, name, candidates) in known_launchers() {
        for dir in candidates {
            if dir.is_dir() {
                let instances = list_dir_instances(id, &dir);
                found.push(DetectedLauncher {
                    id: id.to_string(),
                    name: name.to_string(),
                    instances_dir: dir.to_string_lossy().to_string(),
                    instance_count: instances.len(),
                });
                break;
            }
        }
    }
    found
}

/// List all instances found for a given launcher ID.
pub fn list_launcher_instances(launcher_id: &str) -> Vec<ExternalInstance> {
    for (id, _, candidates) in known_launchers() {
        if id == launcher_id {
            for dir in candidates {
                if dir.is_dir() {
                    return list_dir_instances(id, &dir);
                }
            }
        }
    }
    Vec::new()
}

fn copy_dir_recursive(src: &Path, dst: &Path) -> std::io::Result<()> {
    std::fs::create_dir_all(dst)?;
    for entry in std::fs::read_dir(src)? {
        let entry = entry?;
        let ty = entry.file_type()?;
        let dst_path = dst.join(entry.file_name());
        if ty.is_dir() {
            copy_dir_recursive(&entry.path(), &dst_path)?;
        } else if ty.is_file() {
            std::fs::copy(entry.path(), dst_path)?;
        }
    }
    Ok(())
}

/// Safely copy one or more external instances into Nectar without deleting the originals.
pub async fn import_external_instances(launcher_id: &str, paths: Vec<String>) -> ImportSummary {
    let svc = global_instance_service();
    let mut imported = 0usize;
    let mut failed = 0usize;
    let mut new_ids = Vec::new();

    for p_str in paths {
        let src = PathBuf::from(&p_str);
        if !src.is_dir() {
            failed += 1;
            continue;
        }
        let (name, mc_version, loader) = match launcher_id {
            "prism" | "multimc" => read_prism_meta(&src),
            "curseforge" => read_curseforge_meta(&src),
            _ => (
                src.file_name()
                    .and_then(|s| s.to_str())
                    .unwrap_or("Imported")
                    .to_string(),
                "1.21.4".to_string(),
                "vanilla".to_string(),
            ),
        };

        let created = svc
            .create_instance(CreateInstanceParams {
                name,
                mc_version,
                loader: LoaderType::parse(&loader),
                loader_version: None,
                ram_mb: Some(4096),
                icon_config: None,
            })
            .await;

        let Ok(inst) = created else {
            failed += 1;
            continue;
        };

        let dest_mc = PathBuf::from(inst.game_dir.unwrap_or_default()).join("minecraft");
        let src_mc = if src.join(".minecraft").is_dir() {
            src.join(".minecraft")
        } else if src.join("minecraft").is_dir() {
            src.join("minecraft")
        } else {
            src.clone()
        };

        if copy_dir_recursive(&src_mc, &dest_mc).is_ok() {
            imported += 1;
            new_ids.push(inst.id);
        } else {
            failed += 1;
        }
    }

    ImportSummary {
        imported,
        failed,
        new_ids,
    }
}

/// Delete explicitly confirmed external instance folders (safety-restricted to known launcher dirs).
pub fn delete_external_instances(paths: Vec<String>) -> Result<usize, String> {
    let allowed_roots: Vec<PathBuf> = known_launchers()
        .into_iter()
        .flat_map(|(_, _, cands)| cands)
        .filter(|d| d.is_dir())
        .collect();

    let mut deleted = 0usize;
    for p_str in paths {
        let target = PathBuf::from(&p_str);
        if !target.is_dir() {
            continue;
        }
        let allowed = allowed_roots.iter().any(|root| target.starts_with(root) && target != *root);
        if !allowed {
            continue;
        }
        std::fs::remove_dir_all(&target)
            .map_err(|e| format!("Failed to delete {}: {e}", target.display()))?;
        deleted += 1;
    }
    Ok(deleted)
}
