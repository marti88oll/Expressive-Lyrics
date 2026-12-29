//! Tag reading/writing via lofty. Lyrics are stored with ItemKey::Lyrics, which lofty maps to
//! the LYRICS Vorbis comment (FLAC/OGG/Opus) and the ©lyr atom (M4A/MP4); ID3v2 (MP3) needs
//! ItemKey::UnsyncLyrics, which is written as a USLT frame. SYLT is not written (lofty has no
//! high-level API for it); USLT is the frame virtually all players read LRC text from.
use crate::error::{LyricsError, Result};
use lofty::config::WriteOptions;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::prelude::*;
use lofty::picture::{MimeType, Picture, PictureType};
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
    /// Upper-case file type ("FLAC", "MP3", "M4A"...).
    pub format: String,
    pub sample_rate: u32,
    /// 0 when unknown / lossy.
    pub bit_depth: u32,
    pub bitrate_kbps: u32,
    /// Track / disc number inside the album (0 when unknown).
    pub track_no: u32,
    pub disc_no: u32,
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
        format: path.extension().map(|e| e.to_string_lossy().to_uppercase()).unwrap_or_default(),
        sample_rate: tagged.properties().sample_rate().unwrap_or(0),
        bit_depth: tagged.properties().bit_depth().map(u32::from).unwrap_or(0),
        bitrate_kbps: tagged.properties().audio_bitrate().unwrap_or(0),
        track_no: tag.and_then(|t| t.track()).unwrap_or(0),
        disc_no: tag.and_then(|t| t.disk()).unwrap_or(0),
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
    })?;
    notify_shell_updated(target);
    Ok(())
}

#[derive(Clone, Copy, Debug)]
pub struct WriteOpts {
    /// Write ID3v2.3 instead of 2.4 (what Windows Explorer / mp3tag expect).
    pub id3v23: bool,
    /// Re-write the embedded cover art (normalised MIME type) so Explorer refreshes the thumbnail.
    pub refresh_cover: bool,
}

impl Default for WriteOpts {
    fn default() -> Self {
        WriteOpts { id3v23: true, refresh_cover: true }
    }
}

fn sniff_mime(d: &[u8]) -> Option<MimeType> {
    if d.starts_with(&[0xFF, 0xD8]) {
        Some(MimeType::Jpeg)
    } else if d.starts_with(&[0x89, b'P', b'N', b'G']) {
        Some(MimeType::Png)
    } else if d.starts_with(b"GIF8") {
        Some(MimeType::Gif)
    } else if d.starts_with(b"BM") {
        Some(MimeType::Bmp)
    } else {
        None
    }
}

/// Re-inserts every picture with a MIME type detected from its bytes ("image/jpg" -> "image/jpeg")
/// and makes a lone "other" picture the front cover.
fn refresh_pictures(tag: &mut Tag) {
    let pics: Vec<Picture> = tag.pictures().to_vec();
    if pics.is_empty() {
        return;
    }
    let has_front = pics.iter().any(|p| p.pic_type() == PictureType::CoverFront);
    while !tag.pictures().is_empty() {
        tag.remove_picture(0);
    }
    for p in pics {
        let mime = sniff_mime(p.data()).or_else(|| p.mime_type().cloned());
        let ty = if !has_front && p.pic_type() == PictureType::Other { PictureType::CoverFront } else { p.pic_type() };
        let mut b = Picture::unchecked(p.data().to_vec()).pic_type(ty);
        if let Some(m) = mime {
            b = b.mime_type(m);
        }
        if let Some(d) = p.description() {
            b = b.description(d.to_string());
        }
        tag.push_picture(b.build());
    }
}

/// Front cover (or the first picture) of a file, as raw image bytes.
pub fn read_cover(path: &Path) -> Option<Vec<u8>> {
    let tagged = lofty::read_from_path(path).ok()?;
    let tag = tagged.primary_tag().or_else(|| tagged.first_tag())?;
    let pics = tag.pictures();
    let pic = pics.iter().find(|p| p.pic_type() == PictureType::CoverFront).or_else(|| pics.first())?;
    Some(pic.data().to_vec())
}

pub fn has_pictures(path: &Path) -> bool {
    lofty::read_from_path(path).ok().map(|t| t.primary_tag().or_else(|| t.first_tag()).map(|tag| !tag.pictures().is_empty()).unwrap_or(false)).unwrap_or(false)
}

/// Tells Explorer the file changed so its icon / thumbnail is rebuilt.
#[cfg(windows)]
pub fn notify_shell_updated(path: &Path) {
    use std::os::windows::ffi::OsStrExt;
    #[link(name = "shell32")]
    extern "system" {
        fn SHChangeNotify(event: i32, flags: u32, item1: *const core::ffi::c_void, item2: *const core::ffi::c_void);
    }
    let wide: Vec<u16> = path.as_os_str().encode_wide().chain(std::iter::once(0)).collect();
    // SHCNE_UPDATEITEM, SHCNF_PATHW | SHCNF_FLUSH
    unsafe { SHChangeNotify(0x0000_2000, 0x0005 | 0x1000, wide.as_ptr() as *const core::ffi::c_void, std::ptr::null()) };
}

#[cfg(not(windows))]
pub fn notify_shell_updated(_path: &Path) {}

/// Writes tags (and optionally lyrics) into a temp copy, then swaps it in. The original is
/// untouched when anything fails. `tags = None` leaves metadata fields alone. `lyrics = Some("")` removes embedded lyrics; `None` leaves them.
pub fn write_tags(path: &Path, tags: Option<&EditableTags>, lyrics: Option<&str>, opts: WriteOpts) -> Result<()> {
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
        if opts.refresh_cover {
            refresh_pictures(tag);
        }
        let mut wo = WriteOptions::default();
        wo.use_id3v23(opts.id3v23);
        tagged.save_to_path(&tmp, wo).map_err(terr)?;
        std::fs::rename(&tmp, path).map_err(|e| LyricsError::Locked(format!("{}: {e}", path.display())))?;
        notify_shell_updated(path);
        Ok(())
    })();
    if result.is_err() {
        let _ = std::fs::remove_file(&tmp);
    }
    result
}
