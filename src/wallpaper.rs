// SPDX-License-Identifier: GPL-3.0-or-later
//! Desktop wallpaper seed color and Material You / Bloom scheme extraction.
//!
//! Discovers the current wallpaper across GNOME, Cinnamon, MATE, Budgie,
//! KDE Plasma, Hyprland (`hyprpaper`), Nitrogen, and `feh` (`~/.fehbg`),
//! downsamples it, and extracts Material 3 tonal seeds and full color schemes.

use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::Mutex;
use std::time::SystemTime;

use material_colors::color::Rgb;

use crate::palette;

#[derive(Debug, Clone, PartialEq, Eq)]
enum Source {
    Image { path: PathBuf, modified: Option<SystemTime>, len: u64 },
    Solid(Rgb),
}

static LAST: Mutex<Option<(Source, Option<Rgb>)>> = Mutex::new(None);

/// Returns the Material You seed color for the current desktop wallpaper,
/// caching the result until the wallpaper file changes.
pub fn seed() -> Option<Rgb> {
    let source = current_source()?;
    let mut last = LAST.lock().unwrap_or_else(|e| e.into_inner());
    if let Some((prev, cached)) = last.as_ref()
        && prev == &source
    {
        return *cached;
    }
    let computed = match &source {
        Source::Image { path, .. } => {
            tracing::debug!("Found desktop wallpaper: {}", path.display());
            seed_from_path(path)
        }
        Source::Solid(rgb) => {
            tracing::debug!("Found desktop wallpaper solid color: {:?}", rgb);
            palette::seed_from_pixels(&[*rgb])
        }
    };
    tracing::debug!("Extracted wallpaper seed: {:?}", computed.map(|s| format!("#{:06X}", s.as_u32())));
    *last = Some((source, computed));
    computed
}

/// Returns the JSON-encoded ThemeScheme for the current desktop wallpaper.
pub fn scheme_json() -> Option<String> {
    let s = seed()?;
    Some(palette::scheme_json(s).to_string())
}

/// Returns the catalog of built-in shader wallpapers for Nectar.
pub fn wallpapers_catalog_json() -> String {
    let list = [
        ("cherry_rainbow", "Cherry Rainbow", "cherry_rainbow.jpg"),
        ("cherry_pagoda", "Cherry Pagoda", "cherry_pagoda.jpg"),
        ("ocean_cliffs", "Ocean Cliffs", "ocean_cliffs.jpg"),
        ("starry_night", "Starry Night", "starry_night.jpg"),
        ("new_dawn", "New Dawn", "new_dawn.jpg"),
        ("peaceful_day", "Peaceful Day", "peaceful_day.jpg"),
        ("lonesome_tree", "Lonesome Tree", "lonesome_tree.jpg"),
        ("golden_dusk", "Golden Dusk", "golden_dusk.jpg"),
        ("misty_fjord", "Misty Fjord", "misty_fjord.jpg"),
        ("desert_sunset", "Desert Sunset", "desert_sunset.jpg"),
        ("midnight_ocean", "Midnight Ocean", "midnight_ocean.jpg"),
        ("lush_meadow", "Lush Meadow", "lush_meadow.jpg"),
        ("autumn_twilight", "Autumn Twilight", "autumn_twilight.jpg"),
        ("frozen_peaks", "Frozen Peaks", "frozen_peaks.jpg"),
        ("crystal_caves", "Crystal Caves", "crystal_caves.jpg"),
        ("crimson_depths", "Crimson Depths", "crimson_depths.jpg"),
    ];
    let items: Vec<serde_json::Value> = list.iter().map(|(id, name, file)| {
        serde_json::json!({
            "id": id,
            "name": name,
            "file": file,
            "source": format!("qrc:/wallpapers/{file}")
        })
    }).collect();
    serde_json::to_string(&items).unwrap_or_else(|_| "[]".to_string())
}

fn current_source() -> Option<Source> {
    if let Some(path) = current_wallpaper_path()
        && let Ok(meta) = fs::metadata(&path)
        && meta.is_file()
    {
        return Some(Source::Image { path, modified: meta.modified().ok(), len: meta.len() });
    }
    gnome_solid_color().map(Source::Solid)
}

