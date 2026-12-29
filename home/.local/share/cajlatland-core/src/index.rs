use crate::config;
use ignore::WalkBuilder;
use notify::{Event, RecommendedWatcher, RecursiveMode, Watcher};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::mpsc;
use std::sync::{Arc, RwLock};
use std::thread;
use std::time::{Duration, Instant};
use walkdir::WalkDir;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AppEntry {
    pub kind: String,
    pub id: String,
    pub name: String,
    pub subtitle: String,
    pub keywords: String,
    pub icon: String,
    pub exec: String,
    pub argv: Option<Vec<String>>,
    pub wmclass: String,
    pub categories: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WallpaperEntry {
    pub name: String,
    pub path: String,
    pub folder: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FileEntry {
    pub path: String,
    pub name: String,
    pub folder: String,
    #[serde(rename = "isDir")]
    pub is_dir: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct IndexSnapshot {
    pub apps: Vec<AppEntry>,
    pub wallpapers: Vec<WallpaperEntry>,
    pub files: Vec<FileEntry>,
}

#[derive(Debug, Clone)]
pub struct FsBatchEvent {
    pub count: usize,
    pub paths: Vec<String>,
}

const IMAGE_EXTS: &[&str] = &["jpg", "jpeg", "png", "webp"];
const FIELD_CODES: &[&str] = &[
    "%f", "%F", "%u", "%U", "%d", "%D", "%n", "%N", "%i", "%c", "%k", "%v", "%m",
];
const MAX_HOME_FILES: usize = 40_000;

pub fn cache_path() -> PathBuf {
    config::cache_dir().join("core-index.bin")
}

pub fn load_cached() -> Option<IndexSnapshot> {
    let bytes = fs::read(cache_path()).ok()?;
    bincode::deserialize::<IndexSnapshot>(&bytes).ok()
}

pub fn save_cached(snapshot: &IndexSnapshot) {
    let path = cache_path();
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    if let Ok(bytes) = bincode::serialize(snapshot) {
        let tmp = path.with_extension("bin.tmp");
        if fs::write(&tmp, bytes).is_ok() {
            let _ = fs::rename(tmp, path);
        }
    }
}

fn split_exec(raw: &str) -> Option<Vec<String>> {
    let mut parts = Vec::new();
    let mut cur = String::new();
    let mut quote: Option<char> = None;
    let mut escape = false;
    for ch in raw.chars() {
        if escape {
            cur.push(ch);
            escape = false;
            continue;
        }
        if ch == '\\' && quote != Some('\'') {
            escape = true;
            continue;
        }
        if let Some(q) = quote {
            if ch == q {
                quote = None;
            } else {
                cur.push(ch);
            }
            continue;
        }
        match ch {
            '"' | '\'' => quote = Some(ch),
            c if c.is_whitespace() => {
                if !cur.is_empty() {
                    parts.push(std::mem::take(&mut cur));
                }
            }
            _ => cur.push(ch),
        }
    }
    if !cur.is_empty() {
        parts.push(cur);
    }
    let argv: Vec<String> = parts
        .into_iter()
        .filter(|tok| !FIELD_CODES.contains(&tok.as_str()) && !tok.starts_with('%'))
        .collect();
    if argv.is_empty() {
        None
    } else {
        Some(argv)
    }
}

fn parse_desktop_entry(path: &Path) -> Option<AppEntry> {
    let content = fs::read_to_string(path).ok()?;
    let mut in_entry = false;
    let mut entry_type = String::new();
    let mut no_display = false;
    let mut hidden = false;
    let mut terminal = false;
    let mut dbus_act = false;
    let mut work_path = String::new();
    let mut name = String::new();
    let mut comment = String::new();
    let mut generic_name = String::new();
    let mut keywords = String::new();
    let mut icon = String::new();
    let mut exec = String::new();
    let mut wmclass = String::new();
    let mut categories = Vec::new();

    for raw in content.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line.starts_with('[') && line.ends_with(']') {
            in_entry = line == "[Desktop Entry]";
            continue;
        }
        if !in_entry {
            continue;
        }
        let Some((k, v)) = line.split_once('=') else {
            continue;
        };
        let key = k.trim();
        let val = v.trim();
        match key {
            "Type" => entry_type = val.to_string(),
            "NoDisplay" => no_display = val.eq_ignore_ascii_case("true"),
            "Hidden" => hidden = val.eq_ignore_ascii_case("true"),
            "Terminal" => terminal = val.eq_ignore_ascii_case("true"),
            "DBusActivatable" => dbus_act = val.eq_ignore_ascii_case("true"),
            "Path" => work_path = val.to_string(),
            "Name" if name.is_empty() => name = val.to_string(),
            "Comment" if comment.is_empty() => comment = val.to_string(),
            "GenericName" if generic_name.is_empty() => generic_name = val.to_string(),
            "Keywords" if keywords.is_empty() => keywords = val.to_string(),
            "Icon" => icon = val.to_string(),
            "Exec" => exec = val.to_string(),
            "StartupWMClass" => wmclass = val.to_string(),
            "Categories" => {
                categories = val
                    .split(';')
                    .filter(|s| !s.is_empty())
                    .map(String::from)
                    .collect();
            }
            _ => {}
        }
    }

    if entry_type != "Application" || no_display || hidden || name.is_empty() {
        return None;
    }

    let id = path.file_name()?.to_string_lossy().to_string();
    let subtitle = if !comment.is_empty() {
        comment
    } else if !generic_name.is_empty() {
        generic_name.clone()
    } else {
        "Application".to_string()
    };
    let kw = format!("{name} {keywords} {generic_name}").to_lowercase();
    let argv = if terminal || dbus_act || !work_path.is_empty() || exec.is_empty() {
        None
    } else {
        split_exec(&exec)
    };

    Some(AppEntry {
        kind: "app".to_string(),
        id,
        name,
        subtitle,
        keywords: kw,
        icon,
        exec,
        argv,
        wmclass,
        categories,
    })
}

pub fn scan_applications() -> Vec<AppEntry> {
    let mut dirs = Vec::new();
    dirs.push(config::xdg_data_home().join("applications"));
    let data_dirs = std::env::var("XDG_DATA_DIRS")
        .unwrap_or_else(|_| "/usr/local/share:/usr/share".to_string());
    for dir in data_dirs.split(':') {
        if !dir.is_empty() {
            dirs.push(PathBuf::from(dir).join("applications"));
        }
    }

    let mut seen = HashSet::new();
    let mut apps = Vec::new();
    for dir in dirs {
        let Ok(read) = fs::read_dir(&dir) else {
            continue;
        };
        for item in read.flatten() {
            let file_name = item.file_name().to_string_lossy().to_string();
            if !file_name.ends_with(".desktop") || !seen.insert(file_name) {
                continue;
            }
            if let Some(app) = parse_desktop_entry(&item.path()) {
                apps.push(app);
            }
        }
    }
    apps.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    apps
}

fn pretty_name(filename: &str) -> String {
    let stem = Path::new(filename)
        .file_stem()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_default();
    stem.replace(['-', '_'], " ")
        .split_whitespace()
        .map(|word| {
            let mut chars = word.chars();
            match chars.next() {
                None => String::new(),
                Some(first) => first.to_uppercase().collect::<String>() + chars.as_str(),
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

pub fn scan_wallpapers(dir: &Path) -> Vec<WallpaperEntry> {
    if !dir.is_dir() {
        return Vec::new();
    }
    let mut out = Vec::new();
    for entry in WalkDir::new(dir)
        .follow_links(true)
        .into_iter()
        .filter_map(|e| e.ok())
    {
        if !entry.file_type().is_file() {
            continue;
        }
        let name = entry.file_name().to_string_lossy().to_string();
        if name.starts_with('.') {
            continue;
        }
        let ext = entry
            .path()
            .extension()
            .map(|e| e.to_string_lossy().to_ascii_lowercase())
            .unwrap_or_default();
        if !IMAGE_EXTS.contains(&ext.as_str()) {
            continue;
        }
        let rel = entry
            .path()
            .parent()
            .and_then(|p| p.strip_prefix(dir).ok())
            .map(|p| {
                p.components()
                    .map(|c| c.as_os_str().to_string_lossy().to_string())
                    .filter(|part| part != "." && part != "animated")
                    .collect::<Vec<_>>()
                    .join("/")
            })
            .unwrap_or_default();
        out.push(WallpaperEntry {
            name: pretty_name(&name),
            path: entry.path().to_string_lossy().to_string(),
            folder: rel,
        });
    }
    out.sort_by(|a, b| a.path.cmp(&b.path));
    out
}

pub fn scan_files(root: &Path, limit: usize) -> Vec<FileEntry> {
    if !root.is_dir() {
        return Vec::new();
    }
    let home = config::home_dir();
    let mut out = Vec::new();
    let walker = WalkBuilder::new(root)
        .hidden(true)
        .git_ignore(true)
        .ignore(true)
        .filter_entry(|entry| {
            let name = entry.file_name().to_string_lossy();
            !matches!(
                name.as_ref(),
                ".git" | "node_modules" | ".cache" | "target" | "__pycache__" | ".cargo"
            )
        })
        .build();

    for item in walker.flatten() {
        if item.depth() == 0 {
            continue;
        }
        let p = item.path();
        let name = match p.file_name() {
            Some(n) => n.to_string_lossy().to_string(),
            None => continue,
        };
        let folder = p
            .parent()
            .and_then(|parent| parent.strip_prefix(&home).ok())
            .map(|rel| {
                let s = rel.to_string_lossy();
                if s.is_empty() || s == "." {
                    "~".to_string()
                } else {
                    format!("~/{s}")
                }
            })
            .unwrap_or_else(|| {
                p.parent()
                    .map(|x| x.to_string_lossy().to_string())
                    .unwrap_or_default()
            });
        out.push(FileEntry {
            path: p.to_string_lossy().to_string(),
            name,
            folder,
            is_dir: item.file_type().map(|t| t.is_dir()).unwrap_or(false),
        });
        if out.len() >= limit {
            break;
        }
    }
    out
}

pub fn build_full_index() -> IndexSnapshot {
    let apps = scan_applications();
    let wallpapers = scan_wallpapers(&config::wallpapers_dir());
    let files = scan_files(&config::home_dir(), MAX_HOME_FILES);
    let snap = IndexSnapshot {
        apps,
        wallpapers,
        files,
    };
    save_cached(&snap);
    snap
}

pub struct LiveWatcher {
    watcher: RecommendedWatcher,
}

impl LiveWatcher {
    pub fn start(
        index: Arc<RwLock<IndexSnapshot>>,
        extra_dirs: Vec<PathBuf>,
        on_batch: impl Fn(FsBatchEvent) + Send + 'static,
    ) -> notify::Result<Self> {
        let (tx, rx) = mpsc::channel::<notify::Result<Event>>();
        let mut watcher = notify::recommended_watcher(move |res| {
            let _ = tx.send(res);
        })?;

        let apps_dir = config::xdg_data_home().join("applications");
        if apps_dir.is_dir() {
            let _ = watcher.watch(&apps_dir, RecursiveMode::NonRecursive);
        }
        let walls_dir = config::wallpapers_dir();
        if walls_dir.is_dir() {
            let _ = watcher.watch(&walls_dir, RecursiveMode::Recursive);
        }
        for d in extra_dirs {
            if d.is_dir() {
                let _ = watcher.watch(&d, RecursiveMode::Recursive);
            }
        }

        // Debounce + batch events on a dedicated background thread (150ms window)
        thread::spawn(move || {
            let debounce = Duration::from_millis(120);
            let mut pending: HashSet<String> = HashSet::new();
            let mut last_event: Option<Instant> = None;

            loop {
                let timeout = if last_event.is_some() {
                    Duration::from_millis(40)
                } else {
                    Duration::from_secs(1)
                };
                match rx.recv_timeout(timeout) {
                    Ok(Ok(ev)) => {
                        for p in ev.paths {
                            pending.insert(p.to_string_lossy().to_string());
                        }
                        last_event = Some(Instant::now());
                    }
                    Ok(Err(_)) => {}
                    Err(mpsc::RecvTimeoutError::Timeout) => {}
                    Err(mpsc::RecvTimeoutError::Disconnected) => break,
                }
                if let Some(t) = last_event {
                    if t.elapsed() >= debounce && !pending.is_empty() {
                        let paths: Vec<String> = pending.drain().collect();
                        last_event = None;
                        let touches_apps = paths.iter().any(|p| p.ends_with(".desktop"));
                        let touches_walls = paths.iter().any(|p| p.contains("/wallpapers/"));
                        if touches_apps || touches_walls {
                            if let Ok(mut guard) = index.write() {
                                if touches_apps {
                                    guard.apps = scan_applications();
                                }
                                if touches_walls {
                                    guard.wallpapers = scan_wallpapers(&config::wallpapers_dir());
                                }
                                save_cached(&guard);
                            }
                        }
                        on_batch(FsBatchEvent {
                            count: paths.len(),
                            paths: paths.into_iter().take(16).collect(),
                        });
                    }
                }
            }
        });

        Ok(Self { watcher })
    }

    pub fn watch_dir(&mut self, path: &Path) -> notify::Result<()> {
        if path.is_dir() {
            self.watcher.watch(path, RecursiveMode::Recursive)?;
        }
        Ok(())
    }
}
