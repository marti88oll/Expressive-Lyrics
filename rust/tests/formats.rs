use rust_lib_lyrics_editor::{audio, lrc, peaks, scan, tags};
use std::path::Path;

fn fixture(dir: &Path, ext: &str) -> std::path::PathBuf {
    let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures").join(format!("tone.{ext}"));
    let dst = dir.join(format!("song.{ext}"));
    std::fs::copy(src, &dst).unwrap();
    dst
}

#[test]
fn tag_roundtrip_all_formats() {
    let dir = tempfile::tempdir().unwrap();
    let text = "[00:01.00]<00:01.00>Hi <00:01.50>there\n";
    for ext in ["mp3", "flac", "m4a", "ogg", "opus"] {
        let p = fixture(dir.path(), ext);
        let et = tags::EditableTags { title: Some("T".into()), artist: Some("A".into()), album: Some("Al".into()), album_artist: Some("AA".into()) };
<<<<<<< HEAD
        tags::write_tags(&p, Some(&et), Some(text)).unwrap_or_else(|e| panic!("{ext}: {e}"));
=======
        tags::write_tags(&p, Some(&et), Some(text), Default::default()).unwrap_or_else(|e| panic!("{ext}: {e}"));
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
        let info = tags::read_track(&p).unwrap();
        assert_eq!(info.title.as_deref(), Some("T"), "{ext}");
        assert_eq!(info.album_artist.as_deref(), Some("AA"), "{ext}");
        assert_eq!(info.embedded_lyrics.as_deref().map(str::trim), Some(text.trim()), "{ext}");
        assert!(info.duration_ms > 1000, "{ext}");
        // lyrics survive a tags-only edit; empty string removes them
<<<<<<< HEAD
        tags::write_tags(&p, Some(&et), None).unwrap();
        assert!(tags::read_track(&p).unwrap().embedded_lyrics.is_some(), "{ext}");
        tags::write_tags(&p, Some(&et), Some("")).unwrap();
=======
        tags::write_tags(&p, Some(&et), None, Default::default()).unwrap();
        assert!(tags::read_track(&p).unwrap().embedded_lyrics.is_some(), "{ext}");
        tags::write_tags(&p, Some(&et), Some(""), Default::default()).unwrap();
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
        assert!(tags::read_track(&p).unwrap().embedded_lyrics.is_none(), "{ext}");
        // no temp files left behind
        assert!(std::fs::read_dir(dir.path()).unwrap().all(|e| !e.unwrap().file_name().to_string_lossy().contains("lyrics-tmp")));
    }
}

#[test]
fn decode_and_peaks() {
    let dir = tempfile::tempdir().unwrap();
    for ext in ["mp3", "flac", "m4a", "ogg"] {
        let p = fixture(dir.path(), ext);
        let a = audio::decode_file(&p).unwrap_or_else(|e| panic!("{ext}: {e}"));
        assert!((a.duration_ms() as i64 - 1500).abs() < 150, "{ext}: {}", a.duration_ms());
        let cache = dir.path().join("cache");
        let w1 = peaks::load_or_compute(&p, &cache).unwrap();
        let w2 = peaks::load_or_compute(&p, &cache).unwrap(); // from cache
        assert_eq!(w1, w2);
    }
}

#[test]
fn malformed_files_do_not_panic() {
    let dir = tempfile::tempdir().unwrap();
    for ext in ["mp3", "flac", "m4a", "ogg"] {
        let p = dir.path().join(format!("bad.{ext}"));
        std::fs::write(&p, b"this is not audio at all").unwrap();
        assert!(tags::read_track(&p).is_err());
        assert!(audio::decode_file(&p).is_err());
<<<<<<< HEAD
        assert!(tags::write_tags(&p, None, Some("x")).is_err());
=======
        assert!(tags::write_tags(&p, None, Some("x"), Default::default()).is_err());
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
        assert_eq!(std::fs::read(&p).unwrap(), b"this is not audio at all");
    }
    let r = scan::scan_paths(&[dir.path().to_string_lossy().into_owned()]);
    assert!(r.tracks.is_empty());
    assert_eq!(r.errors.len(), 4);
}

