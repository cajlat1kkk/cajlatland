use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SshHost {
    pub host: String,
    pub hostname: String,
    pub user: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ConvertResult {
    pub result: String,
    pub detail: String,
}

pub fn home_dir() -> PathBuf {
    std::env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/"))
}

pub fn xdg_data_home() -> PathBuf {
    std::env::var_os("XDG_DATA_HOME")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home_dir().join(".local/share"))
}

pub fn xdg_cache_home() -> PathBuf {
    std::env::var_os("XDG_CACHE_HOME")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home_dir().join(".cache"))
}

pub fn xdg_state_home() -> PathBuf {
    std::env::var_os("XDG_STATE_HOME")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home_dir().join(".local/state"))
}

pub fn xdg_runtime_dir() -> PathBuf {
    std::env::var_os("XDG_RUNTIME_DIR")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/tmp"))
}

pub fn cache_dir() -> PathBuf {
    xdg_cache_home().join("cajlatland")
}

pub fn wallpapers_dir() -> PathBuf {
    xdg_data_home().join("wallpapers")
}

pub fn load_frecency_scores() -> std::collections::HashMap<String, (f64, i64)> {
    let path = xdg_state_home().join("quickshell/launcher-history.json");
    let Ok(raw) = fs::read_to_string(path) else {
        return std::collections::HashMap::new();
    };
    let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw) else {
        return std::collections::HashMap::new();
    };
    let mut out = std::collections::HashMap::new();
    if let Some(map) = val.get("launches").and_then(|v| v.as_object()) {
        for (id, entry) in map {
            let count = entry.get("count").and_then(|v| v.as_f64()).unwrap_or(0.0);
            let last = entry.get("last").and_then(|v| v.as_i64()).unwrap_or(0);
            if count > 0.0 {
                out.insert(id.clone(), (count, last));
            }
        }
    }
    out
}

pub fn parse_ssh_hosts() -> Vec<SshHost> {
    let mut seen = HashSet::new();
    let mut hosts = std::collections::BTreeMap::<String, SshHost>::new();
    let root = home_dir().join(".ssh/config");
    parse_ssh_file(&root, &mut seen, &mut hosts);
    hosts.into_values().collect()
}

fn parse_ssh_file(
    path: &Path,
    seen: &mut HashSet<PathBuf>,
    hosts: &mut std::collections::BTreeMap<String, SshHost>,
) {
    let Ok(canonical) = fs::canonicalize(path) else {
        return;
    };
    if !seen.insert(canonical.clone()) {
        return;
    }
    let Ok(content) = fs::read_to_string(&canonical) else {
        return;
    };
    let mut current: Vec<String> = Vec::new();
    for raw in content.lines() {
        let line = raw.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        let mut parts = line.splitn(2, char::is_whitespace);
        let key = parts.next().unwrap_or("").to_ascii_lowercase();
        let val = parts.next().unwrap_or("").trim();
        if val.is_empty() {
            continue;
        }
        match key.as_str() {
            "host" => {
                current = val
                    .split_whitespace()
                    .filter(|h| !h.contains('*') && !h.contains('?') && !h.starts_with('!'))
                    .map(String::from)
                    .collect();
                for h in &current {
                    hosts.entry(h.clone()).or_insert_with(|| SshHost {
                        host: h.clone(),
                        hostname: String::new(),
                        user: String::new(),
                    });
                }
            }
            "hostname" => {
                for h in &current {
                    if let Some(entry) = hosts.get_mut(h) {
                        entry.hostname = val.to_string();
                    }
                }
            }
            "user" => {
                for h in &current {
                    if let Some(entry) = hosts.get_mut(h) {
                        entry.user = val.to_string();
                    }
                }
            }
            _ => {}
        }
    }
}

fn fmt_num(v: f64) -> String {
    if v.abs() >= 1000.0 {
        format!("{v:.2}")
    } else if v.abs() >= 1.0 {
        let s = format!("{v:.4}");
        s.trim_end_matches('0').trim_end_matches('.').to_string()
    } else {
        let s = format!("{v:.6}");
        s.trim_end_matches('0').trim_end_matches('.').to_string()
    }
}

fn rgb_to_hsl(r: u8, g: u8, b: u8) -> (i32, i32, i32) {
    let rf = r as f64 / 255.0;
    let gf = g as f64 / 255.0;
    let bf = b as f64 / 255.0;
    let max = rf.max(gf).max(bf);
    let min = rf.min(gf).min(bf);
    let l = (max + min) / 2.0;
    if (max - min).abs() < f64::EPSILON {
        return (0, 0, (l * 100.0).round() as i32);
    }
    let d = max - min;
    let s = if l > 0.5 {
        d / (2.0 - max - min)
    } else {
        d / (max + min)
    };
    let h = if (max - rf).abs() < f64::EPSILON {
        (gf - bf) / d + if gf < bf { 6.0 } else { 0.0 }
    } else if (max - gf).abs() < f64::EPSILON {
        (bf - rf) / d + 2.0
    } else {
        (rf - gf) / d + 4.0
    } / 6.0;
    (
        (h * 360.0).round() as i32,
        (s * 100.0).round() as i32,
        (l * 100.0).round() as i32,
    )
}

