// Live-reloading user dictionary (~/.config/cajlatland-switcher/user-dictionary.tsv).
// Each non-empty line is either:
//   word              -> keep as-is (never auto-switch or alter)
//   from<TAB>to       -> always replace `from` with `to` (preserves capitalization)
use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::PathBuf;
use std::sync::{LazyLock, RwLock};
use std::time::{Duration, Instant, SystemTime};

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum UserRule {
    Keep,
    Replace(String),
}

struct CachedDict {
    path: PathBuf,
    last_check: Instant,
    last_mtime: Option<SystemTime>,
    last_size: u64,
    keep: HashSet<String>,
    replace: HashMap<String, String>,
}

pub fn default_path() -> PathBuf {
    let base = std::env::var_os("XDG_CONFIG_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            let home = std::env::var_os("HOME")
                .map(PathBuf::from)
                .unwrap_or_default();
            home.join(".config")
        });
    base.join("cajlatland-switcher").join("user-dictionary.tsv")
}

impl CachedDict {
    fn new() -> Self {
        let mut d = Self {
            path: default_path(),
            last_check: Instant::now()
                .checked_sub(Duration::from_secs(10))
                .unwrap_or_else(Instant::now),
            last_mtime: None,
            last_size: u64::MAX,
            keep: HashSet::new(),
            replace: HashMap::new(),
        };
        d.reload_now();
        d
    }

    fn parse_into(&mut self, content: &str) {
        self.keep.clear();
        self.replace.clear();
        for raw_line in content.lines() {
            let line = raw_line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            if let Some((src, dst)) = line.split_once('\t') {
                let s = src.trim().to_lowercase();
                let d = dst.trim();
                if s.is_empty() {
                    continue;
                }
                if d.is_empty() || d.to_lowercase() == s {
                    self.keep.insert(s);
                } else {
                    self.replace.insert(s, d.to_string());
                }
            } else {
                self.keep.insert(line.to_lowercase());
            }
        }
    }

    fn reload_now(&mut self) {
        self.last_check = Instant::now();
        let Ok(meta) = fs::metadata(&self.path) else {
            if !self.keep.is_empty() || !self.replace.is_empty() || self.last_mtime.is_some() {
                self.keep.clear();
                self.replace.clear();
                self.last_mtime = None;
                self.last_size = u64::MAX;
            }
            return;
        };
        let mtime = meta.modified().ok();
        let size = meta.len();
        if mtime.is_some() && mtime == self.last_mtime && size == self.last_size {
            return;
        }
        if let Ok(content) = fs::read_to_string(&self.path) {
            self.parse_into(&content);
            self.last_mtime = mtime;
            self.last_size = size;
        }
    }

    fn lookup_inner(&self, lower: &str) -> Option<UserRule> {
        if let Some(repl) = self.replace.get(lower) {
            return Some(UserRule::Replace(repl.clone()));
        }
        if self.keep.contains(lower) {
            return Some(UserRule::Keep);
        }
        None
    }
}

static DICT: LazyLock<RwLock<CachedDict>> = LazyLock::new(|| RwLock::new(CachedDict::new()));

pub fn warmup() {
    LazyLock::force(&DICT);
}

pub fn lookup(lower: &str) -> Option<UserRule> {
    {
        let guard = DICT.read().ok()?;
        if guard.last_check.elapsed() < Duration::from_millis(250) {
            return guard.lookup_inner(lower);
        }
    }
    if let Ok(mut guard) = DICT.write() {
        guard.reload_now();
        return guard.lookup_inner(lower);
    }
    None
}
