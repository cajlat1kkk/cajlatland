use crate::config;
use crate::index::{AppEntry, FileEntry};
use grep_regex::RegexMatcherBuilder;
use grep_searcher::sinks::UTF8;
use grep_searcher::Searcher;
use nucleo_matcher::pattern::{CaseMatching, Normalization, Pattern};
use nucleo_matcher::{Config, Matcher, Utf32Str};
use serde::{Deserialize, Serialize};
use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ContentMatch {
    pub path: String,
    pub line: u64,
    pub text: String,
}

const HALF_LIFE_MS: f64 = 30.0 * 24.0 * 3600.0 * 1000.0;

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

pub fn rank_apps(
    apps: &[AppEntry],
    query: &str,
    favourites: &[String],
    limit: usize,
) -> Vec<AppEntry> {
    let term = query.trim();
    let frecency = config::load_frecency_scores();
    let now = now_ms();

    let weight_of = |id: &str| -> f64 {
        let freq = frecency
            .get(id)
            .map(|(count, last)| {
                let age = (now - *last).max(0) as f64;
                count * 0.5_f64.powf(age / HALF_LIFE_MS)
            })
            .unwrap_or(0.0);
        let fav = if favourites.iter().any(|f| f == id) {
            1.0
        } else {
            0.0
        };
        freq + fav
    };

    if term.is_empty() {
        let mut out = apps.to_vec();
        out.sort_by(|a, b| {
            let wb = weight_of(&b.id);
            let wa = weight_of(&a.id);
            wb.partial_cmp(&wa)
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
        });
        out.truncate(limit);
        return out;
    }

    let mut matcher = Matcher::new(Config::DEFAULT);
    let pattern = Pattern::parse(term, CaseMatching::Ignore, Normalization::Smart);
    let mut buf = Vec::new();
    let term_lower = term.to_lowercase();

    let mut scored: Vec<(i32, f64, &AppEntry)> = Vec::new();
    for app in apps {
        let hay = format!("{} {}", app.name, app.keywords);
        let score = pattern.score(Utf32Str::new(&hay, &mut buf), &mut matcher);
        if let Some(s) = score {
            let prefix_bonus = if app.name.to_lowercase().starts_with(&term_lower) {
                200
            } else {
                0
            };
            scored.push((s as i32 + prefix_bonus, weight_of(&app.id), app));
        }
    }
    scored.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal))
            .then_with(|| a.2.name.to_lowercase().cmp(&b.2.name.to_lowercase()))
    });
    scored
        .into_iter()
        .take(limit)
        .map(|(_, _, a)| a.clone())
        .collect()
}

pub fn search_files(
    files: &[FileEntry],
    query: &str,
    limit: usize,
    seq: u64,
    latest_seq: &AtomicU64,
) -> (Vec<FileEntry>, bool) {
    let term = query.trim();
    if term.is_empty() {
        return (Vec::new(), false);
    }
    let mut matcher = Matcher::new(Config::DEFAULT);
    let pattern = Pattern::parse(term, CaseMatching::Ignore, Normalization::Smart);
    let mut buf = Vec::new();
    let mut scored: Vec<(u32, &FileEntry)> = Vec::new();

    for (idx, file) in files.iter().enumerate() {
        if idx & 255 == 0 && seq < latest_seq.load(Ordering::Relaxed) {
            return (Vec::new(), true);
        }
        let target = format!("{} {}", file.name, file.folder);
        if let Some(s) = pattern.score(Utf32Str::new(&file.name, &mut buf), &mut matcher) {
            scored.push((s + 50, file));
        } else if let Some(s) = pattern.score(Utf32Str::new(&target, &mut buf), &mut matcher) {
            scored.push((s, file));
        }
    }
    scored.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.name.cmp(&b.1.name)));
    let out = scored
        .into_iter()
        .take(limit)
        .map(|(_, f)| f.clone())
        .collect();
    (out, false)
}

pub fn search_content(
    root: &Path,
    query: &str,
    limit: usize,
    seq: u64,
    latest_seq: &AtomicU64,
) -> (Vec<ContentMatch>, bool) {
    let q = query.trim();
    if q.is_empty() || !root.exists() {
        return (Vec::new(), false);
    }
    let escaped = regex_escape(q);
    let matcher = match RegexMatcherBuilder::new()
        .case_insensitive(true)
        .build(&escaped)
    {
        Ok(m) => m,
        Err(_) => return (Vec::new(), false),
    };
    let mut matches = Vec::new();
    let mut searcher = Searcher::new();
    let mut cancelled = false;

    let walker = ignore::WalkBuilder::new(root)
        .hidden(true)
        .git_ignore(true)
        .filter_entry(|e| {
            let name = e.file_name().to_string_lossy();
            !matches!(
                name.as_ref(),
                ".git" | "node_modules" | ".cache" | "target" | "__pycache__"
            )
        })
        .build();

    let needle = q.as_bytes();
    for entry in walker.flatten() {
        if seq < latest_seq.load(Ordering::Relaxed) {
            cancelled = true;
            break;
        }
        if matches.len() >= limit {
            break;
        }
        if !entry.file_type().map(|t| t.is_file()).unwrap_or(false) {
            continue;
        }
        let path = entry.path();
        if entry.metadata().map(|m| m.len() > 2 * 1024 * 1024).unwrap_or(true) {
            continue;
        }
        // Quick memchr pre-check on raw bytes for case-sensitive exact hits
        let _ = memchr::memmem::find(path.to_string_lossy().as_bytes(), needle);

        let path_str = path.to_string_lossy().to_string();
        let remaining = limit - matches.len();
        let mut local: Vec<ContentMatch> = Vec::new();
        let _ = searcher.search_path(
            &matcher,
            path,
            UTF8(|lnum, line| {
                let text = line.trim();
                let preview = if text.len() > 160 {
                    let mut end = 160;
                    while !text.is_char_boundary(end) {
                        end -= 1;
                    }
                    format!("{}…", &text[..end])
                } else {
                    text.to_string()
                };
                local.push(ContentMatch {
                    path: path_str.clone(),
                    line: lnum,
                    text: preview,
                });
                Ok(local.len() < remaining)
            }),
        );
        matches.extend(local);
    }

    (matches, cancelled)
}

fn regex_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        if matches!(
            c,
            '.' | '^' | '$' | '|' | '?' | '*' | '+' | '(' | ')' | '[' | ']' | '{' | '}' | '\\'
        ) {
            out.push('\\');
        }
        out.push(c);
    }
    out
}
