// SPDX-License-Identifier: GPL-3.0-or-later
//! Modrinth-style Custom Instance Icon Generator.
//! Composites solid/gradient backdrops with 3D isometric Minecraft symbols.

use std::io::Cursor;
use std::path::Path;

use image::imageops::FilterType;
use image::{DynamicImage, ImageFormat, ImageReader, Rgba, RgbaImage};
use serde::{Deserialize, Serialize};

pub const ICON_SIZE: u32 = 256;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum IconBackground {
    Color {
        color: String,
    },
    LinearGradient {
        top_color: String,
        bottom_color: String,
    },
}

impl Default for IconBackground {
    fn default() -> Self {
        Self::LinearGradient {
            top_color: "#E87042".to_string(),
            bottom_color: "#5C2008".to_string(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct IconConfig {
    pub background: IconBackground,
    pub symbol: String,
}

impl Default for IconConfig {
    fn default() -> Self {
        Self {
            background: IconBackground::default(),
            symbol: "crafting-table".to_string(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SymbolInfo {
    pub id: &'static str,
    pub name: &'static str,
    pub category: &'static str,
}

pub const ALL_SYMBOLS: &[SymbolInfo] = &[
    // Loaders
    SymbolInfo { id: "fabric", name: "Fabric", category: "Loaders" },
    SymbolInfo { id: "neoforge", name: "NeoForge", category: "Loaders" },
    SymbolInfo { id: "forge", name: "Forge", category: "Loaders" },
    SymbolInfo { id: "quilt", name: "Quilt", category: "Loaders" },
    SymbolInfo { id: "mr-pack", name: "Modrinth Pack", category: "Loaders" },
    // Blocks
    SymbolInfo { id: "grass-block", name: "Grass Block", category: "Blocks" },
    SymbolInfo { id: "crafting-table", name: "Crafting Table", category: "Blocks" },
    SymbolInfo { id: "furnace", name: "Furnace", category: "Blocks" },
    SymbolInfo { id: "chest", name: "Chest", category: "Blocks" },
    SymbolInfo { id: "ender-chest", name: "Ender Chest", category: "Blocks" },
    SymbolInfo { id: "enchanting-table", name: "Enchanting Table", category: "Blocks" },
    SymbolInfo { id: "bookshelf", name: "Bookshelf", category: "Blocks" },
    SymbolInfo { id: "tnt", name: "TNT", category: "Blocks" },
    SymbolInfo { id: "slime-block", name: "Slime Block", category: "Blocks" },
    SymbolInfo { id: "redstone-block", name: "Redstone Block", category: "Blocks" },
    SymbolInfo { id: "beacon", name: "Beacon", category: "Blocks" },
    SymbolInfo { id: "command-block", name: "Command Block", category: "Blocks" },
    SymbolInfo { id: "campfire", name: "Campfire", category: "Blocks" },
    SymbolInfo { id: "lantern", name: "Lantern", category: "Blocks" },
    SymbolInfo { id: "sculk-sensor", name: "Sculk Sensor", category: "Blocks" },
    // Items & Tools
    SymbolInfo { id: "sword", name: "Diamond Sword", category: "Items" },
    SymbolInfo { id: "pickaxe", name: "Diamond Pickaxe", category: "Items" },
    SymbolInfo { id: "cake", name: "Cake", category: "Items" },
    SymbolInfo { id: "pancakes", name: "Pancakes", category: "Items" },
    SymbolInfo { id: "backpack", name: "Backpack", category: "Items" },
    SymbolInfo { id: "globe", name: "Globe", category: "Items" },
    SymbolInfo { id: "poke-ball", name: "Pixelmon Ball", category: "Items" },
    SymbolInfo { id: "skillet", name: "Skillet", category: "Items" },
    SymbolInfo { id: "cooking-pot", name: "Cooking Pot", category: "Items" },
    SymbolInfo { id: "couch", name: "Couch", category: "Items" },
    // Tech & Mechanical
    SymbolInfo { id: "cogwheel", name: "Cogwheel", category: "Tech" },
    SymbolInfo { id: "wrench", name: "Wrench", category: "Tech" },
    SymbolInfo { id: "wrench-rinth", name: "Modrinth Wrench", category: "Tech" },
    SymbolInfo { id: "engine", name: "Engine", category: "Tech" },
    SymbolInfo { id: "terminal", name: "Terminal", category: "Tech" },
    SymbolInfo { id: "sticky-piston", name: "Sticky Piston", category: "Tech" },
    SymbolInfo { id: "space-helmet", name: "Space Helmet", category: "Tech" },
    SymbolInfo { id: "oxygen-distributor", name: "Oxygen Distributor", category: "Tech" },
    SymbolInfo { id: "orb", name: "Energy Orb", category: "Tech" },
    SymbolInfo { id: "gizmo", name: "Gizmo", category: "Tech" },
    SymbolInfo { id: "tire", name: "Tire", category: "Tech" },
    // Mobs & Creatures
    SymbolInfo { id: "creeper", name: "Creeper", category: "Mobs" },
    SymbolInfo { id: "zombie", name: "Zombie", category: "Mobs" },
    SymbolInfo { id: "skeleton", name: "Skeleton", category: "Mobs" },
    SymbolInfo { id: "ender-dragon", name: "Ender Dragon", category: "Mobs" },
    SymbolInfo { id: "moobloom", name: "Moobloom", category: "Mobs" },
    SymbolInfo { id: "brown-bear", name: "Brown Bear", category: "Mobs" },
    SymbolInfo { id: "blue-shark", name: "Blue Shark", category: "Mobs" },
    SymbolInfo { id: "tiny-potato", name: "Tiny Potato", category: "Mobs" },
];

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GradientPreset {
    pub name: &'static str,
    pub top: &'static str,
    pub bottom: &'static str,
}

pub const PRESET_GRADIENTS: &[GradientPreset] = &[
    GradientPreset { name: "Nectar Sunset", top: "#FF7E47", bottom: "#631F00" },
    GradientPreset { name: "Amber Honey", top: "#FBBF24", bottom: "#78350F" },
    GradientPreset { name: "Emerald Forest", top: "#34D399", bottom: "#064E3B" },
    GradientPreset { name: "Lapis Ocean", top: "#38BDF8", bottom: "#0C4A6E" },
    GradientPreset { name: "Amethyst Shimmer", top: "#C084FC", bottom: "#4A044E" },
    GradientPreset { name: "Rose Quartz", top: "#FB7185", bottom: "#881337" },
    GradientPreset { name: "Nether Fire", top: "#F43F5E", bottom: "#4C0519" },
    GradientPreset { name: "End Portal", top: "#2DD4BF", bottom: "#0F172A" },
    GradientPreset { name: "Deep Obsidian", top: "#64748B", bottom: "#0F172A" },
    GradientPreset { name: "Fabric Violet", top: "#C084FC", bottom: "#3B0764" },
    GradientPreset { name: "NeoForge Flame", top: "#FB923C", bottom: "#431407" },
    GradientPreset { name: "Midnight Void", top: "#334155", bottom: "#020617" },
];

pub const PRESET_SOLIDS: &[&str] = &[
    "#18181B", "#0F172A", "#334155", "#64748B", "#F1F5F9",
    "#EF4444", "#EA580C", "#F59E0B", "#10B981", "#06B6D4",
    "#3B82F6", "#8B5CF6", "#EC4899", "#7C2D12", "#064E3B",
];

/// Parses a hex color string like "#RRGGBB" or "RRGGBB" into [r, g, b].
pub fn parse_hex_color(hex: &str) -> [u8; 3] {
    let clean = hex.trim().trim_start_matches('#');
    if clean.len() == 6
        && let Ok(r) = u8::from_str_radix(&clean[0..2], 16)
        && let Ok(g) = u8::from_str_radix(&clean[2..4], 16)
        && let Ok(b) = u8::from_str_radix(&clean[4..6], 16)
    {
        return [r, g, b];
    }
    if clean.len() == 3
        && let Ok(r) = u8::from_str_radix(&clean[0..1], 16)
        && let Ok(g) = u8::from_str_radix(&clean[1..2], 16)
        && let Ok(b) = u8::from_str_radix(&clean[2..3], 16)
    {
        return [r * 17, g * 17, b * 17];
    }
    [128, 128, 128]
}

/// Renders a complete 256x256 instance icon into PNG bytes.
pub fn render_generated_icon(
    config: &IconConfig,
    symbol_bytes: &[u8],
) -> Result<Vec<u8>, String> {
    let mut canvas = match &config.background {
        IconBackground::Color { color } => {
            let [r, g, b] = parse_hex_color(color);
            RgbaImage::from_pixel(ICON_SIZE, ICON_SIZE, Rgba([r, g, b, 255]))
        }
        IconBackground::LinearGradient { top_color, bottom_color } => {
            let [tr, tg, tb] = parse_hex_color(top_color);
            let [br, bg, bb] = parse_hex_color(bottom_color);
            RgbaImage::from_fn(ICON_SIZE, ICON_SIZE, |_, y| {
                let factor = y as f32 / (ICON_SIZE - 1) as f32;
                let r = (tr as f32 + (br as f32 - tr as f32) * factor).round() as u8;
                let g = (tg as f32 + (bg as f32 - tg as f32) * factor).round() as u8;
                let b = (tb as f32 + (bb as f32 - tb as f32) * factor).round() as u8;
                Rgba([r, g, b, 255])
            })
        }
    };

    if !symbol_bytes.is_empty() {
        let symbol_img = ImageReader::with_format(Cursor::new(symbol_bytes), ImageFormat::Png)
            .decode()
            .map_err(|e| format!("failed to decode symbol png: {e}"))?;

        let resized_symbol = symbol_img
            .resize_exact(ICON_SIZE, ICON_SIZE, FilterType::Lanczos3)
            .to_rgba8();

        image::imageops::overlay(&mut canvas, &resized_symbol, 0, 0);
    }

    let mut out = Cursor::new(Vec::new());
    DynamicImage::ImageRgba8(canvas)
        .write_to(&mut out, ImageFormat::Png)
        .map_err(|e| format!("failed to encode icon png: {e}"))?;

    Ok(out.into_inner())
}

/// Locates and reads the raw PNG bytes for a symbol by its ID.
pub fn load_symbol_bytes(symbol_id: &str) -> Option<Vec<u8>> {
    let clean = symbol_id.trim();
    if clean.is_empty() {
        return None;
    }

    // 1. Try local assets folder
    let local_path = Path::new("assets/instance-icons").join(format!("{clean}.png"));
    if let Ok(bytes) = std::fs::read(&local_path) {
        return Some(bytes);
    }

    // 2. Try relative to executable
    if let Ok(exe) = std::env::current_exe()
        && let Some(parent) = exe.parent()
    {
        let rel_path = parent.join("assets/instance-icons").join(format!("{clean}.png"));
        if let Ok(bytes) = std::fs::read(rel_path) {
            return Some(bytes);
        }
    }

    None
}

/// Returns a randomly generated icon configuration tailored for a loader if provided.
pub fn random_icon_config(loader: Option<&str>) -> IconConfig {
    use std::time::{SystemTime, UNIX_EPOCH};
    let seed = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_micros() as usize)
        .unwrap_or(42);

    match loader.map(|s| s.to_ascii_lowercase()).as_deref() {
        Some("fabric") => IconConfig {
            background: IconBackground::LinearGradient {
                top_color: "#C084FC".into(),
                bottom_color: "#3B0764".into(),
            },
            symbol: "fabric".into(),
        },
        Some("neoforge") => IconConfig {
            background: IconBackground::LinearGradient {
                top_color: "#FB923C".into(),
                bottom_color: "#431407".into(),
            },
            symbol: "neoforge".into(),
        },
        Some("forge") => IconConfig {
            background: IconBackground::LinearGradient {
                top_color: "#60A5FA".into(),
                bottom_color: "#1E293B".into(),
            },
            symbol: "forge".into(),
        },
        Some("quilt") => IconConfig {
            background: IconBackground::LinearGradient {
                top_color: "#F472B6".into(),
                bottom_color: "#4A044E".into(),
            },
            symbol: "quilt".into(),
        },
        _ => {
            let fun_symbols = [
                "grass-block", "crafting-table", "sword", "pickaxe", "tnt",
                "enchanting-table", "chest", "beacon", "campfire", "creeper",
                "slime-block", "redstone-block", "moobloom", "cake", "cogwheel",
            ];
            let sym = fun_symbols[seed % fun_symbols.len()];
            let grad = &PRESET_GRADIENTS[(seed / fun_symbols.len()) % PRESET_GRADIENTS.len()];
            IconConfig {
                background: IconBackground::LinearGradient {
                    top_color: grad.top.into(),
                    bottom_color: grad.bottom.into(),
                },
                symbol: sym.into(),
            }
        }
    }
}

/// Returns the symbols catalogue as a JSON string for QML models.
pub fn symbols_catalog_json() -> String {
    serde_json::to_string(ALL_SYMBOLS).unwrap_or_else(|_| "[]".into())
}

/// Returns the gradient and solid presets as JSON for QML.
pub fn presets_catalog_json() -> String {
    serde_json::json!({
        "gradients": PRESET_GRADIENTS,
        "solids": PRESET_SOLIDS,
    })
    .to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_render_gradient_icon() {
        let config = IconConfig {
            background: IconBackground::LinearGradient {
                top_color: "#FF0000".into(),
                bottom_color: "#0000FF".into(),
            },
            symbol: "crafting-table".into(),
        };
        let symbol_bytes = load_symbol_bytes("crafting-table").unwrap_or_default();
        let bytes = render_generated_icon(&config, &symbol_bytes).expect("failed to render icon");
        assert!(!bytes.is_empty());
        let img = image::load_from_memory(&bytes).expect("failed to load png");
        assert_eq!(img.width(), 256);
        assert_eq!(img.height(), 256);
    }

    #[test]
    fn test_render_solid_color_icon() {
        let config = IconConfig {
            background: IconBackground::Color {
                color: "#10B981".into(),
            },
            symbol: "grass-block".into(),
        };
        let symbol_bytes = load_symbol_bytes("grass-block").unwrap_or_default();
        let bytes = render_generated_icon(&config, &symbol_bytes).expect("failed to render solid icon");
        let img = image::load_from_memory(&bytes).expect("failed to load png");
        assert_eq!(img.width(), 256);
        assert_eq!(img.height(), 256);
    }

    #[test]
    fn test_symbols_catalog() {
        assert_eq!(ALL_SYMBOLS.len(), 49);
        let json = symbols_catalog_json();
        assert!(json.contains("crafting-table"));
        assert!(json.contains("fabric"));
    }
}

