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
        bundled_count: 99,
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
    state.selected_skin_key = Some(skin_key.to_string());
    state.selected_skin_url = Some(result_url.clone());
    state.selected_variant = if variant.eq_ignore_ascii_case("slim") {
        "slim".to_string()
    } else {
        "classic".to_string()
    };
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
