mod config;
mod index;
mod ipc;
mod media;
mod search;

use index::{IndexSnapshot, LiveWatcher};
use ipc::{BinRequest, BinResponse};
use serde_json::{json, Value};
use std::env;
use std::fs;
use std::io::{self, BufRead, Write};
use std::os::unix::net::UnixListener;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use std::thread;

fn handle_bin_request(
    req: BinRequest,
    index: &Arc<RwLock<IndexSnapshot>>,
    latest_seq: &AtomicU64,
) -> BinResponse {
    match req {
        BinRequest::Ping => BinResponse::Pong,
        BinRequest::ListApps => {
            let apps = index.read().map(|g| g.apps.clone()).unwrap_or_default();
            BinResponse::Apps(apps)
        }
        BinRequest::ListWallpapers => {
            let walls = index
                .read()
                .map(|g| g.wallpapers.clone())
                .unwrap_or_default();
            BinResponse::Wallpapers(walls)
        }
        BinRequest::SearchApps {
            query,
            favourites,
            limit,
        } => {
            let apps = index.read().map(|g| g.apps.clone()).unwrap_or_default();
            BinResponse::Apps(search::rank_apps(&apps, &query, &favourites, limit))
        }
        BinRequest::SearchFiles { query, limit } => {
            let seq = latest_seq.fetch_add(1, Ordering::Relaxed) + 1;
            let files = index.read().map(|g| g.files.clone()).unwrap_or_default();
            let (found, _) = search::search_files(&files, &query, limit, seq, latest_seq);
            BinResponse::Files(found)
        }
        BinRequest::SearchContent { root, query, limit } => {
            let seq = latest_seq.fetch_add(1, Ordering::Relaxed) + 1;
            let (found, _) =
                search::search_content(PathBuf::from(root).as_path(), &query, limit, seq, latest_seq);
            BinResponse::Content(found)
        }
        BinRequest::ExtractPalette { path } => match media::extract_palette(PathBuf::from(path).as_path()) {
            Ok(p) => BinResponse::Palette(p),
            Err(e) => BinResponse::Error(e),
        },
        BinRequest::Thumbnail { path, size } => {
            match media::generate_thumbnail(PathBuf::from(path).as_path(), size) {
                Ok(p) => BinResponse::ThumbPath(p.to_string_lossy().to_string()),
                Err(e) => BinResponse::Error(e),
            }
        }
        BinRequest::Convert { expr } => BinResponse::Converted(config::convert_expr(&expr)),
        BinRequest::SshHosts => BinResponse::Ssh(config::parse_ssh_hosts()),
    }
}

fn spawn_unix_server(index: Arc<RwLock<IndexSnapshot>>, latest_seq: Arc<AtomicU64>) {
    let sock = ipc::socket_path();
    let _ = fs::remove_file(&sock);
    let Ok(listener) = UnixListener::bind(&sock) else {
        return;
    };
    thread::spawn(move || {
        for stream in listener.incoming().flatten() {
            let idx = Arc::clone(&index);
            let seq = Arc::clone(&latest_seq);
            thread::spawn(move || {
                let mut s = stream;
                if let Ok(req) = ipc::read_frame::<_, BinRequest>(&mut s) {
                    let resp = handle_bin_request(req, &idx, &seq);
                    let _ = ipc::write_frame(&mut s, &resp);
                }
            });
        }
    });
}