fn sample_grid(path: &Path) -> Option<(u32, u32, Vec<Rgb>)> {
    let bytes = fs::read(path).ok()?;
    let out = crate::bridge::native::ffi::decode_image(&bytes);
    if out.len() < 8 {
        return None;
    }
    let width = u32::from_le_bytes(out[0..4].try_into().ok()?);
    let height = u32::from_le_bytes(out[4..8].try_into().ok()?);
    let bgra = &out[8..];
    if width == 0 || height == 0 || bgra.len() < (width as usize) * (height as usize) * 4 {
        return None;
    }

    let step = (((width as u64 * height as u64) / 4096) as f64).sqrt().floor() as usize;
    let step = step.max(1);
    let dw = (width as usize).div_ceil(step) as u32;
    let dh = (height as usize).div_ceil(step) as u32;
    let mut downsampled = Vec::with_capacity((dw * dh) as usize);
    let stride = width as usize * 4;
    for y in (0..height as usize).step_by(step) {
        let row = y * stride;
        for x in (0..width as usize).step_by(step) {
            let idx = row + x * 4;
            if idx + 2 < bgra.len() {
                downsampled.push(Rgb::new(bgra[idx + 2], bgra[idx + 1], bgra[idx]));
            }
        }
    }
    Some((dw, dh, downsampled))
}

pub fn seed_from_path(path: &Path) -> Option<Rgb> {
    let (w, h, pixels) = sample_grid(path)?;
    palette::seed_from_grid(&pixels, w, h).or_else(|| palette::seed_from_pixels(&pixels))
}

fn expand_tilde(path_str: &str) -> PathBuf {
    if let Some(rest) = path_str.strip_prefix("~/")
        && let Some(home) = dirs::home_dir()
    {
        return home.join(rest);
    }
    if let Some(rest) = path_str.strip_prefix("$HOME/")
        && let Some(home) = dirs::home_dir()
    {
        return home.join(rest);
    }
    PathBuf::from(path_str)
}

fn percent_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let (Some(hi), Some(lo)) =
                ((bytes[i + 1] as char).to_digit(16), (bytes[i + 2] as char).to_digit(16))
        {
            out.push(((hi << 4) | lo) as u8);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub fn parse_gsettings_wallpaper_uri(raw: &str) -> Option<PathBuf> {
    let trimmed = raw
        .trim()
        .strip_prefix("@as ")
        .unwrap_or(raw.trim())
        .trim()
        .trim_matches('\'')
        .trim_matches('"')
        .trim();
    if trimmed.is_empty() || trimmed == "none" {
        return None;
    }
    let without_scheme = trimmed.strip_prefix("file://").unwrap_or(trimmed);
    let decoded = percent_decode(without_scheme);
    let cleaned = decoded.trim();
    if cleaned.is_empty() { None } else { Some(expand_tilde(cleaned)) }
}

pub fn parse_kde_wallpaper_config(content: &str) -> Option<PathBuf> {
    // Parse containment sections so we prefer the active primary screen (lastScreen=0)
    // instead of blindly grabbing the last Image= line (which can be a stale disconnected screen).
    let mut primary_screen_img: Option<PathBuf> = None;
    let mut first_img: Option<PathBuf> = None;
    let mut screen_map: std::collections::HashMap<String, i32> = std::collections::HashMap::new();
    let mut images: Vec<(String, PathBuf)> = Vec::new();
    let mut cur_containment: Option<String> = None;

    for raw in content.lines() {
        let line = raw.trim();
        if line.starts_with('[') && line.ends_with(']') {
            let inner = &line[1..line.len() - 1];
            if let Some(rest) = inner.strip_prefix("Containments][") {
                let cid = rest.split("][").next().unwrap_or(rest).to_string();
                cur_containment = Some(cid);
            } else {
                cur_containment = None;
            }
            continue;
        }
        let Some(ref cid) = cur_containment else {
            continue;
        };
        if let Some(val) = line.strip_prefix("lastScreen=") {
            if let Ok(screen) = val.trim().parse::<i32>() {
                screen_map.insert(cid.clone(), screen);
            }
        } else if let Some(rest) = line.strip_prefix("Image=") {
            if let Some(path) = parse_gsettings_wallpaper_uri(rest)
                && path.extension().is_some()
            {
                if first_img.is_none() {
                    first_img = Some(path.clone());
                }
                images.push((cid.clone(), path));
            }
        }
    }

    for (cid, path) in images {
        if screen_map.get(&cid).copied() == Some(0) {
            primary_screen_img = Some(path);
            break;
        }
    }

    primary_screen_img.or(first_img)
}

pub fn parse_fehbg_wallpaper(content: &str) -> Option<PathBuf> {
    for line in content.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') || !line.contains("feh") {
            continue;
        }
        if let Some(end_quote) = line.rfind('\'')
            && let Some(start_quote) = line[..end_quote].rfind('\'')
        {
            let token = line[start_quote + 1..end_quote].trim();
            if !token.is_empty() && !token.starts_with('-') {
                return Some(expand_tilde(token));
            }
        }
        if let Some(end_quote) = line.rfind('"')
            && let Some(start_quote) = line[..end_quote].rfind('"')
        {
            let token = line[start_quote + 1..end_quote].trim();
            if !token.is_empty() && !token.starts_with('-') {
                return Some(expand_tilde(token));
            }
        }
    }
    None
}

