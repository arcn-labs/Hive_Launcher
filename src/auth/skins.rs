// SPDX-License-Identifier: GPL-3.0-or-later
//! Skins & Capes manager (Modrinth-style):
//! - Renders crisp 3/4 shaded character preview PNGs (head+hat, torso+jacket, arms+sleeves, legs+pants)
//!   and cropped cape front-face thumbnails cached under `~/.cache/nectar/skin_thumbs/`
//! - Bundles all 99 Modrinth default skins (`assets/skins/modrinth_defaults.json`, read-only/locked)
//! - Fetches online Microsoft player's real Mojang skin & owned official capes
//! - Uploads custom/selected skins directly to Mojang (`POST /minecraft/profile/skins`)
//! - Equips/unequips official Mojang capes (`PUT`/`DELETE /minecraft/profile/capes/active`)
//! - Stores custom skins & custom capes (PNG/GIF/AVIF/WebP/sprite sheets) locally per account

use anyhow::{bail, Context, Result};
use base64::Engine;
use image::{Rgba, RgbaImage};
use reqwest::Client;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::path::PathBuf;
use std::time::Duration;

use super::data::{AccountKind, MinecraftAccount};

const MODRINTH_DEFAULTS_JSON: &str = include_str!("../../assets/skins/modrinth_defaults.json");
const MC_PROFILE_URL: &str = "https://api.minecraftservices.com/minecraft/profile";
const MC_SKINS_URL: &str = "https://api.minecraftservices.com/minecraft/profile/skins";
const MC_ACTIVE_CAPE_URL: &str = "https://api.minecraftservices.com/minecraft/profile/capes/active";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SkinEntry {
    pub key: String,
    pub name: String,
    pub section: String,
    pub variant: String, // "classic" | "slim"
    pub texture: String, // data:image/png;base64,... or https://...
    #[serde(default)]
    pub preview_url: String, // file:///... rendered 3/4 character PNG
    #[serde(default)]
    pub locked: bool,
    #[serde(default)]
    pub source: String, // "modrinth" | "custom" | "mojang"
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CapeEntry {
    pub id: String,
    pub alias: String,
    pub url: String,
    #[serde(default)]
    pub preview_url: String, // cropped front cape face PNG
    pub state: String,       // "ACTIVE" | "INACTIVE"
    #[serde(default)]
    pub custom: bool,
    #[serde(default)]
    pub animated: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct AccountSkinState {
    pub selected_skin_key: Option<String>,
    pub selected_skin_url: Option<String>,
    pub selected_variant: String, // "classic" | "slim"
    pub selected_custom_cape: Option<String>,
    #[serde(default)]
    pub custom_skins: Vec<SkinEntry>,
    #[serde(default)]
    pub custom_capes: Vec<CapeEntry>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
struct SkinsStore {
    accounts: HashMap<String, AccountSkinState>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProfileSkinsPayload {
    pub account_id: String,
    pub username: String,
    pub is_microsoft: bool,
    pub active_skin_key: String,
    pub active_skin_url: String,
    pub active_skin_preview_url: String,
    pub active_skin_variant: String,
    pub active_cape_id: String,
    pub active_custom_cape_id: String,
    pub official_capes: Vec<CapeEntry>,
    pub custom_capes: Vec<CapeEntry>,
    pub custom_skins: Vec<SkinEntry>,
    pub bundled_count: usize,
    #[serde(default)]
    pub error_message: String,
}

fn skins_dir() -> PathBuf {
    dirs::data_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("nectar")
        .join("skins")
}

fn thumbs_dir() -> PathBuf {
    dirs::cache_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("nectar")
        .join("skin_thumbs")
}

fn store_path() -> PathBuf {
    skins_dir().join("store.json")
}

fn load_store() -> SkinsStore {
    let p = store_path();
    std::fs::read_to_string(&p)
        .ok()
        .and_then(|s| serde_json::from_str::<SkinsStore>(&s).ok())
        .unwrap_or_default()
}

fn save_store(store: &SkinsStore) {
    let p = store_path();
    if let Some(parent) = p.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    if let Ok(json) = serde_json::to_string_pretty(store) {
        let _ = std::fs::write(&p, json);
    }
}

fn short_hash(s: &str) -> String {
    let mut hasher = Sha256::new();
    hasher.update(s.as_bytes());
    let digest = hasher.finalize();
    digest[..8].iter().map(|b| format!("{b:02x}")).collect()
}

fn http_client() -> Result<Client> {
    Ok(Client::builder()
        .user_agent("NectarLauncher/0.1.0")
        .connect_timeout(Duration::from_secs(10))
        .timeout(Duration::from_secs(20))
        .build()?)
}

fn decode_data_url_png(data_url: &str) -> Result<Vec<u8>> {
    let b64 = data_url
        .split_once("base64,")
        .map(|(_, rest)| rest)
        .ok_or_else(|| anyhow::anyhow!("Invalid data URL format"))?;
    Ok(base64::engine::general_purpose::STANDARD.decode(b64)?)
}

/// Draw a shaded UV region from `src` onto `dst` using nearest-neighbor scaling.
fn blit_region(
    dst: &mut RgbaImage,
    src: &RgbaImage,
    sx: u32,
    sy: u32,
    sw: u32,
    sh: u32,
    dx: i32,
    dy: i32,
    dw: u32,
    dh: u32,
    shade: f32,
    flip_x: bool,
) {
    let (img_w, img_h) = src.dimensions();
    if sw == 0 || sh == 0 || dw == 0 || dh == 0 {
        return;
    }
    for oy in 0..dh {
        let py = dy + oy as i32;
        if py < 0 || py >= dst.height() as i32 {
            continue;
        }
        let ty = sy + ((oy as f32 / dh as f32) * sh as f32) as u32;
        if ty >= img_h {
            continue;
        }
        for ox in 0..dw {
            let px = dx + ox as i32;
            if px < 0 || px >= dst.width() as i32 {
                continue;
            }
            let raw_tx = ((ox as f32 / dw as f32) * sw as f32) as u32;
            let tx = if flip_x {
                sx + sw - 1 - raw_tx.min(sw - 1)
            } else {
                sx + raw_tx.min(sw - 1)
            };
            if tx >= img_w {
                continue;
            }
            let p = src.get_pixel(tx, ty);
            if p[3] < 16 {
                continue;
            }
            let r = (p[0] as f32 * shade).clamp(0.0, 255.0) as u8;
            let g = (p[1] as f32 * shade).clamp(0.0, 255.0) as u8;
            let b = (p[2] as f32 * shade).clamp(0.0, 255.0) as u8;
            if p[3] == 255 {
                dst.put_pixel(px as u32, py as u32, Rgba([r, g, b, 255]));
            } else {
                let a = p[3] as f32 / 255.0;
                let bg = dst.get_pixel(px as u32, py as u32);
                let inv = 1.0 - a;
                let oa = (a + (bg[3] as f32 / 255.0) * inv).clamp(0.0, 1.0);
                if oa > 0.0 {
                    let or = ((r as f32 * a + bg[0] as f32 * (bg[3] as f32 / 255.0) * inv) / oa) as u8;
                    let og = ((g as f32 * a + bg[1] as f32 * (bg[3] as f32 / 255.0) * inv) / oa) as u8;
                    let ob = ((b as f32 * a + bg[2] as f32 * (bg[3] as f32 / 255.0) * inv) / oa) as u8;
                    dst.put_pixel(px as u32, py as u32, Rgba([or, og, ob, (oa * 255.0) as u8]));
                }
            }
        }
    }
}

/// Draw a skewed parallelogram face for pseudo-3D side depth (gives Modrinth-style 3/4 character look).
fn blit_skewed_y(
    dst: &mut RgbaImage,
    src: &RgbaImage,
    sx: u32,
    sy: u32,
    sw: u32,
    sh: u32,
    dx: i32,
    dy: i32,
    dw: u32,
    dh: u32,
    slope_y: f32,
    shade: f32,
) {
    let (img_w, img_h) = src.dimensions();
    if sw == 0 || sh == 0 || dw == 0 || dh == 0 {
        return;
    }
    for ox in 0..dw {
        let px = dx + ox as i32;
        if px < 0 || px >= dst.width() as i32 {
            continue;
        }
        let y_shift = (ox as f32 * slope_y).round() as i32;
        let tx = sx + ((ox as f32 / dw as f32) * sw as f32) as u32;
        if tx >= img_w {
            continue;
        }
        for oy in 0..dh {
            let py = dy + y_shift + oy as i32;
            if py < 0 || py >= dst.height() as i32 {
                continue;
            }
            let ty = sy + ((oy as f32 / dh as f32) * sh as f32) as u32;
            if ty >= img_h {
                continue;
            }
            let p = src.get_pixel(tx, ty);
            if p[3] < 16 {
                continue;
            }
            let r = (p[0] as f32 * shade).clamp(0.0, 255.0) as u8;
            let g = (p[1] as f32 * shade).clamp(0.0, 255.0) as u8;
            let b = (p[2] as f32 * shade).clamp(0.0, 255.0) as u8;
            dst.put_pixel(px as u32, py as u32, Rgba([r, g, b, p[3]]));
        }
    }
}

/// Renders a crisp 3/4 shaded Minecraft character preview from a `64x64` or `64x32` skin PNG.
pub fn render_skin_thumbnail_bytes(png_bytes: &[u8], slim: bool) -> Result<RgbaImage> {
    let img = image::load_from_memory(png_bytes)
        .context("Decoding skin PNG")?
        .to_rgba8();
    let modern = img.height() >= 64;
    let arm_w: u32 = if slim { 3 } else { 4 };

    // Canvas: 180 x 240 with crisp 6x pixel scale
    let s: u32 = 6;
    let mut out = RgbaImage::new(180, 240);

    // Center X shifted slightly right so left 3D side faces balance nicely
    let cx: i32 = 68;
    let head_y: i32 = 16;
    let body_y: i32 = head_y + (8 * s) as i32;
    let leg_y: i32 = body_y + (12 * s) as i32;
    let side_w: u32 = 10; // subtle 3/4 depth
    let slope: f32 = -0.22;

    // Right Arm (viewer's left, slightly behind)
    let r_arm_x = cx - (arm_w * s) as i32;
    blit_skewed_y(&mut out, &img, 40, 20, 4, 12, r_arm_x - side_w as i32, body_y + 2, side_w, 12 * s, slope, 0.72);
    blit_region(&mut out, &img, 44, 20, arm_w, 12, r_arm_x, body_y, arm_w * s, 12 * s, 0.96, false);
    if modern {
        blit_region(&mut out, &img, 44, 36, arm_w, 12, r_arm_x, body_y, arm_w * s, 12 * s, 0.98, false);
    }

    // Right Leg (viewer's left)
    blit_skewed_y(&mut out, &img, 0, 20, 4, 12, cx - side_w as i32, leg_y + 2, side_w, 12 * s, slope, 0.72);
    blit_region(&mut out, &img, 4, 20, 4, 12, cx, leg_y, 4 * s, 12 * s, 0.94, false);
    if modern {
        blit_region(&mut out, &img, 4, 36, 4, 12, cx, leg_y, 4 * s, 12 * s, 0.96, false);
    }

    // Left Leg (viewer's right)
    if modern {
        blit_region(&mut out, &img, 20, 52, 4, 12, cx + (4 * s) as i32, leg_y, 4 * s, 12 * s, 0.94, false);
        blit_region(&mut out, &img, 4, 52, 4, 12, cx + (4 * s) as i32, leg_y, 4 * s, 12 * s, 0.96, false);
    } else {
        blit_region(&mut out, &img, 4, 20, 4, 12, cx + (4 * s) as i32, leg_y, 4 * s, 12 * s, 0.94, true);
    }

    // Torso + Jacket overlay
    blit_region(&mut out, &img, 20, 20, 8, 12, cx, body_y, 8 * s, 12 * s, 1.0, false);
    if modern {
        blit_region(&mut out, &img, 20, 36, 8, 12, cx, body_y, 8 * s, 12 * s, 1.0, false);
    }

    // Left Arm (viewer's right)
    let l_arm_x = cx + (8 * s) as i32;
    if modern {
        blit_region(&mut out, &img, 36, 52, arm_w, 12, l_arm_x, body_y, arm_w * s, 12 * s, 0.96, false);
        blit_region(&mut out, &img, 52, 52, arm_w, 12, l_arm_x, body_y, arm_w * s, 12 * s, 0.98, false);
    } else {
        blit_region(&mut out, &img, 44, 20, arm_w, 12, l_arm_x, body_y, arm_w * s, 12 * s, 0.96, true);
    }

    // Head (right side depth + front + hat overlay)
    let hs: u32 = 6;
    let h_side_w: u32 = 14;
    blit_skewed_y(&mut out, &img, 0, 8, 8, 8, cx - h_side_w as i32, head_y + 3, h_side_w, 8 * hs, slope, 0.78);
    blit_region(&mut out, &img, 8, 8, 8, 8, cx, head_y, 8 * hs, 8 * hs, 1.0, false);
    // Hat outer layer slightly larger
    blit_skewed_y(&mut out, &img, 32, 8, 8, 8, cx - h_side_w as i32 - 2, head_y + 1, h_side_w + 2, 8 * hs + 4, slope, 0.80);
    blit_region(&mut out, &img, 40, 8, 8, 8, cx - 2, head_y - 2, 8 * hs + 4, 8 * hs + 4, 1.0, false);

    Ok(out)
}

/// Crop the front face (`10x16`) of a Minecraft cape sheet and scale cleanly.
pub fn render_cape_thumbnail_bytes(png_bytes: &[u8]) -> Result<RgbaImage> {
    let img = image::load_from_memory(png_bytes)
        .context("Decoding cape image")?
        .to_rgba8();
    let mut out = RgbaImage::new(100, 160);
    if img.width() >= 64 && img.height() >= 32 {
        blit_region(&mut out, &img, 1, 1, 10, 16, 0, 0, 100, 160, 1.0, false);
    } else if img.width() >= 22 && img.height() >= 17 {
        blit_region(&mut out, &img, 1, 1, 10, 16, 0, 0, 100, 160, 1.0, false);
    } else {
        blit_region(&mut out, &img, 0, 0, img.width(), img.height(), 0, 0, 100, 160, 1.0, false);
    }
    Ok(out)
}

fn ensure_skin_thumb_cached(key: &str, texture: &str, variant: &str) -> String {
    let dir = thumbs_dir();
    let _ = std::fs::create_dir_all(&dir);
    let safe_name = format!("skin-{}-{}.png", short_hash(key), if variant == "slim" { "s" } else { "c" });
    let dest = dir.join(safe_name);
    if dest.is_file() {
        return format!("file://{}", dest.to_string_lossy());
    }
    if texture.starts_with("data:image/") {
        if let Ok(bytes) = decode_data_url_png(texture) {
            if let Ok(rendered) = render_skin_thumbnail_bytes(&bytes, variant == "slim") {
                if rendered.save(&dest).is_ok() {
                    return format!("file://{}", dest.to_string_lossy());
                }
            }
        }
    }
    texture.to_string()
}

async fn ensure_remote_skin_thumb_cached(key: &str, url: &str, variant: &str) -> String {
    if url.starts_with("data:image/") {
        return ensure_skin_thumb_cached(key, url, variant);
    }
    let dir = thumbs_dir();
    let _ = std::fs::create_dir_all(&dir);
    let safe_name = format!("skin-{}-{}.png", short_hash(url), if variant == "slim" { "s" } else { "c" });
    let dest = dir.join(safe_name);
    if dest.is_file() {
        return format!("file://{}", dest.to_string_lossy());
    }
    if let Ok(client) = http_client() {
        if let Ok(resp) = client.get(url).send().await {
            if let Ok(bytes) = resp.bytes().await {
                if let Ok(rendered) = render_skin_thumbnail_bytes(&bytes, variant == "slim") {
                    if rendered.save(&dest).is_ok() {
                        return format!("file://{}", dest.to_string_lossy());
                    }
                }
            }
        }
    }
    url.to_string()
}

async fn ensure_cape_thumb_cached(url: &str) -> String {
    let dir = thumbs_dir();
    let _ = std::fs::create_dir_all(&dir);
    let dest = dir.join(format!("cape-{}.png", short_hash(url)));
    if dest.is_file() {
        return format!("file://{}", dest.to_string_lossy());
    }
    let bytes_opt = if let Some(path) = url.strip_prefix("file://") {
        tokio::fs::read(path).await.ok()
    } else if url.starts_with("http") {
        match http_client() {
            Ok(c) => match c.get(url).send().await {
                Ok(r) => r.bytes().await.ok().map(|b| b.to_vec()),
                Err(_) => None,
            },
            Err(_) => None,
        }
    } else {
        None
    };
    if let Some(bytes) = bytes_opt {
        if let Ok(rendered) = render_cape_thumbnail_bytes(&bytes) {
            if rendered.save(&dest).is_ok() {
                return format!("file://{}", dest.to_string_lossy());
            }
        }
    }
    url.to_string()
}

/// Returns all bundled Modrinth default skins with rendered 3/4 character preview thumbnails.
pub fn bundled_modrinth_skins() -> Vec<SkinEntry> {
    let mut list = serde_json::from_str::<Vec<SkinEntry>>(MODRINTH_DEFAULTS_JSON).unwrap_or_default();
    for s in &mut list {
        s.preview_url = ensure_skin_thumb_cached(&s.key, &s.texture, &s.variant);
    }
    list
}

/// Fetch real Mojang skin & owned official capes for a Microsoft account (with rendered thumbnails).
pub async fn fetch_profile_skins(account: &MinecraftAccount) -> ProfileSkinsPayload {
    let mut store = load_store();
    let acc_key = account.id.to_string();
    let mut active_skin_key;
    let mut active_skin_url;
    let mut active_skin_variant;
    let mut custom_capes;
    let mut custom_skins;
    let mut active_custom_cape_id;

    {
        let state = store.accounts.entry(acc_key.clone()).or_default();
        if state.selected_variant.is_empty() {
            state.selected_variant = "classic".to_string();
        }
        active_skin_key = state.selected_skin_key.clone().unwrap_or_default();
        active_skin_url = state
            .selected_skin_url
            .clone()
            .unwrap_or_else(|| format!("https://minotar.net/skin/{}", account.username));
        active_skin_variant = state.selected_variant.clone();
        custom_capes = state.custom_capes.clone();
        custom_skins = state.custom_skins.clone();
        active_custom_cape_id = state.selected_custom_cape.clone().unwrap_or_default();
    }

    let mut active_cape_id = String::new();
    let mut official_capes: Vec<CapeEntry> = Vec::new();
    let mut error_message = String::new();

    if account.kind == AccountKind::Microsoft && !account.access_token.is_empty() {
        if let Ok(client) = http_client() {
            match client
                .get(MC_PROFILE_URL)
                .bearer_auth(&account.access_token)
                .send()
                .await
            {
                Ok(resp) if resp.status().is_success() => {
                    if let Ok(json) = resp.json::<Value>().await {
                        if let Some(skins) = json.get("skins").and_then(|v| v.as_array()) {
                            for s in skins {
                                if s.get("state").and_then(|v| v.as_str()) == Some("ACTIVE") {
                                    if let Some(url) = s.get("url").and_then(|v| v.as_str()) {
                                        active_skin_url = url.to_string();
                                        active_skin_key = s.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                                    }
                                    if let Some(var) = s.get("variant").and_then(|v| v.as_str()) {
                                        active_skin_variant = var.to_ascii_lowercase();
                                    }
                                }
                            }
                        }
                        if let Some(capes) = json.get("capes").and_then(|v| v.as_array()) {
                            for c in capes {
                                let id = c.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                                let alias = c.get("alias").and_then(|v| v.as_str()).unwrap_or("Cape").to_string();
                                let url = c.get("url").and_then(|v| v.as_str()).unwrap_or("").to_string();
                                let st = c.get("state").and_then(|v| v.as_str()).unwrap_or("INACTIVE").to_string();
                                if st == "ACTIVE" {
                                    active_cape_id = id.clone();
                                }
                                if !id.is_empty() && !url.is_empty() {
                                    let preview_url = ensure_cape_thumb_cached(&url).await;
                                    official_capes.push(CapeEntry {
                                        id,
                                        alias,
                                        url,
                                        preview_url,
                                        state: st,
                                        custom: false,
                                        animated: false,
                                    });
                                }
                            }
                        }
                        if let Some(state) = store.accounts.get_mut(&acc_key) {
                            state.selected_skin_url = Some(active_skin_url.clone());
                            state.selected_variant = active_skin_variant.clone();
                        }
                        save_store(&store);
                    }
                }
                Ok(resp) => {
                    error_message = format!("Mojang profile returned HTTP {}", resp.status());
                }
                Err(e) => {
                    error_message = format!("Could not reach Mojang profile API: {e}");
                }
            }
        }
    }

    let active_skin_preview_url =
        ensure_remote_skin_thumb_cached(&active_skin_key, &active_skin_url, &active_skin_variant)
            .await;

    for s in &mut custom_skins {
        s.preview_url = ensure_skin_thumb_cached(&s.key, &s.texture, &s.variant);
    }
    for c in &mut custom_capes {
        c.preview_url = ensure_cape_thumb_cached(&c.url).await;
    }

    ProfileSkinsPayload {
        account_id: acc_key,
        username: account.username.clone(),
        is_microsoft: account.kind == AccountKind::Microsoft,
        active_skin_key,
        active_skin_url,
        active_skin_preview_url,
        active_skin_variant,
        active_cape_id,
        active_custom_cape_id,
        official_capes,
        custom_capes,
        custom_skins,
        bundled_count: bundled_modrinth_skins().len(),
        error_message,
    }
}

/// Upload raw PNG bytes to Mojang servers for a Microsoft account.
async fn upload_skin_to_mojang(access_token: &str, png_bytes: &[u8], variant: &str) -> Result<String> {
    let boundary = format!("----NectarBoundary{}", uuid::Uuid::new_v4().simple());
    let norm_var = if variant.eq_ignore_ascii_case("slim") {
        "slim"
    } else {
        "classic"
    };

    let mut body: Vec<u8> = Vec::with_capacity(png_bytes.len() + 512);
    body.extend_from_slice(
        format!(
            "--{boundary}\r\nContent-Disposition: form-data; name=\"variant\"\r\n\r\n{norm_var}\r\n"
        )
        .as_bytes(),
    );
    body.extend_from_slice(
        format!(
            "--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"skin.png\"\r\nContent-Type: image/png\r\n\r\n"
        )
        .as_bytes(),
    );
    body.extend_from_slice(png_bytes);
    body.extend_from_slice(format!("\r\n--{boundary}--\r\n").as_bytes());

    let client = http_client()?;
    let resp = client
        .post(MC_SKINS_URL)
        .bearer_auth(access_token)
        .header(
            "Content-Type",
            format!("multipart/form-data; boundary={boundary}"),
        )
        .body(body)
        .send()
        .await
        .context("Uploading skin to Mojang")?;

    if !resp.status().is_success() {
        let status = resp.status();
        let text = resp.text().await.unwrap_or_default();
        bail!("Mojang rejected skin upload ({status}): {text}");
    }
    let json = resp.json::<Value>().await.unwrap_or(Value::Null);
    if let Some(skins) = json.get("skins").and_then(|v| v.as_array()) {
        for s in skins {
            if s.get("state").and_then(|v| v.as_str()) == Some("ACTIVE") {
                if let Some(url) = s.get("url").and_then(|v| v.as_str()) {
                    return Ok(url.to_string());
                }
            }
        }
    }
    Ok(String::new())
}

pub async fn apply_skin(
    account: &MinecraftAccount,
    texture: &str,
    variant: &str,
    skin_key: &str,
) -> Result<String> {
    let png_bytes = if texture.starts_with("data:image/") {
        decode_data_url_png(texture)?
    } else if texture.starts_with("file://") {
        tokio::fs::read(texture.trim_start_matches("file://"))
            .await
            .context("Reading skin file")?
    } else if std::path::Path::new(texture).is_file() {
        tokio::fs::read(texture).await.context("Reading skin file")?
    } else {
        bail!("Unsupported skin texture source");
    };

    let mut result_url = texture.to_string();
    if account.kind == AccountKind::Microsoft && !account.access_token.is_empty() {
        let uploaded_url = upload_skin_to_mojang(&account.access_token, &png_bytes, variant).await?;
        if !uploaded_url.is_empty() {
            result_url = uploaded_url;
        }
    }

    let mut store = load_store();
    let state = store.accounts.entry(account.id.to_string()).or_default();
    let norm_var = if variant.eq_ignore_ascii_case("slim") {
        "slim".to_string()
    } else {
        "classic".to_string()
    };
    // Preserve previous/newly-applied skin in saved list so users can keep multiple saved skins!
    if !skin_key.is_empty() && !state.custom_skins.iter().any(|s| s.key == skin_key) {
        let b64 = base64::engine::general_purpose::STANDARD.encode(&png_bytes);
        let data_url = format!("data:image/png;base64,{b64}");
        let preview_url = ensure_skin_thumb_cached(skin_key, &data_url, &norm_var);
        let nice_name = bundled_modrinth_skins()
            .into_iter()
            .find(|s| s.key == skin_key)
            .map(|s| s.name)
            .unwrap_or_else(|| "Saved Skin".to_string());
        state.custom_skins.insert(
            0,
            SkinEntry {
                key: skin_key.to_string(),
                name: nice_name,
                section: "Saved skins".to_string(),
                variant: norm_var.clone(),
                texture: data_url,
                preview_url,
                locked: false,
                source: "saved".to_string(),
            },
        );
    }
    state.selected_skin_key = Some(skin_key.to_string());
    state.selected_skin_url = Some(result_url.clone());
    state.selected_variant = norm_var;
    save_store(&store);
    Ok(result_url)
}

pub async fn add_custom_skin(
    account: &MinecraftAccount,
    file_path: &str,
    name: &str,
    variant: &str,
) -> Result<SkinEntry> {
    let clean_path = file_path.trim_start_matches("file://");
    let bytes = tokio::fs::read(clean_path).await.context("Reading custom skin PNG")?;
    let b64 = base64::engine::general_purpose::STANDARD.encode(&bytes);
    let data_url = format!("data:image/png;base64,{b64}");
    let key = format!("custom-{}", uuid::Uuid::new_v4().simple());
    let norm_var = if variant.eq_ignore_ascii_case("slim") {
        "slim".to_string()
    } else {
        "classic".to_string()
    };
    let preview_url = ensure_skin_thumb_cached(&key, &data_url, &norm_var);
    let entry = SkinEntry {
        key,
        name: if name.trim().is_empty() {
            std::path::Path::new(clean_path)
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("Custom Skin")
                .to_string()
        } else {
            name.trim().to_string()
        },
        section: "Custom Skins".to_string(),
        variant: norm_var,
        texture: data_url,
        preview_url,
        locked: false,
        source: "custom".to_string(),
    };
    let mut store = load_store();
    let state = store.accounts.entry(account.id.to_string()).or_default();
    state.custom_skins.insert(0, entry.clone());
    save_store(&store);
    Ok(entry)
}

pub fn remove_custom_skin(account: &MinecraftAccount, skin_key: &str) -> bool {
    let mut store = load_store();
    if let Some(state) = store.accounts.get_mut(&account.id.to_string()) {
        let before = state.custom_skins.len();
        state.custom_skins.retain(|s| s.key != skin_key || s.locked);
        if state.custom_skins.len() != before {
            save_store(&store);
            return true;
        }
    }
    false
}

pub async fn set_official_cape(account: &MinecraftAccount, cape_id: &str) -> Result<()> {
    if account.kind != AccountKind::Microsoft {
        bail!("Official Mojang capes require a Microsoft account.");
    }
    let client = http_client()?;
    let resp = if cape_id.trim().is_empty() {
        client
            .delete(MC_ACTIVE_CAPE_URL)
            .bearer_auth(&account.access_token)
            .send()
            .await?
    } else {
        client
            .put(MC_ACTIVE_CAPE_URL)
            .bearer_auth(&account.access_token)
            .json(&serde_json::json!({ "capeId": cape_id }))
            .send()
            .await?
    };
    if !resp.status().is_success() {
        let status = resp.status();
        let text = resp.text().await.unwrap_or_default();
        bail!("Mojang cape update failed ({status}): {text}");
    }
    Ok(())
}

pub async fn add_custom_cape(account: &MinecraftAccount, file_path: &str, name: &str) -> Result<CapeEntry> {
    let clean_path = file_path.trim_start_matches("file://");
    let src = std::path::PathBuf::from(clean_path);
    if !src.is_file() {
        bail!("Cape file not found: {clean_path}");
    }
    let ext = src
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("png")
        .to_ascii_lowercase();
    let animated = matches!(ext.as_str(), "gif" | "webp" | "avif");

    let capes_dir = skins_dir().join("capes");
    tokio::fs::create_dir_all(&capes_dir).await?;
    let id = format!("custom-cape-{}", uuid::Uuid::new_v4().simple());
    let dest = capes_dir.join(format!("{id}.{ext}"));
    tokio::fs::copy(&src, &dest).await.context("Copying custom cape")?;
    let file_url = format!("file://{}", dest.to_string_lossy());
    let preview_url = ensure_cape_thumb_cached(&file_url).await;

    let entry = CapeEntry {
        id: id.clone(),
        alias: if name.trim().is_empty() {
            src.file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("Custom Cape")
                .to_string()
        } else {
            name.trim().to_string()
        },
        url: file_url,
        preview_url,
        state: "ACTIVE".to_string(),
        custom: true,
        animated,
    };

    let mut store = load_store();
    let state = store.accounts.entry(account.id.to_string()).or_default();
    for c in &mut state.custom_capes {
        c.state = "INACTIVE".to_string();
    }
    state.custom_capes.insert(0, entry.clone());
    state.selected_custom_cape = Some(id);
    save_store(&store);
    Ok(entry)
}

pub fn select_custom_cape(account: &MinecraftAccount, cape_id: &str) {
    let mut store = load_store();
    let state = store.accounts.entry(account.id.to_string()).or_default();
    for c in &mut state.custom_capes {
        c.state = if c.id == cape_id { "ACTIVE" } else { "INACTIVE" }.to_string();
    }
    state.selected_custom_cape = if cape_id.is_empty() {
        None
    } else {
        Some(cape_id.to_string())
    };
    save_store(&store);
}

pub fn remove_custom_cape(account: &MinecraftAccount, cape_id: &str) {
    let mut store = load_store();
    if let Some(state) = store.accounts.get_mut(&account.id.to_string()) {
        state.custom_capes.retain(|c| c.id != cape_id);
        if state.selected_custom_cape.as_deref() == Some(cape_id) {
            state.selected_custom_cape = None;
        }
        save_store(&store);
    }
}

// ============================================================
// REAL Z-BUFFERED 3D MINECRAFT CHARACTER RASTERIZER
// ============================================================

#[derive(Clone, Copy)]
struct V3 {
    x: f32,
    y: f32,
    z: f32,
}

impl V3 {
    const fn new(x: f32, y: f32, z: f32) -> Self {
        Self { x, y, z }
    }
    fn sub(self, o: V3) -> V3 {
        V3::new(self.x - o.x, self.y - o.y, self.z - o.z)
    }
    fn cross(self, o: V3) -> V3 {
        V3::new(
            self.y * o.z - self.z * o.y,
            self.z * o.x - self.x * o.z,
            self.x * o.y - self.y * o.x,
        )
    }
    fn dot(self, o: V3) -> f32 {
        self.x * o.x + self.y * o.y + self.z * o.z
    }
    fn norm(self) -> V3 {
        let len = (self.x * self.x + self.y * self.y + self.z * self.z).sqrt().max(1e-6);
        V3::new(self.x / len, self.y / len, self.z / len)
    }
    fn rotate_yx(self, yaw: f32, pitch: f32) -> V3 {
        let (sy, cy) = yaw.sin_cos();
        let x1 = self.x * cy + self.z * sy;
        let z1 = -self.x * sy + self.z * cy;
        let (sp, cp) = pitch.sin_cos();
        let y2 = self.y * cp - z1 * sp;
        let z2 = self.y * sp + z1 * cp;
        V3::new(x1, y2, z2)
    }
}

struct Quad3D {
    verts: [V3; 4],
    uvs: [(f32, f32); 4],
}

fn box_quads(
    cx: f32,
    cy: f32,
    cz: f32,
    w: f32,
    h: f32,
    d: f32,
    inflate: f32,
    u: u32,
    v: u32,
    tw: u32,
    th: u32,
    td: u32,
) -> [Quad3D; 6] {
    let hw = w * 0.5 + inflate;
    let hh = h * 0.5 + inflate;
    let hd = d * 0.5 + inflate;
    let p = |sx: f32, sy: f32, sz: f32| V3::new(cx + sx * hw, cy + sy * hh, cz + sz * hd);

    let (fu, fv, ftw, fth, ftd) = (u as f32, v as f32, tw as f32, th as f32, td as f32);
    // Standard Minecraft box net layout
    [
        // Front (+Z)
        Quad3D {
            verts: [p(-1.0, 1.0, 1.0), p(1.0, 1.0, 1.0), p(1.0, -1.0, 1.0), p(-1.0, -1.0, 1.0)],
            uvs: [(fu + ftd, fv + ftd), (fu + ftd + ftw, fv + ftd), (fu + ftd + ftw, fv + ftd + fth), (fu + ftd, fv + ftd + fth)],
        },
        // Back (-Z)
        Quad3D {
            verts: [p(1.0, 1.0, -1.0), p(-1.0, 1.0, -1.0), p(-1.0, -1.0, -1.0), p(1.0, -1.0, -1.0)],
            uvs: [(fu + ftd + ftw + ftd, fv + ftd), (fu + ftd + ftw + ftd + ftw, fv + ftd), (fu + ftd + ftw + ftd + ftw, fv + ftd + fth), (fu + ftd + ftw + ftd, fv + ftd + fth)],
        },
        // Right (-X)
        Quad3D {
            verts: [p(-1.0, 1.0, -1.0), p(-1.0, 1.0, 1.0), p(-1.0, -1.0, 1.0), p(-1.0, -1.0, -1.0)],
            uvs: [(fu, fv + ftd), (fu + ftd, fv + ftd), (fu + ftd, fv + ftd + fth), (fu, fv + ftd + fth)],
        },
        // Left (+X)
        Quad3D {
            verts: [p(1.0, 1.0, 1.0), p(1.0, 1.0, -1.0), p(1.0, -1.0, -1.0), p(1.0, -1.0, 1.0)],
            uvs: [(fu + ftd + ftw, fv + ftd), (fu + ftd + ftw + ftd, fv + ftd), (fu + ftd + ftw + ftd, fv + ftd + fth), (fu + ftd + ftw, fv + ftd + fth)],
        },
        // Top (+Y)
        Quad3D {
            verts: [p(-1.0, 1.0, -1.0), p(1.0, 1.0, -1.0), p(1.0, 1.0, 1.0), p(-1.0, 1.0, 1.0)],
            uvs: [(fu + ftd, fv), (fu + ftd + ftw, fv), (fu + ftd + ftw, fv + ftd), (fu + ftd, fv + ftd)],
        },
        // Bottom (-Y)
        Quad3D {
            verts: [p(-1.0, -1.0, 1.0), p(1.0, -1.0, 1.0), p(1.0, -1.0, -1.0), p(-1.0, -1.0, -1.0)],
            uvs: [(fu + ftd + ftw, fv), (fu + ftd + ftw + ftw, fv), (fu + ftd + ftw + ftw, fv + ftd), (fu + ftd + ftw, fv + ftd)],
        },
    ]
}

fn rasterize_quad(
    img: &mut RgbaImage,
    zbuf: &mut [f32],
    tex: &RgbaImage,
    quad: &Quad3D,
    yaw: f32,
    pitch: f32,
    cam_dist: f32,
    focal: f32,
    alpha_test: bool,
) {
    let w = img.width() as i32;
    let h = img.height() as i32;
    let cx = w as f32 * 0.5;
    let cy = h as f32 * 0.52;

    let rv: [V3; 4] = [
        quad.verts[0].rotate_yx(yaw, pitch),
        quad.verts[1].rotate_yx(yaw, pitch),
        quad.verts[2].rotate_yx(yaw, pitch),
        quad.verts[3].rotate_yx(yaw, pitch),
    ];

    // Directional face normal & soft lighting
    let normal = rv[1].sub(rv[0]).cross(rv[3].sub(rv[0])).norm();
    let light_dir = V3::new(-0.35, 0.55, 0.78).norm();
    let shade = 0.62 + 0.38 * normal.dot(light_dir).max(0.0);

    // Project both triangles (0,1,2) and (0,2,3)
    let proj = |p: V3| -> (f32, f32, f32) {
        let z = cam_dist - p.z;
        let inv_z = if z > 0.5 { focal / z } else { focal / 0.5 };
        (cx + p.x * inv_z, cy - p.y * inv_z, z)
    };
    let sp = [proj(rv[0]), proj(rv[1]), proj(rv[2]), proj(rv[3])];

    let tris = [(0usize, 1usize, 2usize), (0usize, 2usize, 3usize)];
    let (tex_w, tex_h) = tex.dimensions();

    for (i0, i1, i2) in tris {
        let (x0, y0, z0) = sp[i0];
        let (x1, y1, z1) = sp[i1];
        let (x2, y2, z2) = sp[i2];
        let area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0);
        if area.abs() < 0.001 {
            continue;
        }
        let inv_area = 1.0 / area;

        let min_x = x0.min(x1).min(x2).floor().max(0.0) as i32;
        let max_x = x0.max(x1).max(x2).ceil().min((w - 1) as f32) as i32;
        let min_y = y0.min(y1).min(y2).floor().max(0.0) as i32;
        let max_y = y0.max(y1).max(y2).ceil().min((h - 1) as f32) as i32;

        let (u0, v0) = quad.uvs[i0];
        let (u1, v1) = quad.uvs[i1];
        let (u2, v2) = quad.uvs[i2];

        for py in min_y..=max_y {
            let fy = py as f32 + 0.5;
            for px in min_x..=max_x {
                let fx = px as f32 + 0.5;
                let w0 = ((x1 - fx) * (y2 - fy) - (y1 - fy) * (x2 - fx)) * inv_area;
                let w1 = ((x2 - fx) * (y0 - fy) - (y2 - fy) * (x0 - fx)) * inv_area;
                let w2 = 1.0 - w0 - w1;
                if w0 < -0.0005 || w1 < -0.0005 || w2 < -0.0005 {
                    continue;
                }
                let depth = w0 * z0 + w1 * z1 + w2 * z2;
                let idx = (py * w + px) as usize;
                if depth >= zbuf[idx] {
                    continue;
                }
                let tu = (w0 * u0 + w1 * u1 + w2 * u2).floor() as i32;
                let tv = (w0 * v0 + w1 * v1 + w2 * v2).floor() as i32;
                if tu < 0 || tv < 0 || tu >= tex_w as i32 || tv >= tex_h as i32 {
                    continue;
                }
                let p = tex.get_pixel(tu as u32, tv as u32);
                if p[3] < if alpha_test { 128 } else { 16 } {
                    continue;
                }
                zbuf[idx] = depth;
                let r = (p[0] as f32 * shade).clamp(0.0, 255.0) as u8;
                let g = (p[1] as f32 * shade).clamp(0.0, 255.0) as u8;
                let b = (p[2] as f32 * shade).clamp(0.0, 255.0) as u8;
                img.put_pixel(px as u32, py as u32, Rgba([r, g, b, 255]));
            }
        }
    }
}

/// Render a true 3D Minecraft character (+ optional cape on back) at any yaw/pitch angle.
/// Returns a base64 PNG data URL (`data:image/png;base64,...`).
pub fn render_skin_3d_bytes(
    skin_bytes: &[u8],
    slim: bool,
    cape_bytes: Option<&[u8]>,
    yaw_deg: f32,
    pitch_deg: f32,
    width: u32,
    height: u32,
) -> Result<Vec<u8>> {
    let skin = image::load_from_memory(skin_bytes)
        .context("Decoding skin PNG for 3D render")?
        .to_rgba8();
    let modern = skin.height() >= 64;
    let arm_w: u32 = if slim { 3 } else { 4 };
    let arm_wf = arm_w as f32;

    let mut out = RgbaImage::new(width, height);
    let mut zbuf = vec![f32::INFINITY; (width * height) as usize];

    let yaw = yaw_deg.to_radians();
    let pitch = pitch_deg.clamp(-65.0, 65.0).to_radians();
    let cam_dist = 64.0;
    let focal = (height as f32) * 1.65;

    // Minecraft character coordinates (Y up, centered around waist/torso)
    let mut inner_quads: Vec<Quad3D> = Vec::with_capacity(36);
    let mut outer_quads: Vec<Quad3D> = Vec::with_capacity(36);

    // Head (8x8x8) + Hat
    inner_quads.extend(box_quads(0.0, 12.0, 0.0, 8.0, 8.0, 8.0, 0.0, 0, 0, 8, 8, 8));
    outer_quads.extend(box_quads(0.0, 12.0, 0.0, 8.0, 8.0, 8.0, 0.45, 32, 0, 8, 8, 8));
    // Torso (8x12x4) + Jacket
    inner_quads.extend(box_quads(0.0, 2.0, 0.0, 8.0, 12.0, 4.0, 0.0, 16, 16, 8, 12, 4));
    if modern {
        outer_quads.extend(box_quads(0.0, 2.0, 0.0, 8.0, 12.0, 4.0, 0.25, 16, 32, 8, 12, 4));
    }
    // Right Arm (-X) + Sleeve
    let ax = 4.0 + arm_wf * 0.5;
    inner_quads.extend(box_quads(-ax, 2.0, 0.0, arm_wf, 12.0, 4.0, 0.0, 40, 16, arm_w, 12, 4));
    if modern {
        outer_quads.extend(box_quads(-ax, 2.0, 0.0, arm_wf, 12.0, 4.0, 0.25, 40, 32, arm_w, 12, 4));
    }
    // Left Arm (+X) + Sleeve
    if modern {
        inner_quads.extend(box_quads(ax, 2.0, 0.0, arm_wf, 12.0, 4.0, 0.0, 32, 48, arm_w, 12, 4));
        outer_quads.extend(box_quads(ax, 2.0, 0.0, arm_wf, 12.0, 4.0, 0.25, 48, 48, arm_w, 12, 4));
    } else {
        inner_quads.extend(box_quads(ax, 2.0, 0.0, arm_wf, 12.0, 4.0, 0.0, 40, 16, arm_w, 12, 4));
    }
    // Right Leg (-X) + Pants
    inner_quads.extend(box_quads(-2.0, -10.0, 0.0, 4.0, 12.0, 4.0, 0.0, 0, 16, 4, 12, 4));
    if modern {
        outer_quads.extend(box_quads(-2.0, -10.0, 0.0, 4.0, 12.0, 4.0, 0.25, 0, 32, 4, 12, 4));
    }
    // Left Leg (+X) + Pants
    if modern {
        inner_quads.extend(box_quads(2.0, -10.0, 0.0, 4.0, 12.0, 4.0, 0.0, 16, 48, 4, 12, 4));
        outer_quads.extend(box_quads(2.0, -10.0, 0.0, 4.0, 12.0, 4.0, 0.25, 0, 48, 4, 12, 4));
    } else {
        inner_quads.extend(box_quads(2.0, -10.0, 0.0, 4.0, 12.0, 4.0, 0.0, 0, 16, 4, 12, 4));
    }

    for q in &inner_quads {
        rasterize_quad(&mut out, &mut zbuf, &skin, q, yaw, pitch, cam_dist, focal, false);
    }
    for q in &outer_quads {
        rasterize_quad(&mut out, &mut zbuf, &skin, q, yaw, pitch, cam_dist, focal, true);
    }

    // Optional 3D cape hanging on the back (-Z)
    if let Some(cb) = cape_bytes {
        if let Ok(cape_img) = image::load_from_memory(cb).map(|i| i.to_rgba8()) {
            let cape_quads = box_quads(0.0, 0.0, -3.2, 10.0, 16.0, 1.0, 0.0, 0, 0, 10, 16, 1);
            for q in &cape_quads {
                rasterize_quad(&mut out, &mut zbuf, &cape_img, q, yaw, pitch, cam_dist, focal, false);
            }
        }
    }

    let mut png_out = Vec::new();
    let mut cursor = std::io::Cursor::new(&mut png_out);
    out.write_to(&mut cursor, image::ImageFormat::Png)?;
    Ok(png_out)
}

/// Load skin/cape bytes from data URL, file://, local path, or HTTP URL.
async fn load_image_bytes(src: &str) -> Result<Vec<u8>> {
    if src.starts_with("data:image/") {
        return decode_data_url_png(src);
    }
    if let Some(path) = src.strip_prefix("file://") {
        return Ok(tokio::fs::read(path).await?);
    }
    if std::path::Path::new(src).is_file() {
        return Ok(tokio::fs::read(src).await?);
    }
    if src.starts_with("http") {
        let client = http_client()?;
        let resp = client.get(src).send().await?.error_for_status()?;
        return Ok(resp.bytes().await?.to_vec());
    }
    bail!("Unsupported image source: {src}")
}

/// Convenience helper returning a `data:image/png;base64,...` 3D preview frame.
pub async fn render_skin_3d_data_url(
    skin_src: &str,
    variant: &str,
    cape_src: &str,
    yaw_deg: f32,
    pitch_deg: f32,
) -> Result<String> {
    let skin_bytes = load_image_bytes(skin_src).await?;
    let cape_bytes = if !cape_src.trim().is_empty() {
        load_image_bytes(cape_src).await.ok()
    } else {
        None
    };
    let slim = variant.eq_ignore_ascii_case("slim");
    let png = tokio::task::spawn_blocking(move || {
        render_skin_3d_bytes(&skin_bytes, slim, cape_bytes.as_deref(), yaw_deg, pitch_deg, 220, 300)
    })
    .await??;
    let b64 = base64::engine::general_purpose::STANDARD.encode(&png);
    Ok(format!("data:image/png;base64,{b64}"))
}

/// Crop a region `(x,y,w,h)` from an image and save as PNG under `dir`. Returns `file://` URL.
fn crop_save_face(img: &RgbaImage, x: u32, y: u32, w: u32, h: u32, dir: &std::path::Path, name: &str, flip_x: bool) -> String {
    let dest = dir.join(format!("{name}.png"));
    let mut sub = RgbaImage::new(w, h);
    let (iw, ih) = img.dimensions();
    for oy in 0..h {
        let sy = (y + oy).min(ih.saturating_sub(1));
        for ox in 0..w {
            let sx_off = if flip_x { w - 1 - ox } else { ox };
            let sx = (x + sx_off).min(iw.saturating_sub(1));
            sub.put_pixel(ox, oy, *img.get_pixel(sx, sy));
        }
    }
    let _ = sub.save(&dest);
    format!("file://{}", dest.to_string_lossy())
}

/// Export crisp per-face PNGs for native 60fps `QtQuick3D` Minecraft skin + cape + elytra viewer.
pub async fn export_skin_3d_parts(skin_src: &str, variant: &str, cape_src: &str) -> Result<String> {
    let skin_bytes = load_image_bytes(skin_src).await?;
    let cape_bytes = if !cape_src.trim().is_empty() {
        let https_cape = cape_src.replace("http://textures.minecraft.net/", "https://textures.minecraft.net/");
        match load_image_bytes(&https_cape).await {
            Ok(b) => Some(b),
            Err(e) => {
                tracing::warn!("Failed to load cape texture '{https_cape}': {e}");
                load_image_bytes(cape_src).await.ok()
            }
        }
    } else {
        None
    };
    let slim = variant.eq_ignore_ascii_case("slim");
    let hash = short_hash(&format!("{skin_src}|{variant}|{cape_src}"));

    let json = tokio::task::spawn_blocking(move || -> Result<String> {
        let skin = image::load_from_memory(&skin_bytes)?.to_rgba8();
        let modern = skin.height() >= 64;
        let arm_w: u32 = if slim { 3 } else { 4 };
        let dir = thumbs_dir().join("parts").join(&hash);
        std::fs::create_dir_all(&dir)?;

        let mut map: HashMap<String, String> = HashMap::new();
        map.insert("slim".to_string(), if slim { "1" } else { "0" }.to_string());
        map.insert("modern".to_string(), if modern { "1" } else { "0" }.to_string());

        // Helper for standard 6-face Minecraft box net at (u, v, tw, th, td)
        let mut add_box = |prefix: &str, u: u32, v: u32, tw: u32, th: u32, td: u32, flip: bool| {
            map.insert(format!("{prefix}_front"), crop_save_face(&skin, u + td, v + td, tw, th, &dir, &format!("{prefix}_front"), flip));
            map.insert(format!("{prefix}_back"), crop_save_face(&skin, u + td + tw + td, v + td, tw, th, &dir, &format!("{prefix}_back"), flip));
            map.insert(format!("{prefix}_right"), crop_save_face(&skin, u, v + td, td, th, &dir, &format!("{prefix}_right"), flip));
            map.insert(format!("{prefix}_left"), crop_save_face(&skin, u + td + tw, v + td, td, th, &dir, &format!("{prefix}_left"), flip));
            map.insert(format!("{prefix}_top"), crop_save_face(&skin, u + td, v, tw, td, &dir, &format!("{prefix}_top"), flip));
            map.insert(format!("{prefix}_bottom"), crop_save_face(&skin, u + td + tw, v, tw, td, &dir, &format!("{prefix}_bottom"), flip));
        };

        add_box("head", 0, 0, 8, 8, 8, false);
        add_box("hat", 32, 0, 8, 8, 8, false);
        add_box("body", 16, 16, 8, 12, 4, false);
        add_box("rarm", 40, 16, arm_w, 12, 4, false);
        add_box("rleg", 0, 16, 4, 12, 4, false);
        if modern {
            add_box("jacket", 16, 32, 8, 12, 4, false);
            add_box("rsleeve", 40, 32, arm_w, 12, 4, false);
            add_box("larm", 32, 48, arm_w, 12, 4, false);
            add_box("lsleeve", 48, 48, arm_w, 12, 4, false);
            add_box("rpants", 0, 32, 4, 12, 4, false);
            add_box("lleg", 16, 48, 4, 12, 4, false);
            add_box("lpants", 0, 48, 4, 12, 4, false);
        } else {
            add_box("larm", 40, 16, arm_w, 12, 4, true);
            add_box("lleg", 0, 16, 4, 12, 4, true);
        }

        if let Some(cb) = cape_bytes {
            if let Ok(cape) = image::load_from_memory(&cb).map(|i| i.to_rgba8()) {
                let (cw, ch) = cape.dimensions();
                // Support both standard 64x32 (and HD 2:1 multiples) and compact 22x17 sheets
                let is_2_1 = cw >= 2 * ch.saturating_sub(2) && cw >= 64;
                let (sx, sy) = if is_2_1 {
                    (cw as f32 / 64.0, ch as f32 / 32.0)
                } else {
                    (cw as f32 / 22.0, ch as f32 / 17.0)
                };
                let sc = |x: f32, y: f32, w: f32, h: f32| -> (u32, u32, u32, u32) {
                    (
                        (x * sx).round() as u32,
                        (y * sy).round() as u32,
                        (w * sx).round().max(1.0) as u32,
                        (h * sy).round().max(1.0) as u32,
                    )
                };

                map.insert("has_cape".to_string(), "1".to_string());
                // Exact 6-face Minecraft cape box net from template:
                // Outside/Back = (1,1,10,16), Inside/Front = (12,1,10,16),
                // Left = (0,1,1,16), Right = (11,1,1,16), Top = (1,0,10,1), Bottom = (11,0,10,1)
                let (x, y, w, h) = sc(1.0, 1.0, 10.0, 16.0);
                map.insert("cape_back".to_string(), crop_save_face(&cape, x, y, w, h, &dir, "cape_back", false));
                let (x, y, w, h) = sc(12.0, 1.0, 10.0, 16.0);
                map.insert("cape_front".to_string(), crop_save_face(&cape, x, y, w, h, &dir, "cape_front", false));
                let (x, y, w, h) = sc(0.0, 1.0, 1.0, 16.0);
                map.insert("cape_left".to_string(), crop_save_face(&cape, x, y, w, h, &dir, "cape_left", false));
                let (x, y, w, h) = sc(11.0, 1.0, 1.0, 16.0);
                map.insert("cape_right".to_string(), crop_save_face(&cape, x, y, w, h, &dir, "cape_right", false));
                let (x, y, w, h) = sc(1.0, 0.0, 10.0, 1.0);
                map.insert("cape_top".to_string(), crop_save_face(&cape, x, y, w, h, &dir, "cape_top", false));
                let (x, y, w, h) = sc(11.0, 0.0, 10.0, 1.0);
                map.insert("cape_bottom".to_string(), crop_save_face(&cape, x, y, w, h, &dir, "cape_bottom", false));

                // Real Mojang 64x32 Elytra wing texture is at (36, 2, 10, 20) (verified 174/200 opaque pixels;
                // (24, 2, 10, 20) is empty alpha on official Mojang cape sheets).
                if is_2_1 {
                    let (ex, ey, ew, eh) = sc(36.0, 2.0, 10.0, 20.0);
                    map.insert("elytra".to_string(), crop_save_face(&cape, ex, ey, ew, eh, &dir, "elytra", false));
                }
            }
        }
        Ok(serde_json::to_string(&map)?)
    })
    .await??;

    Ok(json)
}