fn run_daemon() {
    let stdout = Arc::new(Mutex::new(io::stdout()));
    let emit = {
        let stdout = Arc::clone(&stdout);
        move |val: Value| {
            if let Ok(mut out) = stdout.lock() {
                if let Ok(line) = serde_json::to_string(&val) {
                    let _ = writeln!(out, "{line}");
                    let _ = out.flush();
                }
            }
        }
    };

    // Instant load from bincode cache, then refresh in background
    let initial = index::load_cached().unwrap_or_else(|| IndexSnapshot {
        apps: index::scan_applications(),
        wallpapers: index::scan_wallpapers(&config::wallpapers_dir()),
        files: Vec::new(),
    });
    let had_files = !initial.files.is_empty();
    let index = Arc::new(RwLock::new(initial));
    let latest_seq = Arc::new(AtomicU64::new(0));

    // Emit ready immediately so Quickshell never blocks
    let (app_count, wall_count) = index
        .read()
        .map(|g| (g.apps.len(), g.wallpapers.len()))
        .unwrap_or((0, 0));
    emit(json!({
        "event": "ready",
        "apps": app_count,
        "wallpapers": wall_count,
        "cached_files": had_files
    }));

    // Start bincode UNIX socket server
    spawn_unix_server(Arc::clone(&index), Arc::clone(&latest_seq));

    // Background refresh of full index (including $HOME file index)
    {
        let idx = Arc::clone(&index);
        let emit_bg = emit.clone();
        thread::spawn(move || {
            let fresh = index::build_full_index();
            let stats = (fresh.apps.len(), fresh.wallpapers.len(), fresh.files.len());
            if let Ok(mut guard) = idx.write() {
                *guard = fresh;
            }
            emit_bg(json!({
                "event": "index_updated",
                "apps": stats.0,
                "wallpapers": stats.1,
                "files": stats.2
            }));
        });
    }

    // Start live FS watcher with 120ms debounce & batching
    let watcher_emit = emit.clone();
    let mut watcher = LiveWatcher::start(Arc::clone(&index), Vec::new(), move |batch| {
        watcher_emit(json!({
            "event": "fs_changed",
            "count": batch.count,
            "paths": batch.paths
        }));
    })
    .ok();

    let stdin = io::stdin();
    for line in stdin.lock().lines().map_while(Result::ok) {
        let Ok(req) = serde_json::from_str::<Value>(&line) else {
            continue;
        };
        let id = req.get("id").and_then(|v| v.as_u64()).unwrap_or(0);
        let cmd = req.get("cmd").and_then(|v| v.as_str()).unwrap_or("");
        match cmd {
            "ping" => emit(json!({"id": id, "ok": true})),
            "list_apps" => {
                let apps = index.read().map(|g| g.apps.clone()).unwrap_or_default();
                emit(json!({"id": id, "apps": apps}));
            }
            "list_wallpapers" => {
                let walls = index
                    .read()
                    .map(|g| g.wallpapers.clone())
                    .unwrap_or_default();
                emit(json!({"id": id, "wallpapers": walls}));
            }
            "search_apps" => {
                let query = req.get("query").and_then(|v| v.as_str()).unwrap_or("");
                let limit = req.get("limit").and_then(|v| v.as_u64()).unwrap_or(20) as usize;
                let favs: Vec<String> = req
                    .get("favourites")
                    .and_then(|v| serde_json::from_value(v.clone()).ok())
                    .unwrap_or_default();
                let apps = index.read().map(|g| g.apps.clone()).unwrap_or_default();
                let results = search::rank_apps(&apps, query, &favs, limit);
                emit(json!({"id": id, "apps": results}));
            }
            "search_files" => {
                let query = req
                    .get("query")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                let limit = req.get("limit").and_then(|v| v.as_u64()).unwrap_or(20) as usize;
                let seq = latest_seq.fetch_add(1, Ordering::Relaxed) + 1;
                let idx = Arc::clone(&index);
                let lseq = Arc::clone(&latest_seq);
                let emit_w = emit.clone();
                thread::spawn(move || {
                    let files = idx.read().map(|g| g.files.clone()).unwrap_or_default();
                    let (found, cancelled) = search::search_files(&files, &query, limit, seq, &lseq);
                    if !cancelled {
                        emit_w(json!({"id": id, "files": found}));
                    }
                });
            }
            "search_content" => {
                let root = req
                    .get("root")
                    .and_then(|v| v.as_str())
                    .map(PathBuf::from)
                    .unwrap_or_else(config::home_dir);
                let query = req
                    .get("query")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                let limit = req.get("limit").and_then(|v| v.as_u64()).unwrap_or(40) as usize;
                let seq = latest_seq.fetch_add(1, Ordering::Relaxed) + 1;
                let lseq = Arc::clone(&latest_seq);
                let emit_w = emit.clone();
                thread::spawn(move || {
                    let (matches, cancelled) =
                        search::search_content(&root, &query, limit, seq, &lseq);
                    if !cancelled {
                        emit_w(json!({"id": id, "matches": matches}));
                    }
                });
            }
            "extract_palette" => {
                let path = req
                    .get("path")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                let emit_w = emit.clone();
                thread::spawn(move || match media::extract_palette(PathBuf::from(path).as_path()) {
                    Ok(pal) => emit_w(json!({"id": id, "palette": pal})),
                    Err(e) => emit_w(json!({"id": id, "error": e})),
                });
            }
            "thumb" => {
                let path = req
                    .get("path")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string();
                let size = req.get("size").and_then(|v| v.as_u64()).unwrap_or(320) as u32;
                let emit_w = emit.clone();
                thread::spawn(move || {
                    match media::generate_thumbnail(PathBuf::from(path).as_path(), size) {
                        Ok(p) => emit_w(json!({"id": id, "path": p.to_string_lossy()})),
                        Err(e) => emit_w(json!({"id": id, "error": e})),
                    }
                });
            }
            "convert" => {
                let expr = req.get("expr").and_then(|v| v.as_str()).unwrap_or("");
                emit(json!({"id": id, "results": config::convert_expr(expr)}));
            }
            "ssh_hosts" => {
                emit(json!({"id": id, "hosts": config::parse_ssh_hosts()}));
            }
            "watch_dir" => {
                if let Some(p) = req.get("path").and_then(|v| v.as_str()) {
                    if let Some(w) = watcher.as_mut() {
                        let _ = w.watch_dir(PathBuf::from(p).as_path());
                    }
                }
                emit(json!({"id": id, "ok": true}));
            }
            "refresh" => {
                let idx = Arc::clone(&index);
                let emit_w = emit.clone();
                thread::spawn(move || {
                    let apps = index::scan_applications();
                    let walls = index::scan_wallpapers(&config::wallpapers_dir());
                    if let Ok(mut guard) = idx.write() {
                        guard.apps = apps.clone();
                        guard.wallpapers = walls.clone();
                        index::save_cached(&guard);
                    }
                    emit_w(json!({"id": id, "apps": apps.len(), "wallpapers": walls.len()}));
                });
            }
            _ => emit(json!({"id": id, "error": format!("unknown cmd: {cmd}")})),
        }
    }
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    match args.first().map(|s| s.as_str()) {
        Some("--version") => println!("cajlatland-core {}", env!("CARGO_PKG_VERSION")),
        Some("daemon") => run_daemon(),
        Some("list-apps") => {
            let apps = index::scan_applications();
            println!("{}", serde_json::to_string(&apps).unwrap_or_else(|_| "[]".into()));
        }
        Some("list-wallpapers") => {
            let walls = index::scan_wallpapers(&config::wallpapers_dir());
            println!("{}", serde_json::to_string(&walls).unwrap_or_else(|_| "[]".into()));
        }
        Some("extract-palette") if args.len() >= 2 => {
            match media::extract_palette(PathBuf::from(&args[1]).as_path()) {
                Ok(p) => println!("{}", serde_json::to_string(&p).unwrap_or_default()),
                Err(e) => {
                    eprintln!("cajlatland-core: {e}");
                    std::process::exit(1);
                }
            }
        }
        Some("thumb") if args.len() >= 2 => {
            let size = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(320);
            match media::generate_thumbnail(PathBuf::from(&args[1]).as_path(), size) {
                Ok(p) => println!("{}", p.to_string_lossy()),
                Err(e) => {
                    eprintln!("cajlatland-core: {e}");
                    std::process::exit(1);
                }
            }
        }
        Some("search-files") if args.len() >= 2 => {
            let limit = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(20);
            let files = index::load_cached()
                .map(|s| s.files)
                .unwrap_or_else(|| index::scan_files(&config::home_dir(), 20_000));
            let seq = AtomicU64::new(1);
            let (found, _) = search::search_files(&files, &args[1], limit, 1, &seq);
            println!("{}", serde_json::to_string(&found).unwrap_or_else(|_| "[]".into()));
        }
        Some("search-content") if args.len() >= 3 => {
            let limit = args.get(3).and_then(|s| s.parse().ok()).unwrap_or(40);
            let seq = AtomicU64::new(1);
            let (found, _) =
                search::search_content(PathBuf::from(&args[1]).as_path(), &args[2], limit, 1, &seq);
            println!("{}", serde_json::to_string(&found).unwrap_or_else(|_| "[]".into()));
        }
        _ => {
            println!("cajlatland-core --version | daemon | list-apps | list-wallpapers | extract-palette <path> | thumb <path> [size] | search-files <q> [limit] | search-content <root> <q> [limit]");
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Cursor;

    #[test]
    fn fuzzy_ranking_prefers_prefix_and_frecency() {
        let apps = vec![
            index::AppEntry {
                kind: "app".into(),
                id: "other.desktop".into(),
                name: "My Kitty Tool".into(),
                subtitle: "".into(),
                keywords: "my kitty tool".into(),
                icon: "".into(),
                exec: "".into(),
                argv: None,
                wmclass: "".into(),
                categories: vec![],
            },
            index::AppEntry {
                kind: "app".into(),
                id: "kitty.desktop".into(),
                name: "Kitty".into(),
                subtitle: "Terminal".into(),
                keywords: "kitty terminal".into(),
                icon: "".into(),
                exec: "".into(),
                argv: None,
                wmclass: "".into(),
                categories: vec![],
            },
        ];
        let ranked = search::rank_apps(&apps, "kit", &[], 10);
        assert_eq!(ranked[0].id, "kitty.desktop");
    }

    #[test]
    fn bincode_ipc_roundtrip() {
        let req = BinRequest::SearchFiles {
            query: "settings".into(),
            limit: 12,
        };
        let mut buf = Vec::new();
        ipc::write_frame(&mut buf, &req).unwrap();
        let decoded: BinRequest = ipc::read_frame(&mut Cursor::new(buf)).unwrap();
        match decoded {
            BinRequest::SearchFiles { query, limit } => {
                assert_eq!(query, "settings");
                assert_eq!(limit, 12);
            }
            _ => panic!("unexpected variant"),
        }
    }

    #[test]
    fn stale_search_is_cancelled() {
        let files = (0..1000)
            .map(|i| index::FileEntry {
                path: format!("/tmp/file_{i}.txt"),
                name: format!("file_{i}.txt"),
                folder: "/tmp".into(),
                is_dir: false,
            })
            .collect::<Vec<_>>();
        let latest = AtomicU64::new(5);
        let (res, cancelled) = search::search_files(&files, "file", 10, 2, &latest);
        assert!(cancelled);
        assert!(res.is_empty());
    }

    #[test]
    fn convert_hex_and_units() {
        let c = config::convert_expr("#E8B98A");
        assert_eq!(c.len(), 2);
        assert_eq!(c[0].result, "rgb(232, 185, 138)");
        let temp = config::convert_expr("32 f in c");
        assert_eq!(temp[0].result, "0 °C");
    }

    #[test]
    fn content_grep_and_image_palette() {
        let dir = env::temp_dir().join("cajlatland_core_test_grep");
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("note.txt"), "hello graphite studio\nline two\n").unwrap();
        let latest = AtomicU64::new(1);
        let (matches, cancelled) = search::search_content(&dir, "graphite", 10, 1, &latest);
        assert!(!cancelled);
        assert_eq!(matches.len(), 1);
        assert_eq!(matches[0].line, 1);

        // Generate synthetic image and test palette extraction + thumbnail cache
        let img_path = dir.join("wall.png");
        let img = image::RgbImage::from_fn(64, 64, |_, _| image::Rgb([210, 140, 90]));
        img.save(&img_path).unwrap();
        let pal = media::extract_palette(&img_path).unwrap();
        assert_eq!(pal.background, "#0D0C0B");
        assert_eq!(pal.surface, "#1A1816");
        assert!(pal.accent.starts_with('#'));

        let thumb = media::generate_thumbnail(&img_path, 32).unwrap();
        assert!(thumb.is_file());
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn bincode_cache_roundtrip() {
        let snap = IndexSnapshot {
            apps: vec![],
            wallpapers: vec![index::WallpaperEntry {
                name: "Test".into(),
                path: "/tmp/test.jpg".into(),
                folder: "".into(),
            }],
            files: vec![],
        };
        let bytes = bincode::serialize(&snap).unwrap();
        let back: IndexSnapshot = bincode::deserialize(&bytes).unwrap();
        assert_eq!(back.wallpapers.len(), 1);
        assert_eq!(back.wallpapers[0].name, "Test");
    }
}
