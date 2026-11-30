//! Folder / file scanner. Unreadable files are reported, never fatal.
use crate::tags::{read_track, TrackInfo};
use std::path::Path;
use walkdir::WalkDir;

pub const EXTENSIONS: &[&str] = &["mp3", "flac", "m4a", "mp4", "aac", "ogg", "oga", "opus", "wav"];

#[derive(Clone, Debug, Default)]
pub struct ScanResult {
    pub tracks: Vec<TrackInfo>,
    /// Human-readable "path: reason" entries for files that could not be read.
    pub errors: Vec<String>,
}

pub fn is_supported(p: &Path) -> bool {
    p.extension().and_then(|e| e.to_str()).map(|e| EXTENSIONS.contains(&e.to_ascii_lowercase().as_str())).unwrap_or(false)
}

pub fn scan_paths(paths: &[String]) -> ScanResult {
    let mut res = ScanResult::default();
    let mut seen = std::collections::HashSet::new();
    for root in paths {
        for entry in WalkDir::new(root).follow_links(true).into_iter() {
            let entry = match entry {
                Ok(e) => e,
                Err(e) => {
                    res.errors.push(e.to_string());
                    continue;
                }
            };
            if !entry.file_type().is_file() || !is_supported(entry.path()) || !seen.insert(entry.path().to_path_buf()) {
                continue;
            }
            match read_track(entry.path()) {
                Ok(t) => res.tracks.push(t),
                Err(e) => res.errors.push(format!("{}: {e}", entry.path().display())),
            }
        }
    }
    res.tracks.sort_by(|a, b| {
        (a.artist.as_deref().unwrap_or("").to_lowercase(), a.title.as_deref().unwrap_or(&a.file_name).to_lowercase())
            .cmp(&(b.artist.as_deref().unwrap_or("").to_lowercase(), b.title.as_deref().unwrap_or(&b.file_name).to_lowercase()))
    });
    res
}
