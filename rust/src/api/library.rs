use crate::lrc;
use crate::model::*;
use crate::scan::{self, ScanResult};
use crate::tags::{self, EditableTags, TrackInfo};
use std::path::Path;

pub fn scan_library(paths: Vec<String>) -> ScanResult {
    scan::scan_paths(&paths)
}

/// Album art bytes (JPEG/PNG...) for the player, or null.
pub fn read_cover_art(path: String) -> Option<Vec<u8>> {
    tags::read_cover(Path::new(&path))
}

<<<<<<< HEAD
=======
/// Small square cover (JPEG) for lists and grids; cached in `cache_dir`.
pub fn get_cover_thumb(path: String, cache_dir: String, size: u32) -> Option<Vec<u8>> {
    crate::cover::cover_thumb(Path::new(&path), Path::new(&cache_dir), size)
}

>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
pub fn read_track_info(path: String) -> Result<TrackInfo, String> {
    tags::read_track(Path::new(&path)).map_err(|e| e.to_string())
}

pub enum LyricsSource {
    Sidecar,
    Embedded,
    None,
}

pub struct LoadedLyrics {
    pub lyrics: Lyrics,
    pub source: LyricsSource,
}

/// Prefers the `.lrc` sidecar, then embedded lyrics.
pub fn load_lyrics(path: String) -> Result<LoadedLyrics, String> {
    let p = Path::new(&path);
    if let Ok(bytes) = std::fs::read(tags::sidecar_path(p)) {
        let text = String::from_utf8_lossy(&bytes);
        return Ok(LoadedLyrics { lyrics: lrc::parse_lrc(&text), source: LyricsSource::Sidecar });
    }
    let info = tags::read_track(p).map_err(|e| e.to_string())?;
    Ok(match info.embedded_lyrics {
        Some(t) => LoadedLyrics { lyrics: lrc::parse_lrc(&t), source: LyricsSource::Embedded },
        None => LoadedLyrics { lyrics: Lyrics::default(), source: LyricsSource::None },
    })
}

pub struct ExportRequest {
    pub audio_path: String,
    pub lyrics: Lyrics,
    pub tags: EditableTags,
    pub write_metadata: bool,
    pub embed_lyrics: bool,
    pub embed_format: LrcFormat,
    pub write_sidecar: bool,
    pub sidecar_format: LrcFormat,
    pub style: LrcStyle,
    /// Write ID3v2.3 (best Windows Explorer / mp3tag compatibility) instead of 2.4.
    pub legacy_id3: bool,
    /// Re-write the embedded cover art on every save so Explorer refreshes the thumbnail.
    pub refresh_cover: bool,
    /// Folder for the `.lrc`; `None` = next to the audio file.
    pub sidecar_dir: Option<String>,
}

pub struct ExportReport {
    pub embedded: bool,
    pub sidecar_path: Option<String>,
    pub cover_refreshed: bool,
    pub warnings: Vec<String>,
}

fn degrade_warning(l: &Lyrics, fmt: LrcFormat, target: &str) -> Option<String> {
    match fmt {
        LrcFormat::Plain => Some(format!("{target}: saved as plain text, all timing is dropped.")),
        LrcFormat::Lines if l.has_word_timing() => Some(format!("{target}: word timings are dropped (line timing only).")),
        _ => None,
    }
}

pub fn export_lyrics(req: ExportRequest) -> Result<ExportReport, String> {
    let audio = Path::new(&req.audio_path);
    let mut report = ExportReport { embedded: false, sidecar_path: None, cover_refreshed: false, warnings: vec![] };
    if req.embed_lyrics {
        report.warnings.extend(degrade_warning(&req.lyrics, req.embed_format, "Embedded tag"));
    }
    if req.write_sidecar {
        report.warnings.extend(degrade_warning(&req.lyrics, req.sidecar_format, ".lrc file"));
    }
    let cover_only = !req.embed_lyrics && !req.write_metadata && req.refresh_cover && tags::has_pictures(audio);
    if req.embed_lyrics || req.write_metadata || cover_only {
        let text = req.embed_lyrics.then(|| lrc::export_lrc_with(&req.lyrics, req.embed_format, &req.style));
        let meta = req.write_metadata.then_some(&req.tags);
        let opts = tags::WriteOpts { id3v23: req.legacy_id3, refresh_cover: req.refresh_cover };
        tags::write_tags(audio, meta, text.as_deref(), opts).map_err(|e| e.to_string())?;
        report.embedded = req.embed_lyrics;
        report.cover_refreshed = req.refresh_cover;
    }
    if req.write_sidecar {
        let mut dest = tags::sidecar_path(audio);
        if let (Some(dir), Some(name)) = (&req.sidecar_dir, dest.file_name()) {
            dest = Path::new(dir).join(name);
        }
        let text = lrc::export_lrc_with(&req.lyrics, req.sidecar_format, &req.style);
        tags::atomic_write(&dest, text.as_bytes()).map_err(|e| e.to_string())?;
        report.sidecar_path = Some(dest.to_string_lossy().into_owned());
    }
    Ok(report)
}

/// Cheap check used by the UI to warn before overwriting.
#[flutter_rust_bridge::frb(sync)]
pub fn lyrics_has_word_timing(lyrics: Lyrics) -> bool {
    lyrics.has_word_timing()
}
