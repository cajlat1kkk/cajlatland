use crate::config;
use image::imageops::FilterType;
use serde::{Deserialize, Serialize};
use std::collections::hash_map::DefaultHasher;
use std::collections::HashMap;
use std::fs;
use std::hash::{Hash, Hasher};
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ExtractedPalette {
    pub background: String,
    pub surface: String,
    #[serde(rename = "surfaceHover")]
    pub surface_hover: String,
    pub border: String,
    pub text: String,
    #[serde(rename = "textMuted")]
    pub text_muted: String,
    pub accent: String,
    #[serde(rename = "accentHover")]
    pub accent_hover: String,
    #[serde(rename = "accentText")]
    pub accent_text: String,
    pub red: String,
    pub green: String,
    pub yellow: String,
    pub blue: String,
}

fn hex(r: u8, g: u8, b: u8) -> String {
    format!("#{r:02x}{g:02x}{b:02x}")
}

fn rgb_to_hsl(r: f64, g: f64, b: f64) -> (f64, f64, f64) {
    let max = r.max(g).max(b);
    let min = r.min(g).min(b);
    let l = (max + min) * 0.5;
    if (max - min).abs() < 1e-6 {
        return (0.0, 0.0, l);
    }
    let d = max - min;
    let s = if l > 0.5 {
        d / (2.0 - max - min)
    } else {
        d / (max + min)
    };
    let h = if (max - r).abs() < 1e-6 {
        (g - b) / d + if g < b { 6.0 } else { 0.0 }
    } else if (max - g).abs() < 1e-6 {
        (b - r) / d + 2.0
    } else {
        (r - g) / d + 4.0
    } / 6.0;
    (h, s, l)
}

fn hsl_to_rgb(h: f64, s: f64, l: f64) -> (u8, u8, u8) {
    if s.abs() < 1e-6 {
        let v = (l * 255.0).round().clamp(0.0, 255.0) as u8;
        return (v, v, v);
    }
    let q = if l < 0.5 {
        l * (1.0 + s)
    } else {
        l + s - l * s
    };
    let p = 2.0 * l - q;
    let hue = |mut t: f64| -> f64 {
        if t < 0.0 {
            t += 1.0;
        }
        if t > 1.0 {
            t -= 1.0;
        }
        if t < 1.0 / 6.0 {
            p + (q - p) * 6.0 * t
        } else if t < 0.5 {
            q
        } else if t < 2.0 / 3.0 {
            p + (q - p) * (2.0 / 3.0 - t) * 6.0
        } else {
            p
        }
    };
    (
        (hue(h + 1.0 / 3.0) * 255.0).round().clamp(0.0, 255.0) as u8,
        (hue(h) * 255.0).round().clamp(0.0, 255.0) as u8,
        (hue(h - 1.0 / 3.0) * 255.0).round().clamp(0.0, 255.0) as u8,
    )
}

fn rel_lum(r: u8, g: u8, b: u8) -> f64 {
    let ch = |v: u8| {
        let f = v as f64 / 255.0;
        if f <= 0.03928 {
            f / 12.92
        } else {
            ((f + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)
}

pub fn extract_palette(path: &Path) -> Result<ExtractedPalette, String> {
    let img = image::open(path).map_err(|e| format!("open image: {e}"))?;
    let small = img.resize(96, 96, FilterType::Triangle).to_rgb8();

    // Quantize into 5-bit buckets per channel for super-fast dominant hue finding.
    let mut buckets: HashMap<(u8, u8, u8), (u64, u64, u64, u64)> = HashMap::new();
    for p in small.pixels() {
        let key = (p[0] >> 3, p[1] >> 3, p[2] >> 3);
        let entry = buckets.entry(key).or_insert((0, 0, 0, 0));
        entry.0 += 1;
        entry.1 += p[0] as u64;
        entry.2 += p[1] as u64;
        entry.3 += p[2] as u64;
    }

    let mut best_rgb = (232u8, 185u8, 138u8); // Graphite Studio warm copper fallback
    let mut best_score = -1.0_f64;

    for (count, rs, gs, bs) in buckets.into_values() {
        if count == 0 {
            continue;
        }
        let r = (rs / count) as f64 / 255.0;
        let g = (gs / count) as f64 / 255.0;
        let b = (bs / count) as f64 / 255.0;
        let (_, s, l) = rgb_to_hsl(r, g, b);
        if l < 0.16 || l > 0.86 {
            continue;
        }
        let freq_weight = (count as f64).sqrt();
        let score = s * 2.2 + (1.0 - (l - 0.55).abs()) + freq_weight * 0.04;
        if s > 0.14 && score > best_score {
            best_score = score;
            best_rgb = (
                (rs / count) as u8,
                (gs / count) as u8,
                (bs / count) as u8,
            );
        }
    }

    // Clamp saturation & lightness to fit the calm Graphite Studio surface system
    let (h, s, l) = rgb_to_hsl(
        best_rgb.0 as f64 / 255.0,
        best_rgb.1 as f64 / 255.0,
        best_rgb.2 as f64 / 255.0,
    );
    let calm_s = s.min(0.48);
    let calm_l = l.clamp(0.60, 0.74);
    let (ar, ag, ab) = hsl_to_rgb(h, calm_s, calm_l);
    let (hr, hg, hb) = hsl_to_rgb(h, calm_s, (calm_l - 0.08).max(0.46));

    Ok(ExtractedPalette {
        background: "#0D0C0B".to_string(),
        surface: "#1A1816".to_string(),
        surface_hover: "#24211E".to_string(),
        border: "#2A2724".to_string(),
        text: "#EDE8E3".to_string(),
        text_muted: "#9A938C".to_string(),
        accent: hex(ar, ag, ab),
        accent_hover: hex(hr, hg, hb),
        accent_text: if rel_lum(ar, ag, ab) > 0.179 {
            "#141210".to_string()
        } else {
            "#EDE8E3".to_string()
        },
        red: "#D46A6A".to_string(),
        green: "#7BAE7F".to_string(),
        yellow: "#D9B26F".to_string(),
        blue: "#7A9EC2".to_string(),
    })
}

pub fn generate_thumbnail(path: &Path, size: u32) -> Result<PathBuf, String> {
    let meta = fs::metadata(path).map_err(|e| format!("stat: {e}"))?;
    let mtime = meta
        .modified()
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_nanos())
        .unwrap_or(0);

    let mut hasher = DefaultHasher::new();
    path.to_string_lossy().hash(&mut hasher);
    mtime.hash(&mut hasher);
    meta.len().hash(&mut hasher);
    size.hash(&mut hasher);
    let key = format!("{:016x}_{size}.png", hasher.finish());

    let dir = config::cache_dir().join("thumbs");
    let out = dir.join(key);
    if out.is_file() {
        return Ok(out);
    }
    fs::create_dir_all(&dir).map_err(|e| format!("mkdir: {e}"))?;
    let img = image::open(path).map_err(|e| format!("decode: {e}"))?;
    let thumb = img.thumbnail(size.max(32).min(1024), size.max(32).min(1024));
    let tmp = out.with_extension("png.tmp");
    thumb
        .save_with_format(&tmp, image::ImageFormat::Png)
        .map_err(|e| format!("save: {e}"))?;
    fs::rename(&tmp, &out).map_err(|e| format!("rename: {e}"))?;
    Ok(out)
}
