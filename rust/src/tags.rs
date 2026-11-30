//! Tag reading/writing via lofty. Lyrics are stored with ItemKey::Lyrics, which lofty maps to
//! the LYRICS Vorbis comment (FLAC/OGG/Opus) and the ©lyr atom (M4A/MP4); ID3v2 (MP3) needs
//! ItemKey::UnsyncLyrics, which is written as a USLT frame. SYLT is not written (lofty has no
//! high-level API for it); USLT is the frame virtually all players read LRC text from.
use crate::error::{LyricsError, Result};
use lofty::config::WriteOptions;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::prelude::*;
use lofty::tag::{ItemKey, Tag, TagType};
use std::path::{Path, PathBuf};

#[derive(Clone, Debug, Default, PartialEq)]
pub struct TrackInfo {
    pub path: String,
    pub file_name: String,
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub album_artist: Option<String>,
    pub duration_ms: u32,
    pub embedded_lyrics: Option<String>,
    pub has_lrc_sidecar: bool,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct EditableTags {
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub album_artist: Option<String>,
}

fn terr(e: impl std::fmt::Display) -> LyricsError {
    LyricsError::Tag(e.to_string())
}

pub fn sidecar_path(audio: &Path) -> PathBuf {
    audio.with_extension("lrc")
}

pub fn read_track(path: &Path) -> Result<TrackInfo> {
    let tagged = lofty::read_from_path(path).map_err(terr)?;
    let tag = tagged.primary_tag().or_else(|| tagged.first_tag());
    let s = |v: Option<std::borrow::Cow<'_, str>>| v.map(|c| c.into_owned()).filter(|x| !x.trim().is_empty());
    Ok(TrackInfo {
        path: path.to_string_lossy().into_owned(),
        file_name: path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default(),
        title: tag.and_then(|t| s(t.title())),
        artist: tag.and_then(|t| s(t.artist())),
        album: tag.and_then(|t| s(t.album())),
        album_artist: tag.and_then(|t| s(t.get_string(ItemKey::AlbumArtist).map(std::borrow::Cow::Borrowed))),
        duration_ms: tagged.properties().duration().as_millis().min(u32::MAX as u128) as u32,
        embedded_lyrics: tag.and_then(|t| s(get_lyrics(t).map(std::borrow::Cow::Borrowed))),
        has_lrc_sidecar: sidecar_path(path).is_file(),
    })
}

fn lyrics_key(tag: &Tag) -> ItemKey {
    if tag.tag_type() == TagType::Id3v2 {
        ItemKey::UnsyncLyrics
    } else {
        ItemKey::Lyrics
    }
}

fn get_lyrics(tag: &Tag) -> Option<&str> {
    tag.get_string(ItemKey::Lyrics).or_else(|| tag.get_string(ItemKey::UnsyncLyrics))
}

fn set_opt(tag: &mut Tag, key: ItemKey, v: &Option<String>) {
    match v.as_deref().map(str::trim) {
        Some(x) if !x.is_empty() => {
            tag.insert_text(key, x.to_string());
        }
        _ => tag.remove_key(key),
    }
}

fn check_writable(path: &Path) -> Result<()> {
    let md = std::fs::metadata(path)?;
    if md.permissions().readonly() {
        return Err(LyricsError::ReadOnly(path.display().to_string()));
    }
    Ok(())
}

/// Atomically replaces `target` with `contents` (temp file + rename).
pub fn atomic_write(target: &Path, contents: &[u8]) -> Result<()> {
    if target.exists() {
        check_writable(target)?;
    }
    let tmp = target.with_extension("lyrics-tmp");
    std::fs::write(&tmp, contents)?;
    std::fs::rename(&tmp, target).map_err(|e| {
        let _ = std::fs::remove_file(&tmp);
        LyricsError::Locked(format!("{}: {e}", target.display()))
    })
}

/// Writes tags (and optionally lyrics) into a temp copy, then swaps it in. The original is
/// untouched when anything fails. `tags = None` leaves metadata fields alone. `lyrics = Some("")` removes embedded lyrics; `None` leaves them.
pub fn write_tags(path: &Path, tags: Option<&EditableTags>, lyrics: Option<&str>) -> Result<()> {
    check_writable(path)?;
    let ext = path.extension().and_then(|e| e.to_str()).unwrap_or("bin");
    let stem = path.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
    let tmp = path.with_file_name(format!("{stem}.lyrics-tmp.{ext}"));
    std::fs::copy(path, &tmp)?;
    let result = (|| -> Result<()> {
        let mut tagged = lofty::read_from_path(&tmp).map_err(terr)?;
        if tagged.primary_tag().is_none() {
            let tt = tagged.primary_tag_type();
            tagged.insert_tag(Tag::new(tt));
        }
        let tag = tagged.primary_tag_mut().ok_or_else(|| LyricsError::Tag("format does not support tags".into()))?;
        if let Some(tags) = tags {
            set_opt(tag, ItemKey::TrackTitle, &tags.title);
            set_opt(tag, ItemKey::TrackArtist, &tags.artist);
            set_opt(tag, ItemKey::AlbumTitle, &tags.album);
            set_opt(tag, ItemKey::AlbumArtist, &tags.album_artist);
        }
        match lyrics {
            Some("") => {
                tag.remove_key(ItemKey::Lyrics);
                tag.remove_key(ItemKey::UnsyncLyrics);
            }
            Some(l) => {
                let key = lyrics_key(tag);
                tag.insert_text(key, l.to_string());
            }
            None => {}
        }
        tagged.save_to_path(&tmp, WriteOptions::default()).map_err(terr)?;
        std::fs::rename(&tmp, path).map_err(|e| LyricsError::Locked(format!("{}: {e}", path.display())))
    })();
    if result.is_err() {
        let _ = std::fs::remove_file(&tmp);
    }
    result
}
