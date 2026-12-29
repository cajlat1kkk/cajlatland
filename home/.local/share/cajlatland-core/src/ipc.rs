use crate::config::{self, ConvertResult, SshHost};
use crate::index::{AppEntry, FileEntry, WallpaperEntry};
use crate::media::ExtractedPalette;
use crate::search::ContentMatch;
use serde::{Deserialize, Serialize};
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;

/// Binary IPC request frame (serialized with bincode over UNIX socket).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum BinRequest {
    Ping,
    ListApps,
    ListWallpapers,
    SearchApps {
        query: String,
        favourites: Vec<String>,
        limit: usize,
    },
    SearchFiles {
        query: String,
        limit: usize,
    },
    SearchContent {
        root: String,
        query: String,
        limit: usize,
    },
    ExtractPalette {
        path: String,
    },
    Thumbnail {
        path: String,
        size: u32,
    },
    Convert {
        expr: String,
    },
    SshHosts,
}

/// Binary IPC response frame (serialized with bincode over UNIX socket).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum BinResponse {
    Pong,
    Apps(Vec<AppEntry>),
    Wallpapers(Vec<WallpaperEntry>),
    Files(Vec<FileEntry>),
    Content(Vec<ContentMatch>),
    Palette(ExtractedPalette),
    ThumbPath(String),
    Converted(Vec<ConvertResult>),
    Ssh(Vec<SshHost>),
    Error(String),
}

pub fn socket_path() -> PathBuf {
    config::xdg_runtime_dir().join("cajlatland-core.sock")
}

pub fn write_frame<W: Write, T: Serialize>(w: &mut W, msg: &T) -> std::io::Result<()> {
    let payload = bincode::serialize(msg)
        .map_err(|e| std::io::Error::new(std::io::ErrorKind::InvalidData, e))?;
    let len = payload.len() as u32;
    w.write_all(&len.to_le_bytes())?;
    w.write_all(&payload)?;
    w.flush()
}

pub fn read_frame<R: Read, T: for<'de> Deserialize<'de>>(r: &mut R) -> std::io::Result<T> {
    let mut len_buf = [0u8; 4];
    r.read_exact(&mut len_buf)?;
    let len = u32::from_le_bytes(len_buf) as usize;
    if len > 64 * 1024 * 1024 {
        return Err(std::io::Error::new(
            std::io::ErrorKind::InvalidData,
            "frame too large",
        ));
    }
    let mut buf = vec![0u8; len];
    r.read_exact(&mut buf)?;
    bincode::deserialize(&buf)
        .map_err(|e| std::io::Error::new(std::io::ErrorKind::InvalidData, e))
}

#[allow(dead_code)]
pub fn send_request(req: &BinRequest) -> std::io::Result<BinResponse> {
    let mut stream = UnixStream::connect(socket_path())?;
    write_frame(&mut stream, req)?;
    read_frame(&mut stream)
}