pub fn parse_nitrogen_wallpaper(content: &str) -> Option<PathBuf> {
    for line in content.lines() {
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("file=") {
            let trimmed = rest.trim();
            if !trimmed.is_empty() {
                return Some(expand_tilde(trimmed));
            }
        }
    }
    None
}

pub fn parse_hyprpaper_wallpaper(content: &str) -> Option<PathBuf> {
    for line in content.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some(rest) = line.strip_prefix("wallpaper") {
            let rest = rest.trim_start();
            if let Some(rhs) = rest.strip_prefix('=') {
                let rhs = rhs.trim();
                let path_part = match rhs.split_once(',') {
                    Some((_, path)) => path.trim(),
                    None => rhs,
                };
                let unquoted = path_part.trim_matches('\'').trim_matches('"').trim();
                if !unquoted.is_empty() {
                    return Some(expand_tilde(unquoted));
                }
            }
        }
    }
    None
}

pub fn current_wallpaper_path() -> Option<PathBuf> {
    // 1. KDE Plasma config
    if let Some(config) = dirs::config_dir() {
        let kde_rc = config.join("plasma-org.kde.plasma.desktop-appletsrc");
        if let Ok(content) = fs::read_to_string(&kde_rc)
            && let Some(candidate) = parse_kde_wallpaper_config(&content)
            && candidate.is_file()
        {
            return Some(candidate);
        }

        let hypr_conf = config.join("hypr").join("hyprpaper.conf");
        if let Ok(content) = fs::read_to_string(&hypr_conf)
            && let Some(candidate) = parse_hyprpaper_wallpaper(&content)
            && candidate.is_file()
        {
            return Some(candidate);
        }

        let nitrogen_cfg = config.join("nitrogen").join("bg-saved.cfg");
        if let Ok(content) = fs::read_to_string(&nitrogen_cfg)
            && let Some(candidate) = parse_nitrogen_wallpaper(&content)
            && candidate.is_file()
        {
            return Some(candidate);
        }
    }

    // 2. GNOME / Cinnamon
    for schema in ["org.gnome.desktop.background", "org.cinnamon.desktop.background"] {
        for key in ["picture-uri", "picture-uri-dark"] {
            if let Ok(output) = Command::new("gsettings").args(["get", schema, key]).output()
                && output.status.success()
                && let Some(candidate) =
                    parse_gsettings_wallpaper_uri(&String::from_utf8_lossy(&output.stdout))
                && candidate.is_file()
            {
                return Some(candidate);
            }
        }
    }

    // 3. MATE
    for key in ["picture-filename", "picture-uri"] {
        if let Ok(output) = Command::new("gsettings").args(["get", "org.mate.background", key]).output()
            && output.status.success()
            && let Some(candidate) = parse_gsettings_wallpaper_uri(&String::from_utf8_lossy(&output.stdout))
            && candidate.is_file()
        {
            return Some(candidate);
        }
    }

    // 4. Feh
    if let Some(home) = dirs::home_dir() {
        let fehbg = home.join(".fehbg");
        if let Ok(content) = fs::read_to_string(&fehbg)
            && let Some(candidate) = parse_fehbg_wallpaper(&content)
            && candidate.is_file()
        {
            return Some(candidate);
        }
    }

    None
}

fn gnome_solid_color() -> Option<Rgb> {
    let output = Command::new("gsettings")
        .args(["get", "org.gnome.desktop.background", "primary-color"])
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    parse_hex_rgb(&String::from_utf8_lossy(&output.stdout))
}

fn parse_hex_rgb(raw: &str) -> Option<Rgb> {
    let trimmed = raw.trim().trim_matches('\'').trim_matches('"').trim();
    let hex = trimmed.strip_prefix('#')?;
    if hex.len() != 6 {
        return None;
    }
    let r = u8::from_str_radix(&hex[0..2], 16).ok()?;
    let g = u8::from_str_radix(&hex[2..4], 16).ok()?;
    let b = u8::from_str_radix(&hex[4..6], 16).ok()?;
    Some(Rgb::new(r, g, b))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_current_wallpaper_path() {
        let path = current_wallpaper_path();
        println!("Detected wallpaper path: {:?}", path);
        assert!(path.is_some(), "Should find a wallpaper path on this system");
    }

    #[test]
    fn test_extract_wallpaper_scheme() {
        if let Some(path) = current_wallpaper_path() {
            let seed = seed_from_path(&path);
            println!("Extracted seed: {:?}", seed.map(|s| format!("#{:06X}", s.as_u32())));
            let scheme = scheme_json();
            println!("Extracted scheme: {:?}", scheme);
            assert!(scheme.is_some());
        }
    }
}