pub fn convert_expr(expr: &str) -> Vec<ConvertResult> {
    let s = expr.trim();
    if s.is_empty() {
        return Vec::new();
    }
    if let Some(hex) = s.strip_prefix('#') {
        let full = if hex.len() == 3 && hex.chars().all(|c| c.is_ascii_hexdigit()) {
            hex.chars().flat_map(|c| [c, c]).collect::<String>()
        } else if hex.len() == 6 && hex.chars().all(|c| c.is_ascii_hexdigit()) {
            hex.to_string()
        } else {
            String::new()
        };
        if full.len() == 6 {
            let r = u8::from_str_radix(&full[0..2], 16).unwrap_or(0);
            let g = u8::from_str_radix(&full[2..4], 16).unwrap_or(0);
            let b = u8::from_str_radix(&full[4..6], 16).unwrap_or(0);
            let (h, sat, l) = rgb_to_hsl(r, g, b);
            let detail = format!("#{}", full.to_ascii_uppercase());
            return vec![
                ConvertResult {
                    result: format!("rgb({r}, {g}, {b})"),
                    detail: detail.clone(),
                },
                ConvertResult {
                    result: format!("hsl({h}, {sat}%, {l}%)"),
                    detail,
                },
            ];
        }
    }

    // Parse "<num> <src> to|in|->|= <dst>"
    let tokens: Vec<&str> = s.split_whitespace().collect();
    if tokens.len() == 4 {
        let sep = tokens[2].to_ascii_lowercase();
        if matches!(sep.as_str(), "to" | "in" | "->" | "=") {
            if let Ok(amount) = tokens[0].replace(',', ".").parse::<f64>() {
                let src = tokens[1].trim_start_matches('°').to_ascii_lowercase();
                let dst = tokens[3].trim_start_matches('°').to_ascii_lowercase();
                if matches!(src.as_str(), "c" | "f" | "k") && matches!(dst.as_str(), "c" | "f" | "k")
                {
                    let c = match src.as_str() {
                        "c" => amount,
                        "f" => (amount - 32.0) * 5.0 / 9.0,
                        _ => amount - 273.15,
                    };
                    let out = match dst.as_str() {
                        "c" => c,
                        "f" => c * 9.0 / 5.0 + 32.0,
                        _ => c + 273.15,
                    };
                    let sym = |u: &str| match u {
                        "c" => "°C",
                        "f" => "°F",
                        _ => "K",
                    };
                    return vec![ConvertResult {
                        result: format!("{} {}", fmt_num(out), sym(&dst)),
                        detail: format!("{} {}", fmt_num(amount), sym(&src)),
                    }];
                }
                let linear = |u: &str| -> Option<(&'static str, f64, &'static str)> {
                    match u {
                        "mm" => Some(("len", 0.001, "mm")),
                        "cm" => Some(("len", 0.01, "cm")),
                        "m" => Some(("len", 1.0, "m")),
                        "km" => Some(("len", 1000.0, "km")),
                        "in" | "inch" | "inches" => Some(("len", 0.0254, "in")),
                        "ft" => Some(("len", 0.3048, "ft")),
                        "mi" => Some(("len", 1609.344, "mi")),
                        "g" => Some(("mass", 1.0, "g")),
                        "kg" => Some(("mass", 1000.0, "kg")),
                        "lb" | "lbs" => Some(("mass", 453.59237, "lb")),
                        "b" => Some(("data", 1.0, "B")),
                        "kb" => Some(("data", 1000.0, "KB")),
                        "mb" => Some(("data", 1_000_000.0, "MB")),
                        "gb" => Some(("data", 1_000_000_000.0, "GB")),
                        "kib" => Some(("data", 1024.0, "KiB")),
                        "mib" => Some(("data", 1024.0 * 1024.0, "MiB")),
                        "gib" => Some(("data", 1024.0 * 1024.0 * 1024.0, "GiB")),
                        _ => None,
                    }
                };
                if let (Some((ca, ma, la)), Some((cb, mb, lb))) = (linear(&src), linear(&dst)) {
                    if ca == cb {
                        let out = amount * ma / mb;
                        return vec![ConvertResult {
                            result: format!("{} {lb}", fmt_num(out)),
                            detail: format!("{} {la}", fmt_num(amount)),
                        }];
                    }
                }
            }
        }
    }
    Vec::new()
}