#[test]
fn readonly_and_sidecar() {
    let dir = tempfile::tempdir().unwrap();
    let p = fixture(dir.path(), "mp3");
    let mut perm = std::fs::metadata(&p).unwrap().permissions();
    perm.set_readonly(true);
    std::fs::set_permissions(&p, perm.clone()).unwrap();
<<<<<<< HEAD
    let err = tags::write_tags(&p, None, Some("x")).unwrap_err();
=======
    let err = tags::write_tags(&p, None, Some("x"), Default::default()).unwrap_err();
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
    assert!(matches!(err, rust_lib_lyrics_editor::error::LyricsError::ReadOnly(_)));
    #[allow(clippy::permissions_set_readonly_false)]
    perm.set_readonly(false);
    std::fs::set_permissions(&p, perm).unwrap();

    let l = lrc::parse_lrc("[00:01.00]x");
    tags::atomic_write(&tags::sidecar_path(&p), lrc::export_lrc(&l, rust_lib_lyrics_editor::model::LrcFormat::Lines).as_bytes()).unwrap();
    let r = scan::scan_paths(&[dir.path().to_string_lossy().into_owned()]);
    assert_eq!(r.tracks.len(), 1);
    assert!(r.tracks[0].has_lrc_sidecar);
}
<<<<<<< HEAD
=======

#[test]
fn cover_is_rewritten_as_id3v23_with_jpeg_mime() {
    let dir = tempfile::tempdir().unwrap();
    let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/tone_cover.mp3");
    let p = dir.path().join("song.mp3");
    std::fs::copy(src, &p).unwrap();
    assert!(tags::has_pictures(&p));
    tags::write_tags(&p, None, None, tags::WriteOpts { id3v23: true, refresh_cover: true }).unwrap();
    assert!(tags::has_pictures(&p));
    let bytes = std::fs::read(&p).unwrap();
    assert_eq!(&bytes[0..3], b"ID3");
    assert_eq!(bytes[3], 3, "ID3v2.3 expected");
    assert!(bytes.windows(10).any(|w| w == b"image/jpeg"), "jpeg mime expected");
    // 2.4 when asked
    tags::write_tags(&p, None, None, tags::WriteOpts { id3v23: false, refresh_cover: false }).unwrap();
    assert_eq!(std::fs::read(&p).unwrap()[3], 4);
    // a file without a cover is not touched by the cover-only path
    let plain = fixture(dir.path(), "flac");
    assert!(!tags::has_pictures(&plain));
}

#[test]
fn cover_and_format_info() {
    let dir = tempfile::tempdir().unwrap();
    let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/tone_cover.mp3");
    let p = dir.path().join("song.mp3");
    std::fs::copy(src, &p).unwrap();
    let cover = tags::read_cover(&p).expect("cover");
    assert!(cover.starts_with(&[0xFF, 0xD8]));
    let info = tags::read_track(&p).unwrap();
    assert_eq!(info.format, "MP3");
    assert_eq!(info.sample_rate, 44_100);
    assert!(info.bitrate_kbps > 0);
    let flac = tags::read_track(&fixture(dir.path(), "flac")).unwrap();
    assert_eq!(flac.format, "FLAC");
    assert_eq!(flac.sample_rate, 44_100);
    assert!(flac.bit_depth > 0, "flac bit depth: {}", flac.bit_depth);
    assert!(tags::read_cover(&fixture(dir.path(), "ogg")).is_none());
}

#[test]
fn cover_thumbnails_are_cached() {
    let dir = tempfile::tempdir().unwrap();
    let cache = dir.path().join("cache");
    let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/tone_cover.mp3");
    let p = dir.path().join("song.mp3");
    std::fs::copy(src, &p).unwrap();
    let t1 = rust_lib_lyrics_editor::cover::cover_thumb(&p, &cache, 48).expect("thumb");
    let img = image::load_from_memory(&t1).unwrap();
    assert_eq!((img.width(), img.height()), (48, 48));
    assert_eq!(rust_lib_lyrics_editor::cover::cover_thumb(&p, &cache, 48).unwrap(), t1); // from the cache
    let flac = fixture(dir.path(), "flac");
    assert!(rust_lib_lyrics_editor::cover::cover_thumb(&flac, &cache, 48).is_none());
    assert!(rust_lib_lyrics_editor::cover::cover_thumb(&flac, &cache, 48).is_none()); // negative cache
}
>>>>>>> 38c2e3e (Lyrics Editor 1.0.0)
